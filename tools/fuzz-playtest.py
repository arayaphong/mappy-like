#!/usr/bin/env python3
"""fuzz-playtest: automated gameplay invariant and monkey-play fuzz harness for reimpl/mappy.

Drives `reimpl/mappy --headless N --trace-state ...` across targeted adversarial scenarios
and seeded random input streams, checking universal and scenario-specific gameplay invariants
without manual playtesting.

Only robustness invariants live here (no stuck actors, bounds, HUD integrity,
audio loops, no softlock). Gameplay rules are not checked here until they are
proven against the MAME master (docs/state-catalog-plan.md): rules without
evidence (door range/toggle, mid-rise steering, broken trampoline, closed doors
being solid) were removed on 2026-12-04.

Exit status:
  0  all scenarios and invariants passed
  1  one or more gameplay invariants failed (bugs detected)
  2  CLI error, missing binary, or subprocess failure
"""

import argparse
import json
import math
import os
import random
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_PROGRAM = ROOT / "reimpl" / "mappy"

SIM_DT = 1.0 / 60.60606060606061
FLOOR_UY = (240.0, 208.0, 176.0, 144.0, 112.0, 80.0)


class FuzzError(Exception):
    """Raised on harness/execution error (exit code 2)."""


# The scenarios below were written when play began at step 239 of --scene play.
# The round's walk-in now follows the original (hop, trampoline, landing, pan), so play
# begins later; run_trace moves inputs and pokes by the difference and drops the extra
# steps, so the step numbers in the scenarios keep their meaning.
SCENARIO_PLAY_START = 239
_play_start_cache = {}


def play_start_step(program, start_round):
    key = (str(program), start_round)
    if key not in _play_start_cache:
        recs = _run_trace_raw(program, 400, "play", start_round, "")
        start = next((i for i, r in enumerate(recs) if r.get("scene_phase") == "active_play"), None)
        if start is None:
            raise FuzzError(f"--scene play --round {start_round}: no active play in 400 steps")
        _play_start_cache[key] = start
    return _play_start_cache[key]


def _shift_inputs(text, shift):
    out = []
    for line in text.splitlines():
        parts = line.split()
        if parts and parts[0].isdigit():
            parts[0] = str(int(parts[0]) + shift)
            line = " ".join(parts)
        out.append(line)
    return "\n".join(out) + ("\n" if text.endswith("\n") else "")


def _shift_pokes(text, shift):
    items = []
    for item in text.split(";"):
        step, sep, rest = item.partition(":")
        if sep and step.strip().isdigit():
            item = f"{int(step) + shift}:{rest}"
        items.append(item)
    return ";".join(items)


def run_trace(program, steps, scene, start_round, input_text, extra_env=None):
    shift = 0
    if scene == "play":
        shift = max(0, play_start_step(program, start_round) - SCENARIO_PLAY_START)
    if shift == 0:
        return _run_trace_raw(program, steps, scene, start_round, input_text, extra_env)
    env = dict(extra_env or {})
    if env.get("MAPPY_TEST_POKE"):
        env["MAPPY_TEST_POKE"] = _shift_pokes(env["MAPPY_TEST_POKE"], shift)
    records = _run_trace_raw(program, steps + shift, scene, start_round,
                             _shift_inputs(input_text, shift), env)[shift:]
    for r in records:
        r["step"] = r["step"] - shift
    return records


def _run_trace_raw(program, steps, scene, start_round, input_text, extra_env=None):
    if not Path(program).exists():
        raise FuzzError(f"program not found: {program}")
    with tempfile.TemporaryDirectory(prefix="fuzz-playtest-") as td:
        td_path = Path(td)
        inp_path = td_path / "fuzz.inputs"
        trace_path = td_path / "trace.jsonl"
        inp_path.write_text(input_text)

        cmd = [
            str(Path(program).resolve()),
            "--headless", str(steps),
            "--scene", scene,
            "--round", str(start_round),
            "--input", str(inp_path),
            "--trace-state", str(trace_path),
        ]
        env = dict(os.environ)
        if extra_env:
            env.update(extra_env)

        proc = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=120)
        if proc.returncode != 0:
            detail = (proc.stderr or proc.stdout).strip()
            raise FuzzError(f"{' '.join(cmd)} exited {proc.returncode}: {detail}")

        records = [json.loads(line) for line in trace_path.read_text().splitlines() if line.strip()]
        if len(records) != steps:
            raise FuzzError(f"expected {steps} trace records, got {len(records)}")
        return records


def make_evasive_play_script(start_step, end_step, seed=42):
    """Generate varied interactive inputs keeping Mappy exploring floors/shafts."""
    rng = random.Random(seed)
    lines = []
    held_dir = None
    step = start_step
    while step < end_step - 10:
        action = rng.choice(["left", "right", "door_left", "door_right", "neutral", "tap_turn"])
        dur = rng.randint(15, 70)
        if held_dir is not None:
            lines.append(f"{step} {held_dir} release\n")
            held_dir = None

        if action == "left":
            lines.append(f"{step} p1_left press\n")
            held_dir = "p1_left"
        elif action == "right":
            lines.append(f"{step} p1_right press\n")
            held_dir = "p1_right"
        elif action in ("door_left", "door_right"):
            d = "p1_left" if action == "door_left" else "p1_right"
            lines.append(f"{step} {d} press\n")
            lines.append(f"{step + 4} p1_button press\n")
            lines.append(f"{step + 8} p1_button release\n")
            held_dir = d
        elif action == "tap_turn":
            lines.append(f"{step} p1_left press\n")
            lines.append(f"{step + 10} p1_left release\n")
            lines.append(f"{step + 12} p1_right press\n")
            held_dir = "p1_right"
            dur = max(dur, 20)

        step += dur
    if held_dir is not None:
        lines.append(f"{min(end_step - 2, step)} {held_dir} release\n")
    return "".join(lines)


