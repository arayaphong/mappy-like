#!/usr/bin/env python3
"""Tests for knowledge/maps/transitions.yaml and tools/transition-matrix.py."""

import copy
import importlib.util
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
TOOL_PATH = ROOT / "tools" / "transition-matrix.py"
SPEC_PATH = ROOT / "knowledge" / "maps" / "transitions.yaml"

spec_loader = importlib.util.spec_from_file_location("transition_matrix", TOOL_PATH)
tm = importlib.util.module_from_spec(spec_loader)
spec_loader.loader.exec_module(tm)

failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


def make_frame(step, mappy_state="on_floor", x=100.0, y=240.0, facing_right=True, shaft=0, aim_dir=0,
               bounces=(0, 0), bouncer=(0, 0), tframe=(0, 0), caught=False, doors=None, cats=None,
               scene_phase=None):
    return {
        "step": step,
        "mode": "play",
        "scene_phase": scene_phase if scene_phase is not None else ("caught_and_death" if caught else "active_play"),
        "round": 1,
        "caught": caught,
        "mappy": {
            "state": mappy_state,
            "x": x,
            "y": y,
            "facing_right": facing_right,
            "shaft": shaft,
            "aim_dir": aim_dir,
        },
        "cats": cats or [],
        "trampolines": [
            {"x": 12.0 + 100.0 * i, "bounces": bounces[i], "broken": bounces[i] >= 4,
             "frame": tframe[i], "bouncer": bouncer[i]}
            for i in range(len(bounces))
        ],
        "doors": doors or [],
    }


def check_schema_and_lua_sync():
    spec = tm.load_spec(SPEC_PATH)
    mappy_sm = next(s for s in spec["layer1_state_machines"] if s["id"] == "mappy")
    check(len(mappy_sm["states"]) == 11, f"mappy closed matrix has 11 active states (got {len(mappy_sm['states'])})")

    # Dropping a state from the spec must fail Lua source sync validation.
    broken = copy.deepcopy(spec)
    broken["layer1_state_machines"][0]["states"].pop()
    with tempfile.TemporaryDirectory(prefix="tm-schema-") as td:
        p = Path(td) / "bad.yaml"
        p.write_text(yaml.safe_dump(broken))
        caught_err = False
        try:
            tm.load_spec(p)
        except tm.MatrixError:
            caught_err = True
        check(caught_err, "missing Lua source state in transitions.yaml is rejected")

        # Movement modules may introduce states that the actor never assigns.
        module = Path(td) / "extra.lua"
        module.write_text('self.state_ = "unlisted_contact"\n')
        mappy_sm["state_modules"].append(str(module))
        p.write_text(yaml.safe_dump(spec))
        caught_err = False
        try:
            tm.load_spec(p)
        except tm.MatrixError as exc:
            caught_err = "unlisted_contact" in str(exc)
        check(caught_err, "an undeclared state in a movement module is rejected")


