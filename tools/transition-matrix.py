#!/usr/bin/env python3
"""transition-matrix: measure 2-layer state transition & input guard coverage on MAME-verified cases.

Architecture plan: docs/transition-matrix-plan.md
Specification:     knowledge/maps/transitions.yaml

    python3 tools/transition-matrix.py report [--out FILE] [--no-cache] [--cases NAME ...]
    python3 tools/transition-matrix.py report --update-baseline
    python3 tools/transition-matrix.py check [--no-cache]

Rules enforced:
1. Only frames inside `compared` ranges of MAME-verified cases (tests/cases/*.yaml) count.
   Frames in `skip`, outside `compared`, or on steps with MAPPY_TEST_POKE state-setup pokes
   are never counted toward coverage.
2. Layer 1A state machines are closed N x (N - 1) grids: every off-diagonal pair not listed
   under `valid_transitions` is automatically `impossible` and must have 0 occurrences.
3. Layer 1B `guarded` rows only count as COVERED when a MAME-compared step actually delivers
   the guarded input stimulus during that state with 0 invariant violations.
"""

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
import cases as case_lib  # noqa: E402

SPEC_PATH = ROOT / "knowledge" / "maps" / "transitions.yaml"
BASELINE_PATH = ROOT / "tests" / "cases" / "coverage" / "transitions-baseline.txt"
DEFAULT_REPORT = ROOT / "build" / "transitions" / "report.md"
CACHE_DIR = ROOT / "build" / "transitions" / "cache"
DEFAULT_PROGRAM = ROOT / "reimpl" / "mappy"
MASTERS_DIR = ROOT / "tests" / "masters"

# Custom cases that do not boot from power-on in mansion play are excluded from cold-boot tracing.
NON_COLDBOOT_CUSTOM_CASES = {"name-entry-tail"}


class MatrixError(Exception):
    pass


def camel_to_snake(name):
    s1 = re.sub(r"(.)([A-Z][a-z]+)", r"\1_\2", name)
    return re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", s1).lower()


def parse_cpp_enum_states(header_path, enum_name):
    """Extract enum class values from a C++ header and convert CamelCase to snake_case."""
    text = header_path.read_text()
    pattern = rf"enum\s+class\s+{re.escape(enum_name)}\s*\{{([^}}]+)\}}"
    m = re.search(pattern, text, re.DOTALL)
    if not m:
        raise MatrixError(f"{header_path}: enum class {enum_name} not found")
    states = []
    for raw_line in m.group(1).splitlines():
        line = raw_line.split("//", 1)[0].strip()
        if not line:
            continue
        for part in line.split(","):
            token = part.split("=", 1)[0].strip()
            if token:
                states.append(camel_to_snake(token))
    return states


def load_spec(path=SPEC_PATH):
    if not path.exists():
        raise MatrixError(f"missing spec {path}")
    data = yaml.safe_load(path.read_text()) or {}
    if data.get("schema_version") != 1:
        raise MatrixError(f"{path}: expected schema_version 1")

    seen_ids = set()

    for sm in data.get("layer1_state_machines") or []:
        sm_id = sm.get("id")
        if not sm_id:
            raise MatrixError("layer1_state_machines entry missing id")
        states = sm.get("states") or []
        if len(states) < 2 or len(states) != len(set(states)):
            raise MatrixError(f"state machine {sm_id}: states must be unique and >= 2")
        state_set = set(states)

        if sm.get("actor_header") and sm.get("enum_name"):
            hdr = ROOT / sm["actor_header"]
            cpp_states = set(parse_cpp_enum_states(hdr, sm["enum_name"]))
            excluded = {e["state"] for e in (sm.get("excluded_states") or [])}
            unknown_excl = excluded - cpp_states
            if unknown_excl:
                raise MatrixError(f"{sm_id}: excluded_states not in C++ enum: {sorted(unknown_excl)}")
            expected = cpp_states - excluded
            if state_set != expected:
                missing = sorted(expected - state_set)
                extra = sorted(state_set - expected)
                raise MatrixError(
                    f"{sm_id}: states out of sync with {sm['actor_header']}::{sm['enum_name']} "
                    f"(missing={missing}, extra={extra})"
                )

        pairs = set()
        for tr in sm.get("valid_transitions") or []:
            tid = tr.get("id")
            if not tid or tid in seen_ids:
                raise MatrixError(f"{sm_id}: duplicate or missing transition id {tid!r}")
            seen_ids.add(tid)
            frm, to = tr.get("from"), tr.get("to")
            if frm not in state_set or to not in state_set or frm == to:
                raise MatrixError(f"{tid}: invalid pair ({frm!r} -> {to!r})")
            if (frm, to) in pairs:
                raise MatrixError(f"{tid}: duplicate pair ({frm!r} -> {to!r})")
            pairs.add((frm, to))
            if not tr.get("summary") or not tr.get("rom_evidence"):
                raise MatrixError(f"{tid}: summary and rom_evidence are required")

    for row in data.get("layer1_input_guards") or []:
        gid = row.get("id")
        if not gid or gid in seen_ids:
            raise MatrixError(f"layer1_input_guards: duplicate or missing id {gid!r}")
        seen_ids.add(gid)
        if row.get("kind") not in ("active", "guarded"):
            raise MatrixError(f"{gid}: kind must be 'active' or 'guarded'")
        if not row.get("state") or not row.get("stimulus") or not row.get("summary") or not row.get("rom_evidence"):
            raise MatrixError(f"{gid}: state, stimulus, summary, and rom_evidence are required")

    for row in data.get("layer2_equivalence_classes") or []:
        cid = row.get("id")
        if not cid or cid in seen_ids:
            raise MatrixError(f"layer2_equivalence_classes: duplicate or missing id {cid!r}")
        seen_ids.add(cid)
        if not row.get("category") or not row.get("summary") or not row.get("rom_evidence"):
            raise MatrixError(f"{cid}: category, summary, and rom_evidence are required")

    return data


def parse_poke_steps(reimpl_poke):
    """Return set of reimpl step indices that inject test pokes (plus step-1 for pre-picture pokes)."""
    steps = set()
    if not reimpl_poke:
        return steps
    for item in str(reimpl_poke).split(";"):
        item = item.strip()
        if not item or ":" not in item:
            continue
        st_str, rest = item.split(":", 1)
        try:
            st = int(st_str)
        except ValueError:
            continue
        cmd = rest.split("=", 1)[0].strip()
        # Only actor/trampoline/round/trap placement pokes alter gameplay state directly.
        if cmd not in ("hud", "hudpoke", "bonuslife", "top5", "nametick", "goroanim"):
            steps.add(st)
            if cmd == "clear" and st > 0:
                steps.add(st - 1)
    return steps


def build_step_inputs(case, max_step):
    """Reconstruct exact per-step button state matching InputScript::step_events."""
    off = case["master_start"]
    raw_events = []
    order = 0
    inputs_file = MASTERS_DIR / f"{case['scenario']}.inputs"
    lines = inputs_file.read_text().splitlines() if inputs_file.exists() else []
    lines = list(lines) + list(case.get("extra_inputs") or [])

    for raw in lines:
        clean = raw.split("#", 1)[0].strip()
        if not clean:
            continue
        parts = clean.split()
        if len(parts) != 3:
            continue
        step = int(parts[0]) - off
        if step < 0:
            continue
        raw_events.append((step, order, parts[1], parts[2] == "press"))
        order += 1

    raw_events.sort(key=lambda e: (e[0], e[1]))

    held = {"p1_left": False, "p1_right": False, "p1_button": False}
    cursor = 0
    per_step = []
    for s in range(max_step + 1):
        door_pressed = False
        while cursor < len(raw_events) and raw_events[cursor][0] <= s:
            _, _, btn, pressed = raw_events[cursor]
            cursor += 1
            if btn in held:
                prev = held[btn]
                held[btn] = pressed
                if btn == "p1_button" and (not prev) and pressed:
                    door_pressed = True
        per_step.append({
            "left": held["p1_left"],
            "right": held["p1_right"],
            "door_held": held["p1_button"],
            "door_pressed": door_pressed,
        })
    return per_step


def mappy_triggered_door(s0, s1):
    """Detect whether Mappy's button press moved a door between s0 and s1.

    Cats never close an open door and never open a power door; a cat only opens
    a closed normal door when standing/walking on that door's floor within 24 px.
    """
    doors0 = s0.get("doors") or []
    doors1 = s1.get("doors") or []
    if len(doors0) != len(doors1):
        return False
    cats0 = s0.get("cats") or []
    for d0, d1 in zip(doors0, doors1):
        if d0.get("open") and d1.get("closing"):
            return True
        if d0.get("closed") and d1.get("opening"):
            if d0.get("power"):
                return True
            door_floor_uy = d0["y"] + 8.0
            cat_near = any(
                c.get("active")
                and abs(c["y"] - door_floor_uy) < 6.0
                and (d0["x"] - 16.0 <= c["x"] <= d0["x"] + 28.0)
                for c in cats0
            )
            if not cat_near:
                return True
    return False


def door_state_of(d):
    if d.get("opening"):
        return "opening"
    if d.get("closing"):
        return "closing"
    if d.get("open"):
        return "open"
    return "closed"


def microwave_state_of(mw):
    if not mw:
        return "inactive"
    if mw.get("active"):
        return "beam"
    if mw.get("score"):
        return "score_popup"
    return "inactive"