def make_monkey_script(start_step, end_step, seed):
    """Adversarial fuzz stream mixing rapid taps, mid-air direction flips, holds, and door presses."""
    rng = random.Random(seed)
    lines = []
    held = set()
    step = start_step
    while step < end_step - 6:
        choice = rng.random()
        if choice < 0.25:
            # Brief tap left or right (2..6 steps)
            btn = rng.choice(["p1_left", "p1_right"])
            other = "p1_right" if btn == "p1_left" else "p1_left"
            if other in held:
                lines.append(f"{step} {other} release\n")
                held.discard(other)
            if btn not in held:
                lines.append(f"{step} {btn} press\n")
                held.add(btn)
            step += rng.randint(2, 6)
            if btn in held:
                lines.append(f"{step} {btn} release\n")
                held.discard(btn)
        elif choice < 0.65:
            # Medium hold left or right (12..55 steps)
            btn = rng.choice(["p1_left", "p1_right"])
            other = "p1_right" if btn == "p1_left" else "p1_left"
            if other in held:
                lines.append(f"{step} {other} release\n")
                held.discard(other)
            if btn not in held:
                lines.append(f"{step} {btn} press\n")
                held.add(btn)
            step += rng.randint(12, 55)
        elif choice < 0.85:
            # Door pulse (either standing or moving)
            if "p1_button" not in held:
                lines.append(f"{step} p1_button press\n")
                lines.append(f"{step + 3} p1_button release\n")
            step += rng.randint(4, 15)
        else:
            # Neutral coast
            for btn in sorted(held):
                lines.append(f"{step} {btn} release\n")
            held.clear()
            step += rng.randint(5, 30)

    for btn in sorted(held):
        lines.append(f"{min(end_step - 2, step)} {btn} release\n")
    return "".join(lines)


