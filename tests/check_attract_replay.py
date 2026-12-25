#!/usr/bin/env python3
"""Verify the no-input attract loop against both the Defold lock and the original scenes.

The extra 90 steps of the D032 title move every later scene by the same
amount. Run the full 5,992 steps with choreography data alone so the end
of the original sequence is still checked.
"""

import shutil
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
sys.path.insert(0, str(ROOT / "tools" / "defold"))
import cases as case_lib  # noqa: E402
import intent_baseline as ib  # noqa: E402
import locks  # noqa: E402

CASE_NAME = "idle"
FRAME_COUNT = 6311 - 410 + 1
TITLE_START = 391
STARRING_START = TITLE_START + 215
EXIT_STEPS = 90


def check(label, header, expected, actual):
    result = ib.verify_frame_streams(header, expected, actual)
    if not result["ok"]:
        print(
            f"[FAIL] {label}: mismatch at step {result['step']} "
            f"(reference frame {result['ref_frame']}), "
            f"{result['diff_count']} difference(s):"
        )
        for line in result["diffs"]:
            print(f"  - {line}")
        return False
    print(f"[ok] {label}: matched {result['steps_verified']} steps of state, draw commands, and sound events")
    return True


def check_top5(assets_dir):
    # Keep the score edits at their original moment within the high-score scene.
    case = ib.load_cases_by_names(["top5-big"])[0]
    header, expected = ib.read_baseline_gz(ib.baseline_path(case["name"]))
    case["cat_choices"] = None
    case["segments"] = [(a + EXIT_STEPS, b + EXIT_STEPS) for a, b in case["segments"]]
    edits = (item.split(":", 1) for item in case["defold_poke"].split(";"))
    case["defold_poke"] = ";".join(f"{int(step) + EXIT_STEPS}:{edit}" for step, edit in edits)
    _, actual = ib.run_case_intent(case, assets_dir=assets_dir)
    aligned = [dict(row, step=row["step"] - EXIT_STEPS) for row in actual]
    return check("top5-big original scores", header, expected, aligned)


def main():
    if not ib.DEFAULT_PROGRAM.exists():
        print(f"missing {ib.DEFAULT_PROGRAM}; run `make defold` first", file=sys.stderr)
        return 2

    try:
        case = ib.load_cases_by_names([CASE_NAME])[0]
        case["cat_choices"] = None
        spec = ib.build_case_run_spec(case)
        if spec["headless_steps"] != FRAME_COUNT:
            raise ib.IntentError(
                f"idle covers {spec['headless_steps']} steps, expected {FRAME_COUNT}"
            )

        header, expected = ib.read_baseline_gz(ib.baseline_path(CASE_NAME))
        lock_header, locked = ib.read_baseline_gz(locks.lock_path(CASE_NAME))
        metadata_matches = (
            header.get("case") == CASE_NAME
            and header.get("master_start") == spec["master_start"]
            and header.get("segments") == spec["step_segments"]
            and header.get("total_steps") == FRAME_COUNT
        )
        if not metadata_matches:
            raise ib.IntentError(f"idle baseline metadata is out of sync: {header}")
        if lock_header != header:
            raise ib.IntentError(f"idle Defold lock metadata is out of sync: {lock_header}")

        first, last = case["segments"][0]
        case["segments"] = [(first, last + EXIT_STEPS)]
        with tempfile.TemporaryDirectory(prefix="attract-intent-") as tmp_dir:
            assets_dir = Path(tmp_dir) / "assets"
            shutil.copytree(ROOT / "assets" / "data", assets_dir / "data")
            _, actual = ib.run_case_intent(case, assets_dir=assets_dir)
            if not check_top5(assets_dir):
                return 1
    except (ib.IntentError, case_lib.CaseError, OSError) as error:
        print(f"attract replay failed: {error}", file=sys.stderr)
        return 2

    if not check("idle Defold lock", lock_header, locked, actual[:FRAME_COUNT]):
        return 1

    # Only the title differs. Align step numbers from the first starring
    # picture onward, preserving every field of the recorded game intent.
    original = expected[:TITLE_START] + expected[STARRING_START:]
    aligned = actual[:TITLE_START] + [
        dict(frame, step=frame["step"] - EXIT_STEPS)
        for frame in actual[STARRING_START + EXIT_STEPS:]
    ]
    if not check("idle original non-title scenes", header, original, aligned):
        return 1
    print("All no-input attract intent checks passed (without MAME, master recordings, or media assets).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
