#!/usr/bin/env python3
"""Task 1.2: the comparator must stop at, and locate, the first difference.

Both sides are fresh Legacy runs. One case at a time, the right side's copy of
what was read is changed before comparison, and the report must name exactly
the frame, pixel or PCM sample, tick and values of the first change.
"""

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from av_trace import RASTER_WIDTH, LegacyTrace  # noqa: E402
from compare_av import (FrameDifference, PixelDifference, SampleDifference,  # noqa: E402
                        compare)

FRAMES = 7800
EXECUTABLE = ROOT / "build" / "mappy"
ASSETS = ROOT / "build" / "mappy.assets"
FIRST_SOUND = (2152, 689, 54_562_336, 2304)  # frame, j, tick, PCM value


class Altered:
    """A Legacy trace whose read copy is changed in place by `alter`."""

    def __init__(self, alter):
        self.trace = LegacyTrace(EXECUTABLE, ASSETS, FRAMES, "altered Legacy")
        self.alter = alter

    def __enter__(self):
        self.trace.__enter__()
        return self

    def __exit__(self, *details):
        self.trace.__exit__(*details)

    def __iter__(self):
        for frame, raster, pcm in self.trace:
            self.alter(frame, raster, pcm)
            yield frame, raster, pcm

    def finish(self):
        self.trace.finish()


def pixel(raster, x, y):
    offset = 4 * (y * RASTER_WIDTH + x)
    return int.from_bytes(raster[offset:offset + 4], "little")


def set_sample(pcm, j, value):
    pcm[2 * j:2 * j + 2] = value.to_bytes(2, "little", signed=True)


def get_sample(pcm, j):
    return int.from_bytes(pcm[2 * j:2 * j + 2], "little", signed=True)


def flip_last_pixel(frame, raster, _):
    if frame == 0:
        flip_last_pixel.left = pixel(raster, 287, 223)
        raster[-4] ^= 1  # lowest bit of 0xAARRGGBB in little-endian order


def bump_first_sound(frame, _, pcm):
    sound_frame, j, _, value = FIRST_SOUND
    if frame == sound_frame:
        if get_sample(pcm, j) != value:
            raise SystemExit(f"Reference sample is {get_sample(pcm, j)}, expected {value}")
        set_sample(pcm, j, value + 1)


def delay_audio(_, __, pcm):
    """Shift the whole PCM stream one sample later, across frame boundaries."""
    last = get_sample(pcm, len(pcm) // 2 - 1)
    pcm[2:] = pcm[:-2]
    set_sample(pcm, 0, delay_audio.carry)
    delay_audio.carry = last


delay_audio.carry = 0


def change_both(frame, raster, pcm):
    if frame == 1000:
        change_both.pixel = pixel(raster, 10, 20)
        change_both.sample = get_sample(pcm, 5)
        offset = 4 * (20 * RASTER_WIDTH + 10)
        raster[offset + 2] ^= 0x80  # red channel
        set_sample(pcm, 5, change_both.sample ^ 1)


def expected_flip():
    left = flip_last_pixel.left
    return FrameDifference(0, PixelDifference(287, 223, 21_504, left, left ^ 1), None)


def expected_sound(right):
    frame, j, tick, value = FIRST_SOUND
    return FrameDifference(frame, None, SampleDifference(j, tick, value, right))


def expected_both():
    left_pixel, left_sample = change_both.pixel, change_both.sample
    return FrameDifference(1000, PixelDifference(10, 20, 25_344 * 1000 + 21_504,
                                                 left_pixel, left_pixel ^ 0x0080_0000),
                           SampleDifference(5, 25_344 * 1000 + 32 * 5,
                                            left_sample, left_sample ^ 1))


CASES = (
    ("flip one bit of the last pixel in frame 0", flip_last_pixel, expected_flip),
    ("sample 689 of frame 2152 from 2304 to 2305", bump_first_sound,
     lambda: expected_sound(2305)),
    ("PCM delayed by one sample", delay_audio, lambda: expected_sound(0)),
    ("pixel and PCM in the same frame", change_both, expected_both),
)


def main():
    for name, alter, expected in CASES:
        with LegacyTrace(EXECUTABLE, ASSETS, FRAMES, "Legacy") as left, Altered(alter) as right:
            difference = compare(left, right).difference
        if difference != expected():
            raise SystemExit(f"{name}: expected {expected()}, got {difference}")
        print(f"{name}: {difference}")
    print(f"Located the first difference in all {len(CASES)} cases.")


if __name__ == "__main__":
    main()