def check_universal_invariants(records, is_bonus_scene=False):
    """Return list of invariant violation dicts found across telemetry records."""
    violations = []
    seen_rules = set()

    def fail(rule, step, detail):
        if rule not in seen_rules:
            seen_rules.add(rule)
            violations.append({"rule": rule, "step": step, "detail": detail})

    prev_round = None
    prev_items = None
    prev_mappy = None
    active_loops = set()
    stop_check_countdown = {}

    # Per-cat tracking across active_play steps.
    cat_idle_streak = {}
    cat_same_pos_streak = {}
    cat_last_pos = {}
    gosenzo_same_pos_streak = 0
    gosenzo_last_pos = None
    gosenzo_last_state = None

    for rec in records:
        step = rec["step"]
        mode = rec["mode"]
        phase = rec["scene_phase"]

        # Audio loop tracking across all modes.
        for sfx in rec.get("sfx", []):
            if sfx == "stop_all":
                active_loops.clear()
            elif sfx.startswith("loop:"):
                active_loops.add(sfx[5:])
            elif sfx.startswith("stop:"):
                active_loops.discard(sfx[5:])

        if mode != "play":
            if stop_check_countdown and any(l.startswith("bgm_") for l in active_loops):
                fail("INV-AUDIO-LOOPS", step, f"BGM loop still active after exiting play: {sorted(active_loops)}")
            prev_mappy = None
            continue

        # Schedule audio loop stop checks when entering terminal/transition phases.
        if phase in ("caught_and_death", "round_clear", "game_over", "bonus_goro_reveal", "bonus_end_pause", "bonus_tally"):
            bgm_loops = [l for l in active_loops if l.startswith("bgm_")]
            # note bgm_bonus_end is a one-shot, loops are bgm_main / bgm_main_hurry / bgm_bonus_play
            if bgm_loops:
                fail("INV-AUDIO-LOOPS", step, f"BGM loop {bgm_loops} still active in phase {phase}")

        # 1. INV-HUD-INTEGRITY
        rnd = rec["round"]
        score = rec["score"]
        high = rec["high_score"]
        lives = rec["lives"]
        items_rem = rec["items_remaining"]
        if score is not None and (score < 0 or score > high or lives < 0):
            fail("INV-HUD-INTEGRITY", step, f"invalid HUD score={score}, high={high}, lives={lives}")
        if prev_round == rnd and prev_items is not None and items_rem is not None:
            if items_rem > prev_items and phase == "active_play":
                fail("INV-HUD-INTEGRITY", step, f"items_remaining increased mid-round ({prev_items} -> {items_rem})")
        if prev_round != rnd:
            prev_items = items_rem
        elif items_rem is not None:
            prev_items = items_rem
        prev_round = rnd

        if phase in ("respawn_ready", "game_over", "bonus_intro", "bonus_tally"):
            prev_mappy = None
            cat_idle_streak.clear()
            cat_same_pos_streak.clear()
            cat_last_pos.clear()
            gosenzo_same_pos_streak = 0
            gosenzo_last_pos = None
            continue

        # 2. INV-BOUNDS
        scroll = rec["scroll_px"]
        if scroll is None or not math.isfinite(scroll) or scroll < 0.0 or scroll > 260.0:
            fail("INV-BOUNDS", step, f"invalid scroll_px={scroll}")

        mp = rec["mappy"]
        if mp is not None and mp["state"] != "hidden":
            mx, my = mp["x"], mp["y"]
            if mx is None or my is None or not (0.0 <= mx <= 480.0 and -16.0 <= my <= 300.0):
                fail("INV-BOUNDS", step, f"Mappy out of bounds ({mx}, {my}) in state {mp['state']}")

        for idx, cat in enumerate(rec["cats"]):
            if not cat["active"]:
                continue
            cx, cy = cat["x"], cat["y"]
            if cx is None or my is None or not (-32.0 <= cx <= 512.0 and -16.0 <= cy <= 300.0):
                fail("INV-BOUNDS", step, f"Cat[{idx}] ({cat['kind']}) out of bounds ({cx}, {cy})")

        gz = rec["gosenzo"]
        if gz is not None and gz["active"]:
            if gz["x"] is None or gz["y"] is None or not (0.0 <= gz["x"] <= 480.0 and -16.0 <= gz["y"] <= 300.0):
                fail("INV-BOUNDS", step, f"Gosenzo out of bounds ({gz['x']}, {gz['y']})")

        if is_bonus_scene or phase.startswith("bonus_"):
            prev_mappy = mp
            continue

        # Normal mansion active_play checks
        if phase == "active_play":
            # 3. INV-NO-STUCK-ACTOR
            if rec.get("hurry_stage", 0) != 1:  # world is legitimately frozen during HURRY banner (~2s)
                for idx, cat in enumerate(rec["cats"]):
                    if not cat["active"] or cat["swept"] or cat["state"] == "chimney_wait":
                        cat_idle_streak[idx] = 0
                        cat_same_pos_streak[idx] = 0
                        cat_last_pos[idx] = None
                        continue

                    # Stuck in Idle state without hiding behind an item -> hard bug!
                    if cat["state"] == "idle" and not cat["hiding"]:
                        cat_idle_streak[idx] = cat_idle_streak.get(idx, 0) + 1
                        if cat_idle_streak[idx] > 15:
                            fail(
                                "INV-NO-STUCK-ACTOR",
                                step,
                                f"{cat['kind']}[{idx}] stuck in state=idle (not hiding) for "
                                f"{cat_idle_streak[idx]} steps at ({cat['x']:.1f}, {cat['y']:.1f})",
                            )
                    else:
                        cat_idle_streak[idx] = 0

                    pos = (round(cat["x"], 2), round(cat["y"], 2))
                    if cat_last_pos.get(idx) == pos:
                        cat_same_pos_streak[idx] = cat_same_pos_streak.get(idx, 0) + 1
                        # Chimney rest is ~256 steps (known MAME quirk for Goro when falling down chimney),
                        # Stunned is 180 steps, item hiding is 120 steps. Anything > 275 steps at one pixel is frozen!
                        cap = 275
                        if cat_same_pos_streak[idx] > cap:
                            fail(
                                "INV-NO-STUCK-ACTOR",
                                step,
                                f"{cat['kind']}[{idx}] frozen at ({pos[0]}, {pos[1]}) in state={cat['state']} "
                                f"for {cat_same_pos_streak[idx]} steps",
                            )
                    else:
                        cat_last_pos[idx] = pos
                        cat_same_pos_streak[idx] = 0

                if gz is not None and gz["active"]:
                    gpos = (round(gz["x"], 2), round(gz["y"], 2))
                    if gosenzo_last_pos == gpos and gz["state"] == gosenzo_last_state:
                        gosenzo_same_pos_streak += 1
                        # He stands up to 256 steps after the chimney (knowledge/maps/states.yaml
                        # gosenzo.wait), 60 after a door; anything else this long is a freeze.
                        limit = 260 if gz["state"] in ("stand", "door_pause") else 90
                        if gosenzo_same_pos_streak > limit:
                            fail(
                                "INV-NO-STUCK-ACTOR",
                                step,
                                f"Gosenzo frozen at ({gpos[0]}, {gpos[1]}) in state={gz['state']} "
                                f"for {gosenzo_same_pos_streak} steps",
                            )
                    else:
                        gosenzo_last_pos = gpos
                        gosenzo_last_state = gz["state"]
                        gosenzo_same_pos_streak = 0

        prev_mappy = mp

    return violations


def scenario_trampoline_break(program):
    # Mappy enters active_play at step 239 at x=410, uy=240. Hold right to drop into Shaft 3 and bounce 4+ times.
    inp = "240 p1_right press\n270 p1_right release\n"
    records = run_trace(program, 1100, "play", 1, inp)
    violations = check_universal_invariants(records)
    broken_seen = any(len(r["trampolines"]) > 3 and r["trampolines"][3]["broken"] for r in records)
    if not broken_seen:
        violations.append({"rule": "SETUP", "step": 1099, "detail": "trampoline[3] never reached 4 bounces in test"})
    return {"name": "trampoline_break_r1", "steps": 1100, "violations": violations}


