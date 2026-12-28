#!/usr/bin/env python3
"""Check Defold JSON shapes and input parser exit codes."""

import gzip
import argparse
import json
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFOLD = ROOT / "tools" / "defold" / "mappy-headless"

# (label, steps, extra options)
STARTS = [
    ("attract", 200, []),
    ("attract-round-8", 50, ["--round", "8"]),
] + [
    (f"scene {name}", 40, ["--scene", name])
    for name in ("boot-sprite-test", "boot-self-test", "title", "starring", "howto",
                 "top5", "credit", "story-intro", "play", "bonus")
] + [
    # Seed 15 starts on the same round as the original drawing fixture.
    ("scene demo-play", 40, ["--scene", "demo-play", "--demo-seed", "15"]),
    ("scene play round 8", 320, ["--scene", "play", "--round", "8"]),
]


def kind(v):
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "bool"
    if isinstance(v, int):
        return "int"
    if isinstance(v, float):
        return "float"
    if isinstance(v, str):
        return "text"
    if isinstance(v, list):
        return "list"
    return "object"


def schema(value):
    if isinstance(value, dict):
        return {key: schema(item) for key, item in value.items()}
    if isinstance(value, list):
        return [schema(item) for item in value]
    return kind(value)


def run(program, steps, extra, tmp, tag):
    state = tmp / f"{tag}.state.jsonl"
    intent = tmp / f"{tag}.intent.jsonl"
    proc = subprocess.run([str(program), "--headless", str(steps), "--trace-state", str(state),
                           "--trace-intent", str(intent), *extra], capture_output=True, text=True, cwd=ROOT)
    if proc.returncode != 0:
        raise RuntimeError(f"{program.name} {' '.join(extra)}: exit {proc.returncode}\n{proc.stderr[-2000:]}")
    return state.read_text().splitlines(), intent.read_text().splitlines()


# Contents of --input files and --cat-choices files that the runner must accept or refuse.
INPUT_FILES = [
    "5 start1 press\n7 start1 release\n",
    "# comment only\n\n   \n",
    "5 p1_left press # trailing comment\n",
    "5 coin1 press\n",
    "x start1 press\n",
    "5x start1 press\n",
    "-1 start1 press\n",
    "+5 start1 press\n",
    "5 start1\n",
    "5 start1 press extra\n",
    "5 start1 hold\n",
    "5\tp1_button\tpress\r\n",
]
CAT_FILES = [
    "0 L\n1 R\n",
    "1 R @5\n2 L @0\n",
    "3L\n",
    "abc\n# comment\n",
    "16 L\n",
    "-1 L\n",
    "0 X\n",
    "0\n",
    "0 L @x\n",
    "0 L @-3\n",
    "0 L @12abc\n",
    "0 L 5\n",
]


INPUT_CODES = [0, 0, 0, 2, 2, 2, 2, 0, 2, 2, 2, 0]
CAT_CODES = [0, 0, 0, 0, 2, 2, 2, 2, 2, 2, 0, 2]


def check_file_parsing():
    bad = 0
    with tempfile.TemporaryDirectory(prefix="defold-parse-") as td:
        tmp = Path(td)
        cases = [("--input", text) for text in INPUT_FILES] + [("--cat-choices", text) for text in CAT_FILES]
        for i, (option, text) in enumerate(cases):
            path = tmp / f"case{i}.txt"
            path.write_text(text)
            expected = INPUT_CODES[i] if option == "--input" else CAT_CODES[i - len(INPUT_FILES)]
            proc = subprocess.run([str(DEFOLD), "--headless", "10", "--trace-state", str(tmp / "s.jsonl"),
                                   option, str(path)], capture_output=True, text=True, cwd=ROOT)
            if proc.returncode != expected:
                bad += 1
                print(f"[FAIL] {option} {text!r}: expected {expected}, got {proc.returncode}")
    if not bad:
        print(f"[ok] {len(INPUT_FILES)} --input and {len(CAT_FILES)} --cat-choices files: same exit status")
    return bad


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--no-build", action="store_true", help="do not run tools/defold/build.sh first")
    args = ap.parse_args()
    if not args.no_build:
        if subprocess.run(["bash", str(ROOT / "tools" / "defold" / "build.sh")]).returncode != 0:
            return 2

    with gzip.open(ROOT / "tests/defold-schema.json.gz", "rt") as fixture:
        expected = json.load(fixture)
    # D086 changes just the demo diagnostics. Keep the original fixture for
    # every other field, including the order and shape of all draw commands.
    states, intents = expected["scene demo-play"]
    for state in states + [row["state"] for row in intents]:
        state.update(round="int", scroll_px="float", items_remaining="int")
        fields = list(state.items())
        index = fields.index(("demo_decisions_unused", "int"))
        fields[index:index + 1] = [("demo_phase", "text"), ("demo_decision", "text")]
        state.clear()
        state.update(fields)
    failed = check_file_parsing()
    with tempfile.TemporaryDirectory(prefix="defold-schema-") as td, ThreadPoolExecutor(max_workers=6) as pool:
        jobs = {label: pool.submit(run, DEFOLD, steps, extra, Path(td), str(i))
                for i, (label, steps, extra) in enumerate(STARTS)}
        for label, job in jobs.items():
            for name, baseline, lines in zip(("state", "intent"), expected[label], job.result()):
                if len(lines) != len(baseline):
                    print(f"[FAIL] {label}: {name} length {len(lines)}, expected {len(baseline)}")
                    failed += 1
                for step, (line, shape) in enumerate(zip(lines, baseline)):
                    if json.dumps(schema(json.loads(line))) != json.dumps(shape):
                        print(f"[FAIL] {label}: {name} shape changed at step {step}")
                        failed += 1
                        break
    print(f"Checked {len(STARTS)} starts, {failed} failures")
    return int(bool(failed))


if __name__ == "__main__":
    sys.exit(main())
