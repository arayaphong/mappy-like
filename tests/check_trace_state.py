#!/usr/bin/env python3
"""Tests for reimpl --trace-state, --trace-intent, --record-input and tools/fuzz-playtest.py.

    python3 tests/check_trace_state.py [--program PATH]

--program runs the trace checks against another program with reimpl's headless options (the
Defold port: tools/defold/mappy-headless). --record-input and tools/fuzz-playtest.py belong to
reimpl/mappy itself and are skipped then.
"""

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
import cases as case_lib  # noqa: E402
REIMPL_BIN = ROOT / "reimpl" / "mappy"
FUZZ_PLAYTEST = ROOT / "tools" / "fuzz-playtest.py"

failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


def check_reimpl_trace_state():
    # Reject --headless with neither --trace-av nor --trace-state.
    bad = subprocess.run([str(REIMPL_BIN), "--headless", "10"], capture_output=True, text=True, timeout=30)
    check(bad.returncode == 2, f"--headless without trace flag returns exit 2 (got {bad.returncode})")

    with tempfile.TemporaryDirectory(prefix="trace-state-test-") as td:
        out_path = Path(td) / "state.jsonl"
        proc = subprocess.run(
            [str(REIMPL_BIN), "--headless", "60", "--scene", "play", "--trace-state", str(out_path)],
            capture_output=True, text=True, timeout=30,
        )
        check(proc.returncode == 0, f"--headless 60 --scene play --trace-state succeeds (exit {proc.returncode})")
        lines = out_path.read_text().splitlines() if out_path.exists() else []
        check(len(lines) == 60, f"--trace-state writes 60 JSONL lines (got {len(lines)})")
        if lines:
            first = json.loads(lines[0])
            required = {
                "step", "mode", "scene_phase", "round", "score", "high_score",
                "lives", "hurry_stage", "caught", "scroll_px",
                "items_remaining", "mappy", "cats", "gosenzo", "trampolines", "doors", "sfx",
            }
            missing = sorted(required - set(first))
            check(not missing and first["step"] == 0 and first["mode"] == "play",
                  f"JSONL schema contains required telemetry keys (missing={missing})")


def check_reimpl_trace_intent():
    draw_layers = {
        "bg_images", "bg_doors", "bg_trampolines", "bg_texts",
        "hud_images", "sprites", "fg_images", "fg_texts",
    }
    valid_text_roles = {
        "green", "blue", "yellow", "red", "ice_white",
        "cream", "orange", "pink", "cyan", "white", "custom",
    }
    valid_tramp_roles = {
        "tramp_stage_0", "tramp_stage_1", "tramp_stage_2", "tramp_stage_3", "custom",
    }

    with tempfile.TemporaryDirectory(prefix="trace-intent-test-") as td:
        td_path = Path(td)
        # Media-free assets dir: copy only plain-text choreography TSVs (zero .png/.ttf/.wav).
        media_free_assets = td_path / "media_free_assets"
        shutil.copytree(ROOT / "assets" / "data", media_free_assets / "data")

        intent_path = td_path / "intent.jsonl"
        state_path = td_path / "state.jsonl"
        proc = subprocess.run(
            [
                str(REIMPL_BIN),
                "--assets", str(media_free_assets),
                "--headless", "320",
                "--scene", "play",
                "--round", "8",
                "--trace-intent", str(intent_path),
                "--trace-state", str(state_path),
            ],
            capture_output=True, text=True, timeout=30,
        )
        check(proc.returncode == 0,
              f"--trace-intent succeeds without any PNG/TTF/WAV files (exit {proc.returncode})")

        intent_rows = [json.loads(line) for line in intent_path.read_text().splitlines()] if intent_path.exists() else []
        state_rows = [json.loads(line) for line in state_path.read_text().splitlines()] if state_path.exists() else []
        check(len(intent_rows) == 320 and len(state_rows) == 320,
              f"--trace-intent and --trace-state both write 320 JSONL lines (got {len(intent_rows)}, {len(state_rows)})")

        if len(intent_rows) == 320 and len(state_rows) == 320:
            active = intent_rows[-1]
            check(set(active.keys()) == {"step", "state", "draw", "sfx"} and active["step"] == 319,
                  f"--trace-intent top-level keys match {{step, state, draw, sfx}} (got {sorted(active.keys())})")
            check(set(active["draw"].keys()) == draw_layers,
                  f"--trace-intent draw contains all 8 layers (got {sorted(active['draw'].keys())})")

            # Active round-8 frame must draw house background, doors, procedural trampolines, HUD, sprites, roof, and HUD text.
            d = active["draw"]
            has_all_play_visuals = (
                len(d["bg_images"]) > 0
                and len(d["bg_doors"]) > 0
                and len(d["bg_trampolines"]) > 0
                and len(d["hud_images"]) > 0
                and len(d["sprites"]) > 0
                and len(d["fg_images"]) > 0
                and len(d["fg_texts"]) > 0
            )
            check(has_all_play_visuals,
                  "--trace-intent active round-8 frame populates bg, doors, trampolines, hud, sprites, fg, texts")

            tramp_roles_ok = all(
                t.get("color_role") in valid_tramp_roles and "color" not in t
                for t in d["bg_trampolines"]
            )
            text_roles_ok = all(
                t.get("color_role") in valid_text_roles and "color" not in t
                for t in (d["bg_texts"] + d["fg_texts"])
            )
            check(tramp_roles_ok and text_roles_ok,
                  "--trace-intent uses semantic color_role tokens without raw RGB values")

            # Post-step coherence: intent[t].state (captured after step t) must equal state_trace[t+1] (captured before step t+1).
            s_next = {k: v for k, v in state_rows[300].items() if k not in ("step", "sfx")}
            check(intent_rows[299]["state"] == s_next,
                  "--trace-intent state at step t matches post-step state before step t+1")

            # Dual trace must preserve identical sfx events on every step.
            sfx_match = all(intent_rows[i]["sfx"] == state_rows[i]["sfx"] for i in range(320))
            any_sfx = any(len(r["sfx"]) > 0 for r in intent_rows)
            check(sfx_match and any_sfx,
                  f"dual --trace-state + --trace-intent preserves non-empty sfx events (any_sfx={any_sfx})")