def scenario_door_toggle(program):
    # Round 1: Mappy enters at x=407 on the bottom floor; turn left, then press the button three times.
    # The ROM door task (knowledge/maps/states.yaml door.swing) steps a requested door 0->3 (open),
    # and a request on an open door steps it 3->6 = shut: each press toggles the nearest door in front.
    inp = ("300 p1_left press\n303 p1_left release\n"
           "320 p1_button press\n322 p1_button release\n"
           "345 p1_button press\n347 p1_button release\n"
           "380 p1_button press\n382 p1_button release\n")
    records = run_trace(program, 420, "play", 1, inp)
    violations = check_universal_invariants(records)
    states = []
    for r in records:
        d = r["doors"][8]
        st = "open" if d["open"] else "closing" if d.get("closing") else "closed" if d["closed"] else "opening"
        if not states or states[-1] != st:
            states.append(st)
    want = ["closed", "opening", "open", "closing", "closed", "opening", "open"]
    if states != want:
        violations.append({"rule": "DOOR_TOGGLE", "step": 419, "detail": f"door 8 went {states}, want {want}"})
    return {"name": "door_toggle_r1", "steps": 420, "violations": violations}


def scenario_microwave_after_catch(program):
    # Round 2, evasive seed 24: a cat swept by a wave scores and Mappy is caught at step 1244
    # while the score popup still flies. The ROM ($AE47-$AE80) keeps the wave and its popup
    # running and starts the death sequence only when both are gone
    # (knowledge/maps/states.yaml flow.mode $72); from there it runs as after a plain catch,
    # 296 steps to the dark screen (measured on coin-start: catch at 1575, dark at 1872).
    inp = make_evasive_play_script(240, 2600, seed=24)
    records = run_trace(program, 2600, "play", 2, inp)
    violations = check_universal_invariants(records)
    caught = next((i for i in range(1, len(records))
                   if records[i].get("caught") and not records[i - 1].get("caught")
                   and records[i]["microwave"] and records[i]["microwave"]["score"]), None)
    if caught is None:
        violations.append({"rule": "SETUP", "step": caught or 0,
                           "detail": "no catch while the wave score popup is on screen"})
        return {"name": "microwave_after_catch_r2", "steps": 2600, "violations": violations}
    quiet = next((i for i in range(caught, len(records))
                  if records[i]["microwave"] and not records[i]["microwave"]["active"]
                  and not records[i]["microwave"]["score"]), None)
    end = next((i for i in range(caught, len(records))
                if records[i]["scene_phase"] in ("game_over", "respawn_ready")), None)
    if quiet is None or end is None or quiet <= caught + 1 or end - quiet != 296:
        violations.append({"rule": "WAVE_BEFORE_DEATH", "step": caught,
                           "detail": f"caught {caught}, popup gone {quiet}, death sequence over {end} (want 296 after the popup)"})
    return {"name": "microwave_after_catch_r2", "steps": 2600, "violations": violations}


def scenario_door_close_knock(program):
    # Round 1, evasive seed 135: Mappy shuts an open door and a cat walking into it is knocked
    # at step 1059. The ROM (knowledge/maps/states.yaml meowky.state $0B/$0C) knocks a cat at a
    # shutting door whichever way it walks, back the way the door shuts, and a door Mappy pushed
    # that is still moving gives 50 points for each cat it knocks ($ECB2-$ECCE, table $D454).
    records = run_trace(program, 1600, "play", 1, make_evasive_play_script(240, 2600, seed=135))
    violations = check_universal_invariants(records)
    hits = []
    for i in range(1, len(records)):
        a, b = records[i - 1], records[i]
        closing = [d for d in b["doors"] if d.get("closing")]
        if not closing:
            continue
        for j, c in enumerate(b["cats"]):
            if (j < len(a["cats"]) and c.get("state") == "door_knockback"
                    and a["cats"][j].get("state") != "door_knockback"):
                hits.append((i, b["score"] - a["score"]))
    if not hits:
        violations.append({"rule": "SETUP", "step": 1599, "detail": "no cat knocked by a shutting door"})
    elif any(gain != 50 for _, gain in hits):
        violations.append({"rule": "DOOR_KNOCK_BONUS", "step": hits[0][0],
                           "detail": f"score gains at the knocks: {hits}, want 50 each"})
    return {"name": "door_close_knock_r1", "steps": 1600, "violations": violations}


