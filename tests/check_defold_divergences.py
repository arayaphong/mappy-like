#!/usr/bin/env python3
"""The Defold game against the intent baselines, minus the differences the owner made on purpose.

Runs every case of tests/cases/ (tools/defold/mappy-headless, like intent-check) and holds it to
defold/divergences.yaml (docs/defold-divergences.md):
  - a case in no entry must match its baseline at every compared step;
  - a case in an entry must match before the entry's from_step (nothing else changed on the way)
    and must differ at from_step or later (the entry is still true);
  - every entry is printed, so the run shows which differences are intended and why.

    python3 tests/check_defold_divergences.py [-j N] [cases ...]
"""

import argparse
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
sys.path.insert(0, str(ROOT / "tools" / "defold"))
import intent_baseline as ib  # noqa: E402
import divergences  # noqa: E402
from progress import DEFAULT_PROGRAM, measure  # noqa: E402


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("cases", nargs="*", help="case names (default: all)")
    ap.add_argument("-j", "--jobs", type=int, default=8)
    ap.add_argument("--program", type=Path, default=DEFAULT_PROGRAM)
    args = ap.parse_args()

    all_cases = [c for c in ib.load_cases_by_names(None) if ib.baseline_path(c["name"]).exists()]
    try:
        entries = divergences.load(case_names={c["name"] for c in all_cases})
    except divergences.RegistryError as exc:
        print(f"[FAIL] {exc}", file=sys.stderr)
        return 1
    meant = divergences.intent_from_steps(entries)
    cases = [c for c in all_cases if not args.cases or c["name"] in args.cases]

    for e in entries:
        listed = ", ".join(f"{i['case']} from step {i['from_step']}" for i in e.get("intent") or []) or "no intent case"
        print(f"[meant] {e['id']} {e['date']}: {e['title']} ({listed})")

    with ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        results = list(pool.map(lambda c: measure(c, args.program.resolve()), cases))

    failures = []
    exact = intended = 0
    for name, ok_steps, n_steps, step, diff in sorted(results):
        from_step, ids = meant.get(name, (None, []))
        if from_step is None:
            if ok_steps == n_steps:
                exact += 1
            else:
                where = f"step {step}: {diff}" if step is not None else diff
                failures.append(f"{name}: differs from its baseline at {where} (no entry in defold/divergences.yaml)")
        elif ok_steps == n_steps:
            failures.append(f"{name}: matches its whole baseline, but {', '.join(ids)} says it differs from step "
                            f"{from_step}; fix the game or the entry")
        elif step is None or step < from_step:
            where = f"step {step}: {diff}" if step is not None else diff
            failures.append(f"{name}: differs at {where}, before step {from_step} where {', '.join(ids)} begins")
        else:
            intended += 1
            print(f"[meant] {name}: matches {ok_steps:,} / {n_steps:,} steps, differs from step {step} "
                  f"as {', '.join(ids)} says")

    for line in failures:
        print(f"[FAIL] {line}", file=sys.stderr)
    if failures:
        print(f"\nFAILED: {len(failures)} of {len(results)} cases", file=sys.stderr)
        return 1
    print(f"ok: {exact} cases match their baselines, {intended} differ only where defold/divergences.yaml "
          f"says ({len(entries)} entries)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
