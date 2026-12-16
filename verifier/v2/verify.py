#!/usr/bin/env python3
"""Check v2 falling-pose case invariants and append each run to v2.jsonl."""
import argparse
import datetime
import json
import subprocess
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
TARGETS = {
    "name-entry": {11071, 11255, 11256},
    "replay-search-name-entry-12500-r2": {11071, 11255, 11256, 14240},
}
EXPECTED_COUNTS = {"name-entry": 13543, "replay-search-name-entry-12500-r2": 14014}


def frames(value):
    parts = str(value).split("-", 1)
    return set(range(int(parts[0]), int(parts[-1]) + 1))


def inspect_case(name):
    data = yaml.safe_load((ROOT / "tests" / "cases" / f"{name}.yaml").read_text())
    compared = set().union(*(frames(item) for item in data["compared"]))
    skipped = set().union(*(frames(item["frame"]) for item in data.get("skip", [])))
    target = TARGETS[name]
    violations = []
    if target & skipped:
        violations.append(f"{name}: target frames remain skipped")
    if not target <= compared:
        violations.append(f"{name}: target frames are not all compared")
    if len(compared) != EXPECTED_COUNTS[name]:
        violations.append(f"{name}: expected {EXPECTED_COUNTS[name]} compared frames, got {len(compared)}")
    return {
        "target_compared": len(target & compared),
        "target_skipped": len(target & skipped),
        "compared_count": len(compared),
    }, violations


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", choices=("baseline", "falls"), required=True)
    args = parser.parse_args()
    command = ["python3", "verifier/v2/verify.py", "--phase", args.phase]
    branch = subprocess.check_output(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=ROOT, text=True).strip()
    values = {"branch": branch}
    violations = [] if branch == "reimpl" else [f"expected reimpl, got {branch}"]
    if args.phase == "falls":
        for name in TARGETS:
            case_values, case_violations = inspect_case(name)
            values[name] = case_values
            violations.extend(case_violations)
    else:
        values["purpose"] = "starting branch and executable verifier"
    diff_check = subprocess.run(["git", "diff", "--check"], cwd=ROOT)
    values["diff_check_exit"] = diff_check.returncode
    if diff_check.returncode:
        violations.append("git diff --check failed")
    record = {
        "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "command": command,
        "exit_code": 1 if violations else 0,
        "values": values,
        "violations": violations,
    }
    with (ROOT / "verifier" / "runs" / "v2.jsonl").open("a") as out:
        out.write(json.dumps(record, sort_keys=True) + "\n")
    print(json.dumps(record, indent=2, sort_keys=True))
    return record["exit_code"]


if __name__ == "__main__":
    sys.exit(main())
