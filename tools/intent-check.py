#!/usr/bin/env python3
"""intent-check: record and verify renderer-free, MAME-free intent baselines.

Plan: docs/intent-baseline-plan.md

    python3 tools/intent-check.py record idle replay-pilot-s5-bell replay-pilot-s5-bonus-goro
    python3 tools/intent-check.py record --all
    python3 tools/intent-check.py verify
    python3 tools/intent-check.py verify --all
    python3 tools/intent-check.py verify idle --assets /path/to/media_free_assets
"""

import argparse
import concurrent.futures
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
import cases as case_lib  # noqa: E402
import intent_baseline as ib  # noqa: E402

DEFAULT_JOBS = min(16, os.cpu_count() or 1)


def _display_path(path):
    try:
        return str(Path(path).resolve().relative_to(ROOT))
    except ValueError:
        return str(path)


def _map_tasks(worker_fn, tasks, jobs):
    if jobs == 1 or len(tasks) <= 1:
        return [worker_fn(t) for t in tasks]
    with concurrent.futures.ProcessPoolExecutor(max_workers=min(jobs, len(tasks))) as pool:
        return list(pool.map(worker_fn, tasks))


def _record_one_worker(task):
    case, program_str, assets_str, intent_dir_str = task
    name = case["name"]
    assets_dir = Path(assets_str) if assets_str else None
    out_path = ib.baseline_path(name, Path(intent_dir_str))
    try:
        spec, frames = ib.run_case_intent(case, program=Path(program_str), assets_dir=assets_dir)
        ib.write_baseline_gz(out_path, spec, frames)
    except ib.IntentError as exc:
        return {"ok": False, "name": name, "error": str(exc)}
    return {
        "ok": True,
        "name": name,
        "steps": len(frames),
        "size_bytes": out_path.stat().st_size,
        "out_path": str(out_path),
    }


def _verify_one_worker(task):
    case, program_str, assets_str, intent_dir_str, max_diffs = task
    name = case["name"]
    assets_dir = Path(assets_str) if assets_str else None
    gz_path = ib.baseline_path(name, Path(intent_dir_str))
    # Use accepted Defold results for intentional changes. Explicit fixture directories stay isolated.
    if Path(intent_dir_str).resolve() == ib.DEFAULT_INTENT_DIR.resolve():
        lock = ib.baseline_path(name, ROOT / "tests" / "intent-defold")
        if lock.is_file():
            gz_path = lock
    if not gz_path.exists():
        return {"ok": False, "steps": 0, "lines": [f"[FAIL] {name}: missing baseline {_display_path(gz_path)}"]}

    try:
        header, exp_frames = ib.read_baseline_gz(gz_path)
        spec = ib.build_case_run_spec(case)
    except ib.IntentError as exc:
        return {"ok": False, "steps": 0, "lines": [f"[FAIL] {name}: {exc}"]}

    if header.get("master_start") != spec["master_start"] or header.get("segments") != spec["step_segments"]:
        return {
            "ok": False,
            "steps": 0,
            "lines": [
                f"[FAIL] {name}: baseline metadata out of sync with case YAML "
                f"(baseline master_start={header.get('master_start')} segments={header.get('segments')}, "
                f"yaml master_start={spec['master_start']} segments={spec['step_segments']})"
            ],
        }

    try:
        _, act_frames = ib.run_case_intent(case, program=Path(program_str), assets_dir=assets_dir)
    except ib.IntentError as exc:
        return {"ok": False, "steps": 0, "lines": [f"[FAIL] {name}: {exc}"]}

    result = ib.verify_frame_streams(header, exp_frames, act_frames, max_diffs=max_diffs)
    if result["ok"]:
        return {
            "ok": True,
            "steps": result["steps_verified"],
            "lines": [f"[ok] {name}: matched {result['steps_verified']} steps"],
        }

    lines = [
        f"[FAIL] {name}: mismatch at step {result['step']} "
        f"(ref frame {result['ref_frame']}), {result['diff_count']} difference(s):"
    ]
    for line in result["diffs"]:
        lines.append(f"  - {line}")
    if result["diff_count"] > len(result["diffs"]):
        lines.append(f"  - ... ({result['diff_count'] - len(result['diffs'])} more)")
    return {"ok": False, "steps": 0, "lines": lines}