def scenario_goro_surprise(program):
    # Round 1, evasive seed 36 up to step 647 (Goro hides behind an item at x 390, y 144 from
    # 627), then Mappy is put on that floor at x 430 and walks left into him. The ROM
    # ($C447-$C475) checks Mappy's row and |x| <= 4 every step of the hide: no catch, 1000
    # points (table $D474) and Goro stands 90 more steps holding up the 1000 sign ($C5DB-$C632).
    base = make_evasive_play_script(240, 3000, seed=36)
    lines = [ln for ln in base.splitlines() if int(ln.split()[0]) < 647]
    lines += ["647 p1_left release", "647 p1_right release", "647 p1_button release",
              "648 p1_left press"]
    records = run_trace(program, 840, "play", 1, "\n".join(lines) + "\n",
                        {"MAPPY_TEST_POKE": "647:mappy=430,144,-1"})
    violations = check_universal_invariants(records)
    start = next((i for i, r in enumerate(records)
                  if any(c.get("surprised") for c in r["cats"])), None)
    if start is None:
        violations.append({"rule": "SETUP", "step": 839, "detail": "Goro never surprised behind an item"})
        return {"name": "goro_surprise_r1", "steps": 840, "violations": violations}
    gain = records[start]["score"] - records[start - 1]["score"]
    item_gain = gain - 1000
    if records[start]["caught"] or item_gain not in (100, 200, 300, 400, 500):
        violations.append({"rule": "GORO_SURPRISE_BONUS", "step": start,
                           "detail": f"score gain {gain} (want 1000 + the item), caught {records[start]['caught']}"})
    end = next((i for i in range(start, len(records))
                if not any(c.get("surprised") for c in records[i]["cats"])), None)
    if end is None or end - start != 90:
        violations.append({"rule": "GORO_SURPRISE_TIME", "step": start,
                           "detail": f"surprised from {start} to {end}, want 90 steps"})
    return {"name": "goro_surprise_r1", "steps": 840, "violations": violations}


def scenario_bell_r8(program):
    # Round 8: Mappy steps right into the right outer shaft and bounces up under the bell
    # (states.yaml bell.state): it drops 4 px a step for 55 steps and stuns a Meowky on its way.
    inp = "240 p1_right press\n262 p1_right release\n"
    records = run_trace(program, 700, "play", 8, inp)
    violations = check_universal_invariants(records)
    start = next((i for i, r in enumerate(records) if r["bells"] and r["bells"][1]["state"] == "falling"), None)
    if start is None:
        violations.append({"rule": "SETUP", "step": 699, "detail": "the right bell never fell"})
        return {"name": "bell_r8", "steps": 700, "violations": violations}
    if records[start]["mappy"]["y"] > 44.0 + 1e-6 or records[start]["bells"][1]["y"] != 48.0:
        violations.append({"rule": "BELL_TRIGGER", "step": start,
                           "detail": f"Mappy y {records[start]['mappy']['y']}, bell y {records[start]['bells'][1]['y']}"})
    gone = next((i for i in range(start, len(records)) if records[i]["bells"][1]["state"] == "gone"), None)
    if gone is None or gone - start != 55 or records[start + 1]["bells"][1]["y"] != 52.0:
        violations.append({"rule": "BELL_FALL", "step": start, "detail": f"fell at {start}, gone at {gone}"})
    hits = [(i, k) for i in range(1, len(records)) for k, c in enumerate(records[i]["cats"])
            if c["state"] == "bell_stunned" and records[i - 1]["cats"][k]["state"] != "bell_stunned"]
    if not hits:
        violations.append({"rule": "SETUP", "step": start, "detail": "the bell stunned no cat"})
    for i, k in hits:
        want = 1000 if records[i]["cats"][k]["kind"] == "goro" else 300
        gain = records[i]["score"] - records[i - 1]["score"]
        end = next((j for j in range(i, len(records)) if records[j]["cats"][k]["state"] != "bell_stunned"), None)
        if gain != want or end is None or end - i != 211 or records[end]["cats"][k]["state"] != "shaft_fall":
            violations.append({"rule": "BELL_STUN", "step": i,
                               "detail": f"gain {gain} (want {want}), stunned until {end}"})
    return {"name": "bell_r8", "steps": 700, "violations": violations}


