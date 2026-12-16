#!/usr/bin/env python3
"""Check v3 Goro-pose case invariants and append each run to v3.jsonl."""
import argparse
import datetime
import json
import subprocess
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
TARGET = 5678
EXPECTED_COUNT = 981


def frames(value):
    parts = str(value).split("-", 1)
    return set(range(int(parts[0]), int(parts[-1]) + 1))


def inspect_case():
    data = yaml.safe_load((ROOT / "tests" / "cases" / "wave-clear.yaml").read_text())
    compared = set().union(*(frames(item) for item in data["compared"]))
    skipped = set().union(*(frames(item["frame"]) for item in data.get("skip", [])))
    violations = []
    if TARGET in skipped:
        violations.append("wave-clear: target frame remains skipped")
    if TARGET not in compared:
        violations.append("wave-clear: target frame is not compared")
    if len(compared) != EXPECTED_COUNT:
        violations.append(f"wave-clear: expected {EXPECTED_COUNT} compared frames, got {len(compared)}")
    return {
        "target_compared": int(TARGET in compared),
        "target_skipped": int(TARGET in skipped),
        "compared_count": len(compared),
    }, violations


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", choices=("baseline", "goro"), required=True)
    args = parser.parse_args()
    command = ["python3", "verifier/v3/verify.py", "--phase", args.phase]
    branch = subprocess.check_output(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=ROOT, text=True).strip()
    values = {"branch": branch}
    violations = [] if branch == "reimpl" else [f"expected reimpl, got {branch}"]
    if args.phase == "goro":
        case_values, case_violations = inspect_case()
        values["wave-clear"] = case_values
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
    with (ROOT / "verifier" / "runs" / "v3.jsonl").open("a") as out:
        out.write(json.dumps(record, sort_keys=True) + "\n")
    print(json.dumps(record, indent=2, sort_keys=True))
    return record["exit_code"]


if __name__ == "__main__":
    raise SystemExit(main())
