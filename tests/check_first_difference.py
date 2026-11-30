#!/usr/bin/env python3
"""Task 1.2: the comparator must stop at, and locate, the first difference.

The left side is Native; the right side is the same Native built as
build/native-inject, with one change injected while it runs:
  output  the raster or PCM of one frame is changed before it is written
  board   a bus write or a coin press changes the running game, so the effect
          reaches the raster and PCM only through the emulated board
The report must name the frame, the pixel or PCM sample, the tick and both
values of the first difference, and no difference may precede the injection.
Board cases record what Native actually shows at that point.
"""

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from av_trace import FrameStateTrace, vblank_tick  # noqa: E402
from compare_av import (FrameDifference, PixelDifference, SampleDifference,  # noqa: E402
                        compare)

FRAMES = 7800
NATIVE = ROOT / "build" / "mappy"
INJECTED = ROOT / "build" / "native-inject"
ASSETS = ROOT / "build" / "mappy.assets"
FRAME_TICKS = 25_344
BLACK, WHITE, PINK, YELLOW = 0xFF000000, 0xFFDEDEFF, 0xFFFF97AE, 0xFFDEDE00


def pixel(frame, x, y, left, right):
    return PixelDifference(x, y, vblank_tick(frame), left, right)


def sample(frame, j, left, right):
    return SampleDifference(j, FRAME_TICKS * frame + 32 * j, left, right)


def write(frame, address, value, offset=0):
    return ["--write", f"{FRAME_TICKS * frame + offset}:main:{address:#06x}:{value:#04x}"]


# (description, injected arguments, injection frame, expected first difference)
CASES = (
    ("output: flip one bit of the last pixel in frame 0", ["--flip-pixel", "0:287:223"], 0,
     FrameDifference(0, pixel(0, 287, 223, BLACK, BLACK ^ 1), None)),
    ("output: sample 689 of frame 2152 from 2304 to 2305", ["--set-sample", "2152:689:2305"], 2152,
     FrameDifference(2152, None, sample(2152, 689, 2304, 2305))),
    ("output: PCM delayed by one sample", ["--delay-audio"], 0,
     FrameDifference(2152, None, sample(2152, 689, 2304, 0))),
    ("board: Video RAM 0x0400 written at the start of frame 1000", write(1000, 0x0400, 0x41), 1000,
     FrameDifference(1000, pixel(1000, 18, 1, BLACK, WHITE), None)),
    ("board: sprite RAM 0x1780 written at the start of frame 3800", write(3800, 0x1780, 0x55), 3800,
     FrameDifference(3800, pixel(3800, 80, 41, BLACK, PINK), None)),
    ("board: voice 0 volume written 1,000 ticks into frame 2300",
     write(2300, 0x4003, 0x0F, offset=1000), 2300,
     # The first sample at or after tick +1,000 is j=32 at tick +1,024.
     FrameDifference(2300, None, sample(2300, 32, 0, 2880))),
    ("board: Work RAM 0x1400 written at the start of frame 3800", write(3800, 0x1400, 0x5A), 3800,
     # The game reads the byte during frame 3800, so the raster changes one frame later.
     FrameDifference(3801, pixel(3801, 88, 30, YELLOW, BLACK), None)),
    ("board: coin 1 held for frames 1000-1004", ["--coin", "1000:5"], 1000,
     # Raster and PCM both differ in the first changed frame; both are reported.
     FrameDifference(1002, pixel(1002, 210, 33, WHITE, BLACK), sample(1002, 687, 0, 2304))),
)


def main():
    for name, arguments, injected_at, expected in CASES:
        with FrameStateTrace(NATIVE, ASSETS, FRAMES, "Native") as left, \
             FrameStateTrace(INJECTED, ASSETS, FRAMES, "injected Native", arguments) as right:
            difference = compare(left, right).difference
        if difference is None or difference.frame < injected_at:
            raise SystemExit(f"{name}: first difference {difference} precedes frame {injected_at}")
        if difference != expected:
            raise SystemExit(f"{name}: expected {expected}, got {difference}")
        print(f"{name}: {difference}")
    print(f"Located the first difference in all {len(CASES)} cases.")


if __name__ == "__main__":
    main()