def scenario_trap_r12(program):
    # Round 12 (states.yaml trap_floor.state): Mappy is put just left of the trap floor at
    # column 6 of floor 176 and walks right over it, like the MAME run with the round index and
    # the demo lever poked. MAME: marks 2 for 4 frames, 3 for 6, open on the 10th, closed 180
    # later; a Meowky put on the hole lands 14 frames later, 300 points, stunned 210 frames;
    # Goro lands 13 frames later and walks on, no points; Mappy walking back in misses 14
    # frames after he drops.
    def mark_and_open(recs, violations, name):
        opened = next((i for i, r in enumerate(recs) if r["trap_floors"][1]["state"] == "open"), None)
        marks = [recs[i]["trap_floors"][1]["marks"] for i in range(240, 250)]
        if opened != 250 or marks != [2] * 4 + [3] * 6:
            violations.append({"rule": "TRAP_OPEN", "step": 240, "detail": f"[{name}] opened {opened}, marks {marks}"})
        return opened

    # Mappy stops past the hole (house D has a shaft at x 84 on that floor) and the other
    # cats are put in the attic so that he lives until the hole closes.
    inp = "230 p1_right press\n262 p1_right release\n"
    out = []
    # 1. A Meowky (cat 1) and 2. Goro (cat 0) put on the open hole.
    for k, kind, fall_steps, pts, stun in ((1, "meowky", 14, 300, 210), (0, "goro", 13, 0, 0)):
        others = ";".join(f"200:cat{j}={250 + 20 * j},48,1" for j in range(7) if j != k)
        env = {"MAPPY_TEST_POKE": f"200:mappy=47,176,1;{others};252:cat{k}=53,176,1"}
        recs = run_trace(program, 520, "play", 12, inp, env)
        v = check_universal_invariants(recs)
        opened = mark_and_open(recs, v, kind)
        closed = next((i for i in range(250, len(recs)) if recs[i]["trap_floors"][1]["state"] == "closed"), None)
        if closed != opened + 180:
            v.append({"rule": "TRAP_CLOSE", "step": 250, "detail": f"[{kind}] opened {opened}, closed {closed}"})
        fell = next((i for i in range(250, len(recs)) if recs[i]["cats"][k]["state"] == "trap_fall"), None)
        landed = next((i for i in range(250, len(recs)) if fell and i > fell and recs[i]["cats"][k]["state"] != "trap_fall"), None)
        if fell != 253 or landed is None or landed - fell != fall_steps:
            v.append({"rule": "TRAP_FALL", "step": 252, "detail": f"[{kind}] fell {fell}, landed {landed}"})
        elif recs[landed]["score"] - recs[landed - 1]["score"] != pts:
            v.append({"rule": "TRAP_POINTS", "step": landed, "detail": f"[{kind}] gain {recs[landed]['score'] - recs[landed - 1]['score']}"})
        elif stun:
            end = next((i for i in range(landed, len(recs)) if recs[i]["cats"][k]["state"] != "trap_stunned"), None)
            if end is None or end - landed != stun:
                v.append({"rule": "TRAP_STUN", "step": landed, "detail": f"[{kind}] stunned {landed} to {end}"})
        elif recs[landed]["cats"][k]["state"] not in ("idle", "walk"):
            v.append({"rule": "TRAP_GORO", "step": landed, "detail": recs[landed]["cats"][k]["state"]})
        out += v
    # 3. Mappy walks back left into the hole.
    env = {"MAPPY_TEST_POKE": "200:mappy=47,176,1;252:mappy=71,176,-1"}
    recs = run_trace(program, 320, "play", 12, "230 p1_right press\n252 p1_right release\n252 p1_left press\n", env)
    out += check_universal_invariants(recs)
    mark_and_open(recs, out, "mappy")
    fell = next((i for i, r in enumerate(recs) if r["mappy"]["state"] == "trap_fall"), None)
    caught = next((i for i, r in enumerate(recs) if r.get("caught")), None)
    if fell is None or caught is None or caught - fell != 14:
        out.append({"rule": "TRAP_MISS", "step": 252, "detail": f"fell {fell}, caught {caught}"})
    return {"name": "trap_r12", "steps": 1360, "violations": out}


def scenario_stacked_r8(program):
    # Round 8 (house C, states.yaml flow.house_floors): the middle trampolines lie in the floors
    # at rows 14, 18 and 22, each shaft open to its own floor only. Mappy is put on floor 176
    # left of the row-22 trampoline (cats moved to the attic) and walks right, like the MAME
    # run with the round index and the demo lever poked. MAME: holding right he hops in, bounces
    # once and lands on the right side at x 237, 54 frames after the hop; letting go he turns
    # back under the trampoline above (y 167 at the top) three times, tears it and falls to
    # floor 208, a miss.
    out = []
    cats = ";".join(f"200:cat{k}={30 + 10 * k},48,-1" for k in range(7))
    env = {"MAPPY_TEST_POKE": "200:mappy=183,176,1;" + cats}
    recs = run_trace(program, 330, "play", 8, "230 p1_right press\n", env)
    out += check_universal_invariants(recs)
    # From the poke on: the round's walk-in has its own hop.
    hop = next((i for i in range(200, len(recs)) if recs[i]["mappy"]["state"] == "hop_off_ledge"), None)
    land = next((i for i in range(hop or 0, len(recs)) if hop and recs[i]["mappy"]["state"] == "on_floor"), None)
    if hop is None or land is None or land - hop not in (53, 54) or abs(recs[land]["mappy"]["x"] - 237.0) > 1.0 \
            or recs[land]["mappy"]["y"] != 176.0:
        out.append({"rule": "STACK_EXIT", "step": hop or 0, "detail": f"hop {hop}, land {land}"})
    recs = run_trace(program, 420, "play", 8, "230 p1_right press\n262 p1_right release\n", env)
    out += check_universal_invariants(recs)
    ceil = [i for i in range(1, len(recs)) if recs[i]["mappy"]["state"] == "ceiling_bounce"
            and recs[i - 1]["mappy"]["state"] != "ceiling_bounce"]
    tops = [min(recs[j]["mappy"]["y"] for j in range(i, i + 11)) for i in ceil]
    caught = next((i for i, r in enumerate(recs) if r.get("caught")), None)
    if len(ceil) != 3 or any(abs(t - 167.0) > 0.6 for t in tops) or caught is None \
            or recs[caught]["mappy"]["y"] != 208.0:
        out.append({"rule": "STACK_CEILING", "step": 262, "detail": f"ceilings {ceil} tops {tops}, caught {caught}"})
    return {"name": "stacked_r8", "steps": 750, "violations": out}