def check_analyzer_rules():
    spec = tm.load_spec(SPEC_PATH)

    # 1. Impossible transition must be flagged as a violation.
    bad_states = [
        make_frame(0, mappy_state="on_floor"),
        make_frame(1, mappy_state="ceiling_bounce"),
    ]
    inps = [{"left": False, "right": False, "door_held": False, "door_pressed": False}] * 2
    res = tm.analyze_trace("syn", bad_states, inps, {410, 411}, 410, set(), spec)
    check(len(res["l1_violations"]) == 1 and "on_floor -> ceiling_bounce" in res["l1_violations"][0],
          f"impossible transition on_floor -> ceiling_bounce caught ({res['l1_violations']})")

    # 2. Poke step teleport must NOT be flagged or counted as a natural transition.
    res_poked = tm.analyze_trace("syn", bad_states, inps, {410, 411}, 410, {0}, spec)
    check(not res_poked["l1_violations"] and not res_poked["l1_hits"],
          "poke teleport step is excluded from natural transition counting and violations")

    # 3. Skipped (uncompared) frames must NOT count toward coverage.
    valid_states = [
        make_frame(0, mappy_state="on_floor"),
        make_frame(1, mappy_state="hop_off_ledge"),
    ]
    res_skip = tm.analyze_trace("syn", valid_states, inps, {410}, 410, set(), spec)
    check("MAPPY-L1-FLOOR-TO-HOP" not in res_skip["l1_hits"],
          "transition ending on an uncompared/skipped frame is not counted")

    # 4. Guarded row gets 0 hits without stimulus, COVERED with stimulus, and VIOLATION if broken.
    rise_states = [
        make_frame(0, mappy_state="trampoline_rise", y=200.0, aim_dir=1),
        make_frame(1, mappy_state="trampoline_rise", y=198.0, aim_dir=1),
    ]
    no_opp_inp = [{"left": False, "right": True, "door_held": False, "door_pressed": False}] * 2
    res_no_stim = tm.analyze_trace("syn", rise_states, no_opp_inp, {410, 411}, 410, set(), spec)
    check("GUARD-RISE-AIMED-REVERSE" not in res_no_stim["guard_hits"],
          "guarded row does not pass for free when opposite direction was never pressed")

    opp_inp = [{"left": True, "right": False, "door_held": False, "door_pressed": False}] * 2
    res_stim = tm.analyze_trace("syn", rise_states, opp_inp, {410, 411}, 410, set(), spec)
    check("GUARD-RISE-AIMED-REVERSE" in res_stim["guard_hits"] and not res_stim["guard_violations"],
          "guarded row is COVERED when opposite direction is held and aim_dir stays locked")

    broken_rise = [
        make_frame(0, mappy_state="trampoline_rise", y=200.0, aim_dir=1),
        make_frame(1, mappy_state="trampoline_rise", y=198.0, aim_dir=-1),
    ]
    res_broken = tm.analyze_trace("syn", broken_rise, opp_inp, {410, 411}, 410, set(), spec)
    check(len(res_broken["guard_violations"]) == 1,
          f"guarded row catches broken aim lock ({res_broken['guard_violations']})")

    # 5. Suite 2: door & microwave impossible transitions must be flagged as violations.
    f0_door = make_frame(0, mappy_state="on_floor")
    f1_door = make_frame(1, mappy_state="on_floor")
    f0_door["doors"] = [{"x": 80.0, "y": 232.0, "power": False, "power_spent": False, "opens_right": True, "mappy_req": False, "closed": True, "opening": False, "open": False, "closing": False}]
    f1_door["doors"] = [{"x": 80.0, "y": 232.0, "power": False, "power_spent": False, "opens_right": True, "mappy_req": False, "closed": False, "opening": False, "open": True, "closing": False}]
    res_door = tm.analyze_trace("syn", [f0_door, f1_door], inps, {410, 411}, 410, set(), spec)
    check(any("door impossible transition closed -> open" in v for v in res_door["l1_violations"]),
          f"door impossible transition closed -> open caught ({res_door['l1_violations']})")

    f0_mw = make_frame(0, mappy_state="on_floor")
    f1_mw = make_frame(1, mappy_state="on_floor")
    f0_mw["microwave"] = {"active": False, "score": False, "x": 0.0, "dir": 0}
    f1_mw["microwave"] = {"active": False, "score": True, "x": 100.0, "dir": -1}
    res_mw = tm.analyze_trace("syn", [f0_mw, f1_mw], inps, {410, 411}, 410, set(), spec)
    check(any("microwave impossible transition inactive -> score_popup" in v for v in res_mw["l1_violations"]),
          f"microwave impossible transition inactive -> score_popup caught ({res_mw['l1_violations']})")

    # 6. Suite 3: item_pair_chain & goro_hiding impossible transitions must be flagged.
    f0_ip = make_frame(0, mappy_state="on_floor")
    f1_ip = make_frame(1, mappy_state="on_floor")
    f0_ip["round"] = 1; f1_ip["round"] = 1
    f0_ip["lives"] = 2; f1_ip["lives"] = 2
    f0_ip["item_pairs"] = 0; f1_ip["item_pairs"] = 2
    res_ip = tm.analyze_trace("syn", [f0_ip, f1_ip], inps, {410, 411}, 410, set(), spec)
    check(any("item_pair_chain impossible transition 0 -> 2" in v for v in res_ip["l1_violations"]),
          f"item_pair_chain impossible transition 0 -> 2 caught ({res_ip['l1_violations']})")

    f0_gh = make_frame(0, mappy_state="on_floor")
    f1_gh = make_frame(1, mappy_state="on_floor")
    f0_gh["cats"] = [{"kind": "goro", "state": "idle", "x": 100.0, "y": 80.0, "active": True, "swept": False, "hiding": True, "surprised": True, "dir": 0}]
    f1_gh["cats"] = [{"kind": "goro", "state": "idle", "x": 100.0, "y": 80.0, "active": True, "swept": False, "hiding": True, "surprised": False, "dir": 0}]
    res_gh = tm.analyze_trace("syn", [f0_gh, f1_gh], inps, {410, 411}, 410, set(), spec)
    check(any("goro_hiding impossible transition surprised -> hiding" in v for v in res_gh["l1_violations"]),
          f"goro_hiding impossible transition surprised -> hiding caught ({res_gh['l1_violations']})")

    # 7. Suite 4: hurry_stage & gosenzo impossible transitions must be flagged.
    f0_hs = make_frame(0, mappy_state="on_floor")
    f1_hs = make_frame(1, mappy_state="on_floor")
    f0_hs["round"] = 1; f1_hs["round"] = 1
    f0_hs["lives"] = 2; f1_hs["lives"] = 2
    f0_hs["hurry_stage"] = 0; f1_hs["hurry_stage"] = 2
    res_hs = tm.analyze_trace("syn", [f0_hs, f1_hs], inps, {410, 411}, 410, set(), spec)
    check(any("hurry_stage impossible transition 0 -> 2" in v for v in res_hs["l1_violations"]),
          f"hurry_stage impossible transition 0 -> 2 caught ({res_hs['l1_violations']})")

    f0_gos = make_frame(0, mappy_state="on_floor")
    f1_gos = make_frame(1, mappy_state="on_floor")
    f0_gos["round"] = 1; f1_gos["round"] = 1
    f0_gos["lives"] = 2; f1_gos["lives"] = 2
    f0_gos["gosenzo"] = {"active": True, "state": "stand", "x": 200.0, "y": 80.0}
    f1_gos["gosenzo"] = {"active": True, "state": "ceiling_bounce", "x": 200.0, "y": 80.0}
    res_gos = tm.analyze_trace("syn", [f0_gos, f1_gos], inps, {410, 411}, 410, set(), spec)
    check(any("gosenzo impossible transition stand -> ceiling_bounce" in v for v in res_gos["l1_violations"]),
          f"gosenzo impossible transition stand -> ceiling_bounce caught ({res_gos['l1_violations']})")

    # 8. Suite 5: bell, trap_floor, bonus_phase impossible transitions must be flagged.
    f0_b = make_frame(0, mappy_state="on_floor")
    f1_b = make_frame(1, mappy_state="on_floor")
    f0_b["bells"] = [{"state": "hanging", "x": 30.0, "y": 48.0}]
    f1_b["bells"] = [{"state": "gone", "x": 30.0, "y": 48.0}]
    res_b = tm.analyze_trace("syn", [f0_b, f1_b], inps, {410, 411}, 410, set(), spec)
    check(any("bell impossible transition hanging -> gone" in v for v in res_b["l1_violations"]),
          f"bell impossible transition hanging -> gone caught ({res_b['l1_violations']})")

    f0_tf = make_frame(0, mappy_state="on_floor")
    f1_tf = make_frame(1, mappy_state="on_floor")
    f0_tf["trap_floors"] = [{"state": "closed", "column": 10, "y": 176.0, "marks": 0, "open_steps": 0}]
    f1_tf["trap_floors"] = [{"state": "open", "column": 10, "y": 176.0, "marks": 0, "open_steps": 180}]
    res_tf = tm.analyze_trace("syn", [f0_tf, f1_tf], inps, {410, 411}, 410, set(), spec)
    check(any("trap_floor impossible transition closed -> open" in v for v in res_tf["l1_violations"]),
          f"trap_floor impossible transition closed -> open caught ({res_tf['l1_violations']})")

    f0_bp = make_frame(0, scene_phase="bonus_intro", mappy_state="shaft_fall")
    f1_bp = make_frame(1, scene_phase="bonus_tally", mappy_state="shaft_fall")
    res_bp = tm.analyze_trace("syn", [f0_bp, f1_bp], inps, {410, 411}, 410, set(), spec)
    check(any("bonus_phase impossible transition intro -> tally" in v for v in res_bp["l1_violations"]),
          f"bonus_phase impossible transition intro -> tally caught ({res_bp['l1_violations']})")


def check_live_baseline():
    proc = subprocess.run([sys.executable, str(TOOL_PATH), "check"], cwd=ROOT, capture_output=True, text=True, timeout=180)
    check(proc.returncode == 0, f"transition-matrix.py check passes:\n{proc.stdout.strip()}{proc.stderr.strip()}")


def main():
    check_schema_and_lua_sync()
    check_analyzer_rules()
    check_live_baseline()
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print("\nAll 2-layer transition matrix checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
