#!/usr/bin/env python3
"""progress: how far the Defold port matches the intent baselines (port plan, section 12).

For every case in tests/cases/ it runs the program (default tools/defold/mappy-headless) the way
tools/intent-check.py does, and counts the compared steps that match before the case's first
difference. The sum over all cases reaches the baseline's total (149,745) when the port is done.

    python3 tools/defold/progress.py [--program PATH] [-j N] [--list] [cases ...]

--list prints one line per case (matched / compared, the first differing step and its first
difference); without it only the cases that are not complete are listed.
"""

import argparse
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
import intent_baseline as ib  # noqa: E402

DEFAULT_PROGRAM = ROOT / "tools" / "defold" / "mappy-headless"


def measure(case, program):
    name = case["name"]
    header, expected = ib.read_baseline_gz(ib.baseline_path(name))
    try:
        _, actual = ib.run_case_intent(case, program=program)
    except ib.IntentError as exc:
        return name, 0, len(expected), None, str(exc).splitlines()[0]
    result = ib.verify_frame_streams(header, expected, actual, max_diffs=1)
    if result["ok"]:
        return name, len(expected), len(expected), None, ""
    step = result["step"]
    matched = sum(1 for frame in expected if frame["step"] < step)
    return name, matched, len(expected), step, result["diffs"][0] if result["diffs"] else ""


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("cases", nargs="*", help="case names (default: all)")
    ap.add_argument("--program", type=Path, default=DEFAULT_PROGRAM)
    ap.add_argument("-j", "--jobs", type=int, default=8)
    ap.add_argument("--list", action="store_true", help="list every case, complete ones too")
    args = ap.parse_args()

    cases = ib.load_cases_by_names(args.cases or None)
    cases = [c for c in cases if ib.baseline_path(c["name"]).exists()]
    with ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        results = list(pool.map(lambda c: measure(c, args.program.resolve()), cases))

    total = matched = complete = 0
    for name, ok_steps, n_steps, step, diff in sorted(results, key=lambda r: (r[1] / max(1, r[2]), r[0])):
        total += n_steps
        matched += ok_steps
        complete += ok_steps == n_steps
        if args.list or ok_steps != n_steps:
            where = f", first difference at step {step}: {diff}" if step is not None else (f": {diff}" if diff else "")
            print(f"{name:42s} {ok_steps:6d} / {n_steps:6d}{where}")
    print(f"\nmatched steps {matched:,} / {total:,} ({100.0 * matched / max(1, total):.1f}%), "
          f"complete cases {complete} / {len(results)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