def goro_hiding_state_of(snap):
    for c in snap.get("cats") or []:
        if c.get("kind") == "goro":
            if c.get("surprised"):
                return "surprised"
            if c.get("hiding") and c.get("state") == "idle":
                return "hiding"
            return "patrol"
    return None


def analyze_trace(case_name, states, step_inputs, compared_frames, master_start, poke_steps, spec):
    """Analyze a single case's JSONL trace and return hits & violations."""
    l1_hits = {}       # (machine_id, from, to) -> [first_frame, count]
    l1_violations = [] # list of strings
    guard_hits = {}    # guard_id -> [first_frame, count]
    guard_violations = []
    l2_hits = {}       # class_id -> [first_frame, count]

    valid_maps = {}
    state_sets = {}
    for sm in spec.get("layer1_state_machines") or []:
        sm_id = sm["id"]
        state_sets[sm_id] = set(sm["states"])
        valid_maps[sm_id] = {(t["from"], t["to"]): t["id"] for t in (sm.get("valid_transitions") or [])}

    def record(table, key, frame):
        if key not in table:
            table[key] = [frame, 1]
        else:
            table[key][1] += 1

    # Context trackers across consecutive active_play frames:
    fall_origin_kind = None      # "upper_hop" | "ceiling" | "rebound" | "other"
    fall_through_start_y = None
    rise_start_y = None
    rise_latched_at_3px_edge = False
    mw_swept_cats = set()        # cat indices swept during current active microwave beam
    mw_swept_goro = False
    door_knocked_cats = set()    # cat indices that entered door_knockback -> stunned -> blinking
    goro_door_knocked = False
    chimney_dropping_cats = set()
    had_pairs_before_respawn = False
    prev_lives = None
    prev_round = None

    for s in range(len(states) - 1):
        s0 = states[s]
        s1 = states[s + 1]
        f0 = master_start + s
        f1 = f0 + 1

        if s0.get("scene_phase") != "active_play":
            # Round clear can be deferred while a microwave wave/score is still running (e.g. wave-clear).
            if (s0.get("scene_phase") == "round_clear"
                    and f0 in compared_frames and f1 in compared_frames and s not in poke_steps
                    and microwave_state_of(s0.get("microwave")) in ("beam", "score_popup")):
                record(l2_hits, "L2-MW-DEFER-CLEAR", f"{case_name}:{f0}")

            # ---------------- Suite 5: Bonus Round (Layer 1A, 1B, 2) ---
            sp0 = s0.get("scene_phase") or ""
            sp1 = s1.get("scene_phase") or ""
            if (sp0.startswith("bonus_") and sp1.startswith("bonus_")
                    and f0 in compared_frames and f1 in compared_frames and s not in poke_steps):
                bp0 = sp0[len("bonus_"):]
                bp1 = sp1[len("bonus_"):]
                if "bonus_phase" in state_sets and bp0 and bp1 and bp0 != bp1:
                    bp_states = state_sets["bonus_phase"]
                    if bp0 in bp_states and bp1 in bp_states:
                        tid = valid_maps["bonus_phase"].get((bp0, bp1))
                        if tid:
                            record(l1_hits, tid, f"{case_name}:{f0}")
                        else:
                            l1_violations.append(
                                f"bonus_phase impossible transition {bp0} -> {bp1} at {case_name}:{f0}"
                            )
                bm0 = s0.get("mappy")
                bm1 = s1.get("mappy")
                if ("bonus_mappy" in state_sets and bp0 == "playing" and bp1 == "playing"
                        and bm0 and bm1 and bm0["state"] != bm1["state"]):
                    bms0, bms1 = bm0["state"], bm1["state"]
                    bm_states = state_sets["bonus_mappy"]
                    if bms0 in bm_states and bms1 in bm_states:
                        tid = valid_maps["bonus_mappy"].get((bms0, bms1))
                        if tid:
                            record(l1_hits, tid, f"{case_name}:{f0}")
                        else:
                            l1_violations.append(
                                f"bonus_mappy impossible transition {bms0} -> {bms1} at {case_name}:{f0}"
                            )
                # Layer 1B & 2 for Bonus Round
                if bp0 == "playing" and bp1 == "end_pause":
                    if s1.get("lives", 0) < s0.get("lives", 0):
                        guard_violations.append(f"GUARD-BONUS-NO-DEATH lost a life in bonus at {case_name}:{f0}")
                    else:
                        record(guard_hits, "GUARD-BONUS-NO-DEATH", f"{case_name}:{f0}")
                        if bm0 and bm0["y"] >= 235.0:
                            record(l2_hits, "L2-BONUS-FALL-OUT-END", f"{case_name}:{f0}")
                brem0 = s0.get("items_remaining")
                brem1 = s1.get("items_remaining")
                if bp0 == "playing" and brem0 is not None and brem1 is not None and brem1 < brem0:
                    if bp1 == "goro_reveal":
                        record(l2_hits, "L2-BONUS-POP-GORO-BALLOON", f"{case_name}:{f0}")
                    else:
                        record(l2_hits, "L2-BONUS-POP-RED-BALLOON", f"{case_name}:{f0}")
                if bp0 == "playing" and bp1 == "goro_reveal":
                    record(l2_hits, "L2-BONUS-POP-GORO-BALLOON", f"{case_name}:{f0}")
                if (bp0 == "end_pause" and bp1 == "tally" and brem1 == 0) or (
                    bp0 == "tally" and bp1 == "tally" and (s1.get("score", 0) - s0.get("score", 0)) >= 10000
                ):
                    record(l2_hits, "L2-BONUS-PERFECT-CLEAR", f"{case_name}:{f0}")

            fall_origin_kind = None
            fall_through_start_y = None
            rise_start_y = None
            rise_latched_at_3px_edge = False
            mw_swept_cats.clear()
            mw_swept_goro = False
            door_knocked_cats.clear()
            goro_door_knocked = False
            chimney_dropping_cats.clear()
            continue

        m0 = s0.get("mappy")
        m1 = s1.get("mappy")
        if not m0 or not m1:
            continue

        st0 = m0["state"]
        st1 = m1["state"]

        # Track context even across skipped frames so geometric origins stay accurate,
        # unless a poke teleport happened on this step.
        if s in poke_steps:
            fall_origin_kind = None
            fall_through_start_y = None
            rise_start_y = None
            rise_latched_at_3px_edge = False
            mw_swept_cats.clear()
            mw_swept_goro = False
            door_knocked_cats.clear()
            goro_door_knocked = False
            chimney_dropping_cats.clear()
            continue

        prev_fall_origin = fall_origin_kind
        prev_ft_start_y = fall_through_start_y
        prev_rise_start_y = rise_start_y
        prev_latched_3px = rise_latched_at_3px_edge

        if st0 != "shaft_fall" and st1 == "shaft_fall":
            if st0 == "hop_off_ledge":
                fall_origin_kind = "upper_hop"
            elif st0 == "ceiling_bounce":
                fall_origin_kind = "ceiling"
            elif st0 == "wall_rebound":
                fall_origin_kind = "rebound"
            else:
                fall_origin_kind = "other"
        elif st1 != "shaft_fall":
            fall_origin_kind = None

        if st0 != "fall_through" and st1 == "fall_through":
            fall_through_start_y = m0["y"]
        elif st1 != "fall_through":
            fall_through_start_y = None

        if st0 != "trampoline_rise" and st1 == "trampoline_rise":
            rise_start_y = m1["y"]
            rise_latched_at_3px_edge = False
        elif st0 == "trampoline_rise" and st1 == "trampoline_rise":
            if m0.get("aim_dir", 0) == 0 and m1.get("aim_dir", 0) != 0 and prev_rise_start_y is not None:
                # Base floor is ~7..11 px above rise_start_y; latching right at fl_uy - 3 holds y for 1 extra step.
                risen = prev_rise_start_y - m0["y"]
                if 4.0 <= risen <= 12.0 and abs(m1["y"] - m0["y"]) < 1e-6:
                    rise_latched_at_3px_edge = True
        elif st1 != "trampoline_rise":
            rise_start_y = None
            rise_latched_at_3px_edge = False

        # Track microwave swept cats across beam lifetime (even across skipped frames).
        mw0_state = microwave_state_of(s0.get("microwave"))
        mw1_state = microwave_state_of(s1.get("microwave"))
        if mw0_state != "beam" and mw1_state == "beam":
            mw_swept_cats.clear()
            mw_swept_goro = False
        if mw1_state == "beam":
            for ci, c1 in enumerate(s1.get("cats") or []):
                if c1.get("swept"):
                    mw_swept_cats.add(ci)
                    if c1.get("kind") == "goro":
                        mw_swept_goro = True
        elif mw0_state != "beam" and mw1_state != "beam":
            mw_swept_cats.clear()
            mw_swept_goro = False

        # Track respawn pair-reset across lives within the same round.
        r0 = s0.get("round")
        l0 = s0.get("lives")
        p0 = s0.get("item_pairs")
        if prev_round is not None and r0 == prev_round and prev_lives is not None and l0 is not None and l0 < prev_lives:
            if had_pairs_before_respawn and p0 == 0 and f0 in compared_frames:
                record(l2_hits, "L2-ITEM-RESPAWN-RESETS-PAIRS", f"{case_name}:{f0}")
            had_pairs_before_respawn = False
        elif prev_round is not None and r0 != prev_round:
            had_pairs_before_respawn = False
        if p0 is not None and p0 > 0:
            had_pairs_before_respawn = True
        prev_round = r0
        prev_lives = l0

        # Strictly require BOTH frames to be inside MAME-compared ranges!
        if f0 not in compared_frames or f1 not in compared_frames:
            continue

        if s1.get("scene_phase") not in ("active_play", "caught_and_death", "round_clear"):
            continue

        inp = step_inputs[s] if s < len(step_inputs) else {
            "left": False, "right": False, "door_held": False, "door_pressed": False
        }
        left_held = inp["left"]
        right_held = inp["right"]
        door_pressed = inp["door_pressed"]

        # ---------------- Layer 1A: Mappy state machine ----------------
        mappy_states = state_sets["mappy"]
        if st0 in mappy_states and st1 in mappy_states and st0 != st1:
            tid = valid_maps["mappy"].get((st0, st1))
            if tid:
                record(l1_hits, tid, f"{case_name}:{f0}")
            else:
                l1_violations.append(f"mappy impossible transition {st0} -> {st1} at {case_name}:{f0}")

        # ---------------- Layer 1A: Trampoline fatigue -----------------
        tr0 = s0.get("trampolines") or []
        tr1 = s1.get("trampolines") or []
        if len(tr0) == len(tr1):
            t_states = state_sets["trampoline_fatigue"]
            for idx, (t0, t1) in enumerate(zip(tr0, tr1)):
                b0, b1 = t0["bounces"], t1["bounces"]
                if b0 in t_states and b1 in t_states and b0 != b1:
                    tid = valid_maps["trampoline_fatigue"].get((b0, b1))
                    if tid:
                        record(l1_hits, tid, f"{case_name}:{f0}")
                    else:
                        l1_violations.append(
                            f"trampoline_fatigue impossible transition {b0} -> {b1} "
                            f"(slot {idx}) at {case_name}:{f0}"
                        )

        # ---------------- Layer 1A: Door state machine -----------------
        doors0 = s0.get("doors") or []
        doors1 = s1.get("doors") or []
        if "door" in state_sets and len(doors0) == len(doors1) and s1.get("scene_phase") == "active_play":
            d_states = state_sets["door"]
            for idx, (a, b) in enumerate(zip(doors0, doors1)):
                ds0, ds1 = door_state_of(a), door_state_of(b)
                if ds0 in d_states and ds1 in d_states and ds0 != ds1:
                    tid = valid_maps["door"].get((ds0, ds1))
                    if tid:
                        record(l1_hits, tid, f"{case_name}:{f0}")
                    else:
                        l1_violations.append(
                            f"door impossible transition {ds0} -> {ds1} (slot {idx}) at {case_name}:{f0}"
                        )

        # ---------------- Layer 1A: Microwave state machine ------------
        if "microwave" in state_sets and mw0_state != mw1_state:
            mw_states = state_sets["microwave"]
            if mw0_state in mw_states and mw1_state in mw_states:
                tid = valid_maps["microwave"].get((mw0_state, mw1_state))
                if tid:
                    record(l1_hits, tid, f"{case_name}:{f0}")
                else:
                    l1_violations.append(
                        f"microwave impossible transition {mw0_state} -> {mw1_state} at {case_name}:{f0}"
                    )

        # ---------------- Layer 1A: Item pair chain (Suite 3) ----------
        p0 = s0.get("item_pairs")
        p1 = s1.get("item_pairs")
        if ("item_pair_chain" in state_sets and p0 is not None and p1 is not None
                and p0 != p1 and s1.get("scene_phase") in ("active_play", "round_clear")
                and s0.get("round") == s1.get("round") and s0.get("lives") == s1.get("lives")):
            ip_states = state_sets["item_pair_chain"]
            if p0 in ip_states and p1 in ip_states:
                tid = valid_maps["item_pair_chain"].get((p0, p1))
                if tid:
                    record(l1_hits, tid, f"{case_name}:{f0}")
                else:
                    l1_violations.append(
                        f"item_pair_chain impossible transition {p0} -> {p1} at {case_name}:{f0}"
                    )

        # ---------------- Layer 1A: Goro hiding lifecycle (Suite 3) ----
        gh0 = goro_hiding_state_of(s0)
        gh1 = goro_hiding_state_of(s1)
        if ("goro_hiding" in state_sets and gh0 is not None and gh1 is not None
                and gh0 != gh1 and s1.get("scene_phase") == "active_play"):
            gh_states = state_sets["goro_hiding"]
            if gh0 in gh_states and gh1 in gh_states:
                tid = valid_maps["goro_hiding"].get((gh0, gh1))
                if tid:
                    record(l1_hits, tid, f"{case_name}:{f0}")
                else:
                    l1_violations.append(
                        f"goro_hiding impossible transition {gh0} -> {gh1} at {case_name}:{f0}"
                    )

        # ---------------- Layer 1A: Hurry-Up stage (Suite 4) -----------
        hs0 = s0.get("hurry_stage")
        hs1 = s1.get("hurry_stage")
        if ("hurry_stage" in state_sets and hs0 is not None and hs1 is not None
                and hs0 != hs1 and s0.get("scene_phase") == "active_play"
                and s1.get("scene_phase") == "active_play"
                and s0.get("round") == s1.get("round") and s0.get("lives") == s1.get("lives")):
            hs_states = state_sets["hurry_stage"]
            if hs0 in hs_states and hs1 in hs_states:
                tid = valid_maps["hurry_stage"].get((hs0, hs1))
                if tid:
                    record(l1_hits, tid, f"{case_name}:{f0}")
                else:
                    l1_violations.append(
                        f"hurry_stage impossible transition {hs0} -> {hs1} at {case_name}:{f0}"
                    )

        # ---------------- Layer 1A: Gosenzo state machine (Suite 4) ----
        gos0 = s0.get("gosenzo")
        gos1 = s1.get("gosenzo")
        gs0 = gos0.get("state") if gos0 else None
        gs1 = gos1.get("state") if gos1 else None
        if ("gosenzo" in state_sets and gs0 is not None and gs1 is not None
                and gs0 != gs1 and s0.get("scene_phase") == "active_play"
                and s1.get("scene_phase") == "active_play"
                and s0.get("round") == s1.get("round") and s0.get("lives") == s1.get("lives")):
            gs_states = state_sets["gosenzo"]
            if gs0 in gs_states and gs1 in gs_states:
                tid = valid_maps["gosenzo"].get((gs0, gs1))
                if tid:
                    record(l1_hits, tid, f"{case_name}:{f0}")
                else:
                    l1_violations.append(
                        f"gosenzo impossible transition {gs0} -> {gs1} at {case_name}:{f0}"
                    )

        # ---------------- Layer 1A: Bell & TrapFloor (Suite 5) ---------
        bells0 = s0.get("bells") or []
        bells1 = s1.get("bells") or []
        if "bell" in state_sets and len(bells0) == len(bells1) and s1.get("scene_phase") == "active_play":
            b_states = state_sets["bell"]
            for bi, (b0, b1) in enumerate(zip(bells0, bells1)):
                bs0, bs1 = b0.get("state"), b1.get("state")
                if bs0 != bs1 and bs0 in b_states and bs1 in b_states:
                    tid = valid_maps["bell"].get((bs0, bs1))
                    if tid:
                        record(l1_hits, tid, f"{case_name}:{f0}")
                    else:
                        l1_violations.append(
                            f"bell impossible transition {bs0} -> {bs1} (slot {bi}) at {case_name}:{f0}"
                        )

        traps0 = s0.get("trap_floors") or []
        traps1 = s1.get("trap_floors") or []
        if "trap_floor" in state_sets and len(traps0) == len(traps1) and s1.get("scene_phase") == "active_play":
            tf_states = state_sets["trap_floor"]
            for ti, (tf0, tf1) in enumerate(zip(traps0, traps1)):
                ts0, ts1 = tf0.get("state"), tf1.get("state")
                if ts0 != ts1 and ts0 in tf_states and ts1 in tf_states:
                    tid = valid_maps["trap_floor"].get((ts0, ts1))
                    if tid:
                        record(l1_hits, tid, f"{case_name}:{f0}")
                    else:
                        l1_violations.append(
                            f"trap_floor impossible transition {ts0} -> {ts1} (slot {ti}) at {case_name}:{f0}"
                        )

        # ---------------- Layer 1B: Input Guards -----------------------
        door_moved_by_mappy = mappy_triggered_door(s0, s1)

        if st0 == "on_floor" and not s0.get("caught"):
            if left_held and not right_held:
                if m1["x"] < m0["x"] or st1 == "hop_off_ledge":
                    record(guard_hits, "GUARD-FLOOR-MOVE-LEFT", f"{case_name}:{f0}")
            if right_held and not left_held:
                if m1["x"] > m0["x"] or st1 == "hop_off_ledge":
                    record(guard_hits, "GUARD-FLOOR-MOVE-RIGHT", f"{case_name}:{f0}")
            if left_held and right_held:
                if m1["x"] < m0["x"] or st1 == "hop_off_ledge":
                    record(guard_hits, "GUARD-FLOOR-BOTH-DIRS", f"{case_name}:{f0}")
                elif m1["x"] > m0["x"]:
                    guard_violations.append(f"GUARD-FLOOR-BOTH-DIRS moved right instead of left at {case_name}:{f0}")
            if door_pressed and door_moved_by_mappy:
                record(guard_hits, "GUARD-FLOOR-DOOR-PRESS", f"{case_name}:{f0}")
            if door_pressed:
                any_swinging0 = any(d.get("mappy_req") for d in doors0)
                started_open = any(
                    a.get("closed") and b.get("opening")
                    and abs((a["y"] + 8.0) - m0["y"]) < 6.0 and abs(a["x"] - m0["x"]) <= 40.0
                    for a, b in zip(doors0, doors1)
                ) if len(doors0) == len(doors1) else False
                started_close = any(
                    a.get("open") and b.get("closing")
                    and abs((a["y"] + 8.0) - m0["y"]) < 6.0 and abs(a["x"] - m0["x"]) <= 40.0
                    for a, b in zip(doors0, doors1)
                ) if len(doors0) == len(doors1) else False
                if started_open:
                    record(guard_hits, "GUARD-DOOR-BTN-ACTIVE-OPEN", f"{case_name}:{f0}")
                if started_close:
                    record(guard_hits, "GUARD-DOOR-BTN-ACTIVE-CLOSE", f"{case_name}:{f0}")
                if any_swinging0:
                    if door_moved_by_mappy:
                        guard_violations.append(
                            f"GUARD-DOOR-BTN-MID-SWING started door while swinging at {case_name}:{f0}"
                        )
                    else:
                        record(guard_hits, "GUARD-DOOR-BTN-MID-SWING", f"{case_name}:{f0}")
                elif not door_moved_by_mappy:
                    near_any = any(
                        abs((d["y"] + 8.0) - m0["y"]) < 6.0 and abs(d["x"] - m0["x"]) <= 40.0
                        for d in doors0
                    )
                    if not near_any:
                        record(guard_hits, "GUARD-DOOR-BTN-NO-DOOR", f"{case_name}:{f0}")

        elif st0 == "hop_off_ledge":
            hop_dir = 1 if m0["facing_right"] else -1
            opp = (hop_dir > 0 and left_held and not right_held) or (hop_dir < 0 and right_held and not left_held)
            if opp:
                if st1 == "hop_off_ledge" and (m1["x"] - m0["x"]) * hop_dir < -1e-6:
                    guard_violations.append(f"GUARD-HOP-OPPOSITE-DIR reversed mid-hop at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-HOP-OPPOSITE-DIR", f"{case_name}:{f0}")
            if door_pressed:
                if door_moved_by_mappy:
                    guard_violations.append(f"GUARD-HOP-DOOR-PRESS opened door mid-hop at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-HOP-DOOR-PRESS", f"{case_name}:{f0}")

        elif st0 == "shaft_fall":
            if left_held or right_held:
                if st1 in ("bounce_to_floor", "wall_rebound", "on_floor") or abs(m1["x"] - m0["x"]) > 1e-6:
                    guard_violations.append(f"GUARD-FALL-DIR-HELD steered during fall at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-FALL-DIR-HELD", f"{case_name}:{f0}")
            if door_pressed:
                if door_moved_by_mappy:
                    guard_violations.append(f"GUARD-FALL-DOOR-PRESS opened door during fall at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-FALL-DOOR-PRESS", f"{case_name}:{f0}")

        elif st0 == "trampoline_dip":
            if left_held or right_held:
                if st1 not in ("trampoline_dip", "trampoline_rise") or abs(m1["x"] - m0["x"]) > 1e-6:
                    guard_violations.append(f"GUARD-DIP-DIR-HELD steered out during dip at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-DIP-DIR-HELD", f"{case_name}:{f0}")
            if door_pressed:
                if door_moved_by_mappy:
                    guard_violations.append(f"GUARD-DIP-DOOR-PRESS opened door during dip at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-DIP-DOOR-PRESS", f"{case_name}:{f0}")

        elif st0 == "trampoline_rise":
            aim0 = m0.get("aim_dir", 0)
            aim1 = m1.get("aim_dir", 0)
            if aim0 == 0 and (left_held != right_held):
                want = -1 if left_held else 1
                if aim1 == want or st1 in ("bounce_to_floor", "wall_rebound"):
                    record(guard_hits, "GUARD-RISE-UNAIMED-STEER", f"{case_name}:{f0}")
            elif aim0 != 0:
                if not left_held and not right_held:
                    if st1 == "trampoline_rise" and aim1 != aim0:
                        guard_violations.append(f"GUARD-RISE-AIMED-RELEASE lost aim_dir at {case_name}:{f0}")
                    else:
                        record(guard_hits, "GUARD-RISE-AIMED-RELEASE", f"{case_name}:{f0}")
                opp = (aim0 > 0 and left_held and not right_held) or (aim0 < 0 and right_held and not left_held)
                if opp:
                    bad_rise = (st1 == "trampoline_rise" and aim1 != aim0)
                    bad_exit = (st1 in ("bounce_to_floor", "wall_rebound") and (m1["x"] - m0["x"]) * aim0 < -1e-6)
                    if bad_rise or bad_exit:
                        guard_violations.append(f"GUARD-RISE-AIMED-REVERSE reversed locked aim at {case_name}:{f0}")
                    else:
                        record(guard_hits, "GUARD-RISE-AIMED-REVERSE", f"{case_name}:{f0}")
            if door_pressed:
                if door_moved_by_mappy:
                    guard_violations.append(f"GUARD-RISE-DOOR-PRESS opened door during rise at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-RISE-DOOR-PRESS", f"{case_name}:{f0}")

        elif st0 == "bounce_to_floor":
            arc_dir = 1 if m0["facing_right"] else -1
            opp = (arc_dir > 0 and left_held and not right_held) or (arc_dir < 0 and right_held and not left_held)
            if opp and st1 == "bounce_to_floor":
                if (m1["x"] - m0["x"]) * arc_dir < -1e-6:
                    guard_violations.append(f"GUARD-BOUNCE-OPPOSITE-DIR reversed arc at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-BOUNCE-OPPOSITE-DIR", f"{case_name}:{f0}")
            if door_pressed and st1 == "bounce_to_floor":
                if door_moved_by_mappy:
                    guard_violations.append(f"GUARD-BOUNCE-DOOR-PRESS opened door mid-arc at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-BOUNCE-DOOR-PRESS", f"{case_name}:{f0}")

        elif st0 == "ceiling_bounce":
            if left_held or right_held:
                if st1 not in ("ceiling_bounce", "shaft_fall") or abs(m1["x"] - m0["x"]) > 1e-6:
                    guard_violations.append(f"GUARD-CEILING-DIR-HELD steered during ceiling bounce at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-CEILING-DIR-HELD", f"{case_name}:{f0}")

        elif st0 == "wall_rebound":
            if left_held or right_held:
                if st1 not in ("wall_rebound", "shaft_fall"):
                    guard_violations.append(f"GUARD-REBOUND-DIR-HELD broke rebound at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-REBOUND-DIR-HELD", f"{case_name}:{f0}")

        # ---------------- Layer 1B (Suite 3): Item & Goro Guards -------
        items0 = s0.get("items") or []
        rem0 = s0.get("items_remaining")
        rem1 = s1.get("items_remaining")
        if st0 != "on_floor" and st1 != "on_floor" and items0 and rem0 is not None and rem1 is not None:
            overlaps_item = any(
                (not it.get("collected"))
                and abs(m0["y"] - it["y"]) < 4.0
                and abs(m0["x"] - it["x"]) <= 4.0
                for it in items0
            )
            if overlaps_item:
                if rem1 < rem0:
                    guard_violations.append(f"GUARD-ITEM-NO-PICKUP-OFF-FLOOR picked up item in {st0} at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-ITEM-NO-PICKUP-OFF-FLOOR", f"{case_name}:{f0}")

        if st0 == "on_floor" and gh0 == "hiding":
            g0 = next((c for c in (s0.get("cats") or []) if c.get("kind") == "goro"), None)
            if g0 and abs(g0["y"] - m1["y"]) <= 2.0 and abs((g0["x"] - 2.0) - m1["x"]) <= 4.5:
                if (not s0.get("caught")) and s1.get("caught"):
                    guard_violations.append(f"GUARD-GORO-HIDING-NO-CATCH caught Mappy while hiding at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-GORO-HIDING-NO-CATCH", f"{case_name}:{f0}")

        # ---------------- Layer 1B (Suite 4): Meowky & Gosenzo Guards --
        cats0 = s0.get("cats") or []
        cats1 = s1.get("cats") or []
        gosenzo_near = (
            gos0 is not None and gos0.get("active")
            and abs(gos0["y"] - m0["y"]) <= 6.0 and abs(gos0["x"] - m0["x"]) <= 6.0
        )
        if st0 in ("shaft_fall", "trampoline_dip", "trampoline_rise", "bounce_to_floor", "ceiling_bounce") and st1 != "on_floor" and not gosenzo_near:
            overlaps_meowky_air = any(
                c.get("kind") == "meowky" and c.get("active")
                and abs(c["y"] - m0["y"]) <= 4.0 and abs((c["x"] - 2.0) - m0["x"]) <= 4.0
                for c in cats0
            )
            if overlaps_meowky_air:
                if (not s0.get("caught")) and s1.get("caught"):
                    guard_violations.append(f"GUARD-MEOWKY-AIR-NO-CATCH caught Mappy in {st0} at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-MEOWKY-AIR-NO-CATCH", f"{case_name}:{f0}")

        if st0 == "on_floor":
            walking_cat_near = any(
                c.get("active") and c.get("state") == "walk"
                and abs(c["y"] - m0["y"]) <= 2.0 and abs((c["x"] - 2.0) - m0["x"]) <= 6.0
                for c in cats0
            )
            if not gosenzo_near:
                overlaps_stunned = any(
                    c.get("kind") == "meowky" and c.get("active")
                    and c.get("state") in ("stunned", "blinking")
                    and abs(c["y"] - m0["y"]) <= 2.0 and abs((c["x"] - 2.0) - m0["x"]) <= 4.0
                    for c in cats0
                )
                if overlaps_stunned and not walking_cat_near:
                    if (not s0.get("caught")) and s1.get("caught"):
                        guard_violations.append(f"GUARD-MEOWKY-STUNNED-NO-CATCH caught Mappy while stunned at {case_name}:{f0}")
                    else:
                        record(guard_hits, "GUARD-MEOWKY-STUNNED-NO-CATCH", f"{case_name}:{f0}")

            if gos0 and gos0.get("state") == "stand" and abs(gos0["y"] - m0["y"]) <= 2.0 and abs(gos0["x"] - (m0["x"] + 1.0)) <= 4.0 and not walking_cat_near:
                if (not s0.get("caught")) and s1.get("caught"):
                    guard_violations.append(f"GUARD-GOSENZO-STAND-NO-CATCH caught Mappy while {gos0['state']} at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-GOSENZO-STAND-NO-CATCH", f"{case_name}:{f0}")

        # ---------------- Layer 1B (Suite 5): Bell & TrapFloor Guards --
        if st0 in ("shaft_fall", "trampoline_dip", "trampoline_rise", "ceiling_bounce") and not gosenzo_near:
            overlaps_bell = any(
                b.get("state") == "falling"
                and abs(b["x"] - m0["x"]) <= 12.0 and abs(b["y"] - m0["y"]) <= 12.0
                for b in bells0
            )
            if overlaps_bell:
                if (not s0.get("caught")) and s1.get("caught"):
                    guard_violations.append(f"GUARD-BELL-NO-HIT-MAPPY caught Mappy at {case_name}:{f0}")
                else:
                    record(guard_hits, "GUARD-BELL-NO-HIT-MAPPY", f"{case_name}:{f0}")

        if traps0:
            for tf0 in traps0:
                if tf0.get("state") == "closed":
                    tf_x = tf0["column"] * 8.0
                    tf_y = tf0["y"]
                    if st0 == "on_floor" and abs(m0["y"] - tf_y) <= 2.0 and (tf_x - 8.0) <= m0["x"] <= (tf_x + 16.0):
                        if st1 == "trap_fall":
                            guard_violations.append(f"GUARD-TRAP-CLOSED-NO-FALL dropped Mappy on closed trap at {case_name}:{f0}")
                        else:
                            record(guard_hits, "GUARD-TRAP-CLOSED-NO-FALL", f"{case_name}:{f0}")
                    for c0, c1 in zip(cats0, cats1):
                        if c0.get("state") == "walk" and abs(c0["y"] - tf_y) <= 2.0 and (tf_x - 8.0) <= c0["x"] <= (tf_x + 16.0):
                            if c1.get("state") == "trap_fall":
                                guard_violations.append(f"GUARD-TRAP-CLOSED-NO-FALL dropped cat on closed trap at {case_name}:{f0}")
                            else:
                                record(guard_hits, "GUARD-TRAP-CLOSED-NO-FALL", f"{case_name}:{f0}")

        # ---------------- Layer 2: Equivalence Classes -----------------
        if st0 == "hop_off_ledge" and st1 in ("trampoline_dip", "fall_through"):
            record(l2_hits, "L2-TRAMP-HOP-OWN-FLOOR", f"{case_name}:{f0}")

        if st0 == "shaft_fall" and st1 == "trampoline_dip" and prev_fall_origin == "upper_hop":
            record(l2_hits, "L2-TRAMP-FALL-UPPER-FLOOR", f"{case_name}:{f0}")

        if len(tr0) == len(tr1):
            for t0, t1 in zip(tr0, tr1):
                if t0["bounces"] == 3 and t1["bounces"] == 0 and st0 == "bounce_to_floor" and st1 == "on_floor" and not s1.get("caught"):
                    record(l2_hits, "L2-TRAMP-RESET-FROM-RED", f"{case_name}:{f0}")
                if t0["bouncer"] == 2 and t0["frame"] > 0 and t1["frame"] == 0 and t1["bouncer"] == 0 and t1["bounces"] == t0["bounces"]:
                    record(l2_hits, "L2-TRAMP-CAT-NO-WEAR", f"{case_name}:{f0}")

        if st0 == "fall_through" and (not s0.get("caught")) and s1.get("caught"):
            start_y = prev_ft_start_y if prev_ft_start_y is not None else m0["y"]
            if start_y >= 235.0:
                record(l2_hits, "L2-TRAMP-BREAK-GROUND-FATAL", f"{case_name}:{f0}")
            else:
                record(l2_hits, "L2-TRAMP-BREAK-UPPER-FATAL", f"{case_name}:{f0}")

        if st0 == "fall_through" and st1 in ("trampoline_dip", "trampoline_rise"):
            start_y = prev_ft_start_y if prev_ft_start_y is not None else m0["y"]
            dy = m1["y"] - start_y
            if dy <= 48.0:
                record(l2_hits, "L2-TRAMP-BREAK-CATCH-SHORT", f"{case_name}:{f0}")
            else:
                record(l2_hits, "L2-TRAMP-BREAK-CATCH-LONG", f"{case_name}:{f0}")

        if st0 in ("shaft_fall", "hop_off_ledge", "fall_through") and st1 in ("trampoline_dip", "trampoline_rise"):
            sh = m1["shaft"]
            if sh < len(tr0) and sh < len(tr1):
                if tr0[sh]["frame"] > 0 and tr0[sh]["bouncer"] == 2 and tr1[sh]["bouncer"] == 1:
                    record(l2_hits, "L2-TRAMP-JOIN-ACTIVE-BOUNCE", f"{case_name}:{f0}")

        if st0 == "trampoline_rise" and st1 == "bounce_to_floor":
            if prev_rise_start_y is not None:
                risen_total = prev_rise_start_y - m0["y"]
                if risen_total >= 24.0:
                    record(l2_hits, "L2-TRAMP-EXIT-UPPER-FLOOR", f"{case_name}:{f0}")
                else:
                    record(l2_hits, "L2-TRAMP-EXIT-OWN-FLOOR", f"{case_name}:{f0}")
                    if prev_latched_3px:
                        record(l2_hits, "L2-TRAMP-EXIT-OWN-FLOOR-3PX-EDGE", f"{case_name}:{f0}")

        if st0 == "trampoline_rise" and st1 == "ceiling_bounce":
            if m0["y"] <= 80.0:
                record(l2_hits, "L2-TRAMP-ROOF-SHAFT-CEILING", f"{case_name}:{f0}")
            else:
                record(l2_hits, "L2-TRAMP-SINGLE-FLOOR-SHAFT-CEILING", f"{case_name}:{f0}")

        if st0 == "trampoline_rise" and st1 == "wall_rebound":
            record(l2_hits, "L2-TRAMP-REBOUND-OUTER-WALL", f"{case_name}:{f0}")

        if st0 == "bounce_to_floor" and st1 == "wall_rebound":
            record(l2_hits, "L2-TRAMP-REBOUND-CLOSED-NORMAL-DOOR", f"{case_name}:{f0}")

        if st0 == "bounce_to_floor" and st1 == "on_floor":
            doors0 = s0.get("doors") or []
            passed_shut_power = any(
                d.get("power") and d.get("closed")
                and abs((d["y"] + 8.0) - m1["y"]) < 6.0
                and abs(d["x"] - m1["x"]) <= 22.0
                for d in doors0
            )
            if passed_shut_power:
                record(l2_hits, "L2-TRAMP-PASS-CLOSED-POWER-DOOR", f"{case_name}:{f0}")

        if (not s0.get("caught")) and s1.get("caught") and st0 not in ("on_floor", "fall_through", "trap_fall"):
            record(l2_hits, "L2-MAPPY-CAUGHT-IN-SHAFT", f"{case_name}:{f0}")

        # ---------------- Layer 2 (Suite 2): Door + Microwave + Knockback ---
        if len(doors0) == len(doors1) and s1.get("scene_phase") == "active_play":
            mw1 = s1.get("microwave") or {}
            cats0 = s0.get("cats") or []
            cats1 = s1.get("cats") or []
            for a, b in zip(doors0, doors1):
                if a.get("power") and not b.get("power") and mw1_state == "beam":
                    if mw1.get("dir", 0) < 0:
                        record(l2_hits, "L2-DOOR-POWER-FIRE-LEFT", f"{case_name}:{f0}")
                    elif mw1.get("dir", 0) > 0:
                        record(l2_hits, "L2-DOOR-POWER-FIRE-RIGHT", f"{case_name}:{f0}")
                if a.get("power_spent") and not a.get("power") and a.get("opening") and b.get("open") and mw1_state != "beam":
                    record(l2_hits, "L2-DOOR-SPENT-POWER-RECLOSE", f"{case_name}:{f0}")
                if not a.get("power") and a.get("closed") and b.get("opening"):
                    mappy_near = abs((a["y"] + 8.0) - m0["y"]) < 6.0 and abs(a["x"] - m0["x"]) <= 40.0
                    cat_near = any(
                        c.get("active") and c.get("state") == "walk"
                        and abs((a["y"] + 8.0) - c["y"]) < 6.0 and abs(a["x"] - c["x"]) <= 36.0
                        for c in cats0
                    )
                    if cat_near and not (door_pressed and mappy_near):
                        record(l2_hits, "L2-DOOR-CAT-OPEN-NORMAL", f"{case_name}:{f0}")
                if a.get("power") and a.get("closed") and b.get("closed") and len(cats0) == len(cats1):
                    hinge_x = a["x"] if a.get("opens_right") else (a["x"] + 16.0)
                    for c0, c1 in zip(cats0, cats1):
                        if (c0.get("active") and c0.get("state") == "walk" and c1.get("state") == "walk"
                                and c0.get("dir", 0) != 0 and c1.get("dir", 0) == -c0.get("dir", 0)
                                and abs((a["y"] + 8.0) - c0["y"]) < 6.0
                                and abs(hinge_x - c0["x"]) <= 24.0):
                            record(l2_hits, "L2-DOOR-CAT-BLOCKED-POWER", f"{case_name}:{f0}")

            if st0 != "door_knockback" and st1 == "door_knockback":
                near_opening = any(
                    (a.get("opening") or b.get("opening") or (a.get("opening") and b.get("open")))
                    and abs((a["y"] + 8.0) - m0["y"]) < 6.0 and abs(a["x"] - m0["x"]) <= 40.0
                    for a, b in zip(doors0, doors1)
                )
                near_closing = any(
                    (a.get("closing") or b.get("closing") or (a.get("closing") and b.get("closed")))
                    and abs((a["y"] + 8.0) - m0["y"]) < 6.0 and abs(a["x"] - m0["x"]) <= 40.0
                    for a, b in zip(doors0, doors1)
                )
                if near_opening:
                    record(l2_hits, "L2-DOOR-KNOCK-MAPPY-OPEN", f"{case_name}:{f0}")
                elif near_closing:
                    record(l2_hits, "L2-DOOR-KNOCK-MAPPY-CLOSE", f"{case_name}:{f0}")

            if len(cats0) == len(cats1):
                for ci, (c0, c1) in enumerate(zip(cats0, cats1)):
                    if c0.get("state") != "door_knockback" and c1.get("state") == "door_knockback":
                        if st0 == "door_knockback" and abs(c0["y"] - m0["y"]) < 6.0 and abs(c0["x"] - m0["x"]) <= 12.0:
                            record(l2_hits, "L2-DOOR-KNOCK-CAT-BUMPED-BY-MAPPY", f"{case_name}:{f0}")
                        else:
                            door_knocked_cats.add(ci)
                    elif ci in door_knocked_cats and c0.get("state") == "stunned" and c1.get("state") == "blinking":
                        record(l2_hits, "L2-DOOR-KNOCK-CAT-BY-MAPPY", f"{case_name}:{f0}")
                        door_knocked_cats.discard(ci)

        if mw0_state == "beam" and mw1_state == "inactive" and not mw_swept_cats:
            record(l2_hits, "L2-MW-SWEEP-EMPTY", f"{case_name}:{f0}")
        if mw0_state == "beam" and mw1_state == "score_popup":
            if mw_swept_goro:
                record(l2_hits, "L2-MW-SWEEP-WITH-GORO", f"{case_name}:{f0}")
            elif mw_swept_cats:
                record(l2_hits, "L2-MW-SWEEP-MEOWKY-ONLY", f"{case_name}:{f0}")

        if mw0_state in ("beam", "score_popup") and s0.get("scene_phase") == "active_play":
            if s0.get("items_remaining") == 0:
                record(l2_hits, "L2-MW-DEFER-CLEAR", f"{case_name}:{f0}")
            if s0.get("caught"):
                record(l2_hits, "L2-MW-DEFER-CAUGHT", f"{case_name}:{f0}")

        # ---------------- Layer 2 (Suite 3): Goro + Item System --------
        if rem0 is not None and rem1 is not None and rem1 < rem0 and s1.get("scene_phase") in ("active_play", "round_clear"):
            bp0 = s0.get("item_blink_pair", -1)
            bp1 = s1.get("item_blink_pair", -1)
            if p0 is not None and p1 is not None and p1 > p0:
                if s0.get("item_badge_showing"):
                    record(l2_hits, "L2-ITEM-PAIR-COMPLETE-BADGE-BUSY", f"{case_name}:{f0}")
                else:
                    record(l2_hits, "L2-ITEM-PAIR-COMPLETE-BADGE", f"{case_name}:{f0}")
            else:
                if bp0 is not None and bp0 >= 0 and bp1 != bp0:
                    record(l2_hits, "L2-ITEM-PAIR-BREAK", f"{case_name}:{f0}")
                if bp1 is not None and bp1 >= 0:
                    record(l2_hits, "L2-ITEM-PICKUP-SINGLE", f"{case_name}:{f0}")
            if rem0 == 1 and rem1 == 0:
                record(l2_hits, "L2-ITEM-LAST-CLEARS-ROUND", f"{case_name}:{f0}")

        if gh0 == "hiding" and gh1 == "patrol":
            record(l2_hits, "L2-GORO-HIDE-TIMEOUT-WALKOUT", f"{case_name}:{f0}")
        if gh0 == "hiding" and gh1 == "surprised":
            record(l2_hits, "L2-GORO-HIDE-SURPRISE-1000", f"{case_name}:{f0}")

        g0 = next((c for c in (s0.get("cats") or []) if c.get("kind") == "goro"), None)
        g1 = next((c for c in (s1.get("cats") or []) if c.get("kind") == "goro"), None)
        if g0 and g1:
            if (not s0.get("caught")) and s1.get("caught") and g0.get("state") == "walk" and abs(g0["y"] - m0["y"]) <= 2.0 and abs((g0["x"] - 1.0) - m0["x"]) <= 6.0:
                record(l2_hits, "L2-GORO-CATCH-MAPPY", f"{case_name}:{f0}")
            if g0.get("state") != "door_knockback" and g1.get("state") == "door_knockback":
                goro_door_knocked = True
            elif goro_door_knocked and g0.get("state") == "stunned" and g1.get("state") == "blinking":
                record(l2_hits, "L2-GORO-KNOCKED-BY-DOOR", f"{case_name}:{f0}")
                goro_door_knocked = False

        # ---------------- Layer 2 (Suite 4): Meowky AI, Chimney, Hurry, Gosenzo
        if len(cats0) == len(cats1):
            for c0, c1 in zip(cats0, cats1):
                cs0, cs1 = c0.get("state"), c1.get("state")
                if c0.get("kind") == "meowky":
                    if ((not s0.get("caught")) and s1.get("caught")
                            and cs0 == "walk" and st0 == "on_floor"
                            and abs(c0["y"] - m0["y"]) <= 2.0 and abs((c0["x"] - 2.0) - m0["x"]) <= 6.0):
                        record(l2_hits, "L2-MEOWKY-CATCH-MAPPY", f"{case_name}:{f0}")
                    if cs0 == "aimed_rise" and cs1 == "bounce_to_floor":
                        record(l2_hits, "L2-MEOWKY-AIMED-EXIT", f"{case_name}:{f0}")
                    if cs0 == "ceiling_bounce" and cs1 == "shaft_fall":
                        record(l2_hits, "L2-MEOWKY-CEILING-BOUNCE", f"{case_name}:{f0}")
                    if cs0 == "wall_rebound" and cs1 == "shaft_fall":
                        record(l2_hits, "L2-MEOWKY-WALL-REBOUND", f"{case_name}:{f0}")
                if cs0 == "chimney_wait" and cs1 == "shaft_fall":
                    chimney_dropping_cats.add((c0.get("kind"), round(c0["x"])))
                elif cs0 == "shaft_fall" and cs1 in ("idle", "walk") and chimney_dropping_cats:
                    record(l2_hits, "L2-CHIMNEY-RESPAWN-LAND", f"{case_name}:{f0}")
                    chimney_dropping_cats.clear()

        if hs0 == 0 and hs1 == 1 and s1.get("scene_phase") == "active_play":
            record(l2_hits, "L2-HURRY-PHASE1-SPEEDUP", f"{case_name}:{f0}")
        if hs0 == 1 and hs1 == 2 and s1.get("scene_phase") == "active_play":
            record(l2_hits, "L2-HURRY-PHASE2-GOSENZO", f"{case_name}:{f0}")

        if gos0 and gos1 and gos0.get("active"):
            if (not s0.get("caught")) and s1.get("caught") and gs0 not in ("stand", "door_pause", "inactive"):
                if st0 == "on_floor" and gs0 == "walk" and abs(gos0["y"] - m0["y"]) <= 3.0 and abs(gos0["x"] - m0["x"]) <= 6.0:
                    record(l2_hits, "L2-GOSENZO-CATCH-FLOOR", f"{case_name}:{f0}")
                elif st0 != "on_floor" and abs(gos0["y"] - m0["y"]) <= 6.0 and abs(gos0["x"] - m0["x"]) <= 6.0:
                    record(l2_hits, "L2-GOSENZO-CATCH-AIR", f"{case_name}:{f0}")
            if gs0 == "walk" and len(doors0) == len(doors1):
                for a, b in zip(doors0, doors1):
                    if a.get("power") and a.get("closed") and b.get("opening") and not b.get("mappy_req"):
                        if abs((a["y"] + 8.0) - gos0["y"]) <= 3.0 and abs(a["x"] - gos0["x"]) <= 20.0:
                            record(l2_hits, "L2-GOSENZO-OPEN-POWER-DOOR-FIRES-BEAM", f"{case_name}:{f0}")
            if gs0 == "walk" and gs1 == "walk" and len(doors0) == len(doors1):
                for a, b in zip(doors0, doors1):
                    if (not a.get("power")) and a.get("closed") and b.get("opening") and b.get("mappy_req"):
                        if abs((a["y"] + 8.0) - gos0["y"]) <= 3.0 and abs(a["x"] - gos0["x"]) <= 24.0:
                            record(l2_hits, "L2-GOSENZO-IMMUNE-DOOR-SLAM", f"{case_name}:{f0}")
            if gs0 == "trampoline_dip" and gs1 == "trampoline_rise" and len(tr0) == len(tr1):
                for t0, t1 in zip(tr0, tr1):
                    if abs(t0["x"] - gos0["x"]) <= 12.0 and t1["bounces"] == t0["bounces"]:
                        record(l2_hits, "L2-GOSENZO-TRAMP-NO-WEAR", f"{case_name}:{f0}")

        # ---------------- Layer 2 (Suite 5): Bell & TrapFloor ----------
        if len(bells0) == len(bells1):
            for b0, b1 in zip(bells0, bells1):
                if b0.get("state") == "hanging" and b1.get("state") == "falling":
                    record(l2_hits, "L2-BELL-TRIGGER-BY-MAPPY", f"{case_name}:{f0}")
        if len(cats0) == len(cats1):
            for c0, c1 in zip(cats0, cats1):
                if c0.get("state") != "bell_stunned" and c1.get("state") == "bell_stunned":
                    record(l2_hits, "L2-BELL-STUN-CAT", f"{case_name}:{f0}")
                if c0.get("state") != "trap_fall" and c1.get("state") == "trap_fall":
                    record(l2_hits, "L2-TRAP-DROP-CAT", f"{case_name}:{f0}")
        if st0 != "trap_fall" and st1 == "trap_fall":
            record(l2_hits, "L2-TRAP-DROP-MAPPY", f"{case_name}:{f0}")
        if len(traps0) == len(traps1):
            for tf0, tf1 in zip(traps0, traps1):
                if tf0.get("state") == "armed" and tf1.get("state") == "open":
                    record(l2_hits, "L2-TRAP-MAPPY-ARM-AND-OPEN", f"{case_name}:{f0}")
                if tf0.get("state") == "open" and tf1.get("state") == "closed":
                    record(l2_hits, "L2-TRAP-EXPIRE-TO-PLAIN", f"{case_name}:{f0}")

    return {
        "l1_hits": l1_hits,
        "l1_violations": l1_violations,
        "guard_hits": guard_hits,
        "guard_violations": guard_violations,
        "l2_hits": l2_hits,
    }


