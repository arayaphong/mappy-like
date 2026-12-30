#!/usr/bin/env python3
"""Checks for tools/behavior-report.py and knowledge/maps/behaviors.csv (docs/behavior-matrix.md).

    python3 tests/check_behaviors.py    needs mappy.zip, not MAME

The matrix must pass, and the checker must notice each way a row can go wrong.
"""

import importlib.util
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("behavior_report", ROOT / "tools" / "behavior-report.py")
report = importlib.util.module_from_spec(spec)
spec.loader.exec_module(report)
failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


def main():
    _cmap, points, scopes, rows = report.open_chapter()
    errors = report.check_rows(rows, points, scopes)
    check(not errors, f"{len(rows)} rows, no mistakes" + "".join(f"\n    {e}" for e in errors[:20]))

    def broken(message, expect, row_id, **change):
        changed = [dict(r, **change) if r["id"] == row_id else r for r in rows]
        found = report.check_rows(changed, points, scopes)
        check(any(expect in e for e in found), message)

    without = [r for r in rows if r["id"] != "GORO-E576T"]
    check("goro E576T: no row" in report.check_rows(without, points, scopes), "a missing row is noticed")
    twice = rows + [dict(rows[0], id="COPY")]
    check(any("second row" in e for e in report.check_rows(twice, points, scopes)), "a second row for one point is noticed")
    broken("a row for a point the code does not have is noticed", "no such point", "GORO-E576T", point="E577T")
    broken("a hidden sound is noticed", "the code writes $4052", "MEOWKY-EE19T", sound=report.NONE)
    broken("a made-up sound is noticed", "starts none", "GORO-E576T", sound="ding")
    broken("a hidden picture change is noticed", "the code writes", "GORO-E8D4T", picture=report.SAME)
    broken("an impossible row needs a reason", "without a reason", "GORO-E576F", kind="impossible", note="")
    broken("a way the kind byte rules out cannot be a behaviour", "not `impossible`", "GORO-E8D4F", kind="behaviour")

    broken("Mappy's rows are checked too: a hidden sound", "the code writes $4048", "MAPPY-F02BF", sound=report.NONE)
    broken("a way only cats go cannot be Mappy's", "not `impossible`", "MAPPY-E5D6F", kind="behaviour")
    broken("a left out row needs a reason", "without a reason", "GORO-F23AF", note="")

    outcomes = report.read_ran(["x C395 C398", "e C395 C398T 12", "j C57B E94E E9B0 40", "e C395 C398T 99", "stats 5 2 0"])
    check(outcomes == ({("C395", "C398")}, {("C395", "C398T"): 12, ("C57B", "E94E>E9B0"): 40}, [5, 2, 0]),
          "trace lines are read, the first frame kept")
    _ran, shifted, _stats = report.read_ran(["e A B 415", "stats 1 10 0", "e A C 901", "stats 1 5 0"], [(410, 429), (900, 904)])
    check(shifted == {("A", "B"): 424, ("A", "C"): 900}, "frames without an interrupt at the start of a segment are added back")
    check(report.load_tests(rows) is not None, "tests/behaviors.yaml names only rows and files that exist")
    tests, differs, taken = report.load_scenes(rows)
    check(set(tests) | set(differs) == taken, "the cat scenes name only rows that can happen")
    try:
        report.load_scenes([dict(r, kind="impossible") if r["id"] == "GORO-E576T" else r for r in rows])
        check(False, "a scene for an impossible row is noticed")
    except report.BehaviorError as e:
        check("GORO-E576T" in str(e), "a scene for an impossible row is noticed")
    run = subprocess.run([sys.executable, str(ROOT / "tools/cat-behaviors.py"), "check"], text=True, capture_output=True)
    check(run.returncode == 0, "the measured cat tracks belong to the scenes " + run.stdout.strip())
    print(f"{len(failures)} failures")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
