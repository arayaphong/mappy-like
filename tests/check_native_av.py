#!/usr/bin/env python3
"""Task 1.1: compare two fresh Native runs over 7,800 idle frames.

Checks the raster and PCM digests against the recorded reference so that a
reader that misreads both sides the same way still fails, and checks that the
comparator's memory does not grow with the number of frames.
"""

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from compare_av import peak_rss_kib, run  # noqa: E402

FRAMES = 7800
EXPECTED = {
    "pixels": 503_193_600,
    "samples": 6_177_600,
    "nonzero_pcm_frames": 898,
    "video_sha256": "9253a08087a4847cd20f32b00ee075bb02964516a7550358a0ad1c553dad9b99",
    "pcm_sha256": "ec82e52a8df12eb167eb9760f843d6de78039f33980e1ac633963c04a34f86af",
}
SHORT_FRAMES = 60
# One trace frame is about 255 KiB, so buffering frames would exceed this at once.
MAX_RSS_GROWTH_KIB = 4 * 1024


def checked_run(frames):
    result = run(ROOT / "build" / "mappy", ROOT / "build" / "mappy", ROOT / "build" / "mappy.assets",
                 frames)
    if result.difference:
        raise SystemExit(result.difference)
    if result.frames != frames:
        raise SystemExit(f"Compared {result.frames} of {frames} frames")
    return result


def main():
    checked_run(SHORT_FRAMES)
    short_rss = peak_rss_kib()
    result = checked_run(FRAMES)
    growth = peak_rss_kib() - short_rss

    for field, expected in EXPECTED.items():
        actual = getattr(result, field)
        if actual != expected:
            raise SystemExit(f"{field}: expected {expected}, got {actual}")
        print(f"{field}: {actual}")
    if growth > MAX_RSS_GROWTH_KIB:
        raise SystemExit(f"Peak RSS grew by {growth} KiB from {SHORT_FRAMES} to {FRAMES} frames")
    print(f"Peak RSS growth from {SHORT_FRAMES} to {FRAMES} frames: {growth} KiB")
    print(f"Matched {FRAMES} frames from two fresh Native processes.")


if __name__ == "__main__":
    main()