def check_record_input():
    # --record-input writes the switches an input script drives back in master frames (step + 410):
    # replaying a master's inputs gives the same events (the order inside a frame aside).
    bad = subprocess.run([str(REIMPL_BIN), "--record-input", "/dev/null", "--round", "3"],
                         capture_output=True, text=True, timeout=30)
    check(bad.returncode == 2, f"--record-input with --round returns exit 2 (got {bad.returncode})")
    for name in ("coin-start", "name-entry"):
        master = ROOT / "tests" / "masters" / f"{name}.inputs"
        translated = case_lib.translate_master_events_for_reimpl(master.read_text().splitlines(), 410)
        events = [line.split() for _, line in translated]
        with tempfile.TemporaryDirectory(prefix="record-input-test-") as td:
            steps = Path(td) / "steps.txt"
            steps.write_text("".join(f"{line}\n" for _, line in translated))
            rec = Path(td) / "rec.inputs"
            last = max(int(e[0]) for e in events) + 2
            proc = subprocess.run([str(REIMPL_BIN), "--headless", str(last), "--trace-state", "/dev/null",
                                   "--input", str(steps), "--record-input", str(rec)],
                                  capture_output=True, text=True, timeout=120)
            got = sorted(" ".join(line.split()) for line in rec.read_text().splitlines()
                         if line.strip() and not line.startswith("#")) if rec.exists() else []
            want = sorted(f"{int(s) + 410} {b} {a}" for s, b, a in events)
            check(proc.returncode == 0 and got == want,
                  f"--record-input gives back translated {name}.inputs ({len(got)}/{len(want)} events)")


def check_fuzz_playtest_tool():
    with tempfile.TemporaryDirectory(prefix="fuzz-test-") as td:
        report_path = Path(td) / "fuzz.json"
        proc = subprocess.run(
            [
                sys.executable, str(FUZZ_PLAYTEST),
                "--scenario", "trampoline_break_r1",
                "--scenario", "goro_no_freeze_r4",
                "--json-out", str(report_path),
            ],
            capture_output=True, text=True, timeout=120,
        )
        check(proc.returncode == 0,
              f"fuzz-playtest passes selected scenarios (exit {proc.returncode})")
        data = json.loads(report_path.read_text()) if report_path.exists() else {}
        check(data.get("total_scenarios") == 2 and len(data.get("scenarios", [])) == 2,
              f"fuzz-playtest JSON report covers 2 scenarios (got {data.get('total_scenarios')})")
        statuses = {r["name"]: r.get("status") for r in data.get("scenarios", [])}
        check(statuses.get("goro_no_freeze_r4") == "PASS",
              f"goro_no_freeze_r4 passes with no known failures listed (got {statuses.get('goro_no_freeze_r4')})")


