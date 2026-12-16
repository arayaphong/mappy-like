#!/usr/bin/env python3
"""Check v4 outer-wall case invariants and append each run to v4.jsonl."""
import argparse
import datetime
import json
import subprocess
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
TARGETS = {
    "idle": (1974, 5902),
    "replay-wander": (2286, 4763),
    "r12-cat-catch": (2209, 954),
}
PRESERVED = {
    "coin-start": {1996, 2739},
    "replay-wander": {3222},
    "r12-cat-catch": {1767, 1768, 2333, 2334},
}


def frames(value):
    parts = str(value).split("-", 1)
    return set(range(int(parts[0]), int(parts[-1]) + 1))


def inspect_case(name):
    data = yaml.safe_load((ROOT / "tests" / "cases" / f"{name}.yaml").read_text())
    compared = set().union(*(frames(item) for item in data["compared"]))
    skipped = set().union(*(frames(item["frame"]) for item in data.get("skip", [])))
    return compared, skipped


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", choices=("baseline", "walls"), required=True)
    args = parser.parse_args()
    command = ["python3", "verifier/v4/verify.py", "--phase", args.phase]
    branch = subprocess.check_output(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=ROOT, text=True).strip()
    values = {"branch": branch}
    violations = [] if branch == "reimpl" else [f"expected reimpl, got {branch}"]
    for name, (target, expected_count) in TARGETS.items():
        compared, skipped = inspect_case(name)
        case_values = {
            "target_compared": int(target in compared),
            "target_skipped": int(target in skipped),
            "compared_count": len(compared),
        }
        if name in PRESERVED:
            case_values["preserved_skipped"] = sorted(skipped & PRESERVED[name])
        values[name] = case_values
        if args.phase == "baseline":
            if target not in skipped:
                violations.append(f"{name}: baseline target is not skipped")
        else:
            if target in skipped:
                violations.append(f"{name}: target frame remains skipped")
            if target not in compared:
                violations.append(f"{name}: target frame is not compared")
            if len(compared) != expected_count:
                violations.append(f"{name}: expected {expected_count} compared frames, got {len(compared)}")
            if name in PRESERVED and not PRESERVED[name].issubset(skipped):
                violations.append(f"{name}: a residual skip outside this slice was removed")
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
    with (ROOT / "verifier" / "runs" / "v4.jsonl").open("a") as out:
        out.write(json.dumps(record, sort_keys=True) + "\n")
    print(json.dumps(record, indent=2, sort_keys=True))
    return record["exit_code"]


if __name__ == "__main__":
    raise SystemExit(main())
