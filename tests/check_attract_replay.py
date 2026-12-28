#!/usr/bin/env python3
"""Compare the original attract scenes on either side of a live, seeded demo."""

import shutil
import sys
import tempfile
from itertools import groupby
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
import cases as case_lib  # noqa: E402
import intent_baseline as ib  # noqa: E402

CASE_NAME = "idle"
FRAME_COUNT = 6311 - 410 + 1


def demo_bounds(frames):
    indices = [i for i, row in enumerate(frames) if row["state"]["scene_phase"] == "demo"]
    if not indices or indices[-1] - indices[0] + 1 != len(indices):
        raise ib.IntentError("expected exactly one continuous demo")
    return indices[0], indices[-1] + 1


def compare(header, ref, observed):
    result = ib.verify_frame_streams(header, ref, observed)
    if not result["ok"]:
        raise ib.IntentError(f"idle mismatch at reference step {result['step']}: {result['diffs']}")


def check_demo(rows):
    states = [row["state"] for row in rows]
    phases = [phase for phase, _ in groupby(state["demo_phase"] for state in states)]
    if phases[:2] != ["demo_entry", "active_play"] or phases[2:] not in (["caught_and_death"], ["round_clear"]):
        raise ib.IntentError(f"unexpected demo sequence: {phases}")
    last = states[-1]
    number = last["round"]
    if not 1 <= number <= 16 or number % 4 == 3 or any(s["round"] != number for s in states):
        raise ib.IntentError("demo advanced rounds or entered a bonus")
    if last["demo_phase"] == "round_clear":
        if last["caught"] or last["items_remaining"] != 0:
            raise ib.IntentError("invalid demo clear")
    elif last["demo_phase"] != "caught_and_death" or not last["caught"]:
        raise ib.IntentError("invalid demo death")
    if any("sfx_death" in row["sfx"] for row in rows):
        raise ib.IntentError("death sound in attract mode")
    print(f"[ok] live demo: round {number}, {len(rows):,} steps, {last['demo_phase']}")


def verify():
    case = ib.load_cases_by_names([CASE_NAME])[0]
    case["cat_choices"] = None
    spec = ib.build_case_run_spec(case)
    header, expected = ib.read_baseline_gz(ib.baseline_path(CASE_NAME))
    if (header.get("case") != CASE_NAME or header.get("master_start") != spec["master_start"]
            or header.get("segments") != spec["step_segments"] or header.get("total_steps") != FRAME_COUNT):
        raise ib.IntentError(f"idle baseline metadata is out of sync: {header}")
    before, after = demo_bounds(expected)
    top5_length = len(expected) - after
    with tempfile.TemporaryDirectory(prefix="attract-intent-") as tmp_dir:
        assets_dir = Path(tmp_dir) / "assets"
        (assets_dir / "data").mkdir(parents=True)
        shutil.copy2(ROOT / "assets/data/boot_sprite_test.tsv", assets_dir / "data")
        # The data budget applies only to this test. Longer demos need a longer trace.
        for count in (FRAME_COUNT, FRAME_COUNT * 2, FRAME_COUNT * 4):
            start = spec["master_start"]
            case["segments"] = [(start, start + count - 1)]
            _, actual = ib.run_case_intent(case, assets_dir=assets_dir)
            entry, exit_step = demo_bounds(actual)
            if exit_step + top5_length <= count:
                break
        else:
            raise ib.IntentError("demo never reached a complete Top 5 within the trace budget")

    compare(header, expected[:before], actual[:entry])
    check_demo(actual[entry:exit_step])
    # Align the board to its own entry. Only the explicit stop of demo audio is new.
    board = [dict(row, step=after + i) for i, row in enumerate(actual[exit_step:exit_step + top5_length])]
    reference = expected[after:]
    reference[0] = dict(reference[0], sfx=["stop_all"] + reference[0]["sfx"])
    compare(header, reference, board)
    print(f"[ok] idle: {before:,} pre-demo and {top5_length:,} Top 5 steps matched the original scenes")

    # The full seeded trace is checked again by make test-defold once approved.
    lock = ROOT / "tests/intent-defold/idle.intent.jsonl.gz"
    if lock.exists():
        locked_header, locked = ib.read_baseline_gz(lock)
        compare(locked_header, locked, actual[:FRAME_COUNT])
        print(f"[ok] idle: {FRAME_COUNT:,} steps matched the accepted Defold trace")


if __name__ == "__main__":
    try:
        verify()
    except (ib.IntentError, case_lib.CaseError, OSError) as error:
        print(f"attract replay failed: {error}", file=sys.stderr)
        sys.exit(1)