def scenario_goro_no_freeze(program, round_num, seed, steps=2600):
    inp = make_evasive_play_script(240, steps, seed=seed)
    records = run_trace(program, steps, "play", round_num, inp)
    violations = check_universal_invariants(records)
    goro_seen = any(any(c["kind"] == "goro" and c["active"] for c in r["cats"]) for r in records)
    if not goro_seen:
        violations.append({"rule": "SETUP", "step": 300, "detail": "Goro never active"})
    return {"name": f"goro_no_freeze_r{round_num}", "steps": steps, "violations": violations}


def scenario_attic_fuzz(program):
    # Enter Attic Shaft 2/3 climb early then monkey-play across Round 4 (Attic Blue).
    inp = "240 p1_right press\n270 p1_right release\n" + make_monkey_script(340, 2500, seed=404)
    records = run_trace(program, 2500, "play", 4, inp)
    violations = check_universal_invariants(records)
    return {"name": "attic_fuzz_r4", "steps": 2500, "violations": violations}


def scenario_hurry_gosenzo(program):
    # Keep Mappy on Round 18 long enough to hit Hurry-Up #1 (~1200) and Gosenzo Coin (~3800+).
    # Mappy may not bounce a fourth time on red (states.yaml trampoline.bounces 3 -> 4),
    # so he steps out after the third bounce and back in (same script as check_range_and_assets).
    inp = (ROOT / "tests" / "inputs" / "round18-stay.inputs").read_text()
    records = run_trace(program, 4700, "play", 18, inp)
    violations = check_universal_invariants(records)
    hurry_seen = any(r.get("hurry_stage", 0) >= 1 for r in records)
    gosenzo_seen = any(r.get("gosenzo") and r["gosenzo"]["active"] for r in records)
    if not hurry_seen:
        violations.append({"rule": "SETUP", "step": 4699, "detail": "Round 18 never reached hurry_stage >= 1"})
    if not gosenzo_seen:
        violations.append({"rule": "SETUP", "step": 4699, "detail": "Round 18 never spawned active Gosenzo"})
    else:
        # The ROM (coin-start with $13B8 poked, knowledge/maps/states.yaml gosenzo.wait) spawns the
        # coin at 1600 and walks it at 1857: its wait counter starts at 0 and runs down through
        # the chimney fall and the stand, 257 steps in all.
        spawn = next(i for i, r in enumerate(records) if r.get("gosenzo") and r["gosenzo"]["active"])
        walk = next((i for i in range(spawn, len(records)) if records[i]["gosenzo"]["state"] == "walk"), None)
        if walk is None or walk - spawn != 257:
            violations.append({"rule": "GOSENZO_WAIT", "step": spawn,
                               "detail": f"spawned {spawn}, first walk {walk}, want 257 steps later"})
    return {"name": "hurry_gosenzo_r18", "steps": 4700, "violations": violations}


def scenario_bonus_round(program):
    all_v = []
    for seed in (501, 502, 503):
        inp = make_monkey_script(290, 2400, seed=seed)
        records = run_trace(program, 3500, "bonus", 3, inp)
        vs = check_universal_invariants(records, is_bonus_scene=True)
        for v in vs:
            v["detail"] = f"[seed={seed}] {v['detail']}"
            all_v.append(v)
        if not any(r["round"] == 4 for r in records):
            all_v.append({
                "rule": "INV-NO-SOFTLOCK",
                "step": 3499,
                "detail": f"[seed={seed}] Bonus round failed to advance to Round 4 within 3500 steps",
            })
    return {"name": "bonus_round_fuzz", "steps": 3500 * 3, "violations": all_v}


def scenario_monkey_multi_seed(program):
    all_v = []
    configs = [
        (1, 101, None),
        (1, 101, {"MAPPY_TEST_SUBSTEPS": "1"}),
        (2, 102, None),
        (4, 103, None),
        (5, 104, None),
    ]
    for rnd, seed, extra_env in configs:
        tag = f"r{rnd}_s{seed}{'_sub' if extra_env else ''}"
        inp = make_monkey_script(240, 2400, seed=seed)
        records = run_trace(program, 2400, "play", rnd, inp, extra_env=extra_env)
        for v in check_universal_invariants(records):
            v["detail"] = f"[{tag}] {v['detail']}"
            all_v.append(v)
    return {"name": "monkey_play_multi_seed", "steps": 2400 * len(configs), "violations": all_v}


