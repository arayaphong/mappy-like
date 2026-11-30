#!/usr/bin/env python3
"""Task M2: the MAME master's raster through tools/mame/trace.lua.

1. Two fresh MAME processes give the same raster for 7,800 frames, and the
   digest equals the recorded reference, so a reader that misreads both sides
   the same way still fails. The comparator's memory does not grow with the
   number of frames.
2. A third run checks every pixel's alpha, the black stretch, and the raster
   digest of each checkpoint frame.
3. A trace that ends early, runs long, or whose script fails is reported as a
   TraceError, never as a normal run.

Needs third_party/mame/mappy (make mame) and mappy.zip in the project root.
"""

import hashlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from av_trace import RASTER_BYTES, MameTrace, TraceError  # noqa: E402
from compare_av import compare, peak_rss_kib  # noqa: E402

MAME = ROOT / "third_party" / "mame" / "mappy"
FRAMES = 7800
SHORT_FRAMES = 60
MAX_RSS_GROWTH_KIB = 4 * 1024  # One frame is about 252 KiB.
VIDEO_SHA256 = "cacafbe08955c51bbec008d748f9928145367e6ecdc6e268ddf6698a08ade298"
BLACK = range(287, 410)  # frames 287-409: every pixel 0xFF000000
BLACK_PIXEL = (0xFF000000).to_bytes(4, "little")
CHECKPOINTS = {  # frame: raster SHA-256
    0: "03cf64b4afcff7fb89dd8e1a7a38e6c820ebdbb45fb3a009293dd6b953d01e07",
    286: "e5f7a4bc2ade910160d0147afd6c68d88f1ee53781126329890b9b7905a8981e",  # last before black
    410: "5b4abff2b5411e59f103d61886469bc7aa5e565dccf4738ef4784ff6cb5b8379",  # first after black
    834: "429c537588c5582729825ee20d0cce5380f80eed9b0c8176d2a7c3fee3e7135c",  # title
    1536: "3c5da19478ed991213ed629cc7db0a99d1950fb27a323163771b383560592a96",  # characters
    2160: "d729ce8a00083f65785b13eb7733da7b294935bc2718a492cb1958cb28ade122",  # how to play
    3720: "67a5c7fd7516dcdf667e5e732acdc7274ccf3ae98ae7e8550447e106215274d7",  # demo play
    5759: "7d993e77af2ce53cb09ad71266678aa423a6101f37f3a30fbf9630167d922c67",  # TOP 5
    6344: "4cca7b9e3b8b54dc06ac4546a37eb88d424749706f636de4274debcf3167f152",  # title again
    7799: "594b234886d7fda7b5b6c3294b7342314a1b4b927de5383296e86aa8ab4d8a09",
}


def trace(frames, name="MAME", **options):
    return MameTrace(MAME, ROOT, frames, name, **options)


def matched_run(frames):
    with trace(frames, "left MAME") as left, trace(frames, "right MAME") as right:
        result = compare(left, right)
    if result.difference:
        raise SystemExit(result.difference)
    if result.frames != frames:
        raise SystemExit(f"Compared {result.frames} of {frames} frames")
    return result


def check_frames():
    black, found = [], {}
    with trace(FRAMES) as run:
        for frame, raster, _ in run:
            if raster[3::4].count(0xFF) != RASTER_BYTES // 4:
                raise SystemExit(f"Frame {frame}: a pixel has alpha other than 0xFF")
            if raster.count(BLACK_PIXEL) == RASTER_BYTES // 4:
                black.append(frame)
            if frame in CHECKPOINTS:
                found[frame] = hashlib.sha256(raster).hexdigest()
        run.finish()
    if black != list(BLACK):
        raise SystemExit(f"Black frames are {black[:3]}...{black[-3:]} ({len(black)} frames), "
                         f"expected {BLACK.start}-{BLACK.stop - 1}")
    for frame, expected in CHECKPOINTS.items():
        if found[frame] != expected:
            raise SystemExit(f"Frame {frame}: raster SHA-256 {found[frame]}, expected {expected}")
    print(f"Alpha 0xFF in every pixel; black frames {BLACK.start}-{BLACK.stop - 1}; "
          f"{len(CHECKPOINTS)} checkpoint digests match")


def expect_error(description, text, frames, **options):
    try:
        with trace(frames, **options) as run:
            for _ in run:
                pass
            run.finish()
    except TraceError as error:
        if text not in str(error):
            raise SystemExit(f"{description}: expected {text!r} in: {error}")
        print(f"{description}: {str(error).splitlines()[0]}")
        return
    raise SystemExit(f"{description}: no error reported")


def main():
    matched_run(SHORT_FRAMES)
    short_rss = peak_rss_kib()
    result = matched_run(FRAMES)
    growth = peak_rss_kib() - short_rss
    if result.video_sha256 != VIDEO_SHA256:
        raise SystemExit(f"raster SHA-256 {result.video_sha256}, expected {VIDEO_SHA256}")
    if growth > MAX_RSS_GROWTH_KIB:
        raise SystemExit(f"Peak RSS grew by {growth} KiB from {SHORT_FRAMES} to {FRAMES} frames")
    print(f"Matched {FRAMES} frames from two fresh MAME processes: {result.pixels} pixels, "
          f"raster SHA-256 {result.video_sha256}, peak RSS growth {growth} KiB")

    check_frames()

    expect_error("trace ends early", "MAME: stream ended in header of frame 10", 11,
                 script_frames=10)
    expect_error("trace runs long", "MAME: data continues after frame 10", 11, script_frames=12)
    expect_error("script fails", "exit status 3", 5, script_frames=0)


if __name__ == "__main__":
    main()