def file_sha256(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def run_case_analysis(case, program, spec, spec_hash, prog_hash, use_cache=True):
    name = case["name"]
    if case["compare"] == "custom" and name in NON_COLDBOOT_CUSTOM_CASES:
        return None

    last_frame = case["segments"][-1][1]
    off = case["master_start"]
    total_steps = last_frame - off + 2
    if total_steps <= 1:
        return None

    poke_str = str(case.get("reimpl_poke") or "")
    cat_rel = case.get("cat_choices") or ""
    cat_hash = file_sha256(ROOT / cat_rel) if cat_rel and (ROOT / cat_rel).exists() else ""

    cache_key_obj = {
        "case": name,
        "run_key": case["run_key"],
        "reimpl_poke": poke_str,
        "cat_hash": cat_hash,
        "master_start": off,
        "prog_hash": prog_hash,
        "spec_hash": spec_hash,
        "analyzer_v": 1,
    }
    cache_key = hashlib.sha256(json.dumps(cache_key_obj, sort_keys=True).encode()).hexdigest()
    cache_file = CACHE_DIR / f"{name}-{cache_key[:16]}.json"

    if use_cache and cache_file.exists():
        return json.loads(cache_file.read_text())

    step_inputs = build_step_inputs(case, total_steps)

    # Build the shifted input script file for headless reimpl:
    events = []
    inputs_file = MASTERS_DIR / f"{case['scenario']}.inputs"
    raw_lines = list(inputs_file.read_text().splitlines() if inputs_file.exists() else [])
    raw_lines += list(case.get("extra_inputs") or [])
    for raw in raw_lines:
        parts = raw.split("#", 1)[0].split()
        if len(parts) == 3 and int(parts[0]) - off >= 0:
            events.append((int(parts[0]) - off, f"{int(parts[0]) - off} {parts[1]} {parts[2]}"))
    events.sort(key=lambda item: item[0])

    with tempfile.TemporaryDirectory(prefix=f"tm-{name}-") as tmp:
        tmp_dir = Path(tmp)
        inp_path = tmp_dir / "in.txt"
        trace_path = tmp_dir / "state.jsonl"
        inp_path.write_text("\n".join(line for _, line in events) + ("\n" if events else ""))

        cmd = [str(program), "--headless", str(total_steps), "--trace-state", str(trace_path),
               "--input", str(inp_path)]
        if cat_rel:
            cmd += ["--cat-choices", str(ROOT / cat_rel)]

        env = dict(os.environ)
        env.pop("MAPPY_TEST_POKE", None)
        env.pop("MAPPY_TEST_SUBSTEPS", None)
        if poke_str:
            env["MAPPY_TEST_POKE"] = poke_str

        proc = subprocess.run(cmd, cwd=ROOT, env=env, capture_output=True, text=True, timeout=180)
        if proc.returncode != 0:
            raise MatrixError(f"case {name}: reimpl failed (exit {proc.returncode}): {proc.stderr.strip()}")

        states = [json.loads(line) for line in trace_path.read_text().splitlines() if line.strip()]

    compared_frames = set()
    for a, b in case["segments"]:
        compared_frames.update(range(a, b + 1))

    poke_steps = parse_poke_steps(poke_str)
    result = analyze_trace(name, states, step_inputs, compared_frames, off, poke_steps, spec)

    if use_cache:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        cache_file.write_text(json.dumps(result, sort_keys=True))

    return result


def aggregate_results(case_names, program, spec, use_cache=True):
    if not program.exists():
        raise MatrixError(f"missing binary {program}; run 'make reimpl' first")
    spec_hash = hashlib.sha256(SPEC_PATH.read_bytes()).hexdigest()
    prog_hash = file_sha256(program)
    cases = case_lib.load_cases(case_names)

    merged = {
        "cases_scanned": 0,
        "l1_hits": {},
        "l1_violations": [],
        "guard_hits": {},
        "guard_violations": [],
        "l2_hits": {},
    }

    def merge_table(dst, src):
        for k, (first_ref, cnt) in src.items():
            if k not in dst:
                dst[k] = [first_ref, cnt]
            else:
                dst[k][1] += cnt

    for c in cases:
        res = run_case_analysis(c, program, spec, spec_hash, prog_hash, use_cache=use_cache)
        if res is None:
            continue
        merged["cases_scanned"] += 1
        merge_table(merged["l1_hits"], res["l1_hits"])
        merge_table(merged["guard_hits"], res["guard_hits"])
        merge_table(merged["l2_hits"], res["l2_hits"])
        merged["l1_violations"].extend(res["l1_violations"])
        merged["guard_violations"].extend(res["guard_violations"])

    return merged


def compute_summary(spec, merged):
    l1_total = 0
    l1_covered = 0
    impossible_total = 0
    for sm in spec.get("layer1_state_machines") or []:
        n = len(sm["states"])
        v = len(sm.get("valid_transitions") or [])
        l1_total += v
        impossible_total += n * (n - 1) - v
        for tr in sm.get("valid_transitions") or []:
            if tr["id"] in merged["l1_hits"]:
                l1_covered += 1

    guards = spec.get("layer1_input_guards") or []
    g_total = len(guards)
    g_covered = sum(1 for g in guards if g["id"] in merged["guard_hits"])

    l2 = spec.get("layer2_equivalence_classes") or []
    l2_reachable = [c for c in l2 if not c.get("unreachable_in_official_layouts")]
    l2_total = len(l2_reachable)
    l2_covered = sum(1 for c in l2_reachable if c["id"] in merged["l2_hits"])

    return {
        "l1_covered": l1_covered,
        "l1_total": l1_total,
        "impossible_total": impossible_total,
        "guards_covered": g_covered,
        "guards_total": g_total,
        "l2_covered": l2_covered,
        "l2_total": l2_total,
        "violations": len(merged["l1_violations"]) + len(merged["guard_violations"]),
    }


def format_markdown_report(spec, merged, summary):
    lines = [
        "# รายงานความครอบคลุม Transition Matrix 2 ชั้น (MAME-Verified)",
        "",
        f"- **ขอบเขต:** {spec.get('scope', '')}",
        f"- **จำนวนเคสเทียบ MAME ที่สแกน:** {merged['cases_scanned']} เคส",
        f"- **Layer 1A (Valid State Transitions):** {summary['l1_covered']}/{summary['l1_total']} "
        f"({100.0 * summary['l1_covered'] / max(1, summary['l1_total']):.1f}%)",
        f"- **Layer 1A (Impossible Pairs Checked = 0):** {summary['impossible_total']} คู่ "
        f"(การละเมิด: {len(merged['l1_violations'])})",
        f"- **Layer 1B (Input Actions & Guards):** {summary['guards_covered']}/{summary['guards_total']} "
        f"({100.0 * summary['guards_covered'] / max(1, summary['guards_total']):.1f}%, "
        f"การละเมิด: {len(merged['guard_violations'])})",
        f"- **Layer 2 (Topology & Interaction Equivalence Classes):** {summary['l2_covered']}/{summary['l2_total']} "
        f"({100.0 * summary['l2_covered'] / max(1, summary['l2_total']):.1f}%)",
        "",
    ]

    if merged["l1_violations"] or merged["guard_violations"]:
        lines.append("## การละเมิดกติกาที่พบ (Violations)")
        lines.append("")
        for v in merged["l1_violations"] + merged["guard_violations"]:
            lines.append(f"- **VIOLATION:** `{v}`")
        lines.append("")

    for sm in spec.get("layer1_state_machines") or []:
        lines.append(f"## Layer 1A: `{sm['id']}` — {sm['title']}")
        lines.append("")
        n = len(sm["states"])
        v_list = sm.get("valid_transitions") or []
        lines.append(
            f"เซตปิด {n} สถานะ = {n * (n - 1)} คู่เปลี่ยนสถานะ (`valid` {len(v_list)} คู่, "
            f"`impossible` {n * (n - 1) - len(v_list)} คู่)"
        )
        lines.append("")
        lines.append("| ID | From | To | Status | Hits | First MAME Case:Frame | Summary |")
        lines.append("| --- | --- | --- | --- | ---: | --- | --- |")
        for tr in v_list:
            hit = merged["l1_hits"].get(tr["id"])
            status = "COVERED" if hit else "**MISSING**"
            cnt = hit[1] if hit else 0
            ref = f"`{hit[0]}`" if hit else "—"
            lines.append(
                f"| `{tr['id']}` | `{tr['from']}` | `{tr['to']}` | {status} | {cnt} | {ref} | {tr['summary']} |"
            )
        lines.append("")

    lines.append("## Layer 1B: Input Actions & Guards")
    lines.append("")
    lines.append("| ID | State | Stimulus | Kind | Status | Hits | First MAME Case:Frame | Summary |")
    lines.append("| --- | --- | --- | --- | --- | ---: | --- | --- |")
    for g in spec.get("layer1_input_guards") or []:
        hit = merged["guard_hits"].get(g["id"])
        status = "COVERED" if hit else "**MISSING**"
        cnt = hit[1] if hit else 0
        ref = f"`{hit[0]}`" if hit else "—"
        lines.append(
            f"| `{g['id']}` | `{g['state']}` | `{g['stimulus']}` | `{g['kind']}` | "
            f"{status} | {cnt} | {ref} | {g['summary']} |"
        )
    lines.append("")

    lines.append("## Layer 2: Topology & Interaction Equivalence Classes")
    lines.append("")
    lines.append("| ID | Category | Status | Hits | First MAME Case:Frame | Summary |")
    lines.append("| --- | --- | --- | ---: | --- | --- |")
    for c in spec.get("layer2_equivalence_classes") or []:
        hit = merged["l2_hits"].get(c["id"])
        if c.get("unreachable_in_official_layouts") and not hit:
            status = "UNREACHABLE"
        else:
            status = "COVERED" if hit else "**MISSING**"
        cnt = hit[1] if hit else 0
        ref = f"`{hit[0]}`" if hit else "—"
        lines.append(
            f"| `{c['id']}` | `{c['category']}` | {status} | {cnt} | {ref} | {c['summary']} |"
        )
    lines.append("")

    missing_ids = []
    for sm in spec.get("layer1_state_machines") or []:
        for tr in sm.get("valid_transitions") or []:
            if tr["id"] not in merged["l1_hits"]:
                missing_ids.append((tr["id"], f"{tr['from']} -> {tr['to']}: {tr['summary']}"))
    for g in spec.get("layer1_input_guards") or []:
        if g["id"] not in merged["guard_hits"]:
            missing_ids.append((g["id"], f"[{g['kind']}] {g['state']} + {g['stimulus']}: {g['summary']}"))
    for c in spec.get("layer2_equivalence_classes") or []:
        if not c.get("unreachable_in_official_layouts") and c["id"] not in merged["l2_hits"]:
            missing_ids.append((c["id"], f"[{c['category']}] {c['summary']}"))

    lines.append(f"## รายการช่องที่ยังเป็น 0 บนเคสเทียบ MAME ({len(missing_ids)} ช่อง)")
    lines.append("")
    for mid, desc in missing_ids:
        lines.append(f"- `{mid}` — {desc}")
    lines.append("")
    return "\n".join(lines)


def write_baseline(summary, path=BASELINE_PATH):
    path.parent.mkdir(parents=True, exist_ok=True)
    text = (
        "# Minimum MAME-verified 2-layer transition matrix coverage (tools/transition-matrix.py).\n"
        f"layer1_transitions {summary['l1_covered']}/{summary['l1_total']}\n"
        f"layer1_input_guards {summary['guards_covered']}/{summary['guards_total']}\n"
        f"layer2_equivalence_classes {summary['l2_covered']}/{summary['l2_total']}\n"
    )
    path.write_text(text)


def read_baseline(path=BASELINE_PATH):
    if not path.exists():
        raise MatrixError(f"missing baseline {path}; run 'tools/transition-matrix.py report --update-baseline'")
    out = {}
    for raw in path.read_text().splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        key, val = line.split()
        cov, tot = val.split("/")
        out[key] = (int(cov), int(tot))
    return out


def cmd_report(args):
    spec = load_spec()
    merged = aggregate_results(args.cases, args.program, spec, use_cache=not args.no_cache)
    summary = compute_summary(spec, merged)
    report_md = format_markdown_report(spec, merged, summary)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(report_md)

    print(
        f"Scanned {merged['cases_scanned']} MAME-compared cases -> {args.out.relative_to(ROOT)}\n"
        f"  Layer 1A transitions : {summary['l1_covered']}/{summary['l1_total']} "
        f"(+{summary['impossible_total']} impossible pairs checked)\n"
        f"  Layer 1B input guards: {summary['guards_covered']}/{summary['guards_total']}\n"
        f"  Layer 2 eq. classes  : {summary['l2_covered']}/{summary['l2_total']}\n"
        f"  Violations           : {summary['violations']}"
    )
    if args.update_baseline:
        if args.cases:
            raise MatrixError("--update-baseline requires scanning all cases")
        if summary["violations"] > 0:
            raise MatrixError("refusing to update baseline while violations exist")
        write_baseline(summary)
        print(f"Updated baseline -> {BASELINE_PATH.relative_to(ROOT)}")
    return 1 if summary["violations"] > 0 else 0


def cmd_check(args):
    spec = load_spec()
    merged = aggregate_results(None, args.program, spec, use_cache=not args.no_cache)
    summary = compute_summary(spec, merged)
    if summary["violations"] > 0:
        for v in merged["l1_violations"] + merged["guard_violations"]:
            print(f"[FAIL] {v}", file=sys.stderr)
        return 1

    base = read_baseline()
    checks = [
        ("layer1_transitions", summary["l1_covered"], summary["l1_total"]),
        ("layer1_input_guards", summary["guards_covered"], summary["guards_total"]),
        ("layer2_equivalence_classes", summary["l2_covered"], summary["l2_total"]),
    ]
    failed = False
    for key, cov, tot in checks:
        bcov, btot = base.get(key, (0, 0))
        if cov < bcov:
            print(f"[FAIL] {key} regressed: {cov}/{tot} < baseline {bcov}/{btot}", file=sys.stderr)
            failed = True
        else:
            print(f"[ok] {key}: {cov}/{tot} (baseline {bcov}/{btot})")
    print(f"[ok] 0 impossible/guard violations across {merged['cases_scanned']} MAME cases")
    return 1 if failed else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)

    rep = sub.add_parser("report")
    rep.add_argument("--program", type=Path, default=DEFAULT_PROGRAM)
    rep.add_argument("--out", type=Path, default=DEFAULT_REPORT)
    rep.add_argument("--no-cache", action="store_true")
    rep.add_argument("--update-baseline", action="store_true")
    rep.add_argument("--cases", nargs="*")

    chk = sub.add_parser("check")
    chk.add_argument("--program", type=Path, default=DEFAULT_PROGRAM)
    chk.add_argument("--no-cache", action="store_true")

    args = parser.parse_args()
    try:
        return cmd_report(args) if args.cmd == "report" else cmd_check(args)
    except MatrixError as exc:
        print(f"transition-matrix: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
