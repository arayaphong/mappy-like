#!/usr/bin/env python3
"""Verify the complete no-input attract loop against its intent baseline.

The baseline covers game state, draw commands, and sound events on all 5,902
steps. The run uses only choreography data, without MAME, master recordings,
SDL rendering, or PNG/TTF/WAV assets.
"""

import shutil
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
import cases as case_lib  # noqa: E402
import intent_baseline as ib  # noqa: E402

CASE_NAME = "idle"
FRAME_COUNT = 6311 - 410 + 1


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

        baseline_path = ib.baseline_path(CASE_NAME)
        header, expected = ib.read_baseline_gz(baseline_path)
        metadata_matches = (
            header.get("case") == CASE_NAME
            and header.get("master_start") == spec["master_start"]
            and header.get("segments") == spec["step_segments"]
            and header.get("total_steps") == FRAME_COUNT
        )
        if not metadata_matches:
            raise ib.IntentError(f"idle baseline metadata is out of sync: {header}")

        with tempfile.TemporaryDirectory(prefix="attract-intent-") as tmp_dir:
            assets_dir = Path(tmp_dir) / "assets"
            shutil.copytree(ROOT / "assets" / "data", assets_dir / "data")
            _, actual = ib.run_case_intent(case, assets_dir=assets_dir)
    except (ib.IntentError, case_lib.CaseError, OSError) as error:
        print(f"attract replay failed: {error}", file=sys.stderr)
        return 2

    result = ib.verify_frame_streams(header, expected, actual)
    if not result["ok"]:
        print(
            f"[FAIL] idle: mismatch at step {result['step']} "
            f"(reference frame {result['ref_frame']}), "
            f"{result['diff_count']} difference(s):"
        )
        for line in result["diffs"]:
            print(f"  - {line}")
        return 1

    print(
        f"[ok] idle: matched {result['steps_verified']} steps "
        "of state, draw commands, and sound events"
    )
    print("All no-input attract intent checks passed (without MAME, master recordings, or media assets).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
