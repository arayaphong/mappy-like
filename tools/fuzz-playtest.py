#!/usr/bin/env python3
"""fuzz-playtest: automated gameplay invariant and monkey-play fuzz harness for reimpl/mappy.

Drives `reimpl/mappy --headless N --trace-state ...` across targeted adversarial scenarios
and seeded random input streams, checking universal and scenario-specific gameplay invariants
without manual playtesting.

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


def run_trace(program, steps, scene, start_round, input_text, extra_env=None):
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
    prev_doors = None
    active_loops = set()
    stop_check_countdown = {}

    # Per-cat tracking across active_play steps.
    cat_idle_streak = {}
    cat_same_pos_streak = {}
    cat_last_pos = {}
    gosenzo_same_pos_streak = 0
    gosenzo_last_pos = None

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
            prev_doors = None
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
            prev_doors = None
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
            tramps = rec["trampolines"]

            # 3. INV-BROKEN-TRAMPOLINE
            if mp is not None and mp["state"] in ("trampoline_dip", "trampoline_rise"):
                sh = mp["shaft"]
                if 0 <= sh < len(tramps) and tramps[sh]["broken"]:
                    fail(
                        "INV-BROKEN-TRAMPOLINE",
                        step,
                        f"Mappy entered {mp['state']} on BROKEN trampoline[{sh}] "
                        f"(bounces={tramps[sh]['bounces']}, y={mp['y']})",
                    )

            for idx, cat in enumerate(rec["cats"]):
                if not cat["active"] or cat["swept"]:
                    continue
                if cat["state"] in ("trampoline_dip", "trampoline_rise"):
                    for ti, tr in enumerate(tramps):
                        if abs(cat["x"] - (tr["x"] + 6.0)) <= 12.0 and tr["broken"]:
                            fail(
                                "INV-BROKEN-TRAMPOLINE",
                                step,
                                f"{cat['kind']}[{idx}] entered {cat['state']} on BROKEN trampoline[{ti}] "
                                f"(bounces={tr['bounces']}, x={cat['x']}, y={cat['y']})",
                            )

            # 4. INV-CLOSED-DOOR-SOLID
            doors = rec["doors"]
            if prev_mappy is not None and prev_doors is not None and len(doors) == len(prev_doors):
                if mp["state"] == "on_floor" and prev_mappy["state"] == "on_floor" and abs(mp["y"] - prev_mappy["y"]) < 2.0:
                    x0 = prev_mappy["x"] + 8.0
                    x1 = mp["x"] + 8.0
                    for di, (dp, dc) in enumerate(zip(prev_doors, doors)):
                        if not (dp["closed"] and dc["closed"]):
                            continue
                        door_floor_uy = dc["y"] + 8.0
                        if abs(door_floor_uy - mp["y"]) > 4.0:
                            continue
                        hx = dc["x"] + 8.0
                        if (x0 < hx and x1 > hx) or (x0 > hx and x1 < hx):
                            fail(
                                "INV-CLOSED-DOOR-SOLID",
                                step,
                                f"Mappy crossed closed door[{di}] (x={dc['x']}, floor={door_floor_uy}): "
                                f"center_x {x0:.1f} -> {x1:.1f}",
                            )

            # 5. INV-NO-STUCK-ACTOR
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
                    if gosenzo_last_pos == gpos:
                        gosenzo_same_pos_streak += 1
                        if gosenzo_same_pos_streak > 90:
                            fail(
                                "INV-NO-STUCK-ACTOR",
                                step,
                                f"Gosenzo frozen at ({gpos[0]}, {gpos[1]}) in state={gz['state']} "
                                f"for {gosenzo_same_pos_streak} steps",
                            )
                    else:
                        gosenzo_last_pos = gpos
                        gosenzo_same_pos_streak = 0

            prev_doors = doors
        else:
            prev_doors = None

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


def scenario_door_toggle_and_range(program):
    # Sub-test A: Walk left to x~325 (across Shaft 2 from Floor 0 door[8] at x=208, inside camera view),
    # pulse p1_button -> must NOT open any door > 40 px away across the shaft!
    inp_range = (
        "240 p1_left press\n"
        "325 p1_left release\n"
        "328 p1_button press\n"
        "332 p1_button release\n"
    )
    recs_range = run_trace(program, 360, "play", 1, inp_range)
    violations = check_universal_invariants(recs_range)

    for rec in recs_range[327:338]:
        mp = rec["mappy"]
        if mp is not None and any(d["opening"] or d["open"] for d in rec["doors"]):
            nearest = min(abs(mp["x"] - d["x"]) for d in rec["doors"] if d["opening"] or d["open"])
            if nearest > 40.0:
                violations.append({
                    "rule": "INV-DOOR-RANGE",
                    "step": rec["step"],
                    "detail": f"Action opened distant door {nearest:.1f} px away (across shaft!)",
                })
                break

    # Sub-test B: Drop left off ledge into Shaft 2, exit onto Floor 0 right beside normal door[8] (x=208, y=232),
    # ensure door is opened (or open already), wait, then press p1_button again -> normal door must close!
    inp_toggle = (
        "240 p1_left press\n"
        "440 p1_left release\n"
        "445 p1_button press\n"
        "449 p1_button release\n"
        "485 p1_button press\n"
        "489 p1_button release\n"
    )
    recs_toggle = run_trace(program, 530, "play", 1, inp_toggle)
    violations.extend(check_universal_invariants(recs_toggle))

    door_idx = next(
        (i for i, d in enumerate(recs_toggle[240]["doors"])
         if not d["power"] and abs(d["x"] - 208.0) < 2.0 and abs(d["y"] - 232.0) < 2.0),
        None,
    )
    if door_idx is None:
        violations.append({"rule": "SETUP", "step": 240, "detail": "could not locate Floor 0 normal door at (208, 232)"})
    else:
        d_mid = recs_toggle[470]["doors"][door_idx]
        d_end = recs_toggle[515]["doors"][door_idx]
        if not (d_mid["open"] or d_mid["opening"]):
            violations.append({
                "rule": "SETUP",
                "step": 470,
                "detail": f"Floor 0 normal door[{door_idx}] not open before 2nd toggle press (mappy_x={recs_toggle[445]['mappy']['x']:.1f})",
            })
        elif not d_end["closed"]:
            violations.append({
                "rule": "INV-DOOR-TOGGLE",
                "step": 515,
                "detail": f"Normal door[{door_idx}] stayed open after pressing door button beside it",
            })

    return {"name": "door_toggle_and_range_r1", "steps": 360 + 530, "violations": violations}


def scenario_mid_rise_steering(program):
    # Enter Shaft 2 (middle shaft with floors on both sides), bounce once, tap p1_left for 3 steps early in rise,
    # then release briefly and hold p1_right to steer right onto a right floor instead of being locked to early tap.
    # Let's first run coast-to-shaft-2 to find exact rise step, OR inspect Mappy entering Shaft 2!
    # Wait: x=410 walk left at 1px/step: Floor 0 right segment ends around x=301 -> step ~348 HopOffLedge -> ~370 ShaftFall -> ~402 TrampolineDip -> ~407 TrampolineRise!
    # Wait: from uy=176? No from uy=240 deep dip: Floor 0 ends at 301 -> uy=240 drops ~301 to shaft 2 (291). Dip finishes ~415, then rises past Floor 1 (uy=208, ~435).
    inp = (
        "240 p1_left press\n"
        "355 p1_left release\n"
        "414 p1_left press\n"
        "416 p1_left release\n"
        "419 p1_right press\n"
        "465 p1_right release\n"
    )
    records = run_trace(program, 550, "play", 1, inp)
    violations = check_universal_invariants(records)
    rise_seen = any(r["mappy"] and r["mappy"]["state"] == "trampoline_rise" for r in records[400:460])
    exited_left = any(
        r["mappy"] and r["mappy"]["state"] == "bounce_to_floor" and not r["mappy"]["facing_right"]
        for r in records[415:470]
    )
    if rise_seen and exited_left:
        violations.append({
            "rule": "INV-MID-RISE-STEER",
            "step": 430,
            "detail": "Early 2-step left tap permanently locked rise_aim_dir_ left despite holding right immediately after",
        })
    elif not rise_seen:
        violations.append({"rule": "SETUP", "step": 420, "detail": "Mappy did not enter trampoline_rise in window"})
    return {"name": "mid_rise_steering_r1", "steps": 550, "violations": violations}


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
    inp = "240 p1_right press\n268 p1_right release\n"
    records = run_trace(program, 4700, "play", 18, inp)
    violations = check_universal_invariants(records)
    hurry_seen = any(r.get("hurry_stage", 0) >= 1 for r in records)
    gosenzo_seen = any(r.get("gosenzo") and r["gosenzo"]["active"] for r in records)
    if not hurry_seen:
        violations.append({"rule": "SETUP", "step": 4699, "detail": "Round 18 never reached hurry_stage >= 1"})
    if not gosenzo_seen:
        violations.append({"rule": "SETUP", "step": 4699, "detail": "Round 18 never spawned active Gosenzo"})
    return {"name": "hurry_gosenzo_r18", "steps": 4700, "violations": violations}


def scenario_bonus_round(program):
    all_v = []
    for seed in (501, 502, 503):
        inp = make_monkey_script(290, 2400, seed=seed)
        records = run_trace(program, 3050, "bonus", 3, inp)
        vs = check_universal_invariants(records, is_bonus_scene=True)
        for v in vs:
            v["detail"] = f"[seed={seed}] {v['detail']}"
            all_v.append(v)
        if not any(r["round"] == 4 for r in records):
            all_v.append({
                "rule": "INV-NO-SOFTLOCK",
                "step": 3049,
                "detail": f"[seed={seed}] Bonus round failed to advance to Round 4 within 3050 steps",
            })
    return {"name": "bonus_round_fuzz", "steps": 3050 * 3, "violations": all_v}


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


SCENARIOS = {
    "trampoline_break_r1": lambda p: scenario_trampoline_break(p),
    "door_toggle_and_range_r1": lambda p: scenario_door_toggle_and_range(p),
    "mid_rise_steering_r1": lambda p: scenario_mid_rise_steering(p),
    "goro_no_freeze_r1": lambda p: scenario_goro_no_freeze(p, 1, 701),
    "goro_no_freeze_r2": lambda p: scenario_goro_no_freeze(p, 2, 702),
    "goro_no_freeze_r4": lambda p: scenario_goro_no_freeze(p, 4, 711, steps=2000),
    "attic_fuzz_r4": lambda p: scenario_attic_fuzz(p),
    "hurry_gosenzo_r18": lambda p: scenario_hurry_gosenzo(p),
    "bonus_round_fuzz": lambda p: scenario_bonus_round(p),
    "monkey_play_multi_seed": lambda p: scenario_monkey_multi_seed(p),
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

    passed = sum(1 for r in results if not r["violations"])
    failed = len(results) - passed
    report = {
        "total_scenarios": len(results),
        "passed": passed,
        "failed": failed,
        "scenarios": results,
    }
    if args.json_out is not None:
        args.json_out.parent.mkdir(parents=True, exist_ok=True)
        args.json_out.write_text(json.dumps(report, indent=2) + "\n")

    for r in results:
        status = "PASS" if not r["violations"] else "FAIL"
        print(f"[{status}] {r['name']} ({r['steps']} steps, {len(r['violations'])} violations)")
        for v in r["violations"][:5]:
            print(f"   - {v['rule']} @ step {v['step']}: {v['detail']}")

    print(f"\nfuzz-playtest summary: {passed}/{len(results)} scenarios passed, {failed} failed")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
