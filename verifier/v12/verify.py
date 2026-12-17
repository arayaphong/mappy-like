#!/usr/bin/env python3
"""Verify round-2 torn-trampoline falls and append every invocation to v12.jsonl."""
import argparse
import datetime
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
from cases import load_case  # noqa: E402

PROGRAM = ROOT / "reimpl" / "mappy"

CASES = {
    "round2_left": {
        "round": 2,
        "poke": "300:fall=11,110,0;300:tramp=0,3,0",
        "lower": 1,
    },
    "round2_right": {
        "round": 2,
        "poke": "300:fall=427,60,4;300:tramp=4,3,0",
        "lower": 5,
    },
    "round2_left_lower_torn": {
        "round": 2,
        "poke": "300:fall=11,110,0;300:tramp=0,3,0;300:tramp=1,4,0",
        "lower": 1,
        "fatal": True,
    },
    "round2_right_lower_torn": {
        "round": 2,
        "poke": "300:fall=427,60,4;300:tramp=4,3,0;300:tramp=5,4,0",
        "lower": 5,
        "fatal": True,
    },
    "round8_torn_intermediate": {
        "round": 8,
        "poke": ("300:fall=219,110,2;300:tramp=2,3,0;300:tramp=3,4,0;"
                 "300:cat0=0,80,1;300:cat1=0,176,1;300:cat2=0,144,1"),
        "lower": 4,
        "fatal": True,
    },
}


def run_case(case):
    with tempfile.TemporaryDirectory(prefix="verifier-v12-") as tmp:
        trace = Path(tmp) / "state.jsonl"
        proc = subprocess.run(
            [str(PROGRAM), "--headless", "400", "--scene", "play", "--round", str(case["round"]),
             "--trace-state", str(trace)],
            cwd=ROOT,
            env=dict(os.environ, MAPPY_TEST_POKE=case["poke"]),
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=30,
        )
        states = [json.loads(line) for line in trace.read_text().splitlines()]
    fall = next((s["step"] for s in states if s["mappy"]["state"] == "fall_through"), None)
    dip = next((s["step"] for s in states
                if fall is not None and s["step"] > fall
                and s["mappy"]["state"] == "trampoline_dip"
                and s["mappy"]["shaft"] == case["lower"]), None)
    return {
        "exit_code": proc.returncode,
        "fall_step": fall,
        "lower_dip_step": dip,
        "final_caught": states[-1]["caught"],
    }


def coverage_values():
    case_path = ROOT / "tests" / "cases" / "wave-clear.yaml"
    cov_path = ROOT / "tests" / "cases" / "coverage" / "wave-clear.cov"
    digest = load_case(case_path)["run_key"]
    header = {}
    for line in cov_path.read_text().splitlines():
        if not line or line[0] in "#xef":
            continue
        key, _separator, value = line.partition(" ")
        header[key] = value
        if key == "stats":
            break
    return {"expected_case": digest, "collected_case": header.get("case")}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", choices=("baseline", "fallthrough", "coverage"), required=True)
    args = parser.parse_args()
    command = ["python3", "verifier/v12/verify.py", "--phase", args.phase]
    branch = subprocess.check_output(
        ["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=ROOT, text=True).strip()
    violations = [] if branch == "reimpl" else [f"expected reimpl, got {branch}"]
    values = {"branch": branch, "cases": {}}
    for name, case in CASES.items():
        result = run_case(case)
        values["cases"][name] = result
        caught = result["final_caught"]
        dip = result["lower_dip_step"]
        if result["exit_code"] != 0 or result["fall_step"] is None:
            violations.append(f"{name}: the fall-through setup did not run")
        if case.get("fatal"):
            if not caught or dip is not None:
                violations.append(f"{name}: a torn intermediate/lower trampoline must not save Mappy")
        elif args.phase == "baseline":
            if dip is not None or not caught:
                violations.append(f"{name}: baseline no longer reproduces the premature miss")
        elif dip is None or caught:
            violations.append(f"{name}: the intact lower trampoline did not catch Mappy")
    if args.phase == "coverage":
        values["wave_clear"] = coverage_values()
        if values["wave_clear"]["expected_case"] != values["wave_clear"]["collected_case"]:
            violations.append("wave-clear: collected coverage does not match the current case")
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
    with (ROOT / "verifier" / "runs" / "v12.jsonl").open("a") as out:
        out.write(json.dumps(record, sort_keys=True) + "\n")
    print(json.dumps(record, indent=2, sort_keys=True))
    return record["exit_code"]


if __name__ == "__main__":
    raise SystemExit(main())
