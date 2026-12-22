#!/usr/bin/env python3
"""lock: record the Defold game's own intent baselines once the owner accepts a change
(docs/defold-divergences.md), so later work cannot break it.

    python3 tools/defold/lock.py CASE [CASE ...]
    python3 tools/defold/lock.py --entry D001        every case of entry D001 and its Defold cases

CASE is a case of tests/cases/ listed in an entry of defold/divergences.yaml, or a Defold case of
tests/defold-cases/. The baseline goes to tests/intent-defold/CASE.intent.jsonl.gz and is checked
by tests/check_defold_divergences.py (in make test-defold) from then on. Still pictures are locked
with tools/defold/still-diff.py --set --lock-meant.

Run it after tools/defold/build.sh, and only for results the owner has accepted.
"""

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
sys.path.insert(0, str(ROOT / "tools" / "defold"))
import intent_baseline as ib  # noqa: E402
import divergences  # noqa: E402
import locks  # noqa: E402


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("cases", nargs="*")
    ap.add_argument("--entry", help="lock every case of this entry (intent list and Defold cases)")
    ap.add_argument("--program", type=Path, default=locks.PROGRAM)
    args = ap.parse_args()

    mame_cases = {c["name"]: c for c in ib.load_cases_by_names(None) if ib.baseline_path(c["name"]).exists()}
    try:
        entries = divergences.load(case_names=set(mame_cases))
        defold_cases = locks.load_defold_cases()
    except (divergences.RegistryError, locks.LockError) as exc:
        print(f"lock: {exc}", file=sys.stderr)
        return 1
    listed = divergences.intent_from_steps(entries)

    names = list(args.cases)
    if args.entry:
        entry = next((e for e in entries if e["id"] == args.entry), None)
        if entry is None:
            print(f"lock: no entry {args.entry} in defold/divergences.yaml", file=sys.stderr)
            return 1
        names += [i["case"] for i in entry.get("intent") or []]
        names += [n for n, c in defold_cases.items() if c["divergence"] == args.entry]
    if not names:
        ap.error("give case names or --entry")

    for name in dict.fromkeys(names):
        if name in defold_cases:
            spec, frames = locks.run_defold_case(defold_cases[name], program=args.program.resolve())
        elif name in mame_cases:
            if name not in listed:
                print(f"lock: {name} is in no entry of defold/divergences.yaml: it must match tests/intent/, "
                      f"there is nothing of the Defold game's own to lock", file=sys.stderr)
                return 1
            spec, frames = ib.run_case_intent(mame_cases[name], program=args.program.resolve())
        else:
            print(f"lock: no case {name} in tests/cases/ or tests/defold-cases/", file=sys.stderr)
            return 1
        ib.write_baseline_gz(locks.lock_path(name), spec, frames)
        print(f"lock: {name}: {len(frames):,} steps -> {locks.lock_path(name).relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
