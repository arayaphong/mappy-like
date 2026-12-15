#!/usr/bin/env python3
"""Tests for reimpl --trace-state, --record-input and tools/fuzz-playtest.py."""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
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
                "lives", "credits", "hurry_stage", "caught", "scroll_px",
                "items_remaining", "mappy", "cats", "gosenzo", "trampolines", "doors", "sfx",
            }
            missing = sorted(required - set(first))
            check(not missing and first["step"] == 0 and first["mode"] == "play",
                  f"JSONL schema contains required telemetry keys (missing={missing})")


def check_record_input():
    # --record-input writes the switches an input script drives back in master frames (step + 410):
    # replaying a master's inputs gives the same events (the order inside a frame aside).
    bad = subprocess.run([str(REIMPL_BIN), "--record-input", "/dev/null", "--round", "3"],
                         capture_output=True, text=True, timeout=30)
    check(bad.returncode == 2, f"--record-input with --round returns exit 2 (got {bad.returncode})")
    for name in ("coin-start", "name-entry"):
        master = ROOT / "tests" / "masters" / f"{name}.inputs"
        events = [line.split("#", 1)[0].split() for line in master.read_text().splitlines()]
        events = [e for e in events if len(e) == 3]
        with tempfile.TemporaryDirectory(prefix="record-input-test-") as td:
            steps = Path(td) / "steps.txt"
            steps.write_text("".join(f"{int(f) - 410} {b} {a}\n" for f, b, a in events))
            rec = Path(td) / "rec.inputs"
            last = max(int(e[0]) for e in events) - 410 + 2
            proc = subprocess.run([str(REIMPL_BIN), "--headless", str(last), "--trace-state", "/dev/null",
                                   "--input", str(steps), "--record-input", str(rec)],
                                  capture_output=True, text=True, timeout=120)
            got = sorted(" ".join(line.split()) for line in rec.read_text().splitlines()
                         if line.strip() and not line.startswith("#")) if rec.exists() else []
            want = sorted(" ".join(e) for e in events)
            check(proc.returncode == 0 and got == want,
                  f"--record-input gives back {name}.inputs ({len(got)}/{len(want)} events)")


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


def main():
    check_reimpl_trace_state()
    check_record_input()
    check_fuzz_playtest_tool()
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print("\nAll trace-state, record-input and fuzz-playtest harness checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