def check_single_player_and_menu_controls():
    with tempfile.TemporaryDirectory(prefix="single-player-ctrl-") as td:
        td_path = Path(td)

        def run_trace(lines, frames, extra_args=(), trace_intent=False, env_extra=None):
            inp = td_path / "in.txt"
            out = td_path / ("intent.jsonl" if trace_intent else "state.jsonl")
            inp.write_text("".join(f"{line}\n" for line in lines))
            flag = "--trace-intent" if trace_intent else "--trace-state"
            env = {**os.environ, **(env_extra or {})}
            proc = subprocess.run(
                [str(REIMPL_BIN), "--headless", str(frames), "--input", str(inp), flag, str(out), *extra_args],
                capture_output=True, text=True, timeout=60, env=env,
            )
            check(proc.returncode == 0, f"control test run succeeds (exit {proc.returncode}, args={extra_args})")
            return [json.loads(raw) for raw in out.read_text().splitlines()] if out.exists() else []

        # 1. Door button acts as Start on Attract -> CreditScene -> StoryIntro -> Play.
        door_start_rows = run_trace(
            [
                "395 p1_button press", "399 p1_button release",
                "460 p1_button press", "464 p1_button release",
            ],
            740,
        )
        check(
            len(door_start_rows) == 740
            and door_start_rows[396]["mode"] == "credit"
            and door_start_rows[465]["mode"] == "story_intro"
            and door_start_rows[729]["mode"] == "play",
            "p1_button advances Attract -> credit -> story_intro -> play",
        )

        # 2. During Play, start1 does NOT open doors; p1_button DOES open a door.
        base_start = [
            "395 start1 press", "399 start1 release",
            "460 start1 press", "464 start1 release",
        ]
        poke_door = {"MAPPY_TEST_POKE": "1000:stand=200,240,1"}
        start_only = run_trace(base_start + ["1002 start1 press", "1006 start1 release"], 1020, env_extra=poke_door)
        door_press = run_trace(base_start + ["1002 p1_button press", "1006 p1_button release"], 1020, env_extra=poke_door)
        def target_door_opened(rows):
            return any(
                d["x"] == 208.0 and d["y"] == 232.0 and (d["opening"] or d["open"] or d["mappy_req"])
                for r in rows[1002:]
                for d in r["doors"]
            )

        start_opened = target_door_opened(start_only)
        door_opened = target_door_opened(door_press)
        check(not start_opened and door_opened,
              f"start1 does not open doors in Play while p1_button does (start_opened={start_opened}, door_opened={door_opened})")

        # 3. Bonus Round 11 secret sequence: door x3 -> start1 x3 shows secret text; 7th press cancels it.
        secret_ok_seq = [
            "440 p1_button press", "443 p1_button release",
            "446 p1_button press", "449 p1_button release",
            "452 p1_button press", "455 p1_button release",
            "460 start1 press", "463 start1 release",
            "466 start1 press", "469 start1 release",
            "472 start1 press", "475 start1 release",
        ]
        secret_cancel_seq = secret_ok_seq + ["480 start1 press", "483 start1 release"]

        def has_secret_text(rows):
            for r in rows:
                if r["state"].get("bonus_phase") == "bonus_tally":
                    texts = {t["text"] for t in r["draw"]["fg_texts"]}
                    if "© 1983 NAMCO" in texts and "ALL RIGHTS RESERVED" in texts:
                        return True
            return False

        ok_rows = run_trace(secret_ok_seq, 2020, ("--scene", "bonus", "--round", "11"), trace_intent=True)
        cancel_rows = run_trace(secret_cancel_seq, 2020, ("--scene", "bonus", "--round", "11"), trace_intent=True)
        check(has_secret_text(ok_rows) and not has_secret_text(cancel_rows),
              f"bonus round 11 secret triggers on door x3 + start1 x3 and cancels on 7th press "
              f"(ok={has_secret_text(ok_rows)}, cancel={has_secret_text(cancel_rows)})")


def main():
    global REIMPL_BIN
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--program", type=Path, default=REIMPL_BIN,
                    help="program with reimpl's headless options (default: reimpl/mappy)")
    args = ap.parse_args()
    REIMPL_BIN = args.program.resolve()
    own_program = REIMPL_BIN == (ROOT / "reimpl" / "mappy").resolve()

    check_reimpl_trace_state()
    check_reimpl_trace_intent()
    if own_program:
        check_record_input()
    else:
        print("[skip] --record-input (reimpl/mappy only)")
    check_single_player_and_menu_controls()
    if own_program:
        check_fuzz_playtest_tool()
    else:
        print("[skip] tools/fuzz-playtest.py (runs reimpl/mappy)")
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print("\nAll trace-state, record-input and fuzz-playtest harness checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
