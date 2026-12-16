#!/usr/bin/env python3
"""Check v6 roof-colour-case invariants and append each run to v6.jsonl."""
import argparse
import datetime
import json
import subprocess
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
TARGETS = {"coin-start": ({1996, 2739}, 2590)}
PRESERVED = {
    "replay-wander": {3222},
    "round8": {1767, 1768, 2483, 2484, 3199, 3200},
    "round12": {1767, 1768, 2350, 2931, 2932},
    "r12-cat-catch": {1767, 2333},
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
    parser.add_argument("--phase", choices=("baseline", "roof-colour", "deferred"), required=True)
    args = parser.parse_args()
    command = ["python3", "verifier/v6/verify.py", "--phase", args.phase]
    branch = subprocess.check_output(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=ROOT, text=True).strip()
    values = {"branch": branch}
    violations = [] if branch == "reimpl" else [f"expected reimpl, got {branch}"]
    for name, (targets, expected_count) in TARGETS.items():
        compared, skipped = inspect_case(name)
        values[name] = {
            "targets_compared": sorted(targets & compared),
            "targets_skipped": sorted(targets & skipped),
            "compared_count": len(compared),
            "preserved_skipped": sorted(skipped & PRESERVED.get(name, set())),
        }
        if args.phase in ("baseline", "deferred"):
            if not targets.issubset(skipped):
                violations.append(f"{name}: a baseline/deferred target is not skipped")
            if args.phase == "deferred":
                if targets & compared:
                    violations.append(f"{name}: a deferred target was moved into compared coverage")
                deferred_count = expected_count - len(targets)
                if len(compared) != deferred_count:
                    violations.append(f"{name}: expected {deferred_count} compared frames, got {len(compared)}")
        else:
            if targets & skipped:
                violations.append(f"{name}: a target frame remains skipped")
            if not targets.issubset(compared):
                violations.append(f"{name}: a target frame is not compared")
            if len(compared) != expected_count:
                violations.append(f"{name}: expected {expected_count} compared frames, got {len(compared)}")
    for name, required in PRESERVED.items():
        _compared, skipped = inspect_case(name)
        values.setdefault(name, {})["preserved_skipped"] = sorted(skipped & required)
        if args.phase != "baseline" and not required.issubset(skipped):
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
    with (ROOT / "verifier" / "runs" / "v6.jsonl").open("a") as out:
        out.write(json.dumps(record, sort_keys=True) + "\n")
    print(json.dumps(record, indent=2, sort_keys=True))
    return record["exit_code"]


if __name__ == "__main__":
    raise SystemExit(main())
