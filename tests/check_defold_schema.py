#!/usr/bin/env python3
"""check_defold_schema: the Defold port's traces have the shape of reimpl's (port plan, phase 1).

Runs reimpl/mappy and tools/defold/mappy-headless with the same options on a set of starts (the
attract sequence and every --scene) and compares each pair of --trace-state and --trace-intent
lines by shape, not by value: the same keys in the same order, and the same kind of value at each
key (null, bool, integer, number with decimals, text, list, object). Lists are compared element by
element where both have elements; a list that is empty on one side only cannot be compared, and is
counted and reported, since scenes that are not ported yet draw and hold nothing.

    python3 tests/check_defold_schema.py [--no-build]

It also runs both programs on odd --input and --cat-choices files and checks that they accept
or refuse each one alike (exit status 0 or 2).

Exit status 0 when no shape and no exit status differs.
"""

import argparse
import json
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REIMPL = ROOT / "reimpl" / "mappy"
DEFOLD = ROOT / "tools" / "defold" / "mappy-headless"

# (label, steps, extra options)
STARTS = [
    ("attract", 200, []),
    ("attract-round-8", 50, ["--round", "8"]),
] + [
    (f"scene {name}", 40, ["--scene", name])
    for name in ("boot-sprite-test", "boot-self-test", "title", "starring", "howto", "demo-play",
                 "top5", "credit", "story-intro", "play", "bonus")
] + [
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


class Shape:
    def __init__(self):
        self.diffs = []
        self.lists_compared = 0
        self.one_sided = {}  # path -> count

    def compare(self, path, a, b):
        ka, kb = kind(a), kind(b)
        if ka != kb:
            self.diffs.append(f"{path}: {ka} in reimpl, {kb} in Defold")
            return
        if ka == "object":
            if list(a) != list(b):
                self.diffs.append(f"{path}: keys {list(a)} in reimpl, {list(b)} in Defold")
            for key in a:
                if key in b:
                    self.compare(f"{path}.{key}", a[key], b[key])
        elif ka == "list":
            if a and b:
                self.lists_compared += 1
                for i in range(min(len(a), len(b))):
                    self.compare(f"{path}[]", a[i], b[i])
            elif a or b:
                self.one_sided[path] = self.one_sided.get(path, 0) + 1


def run(program, steps, extra, tmp, tag):
    state = tmp / f"{tag}.state.jsonl"
    intent = tmp / f"{tag}.intent.jsonl"
    proc = subprocess.run([str(program), "--headless", str(steps), "--trace-state", str(state),
                           "--trace-intent", str(intent), *extra], capture_output=True, text=True, cwd=ROOT)
    if proc.returncode != 0:
        raise RuntimeError(f"{program.name} {' '.join(extra)}: exit {proc.returncode}\n{proc.stderr[-2000:]}")
    return state.read_text().splitlines(), intent.read_text().splitlines()


# Contents of --input files and --cat-choices files that both programs must accept or refuse alike.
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


def check_file_parsing():
    bad = 0
    with tempfile.TemporaryDirectory(prefix="defold-parse-") as td:
        tmp = Path(td)
        cases = [("--input", text) for text in INPUT_FILES] + [("--cat-choices", text) for text in CAT_FILES]
        for i, (option, text) in enumerate(cases):
            path = tmp / f"case{i}.txt"
            path.write_text(text)
            codes = []
            for program in (REIMPL, DEFOLD):
                proc = subprocess.run([str(program), "--headless", "10", "--trace-state", str(tmp / "s.jsonl"),
                                       option, str(path)], capture_output=True, text=True, cwd=ROOT)
                codes.append(proc.returncode)
            same = codes[0] == codes[1]
            bad += not same
            if not same:
                print(f"[FAIL] {option} {text!r}: exit {codes[0]} in reimpl, {codes[1]} in Defold")
    if not bad:
        print(f"[ok] {len(INPUT_FILES)} --input and {len(CAT_FILES)} --cat-choices files: same exit status")
    return bad


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--no-build", action="store_true", help="do not run tools/defold/build.sh first")
    args = ap.parse_args()
    if not REIMPL.exists():
        print("check_defold_schema: missing reimpl/mappy; run make reimpl", file=sys.stderr)
        return 2
    if not args.no_build:
        if subprocess.run(["bash", str(ROOT / "tools" / "defold" / "build.sh")]).returncode != 0:
            return 2

    failed = 0
    with tempfile.TemporaryDirectory(prefix="defold-schema-") as td:
        tmp = Path(td)
        jobs = []
        with ThreadPoolExecutor(max_workers=8) as pool:
            for i, (label, steps, extra) in enumerate(STARTS):
                jobs.append((label, pool.submit(run, REIMPL, steps, extra, tmp, f"r{i}"),
                             pool.submit(run, DEFOLD, steps, extra, tmp, f"d{i}")))
            for label, rj, dj in jobs:
                (r_state, r_intent), (d_state, d_intent) = rj.result(), dj.result()
                shape = Shape()
                for name, r_lines, d_lines in (("state", r_state, d_state), ("intent", r_intent, d_intent)):
                    if len(r_lines) != len(d_lines):
                        shape.diffs.append(f"{name}: {len(r_lines)} lines in reimpl, {len(d_lines)} in Defold")
                    for r_line, d_line in zip(r_lines, d_lines):
                        shape.compare(name, json.loads(r_line), json.loads(d_line))
                ok = not shape.diffs
                failed += not ok
                one_sided = ", ".join(f"{p} ({n})" for p, n in sorted(shape.one_sided.items()))
                print(f"[{'ok' if ok else 'FAIL'}] {label}: {len(r_state)} steps, "
                      f"{shape.lists_compared} non-empty list pairs compared"
                      + (f"; empty on one side only: {one_sided}" if one_sided else ""))
                seen = set()
                for diff in shape.diffs:
                    if diff not in seen and len(seen) < 8:
                        print(f"    {diff}")
                    seen.add(diff)
    bad_files = check_file_parsing()
    if failed or bad_files:
        print(f"\nFAILED: {failed} of {len(STARTS)} starts differ in shape, "
              f"{bad_files} of {len(INPUT_FILES) + len(CAT_FILES)} files are parsed differently", file=sys.stderr)
        return 1
    print(f"\nok: the Defold traces have reimpl's shape in all {len(STARTS)} starts, and both programs "
          f"accept or refuse the same {len(INPUT_FILES) + len(CAT_FILES)} input and cat-choice files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
