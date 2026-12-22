#!/usr/bin/env python3
"""The Defold game against the intent baselines, the differences the owner made on purpose, and the
locks that keep those accepted changes from breaking (docs/defold-divergences.md).

Every case of tests/cases/ runs once (tools/defold/mappy-headless) and is held to
defold/divergences.yaml:
  - a case in no entry must match tests/intent/ at every compared step;
  - a case in an entry must match tests/intent/ before the entry's from_step (nothing else changed
    on the way), must differ at from_step or later (the entry is still true), and must match its
    lock tests/intent-defold/CASE at every step (the accepted change has not broken since).
Every Defold case of tests/defold-cases/ must name an entry and match its lock. Every entry must be
covered by at least one test (a listed case, a Defold case, a locked still picture or a check of its
own named in its "test" field), and every
lock must belong to a listed case or a Defold case.

    python3 tests/check_defold_divergences.py [-j N]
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
import locks  # noqa: E402


def first_diff(header, expected, actual):
    """(None, '') when equal, else (step, first difference)."""
    result = ib.verify_frame_streams(header, expected, actual, max_diffs=1)
    if result["ok"]:
        return None, ""
    return result["step"], (result["diffs"][0] if result["diffs"] else "")


def check_mame_case(case, program, listed):
    """Failures and notes for one case of tests/cases/."""
    name = case["name"]
    try:
        _, actual = ib.run_case_intent(case, program=program)
    except ib.IntentError as exc:
        return [f"{name}: {str(exc).splitlines()[0]}"], []
    header, expected = ib.read_baseline_gz(ib.baseline_path(name))
    step, diff = first_diff(header, expected, actual)
    has_lock = locks.lock_path(name).exists()
    if name not in listed:
        fails = []
        if step is not None:
            fails.append(f"{name}: differs from tests/intent/ at step {step}: {diff} "
                         f"(no entry in defold/divergences.yaml)")
        if has_lock:
            fails.append(f"{name}: has a lock in tests/intent-defold/ but is in no entry; remove the lock")
        return fails, []
    from_step, ids = listed[name]
    by = ", ".join(ids)
    if step is None:
        return [f"{name}: matches the whole of tests/intent/, but {by} says it differs from step {from_step}; "
                f"fix the game or the entry"], []
    if step < from_step:
        return [f"{name}: differs from tests/intent/ at step {step}: {diff}, before step {from_step} "
                f"where {by} begins"], []
    if not has_lock:
        return [f"{name}: differs as {by} says but is not locked; once the owner accepts it run "
                f"tools/defold/lock.py {name}"], []
    lock_header, locked = ib.read_baseline_gz(locks.lock_path(name))
    lstep, ldiff = first_diff(lock_header, locked, actual)
    if lstep is not None:
        return [f"{name}: differs from its lock tests/intent-defold/ at step {lstep}: {ldiff} "
                f"(the change accepted in {by} broke, or a new change needs an entry)"], []
    matched = sum(1 for f in expected if f["step"] < step)
    return [], [f"{name}: matches tests/intent/ for {matched:,} / {len(expected):,} steps, differs from step "
                f"{step} as {by} says, and matches its lock ({len(locked):,} steps)"]


def check_defold_case(case, program, entry_ids):
    name = case["name"]
    if case["divergence"] not in entry_ids:
        return [f"tests/defold-cases/{name}.yaml: names {case['divergence']}, which is not in "
                f"defold/divergences.yaml"], []
    if not locks.lock_path(name).exists():
        return [f"{name}: Defold case of {case['divergence']} is not locked; once the owner accepts it run "
                f"tools/defold/lock.py {name}"], []
    try:
        _, actual = locks.run_defold_case(case, program=program)
    except locks.LockError as exc:
        return [str(exc)], []
    header, locked = ib.read_baseline_gz(locks.lock_path(name))
    step, diff = first_diff(header, locked, actual)
    if step is not None:
        return [f"{name}: differs from its lock at step {step}: {diff} (Defold case of {case['divergence']}: "
                f"{case['purpose']})"], []
    return [], [f"{name}: matches its lock ({len(locked):,} steps), Defold case of {case['divergence']}"]


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("-j", "--jobs", type=int, default=8)
    ap.add_argument("--program", type=Path, default=locks.PROGRAM)
    args = ap.parse_args()
    program = args.program.resolve()

    mame_cases = [c for c in ib.load_cases_by_names(None) if ib.baseline_path(c["name"]).exists()]
    try:
        entries = divergences.load(case_names={c["name"] for c in mame_cases})
        defold_cases = locks.load_defold_cases()
    except (divergences.RegistryError, locks.LockError) as exc:
        print(f"[FAIL] {exc}", file=sys.stderr)
        return 1
    listed = divergences.intent_from_steps(entries)
    entry_ids = {e["id"] for e in entries}
    clash = set(defold_cases) & {c["name"] for c in mame_cases}
    failures = [f"tests/defold-cases/{n}.yaml: name already used by tests/cases/{n}.yaml" for n in sorted(clash)]

    for e in entries:
        own_cases = [n for n, c in defold_cases.items() if c["divergence"] == e["id"]]
        if not e.get("intent") and not e.get("still") and not e.get("test") and not own_cases:
            failures.append(f"{e['id']}: no test locks this change (needs listed cases, still pictures or a "
                            f"Defold case in tests/defold-cases/)")
        listed_cases = ", ".join(f"{i['case']} from step {i['from_step']}" for i in e.get("intent") or [])
        tests = ", ".join(filter(None, [listed_cases, ", ".join(own_cases),
                                        ", ".join(e.get("still") or []), e.get("test")])) or "none"
        print(f"[meant] {e['id']} {e['date']}: {e['title']} (tests: {tests})")

    for name in sorted(locks.locked_names() - set(listed) - set(defold_cases)):
        failures.append(f"tests/intent-defold/{name}: lock of no listed case or Defold case; remove it")

    with ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        mame = list(pool.map(lambda c: check_mame_case(c, program, listed), mame_cases))
        own = list(pool.map(lambda c: check_defold_case(c, program, entry_ids), defold_cases.values()))

    for fails, notes in mame + own:
        failures += fails
        for note in notes:
            print(f"[meant] {note}")
    for line in failures:
        print(f"[FAIL] {line}", file=sys.stderr)
    if failures:
        print(f"\nFAILED: {len(failures)} problems", file=sys.stderr)
        return 1
    exact = sum(1 for c in mame_cases if c["name"] not in listed)
    print(f"ok: {exact} cases match tests/intent/, {len(mame_cases) - exact} differ only as defold/divergences.yaml "
          f"says and match their locks, {len(defold_cases)} Defold cases match their locks "
          f"({len(entries)} entries)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
