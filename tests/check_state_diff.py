#!/usr/bin/env python3
"""Tests for --trace-state, tools/state-diff.py, and tools/fuzz-playtest.py."""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REIMPL_BIN = ROOT / "reimpl" / "mappy"
STATE_DIFF = ROOT / "tools" / "state-diff.py"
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


def check_state_diff_tool():
    bad1 = subprocess.run(
        [sys.executable, str(STATE_DIFF), "--master-start", "410", "--from", "100", "--to", "200"],
        capture_output=True, text=True, timeout=30,
    )
    check(bad1.returncode == 2, f"state-diff rejects --from < --master-start with exit 2 (got {bad1.returncode})")

    bad2 = subprocess.run(
        [sys.executable, str(STATE_DIFF), "--from", "1200", "--to", "1150"],
        capture_output=True, text=True, timeout=30,
    )
    check(bad2.returncode == 2, f"state-diff rejects --to < --from with exit 2 (got {bad2.returncode})")

    with tempfile.TemporaryDirectory(prefix="state-diff-test-") as td:
        report_path = Path(td) / "diff.json"
        proc = subprocess.run(
            [
                sys.executable, str(STATE_DIFF),
                "--scenario", "coin-start",
                "--from", "1134",
                "--to", "1430",
                "--json-out", str(report_path),
            ],
            capture_output=True, text=True, timeout=180,
        )
        check(proc.returncode in (0, 1),
              f"state-diff executes cleanly on coin-start 1134-1430 (exit {proc.returncode})")
        data = json.loads(report_path.read_text()) if report_path.exists() else {}
        check(data.get("compared_frames") == 297 and "first_by_metric" in data,
              f"state-diff JSON report records 297 compared frames (got {data.get('compared_frames')})")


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
        check(proc.returncode in (0, 1),
              f"fuzz-playtest executes selected scenarios cleanly (exit {proc.returncode})")
        data = json.loads(report_path.read_text()) if report_path.exists() else {}
        check(data.get("total_scenarios") == 2 and len(data.get("scenarios", [])) == 2,
              f"fuzz-playtest JSON report covers 2 scenarios (got {data.get('total_scenarios')})")


def main():
    check_reimpl_trace_state()
    check_state_diff_tool()
    check_fuzz_playtest_tool()
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print("\nAll state-diff and fuzz-playtest harness checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