# Known bugs that are not fixed yet: scenario -> {rule: reason}. A violation of a
# listed rule in that scenario is reported as XFAIL and does not fail the run, so
# a red run always means a new problem. When the bug is fixed the scenario reports
# XPASS and fails the run until the entry is removed here.
def scenario_bonus_life_r1(program):
    # Round 1, evasive seed 4, the score set to 19900 at step 200: the first item (step 621)
    # takes it to 20100. The ROM ($F263, states.yaml hud.bonus_life and hud.high_score) gives a
    # life once the score reaches 20000 and moves the high score only once it is passed; then
    # 70000 is the next and last bonus life (not reached here).
    recs = run_trace(program, 1000, "play", 1, make_evasive_play_script(240, 2600, seed=4),
                     {"MAPPY_TEST_POKE": "200:hud=19900,2,0"})
    out = check_universal_invariants(recs)
    cross = next((i for i in range(201, len(recs)) if recs[i]["score"] >= 20000), None)
    if cross is None:
        out.append({"rule": "SETUP", "step": 999, "detail": "the score never reached 20000"})
    else:
        a, b = recs[cross - 1], recs[cross]
        if b["lives"] != a["lives"] + 1 or b["high_score"] != b["score"]:
            out.append({"rule": "BONUS_LIFE", "step": cross,
                        "detail": f"score {a['score']} -> {b['score']}, lives {a['lives']} -> {b['lives']}, "
                                  f"high {b['high_score']} (want one life and the high score = the score)"})
        later = [r for r in recs[cross + 1:] if r["lives"] > b["lives"]]
        if later:
            out.append({"rule": "BONUS_LIFE", "step": later[0]["step"], "detail": "a second life before 70000"})
    return {"name": "bonus_life_r1", "steps": 1000, "violations": out}


# Empty since 2026-12-04: goro_no_freeze_r4 no longer shows the Goro freeze (handoff
# 2026-12-03, bug 1) after Mappy falls through red trampolines as the ROM does; the bug
# itself is not confirmed fixed, the run just takes another course now.
KNOWN_FAILURES = {}


SCENARIOS = {
    "trampoline_break_r1": lambda p: scenario_trampoline_break(p),
    "door_toggle_r1": lambda p: scenario_door_toggle(p),
    "microwave_after_catch_r2": lambda p: scenario_microwave_after_catch(p),
    "door_close_knock_r1": lambda p: scenario_door_close_knock(p),
    "goro_surprise_r1": lambda p: scenario_goro_surprise(p),
    "bell_r8": lambda p: scenario_bell_r8(p),
    "trap_r12": lambda p: scenario_trap_r12(p),
    "stacked_r8": lambda p: scenario_stacked_r8(p),
    "goro_no_freeze_r1": lambda p: scenario_goro_no_freeze(p, 1, 701),
    "goro_no_freeze_r2": lambda p: scenario_goro_no_freeze(p, 2, 702),
    "goro_no_freeze_r4": lambda p: scenario_goro_no_freeze(p, 4, 711, steps=2000),
    "attic_fuzz_r4": lambda p: scenario_attic_fuzz(p),
    "hurry_gosenzo_r18": lambda p: scenario_hurry_gosenzo(p),
    "bonus_round_fuzz": lambda p: scenario_bonus_round(p),
    "monkey_play_multi_seed": lambda p: scenario_monkey_multi_seed(p),
    "bonus_life_r1": lambda p: scenario_bonus_life_r1(p),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--program", type=Path, default=DEFAULT_PROGRAM,
                        help="reimpl binary (default: reimpl/mappy)")
    parser.add_argument("--scenario", action="append", choices=sorted(SCENARIOS),
                        help="run specific scenario(s) only (repeatable; default: all)")
    parser.add_argument("--json-out", type=Path,
                        help="write structured JSON report to path")
    args = parser.parse_args()

    chosen = args.scenario if args.scenario else list(SCENARIOS.keys())
    results = []
    try:
        for name in chosen:
            res = SCENARIOS[name](args.program)
            results.append(res)
    except (FuzzError, OSError, subprocess.SubprocessError, ValueError) as exc:
        print(f"fuzz-playtest error: {exc}", file=sys.stderr)
        return 2

    for r in results:
        known = KNOWN_FAILURES.get(r["name"], {})
        r["known_violations"] = [v for v in r["violations"] if v["rule"] in known]
        r["violations"] = [v for v in r["violations"] if v["rule"] not in known]
        seen = {v["rule"] for v in r["known_violations"]}
        r["fixed_known"] = sorted(rule for rule in known if rule not in seen)
        if r["violations"] or r["fixed_known"]:
            r["status"] = "FAIL" if r["violations"] else "XPASS"
        else:
            r["status"] = "XFAIL" if r["known_violations"] else "PASS"

    passed = sum(1 for r in results if r["status"] == "PASS")
    xfailed = sum(1 for r in results if r["status"] == "XFAIL")
    failed = len(results) - passed - xfailed
    report = {
        "total_scenarios": len(results),
        "passed": passed,
        "known_failures": xfailed,
        "failed": failed,
        "scenarios": results,
    }
    if args.json_out is not None:
        args.json_out.parent.mkdir(parents=True, exist_ok=True)
        args.json_out.write_text(json.dumps(report, indent=2) + "\n")

    for r in results:
        print(f"[{r['status']}] {r['name']} ({r['steps']} steps, {len(r['violations'])} violations)")
        for v in r["violations"][:5]:
            print(f"   - {v['rule']} @ step {v['step']}: {v['detail']}")
        for v in r["known_violations"][:5]:
            print(f"   - known {v['rule']} @ step {v['step']}: {KNOWN_FAILURES[r['name']][v['rule']]}")
        for rule in r["fixed_known"]:
            print(f"   - known {rule} no longer occurs: remove it from KNOWN_FAILURES")

    print(f"\nfuzz-playtest summary: {passed}/{len(results)} scenarios passed, "
          f"{xfailed} known failures, {failed} failed")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
