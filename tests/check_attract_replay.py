#!/usr/bin/env python3
"""Run the complete no-input attract loop without MAME or master files.

The expected raster SHA-256 values are baselines of the verified reimplementation.
No scenario, input file, stored master image, or MAME process is used.
"""

import hashlib
import json
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
from av_trace import ReimplTrace  # noqa: E402

REIMPL_BIN = ROOT / "reimpl" / "mappy"
FRAME_COUNT = 6311 - 410 + 1
BASELINE = {
    "boot-sprite-test": (0, 336, "98edd7e72afbc7bb84ed1df893eee48a9bb5aecf486693502cad9e859a4e1f65"),
    "boot-self-test": (337, 391, "9d12ff1aed9dd0b62bea9b82911088dba87567eb0bdaf758faf2912a65a1b4e6"),
    "title": (392, 606, "4f04d043ae0472e1f40b1c85f2524faba574466d05c101076821a13ec7003245"),
    "starring": (607, 1564, "25da69dfb712bffbd6044971bb843733d5460e9560b3881449ca1e9133dfde4b"),
    "howto": (1565, 3221, "e03c4a98fd3ee48a45575a23630f2d77b9a951a75fac61186a6aeb9af4fcab9a"),
    "demo-play": (3222, 5122, "f6d6a0235973870cb8d2c117ffb4ac238754a30b4a6ab0b3e218b904b96eeffc"),
    "top5-draw": (5123, 5348, "12ab10f30a803f1f8f6d5eb161ef57c7dd67dd649625d8db81f75db156e37298"),
    "top5": (5349, 5824, "84e3f68ddf0c0019597ae67ebaf05891bb3e4f4287b189b315a4870b163143a0"),
    "blank": (5825, 5901, "087114fe701871b14cda7417eaa6cfadff7920f6ab2d311493bcfeecde3057d6"),
}

failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


def main():
    if not REIMPL_BIN.exists():
        print(f"missing {REIMPL_BIN}; run `make reimpl` first", file=sys.stderr)
        return 2

    with tempfile.TemporaryDirectory(prefix="attract-replay-") as tmp_dir:
        state_path = Path(tmp_dir) / "attract.jsonl"
        digests = {name: hashlib.sha256() for name in BASELINE}
        counts = {name: 0 for name in BASELINE}
        try:
            with ReimplTrace(REIMPL_BIN, FRAME_COUNT,
                             arguments=("--trace-state", str(state_path))) as trace:
                segment_names = list(BASELINE)
                segment_index = 0
                for frame, raster, _ in trace:
                    while segment_index + 1 < len(segment_names) and frame > BASELINE[segment_names[segment_index]][1]:
                        segment_index += 1
                    name = segment_names[segment_index]
                    first, _, _ = BASELINE[name]
                    if frame >= first:
                        digests[name].update(raster)
                        counts[name] += 1
                trace.finish()
        except Exception as error:
            print(f"attract replay failed: {error}", file=sys.stderr)
            return 2

        for name, (first, last, expected) in BASELINE.items():
            expected_count = last - first + 1
            actual = digests[name].hexdigest()
            check(counts[name] == expected_count and actual == expected,
                  f"{name}: {counts[name]}/{expected_count} frames, raster SHA-256 "
                  f"{'matches' if actual == expected else f'{actual} != {expected}'}")

        states = [json.loads(line) for line in state_path.read_text().splitlines()]
        demo_states = [state for state in states if state["scene_phase"] == "demo"]
        unused = demo_states[-1]["demo_decisions_unused"] if demo_states else -1
        check(unused == 0, f"demo-play consumes every recorded cat decision (unused={unused})")
        check(len(states) == FRAME_COUNT, f"no-input attract emits all {FRAME_COUNT} frames (got {len(states)})")

    if failures:
        print(f"\n{len(failures)} attract regression checks failed.")
        return 1
    print("\nAll no-input attract checks passed (without MAME or master files).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
