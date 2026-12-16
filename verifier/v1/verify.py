#!/usr/bin/env python3
"""Check v1 goal invariants and append every run to the verifier trajectory."""
import argparse
import datetime
import json
import subprocess
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
CASE_NAMES = ("name-entry", "replay-search-name-entry-12500-r2")
TARGET = set(range(10888, 10921))


def parse_range(value):
    parts = str(value).split("-", 1)
    first = int(parts[0])
    last = int(parts[-1])
    return set(range(first, last + 1))


def inspect_cases():
    values = {}
    violations = []
    for name in CASE_NAMES:
        path = ROOT / "tests" / "cases" / f"{name}.yaml"
        data = yaml.safe_load(path.read_text())
        compared = set().union(*(parse_range(item) for item in data["compared"]))
        skipped = set().union(*(parse_range(item["frame"]) for item in data.get("skip", [])))
        values[name] = {
            "target_compared": len(TARGET & compared),
            "target_skipped": len(TARGET & skipped),
            "compared_count": len(compared),
        }
        if TARGET & skipped:
            violations.append(f"{name}: target frames remain skipped")
        if not TARGET <= compared:
            violations.append(f"{name}: target frames are not all compared")
    return values, violations


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", choices=("baseline", "chimney"), required=True)
    args = parser.parse_args()
    command = ["python3", "verifier/v1/verify.py", "--phase", args.phase]
    branch = subprocess.check_output(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=ROOT, text=True).strip()
    values = {"branch": branch}
    violations = [] if branch == "reimpl" else [f"expected reimpl, got {branch}"]
    if args.phase == "baseline":
        values["purpose"] = "starting branch and executable verifier"
    else:
        case_values, case_violations = inspect_cases()
        values.update(case_values)
        violations.extend(case_violations)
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
    runs = ROOT / "verifier" / "runs"
    runs.mkdir(parents=True, exist_ok=True)
    with (runs / "v1.jsonl").open("a") as out:
        out.write(json.dumps(record, sort_keys=True) + "\n")
    print(json.dumps(record, indent=2, sort_keys=True))
    return record["exit_code"]


if __name__ == "__main__":
    sys.exit(main())