def cmd_record(args):
    if args.jobs < 1:
        print("intent-check record: --jobs must be >= 1", file=sys.stderr)
        return 2
    if bool(args.cases) == bool(args.all):
        print("intent-check record: specify either case name(s) or --all", file=sys.stderr)
        return 2

    try:
        selected = ib.load_cases_by_names(None if args.all else args.cases)
    except case_lib.CaseError as exc:
        print(f"intent-check record: {exc}", file=sys.stderr)
        return 2

    tasks = [(case, args.program, args.assets, args.intent_dir) for case in selected]
    results = _map_tasks(_record_one_worker, tasks, args.jobs)

    total_steps = 0
    total_bytes = 0
    failed = 0
    for res in results:
        if not res["ok"]:
            print(f"intent-check record: {res['error']}", file=sys.stderr)
            failed += 1
            continue
        total_steps += res["steps"]
        total_bytes += res["size_bytes"]
        print(
            f"[recorded] {res['name']}: {res['steps']} steps -> "
            f"{_display_path(res['out_path'])} ({res['size_bytes'] / 1024:.1f} KB)"
        )

    if failed:
        return 2

    print(
        f"Recorded {len(selected)} intent baseline(s): "
        f"{total_steps} steps, {total_bytes / 1024:.1f} KB total"
    )
    return 0


def cmd_verify(args):
    if args.jobs < 1:
        print("intent-check verify: --jobs must be >= 1", file=sys.stderr)
        return 2

    intent_dir = Path(args.intent_dir)

    if args.all and args.cases:
        print("intent-check verify: specify either case name(s) or --all, not both", file=sys.stderr)
        return 2

    try:
        if args.all:
            selected = ib.load_cases_by_names(None)
        elif args.cases:
            selected = ib.load_cases_by_names(args.cases)
        else:
            names = ib.discover_baselines(intent_dir)
            if not names:
                print(
                    f"intent-check verify: no *{ib.BASELINE_SUFFIX} baselines found in {intent_dir}",
                    file=sys.stderr,
                )
                return 2
            selected = ib.load_cases_by_names(names)
    except case_lib.CaseError as exc:
        print(f"intent-check verify: {exc}", file=sys.stderr)
        return 2

    tasks = [(case, args.program, args.assets, args.intent_dir, args.max_diffs) for case in selected]
    results = _map_tasks(_verify_one_worker, tasks, args.jobs)

    passed = 0
    total_steps = 0
    for res in results:
        for line in res["lines"]:
            print(line)
        if res["ok"]:
            passed += 1
            total_steps += res["steps"]

    print(f"Verified {passed}/{len(selected)} intent baselines ({total_steps} steps)")
    return 0 if passed == len(selected) else 1


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Record and verify renderer-free, MAME-free intent baselines."
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_rec = sub.add_parser("record", help="Record delta-gzipped intent baseline(s)")
    p_rec.add_argument("cases", nargs="*", help="Case name(s) from tests/cases/*.yaml")
    p_rec.add_argument("--all", action="store_true", help="Record all cases in tests/cases/*.yaml")
    p_rec.add_argument("--program", default=str(ib.DEFAULT_PROGRAM), help="Path to tools/defold/mappy-headless binary")
    p_rec.add_argument("--assets", default=None, help="Optional alternate assets directory")
    p_rec.add_argument("--intent-dir", default=str(ib.DEFAULT_INTENT_DIR), help="Directory for baseline files")
    p_rec.add_argument(
        "-j", "--jobs", type=int, default=DEFAULT_JOBS, help="Parallel worker processes (default: up to 16)"
    )
    p_rec.set_defaults(func=cmd_record)

    p_ver = sub.add_parser("verify", help="Verify defold against stored intent baseline(s)")
    p_ver.add_argument("cases", nargs="*", help="Case name(s) to verify (default: all stored baselines)")
    p_ver.add_argument("--all", action="store_true", help="Verify all cases in tests/cases/*.yaml")
    p_ver.add_argument("--program", default=str(ib.DEFAULT_PROGRAM), help="Path to tools/defold/mappy-headless binary")
    p_ver.add_argument("--assets", default=None, help="Optional alternate assets directory")
    p_ver.add_argument("--intent-dir", default=str(ib.DEFAULT_INTENT_DIR), help="Directory for baseline files")
    p_ver.add_argument("--max-diffs", type=int, default=10, help="Maximum differing fields to print per case")
    p_ver.add_argument(
        "-j", "--jobs", type=int, default=DEFAULT_JOBS, help="Parallel worker processes (default: up to 16)"
    )
    p_ver.set_defaults(func=cmd_verify)

    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
