#!/usr/bin/env python3
"""Compare raster and PCM from two cold-boot runs, frame by frame.

Master mode (the default): the left side is the MAME master, run unmodified
with tools/mame/trace.lua; the right side is Native run with --trace-av. Both
write MPNF version 2 on the master's timeline, and the reader checks every
header. --left-native puts a second Native --trace-av run on the left instead,
to test the comparator where Native does not yet match MAME.

Frame-state mode (--frame-state): two Native runs with --trace-frame-state,
Native's regression check against its own recorded digests.

Frames are paired by arrival order and compared as exact integers. The SHA-256
digests cover the raw little-endian raster and PCM bytes in frame order, so
they can be checked against the recorded reference.

Exit status: 0 when every frame matches and both processes end normally after
exactly the requested frames. 1 when a fully read frame differs; the processes
are then stopped and the result stays 1. 2 when a trace is malformed, missing
data, too short or too long, or a process fails before any difference is found.
Any other failure of the comparator also returns 2, never 1.
"""

import argparse
import hashlib
import resource
import sys
from dataclasses import dataclass
from pathlib import Path

from av_trace import (RASTER_BYTES, RASTER_WIDTH, FrameStateTrace, MameTrace,
                      NativeTrace, TraceError, sample_tick, vblank_tick)

ROOT = Path(__file__).resolve().parents[1]
MAME = ROOT / "third_party" / "mame" / "mappy"
NATIVE = ROOT / "build" / "mappy"
ASSETS = ROOT / "build" / "mappy.assets"
SEARCH_CHUNK = 4096  # bytes; a multiple of the pixel and sample sizes


@dataclass(frozen=True)
class PixelDifference:
    x: int
    y: int
    vblank_tick: int
    left: int  # 0xAARRGGBB
    right: int

    def __str__(self):
        return (f"raster at (x={self.x}, y={self.y}), VBlank tick {self.vblank_tick}: "
                f"left=0x{self.left:08X}, right=0x{self.right:08X}")


@dataclass(frozen=True)
class SampleDifference:
    sample: int  # j, counted from zero within the frame
    tick: int
    left: int  # signed 16-bit PCM
    right: int

    def __str__(self):
        return (f"PCM sample j={self.sample}, tick {self.tick}: "
                f"left={self.left}, right={self.right}")


@dataclass(frozen=True)
class FrameDifference:
    frame: int
    pixel: PixelDifference | None
    sample: SampleDifference | None

    def __str__(self):
        parts = [str(part) for part in (self.pixel, self.sample) if part]
        return f"Frame {self.frame}: " + "; ".join(parts)


def first_difference(left, right, item_size):
    """Index of the first `item_size`-byte item that differs, or None."""
    left, right = memoryview(left), memoryview(right)
    for start in range(0, len(left), SEARCH_CHUNK):
        stop = start + SEARCH_CHUNK
        if left[start:stop] != right[start:stop]:
            offset = next(i for i in range(start, min(stop, len(left))) if left[i] != right[i])
            return offset // item_size
    return None


def pixel_difference(frame, left, right, tick=vblank_tick):
    index = first_difference(left, right, 4)
    if index is None:
        return None
    value = lambda raster: int.from_bytes(raster[4 * index:4 * index + 4], "little")
    y, x = divmod(index, RASTER_WIDTH)
    return PixelDifference(x, y, tick(frame), value(left), value(right))


def sample_difference(frame, left, right, tick=sample_tick):
    index = first_difference(left, right, 2)
    if index is None:
        return None
    value = lambda pcm: int.from_bytes(pcm[2 * index:2 * index + 2], "little", signed=True)
    return SampleDifference(index, tick(frame, index), value(left), value(right))


@dataclass
class Result:
    frames: int = 0
    pixels: int = 0
    samples: int = 0
    nonzero_pcm_frames: int = 0
    video_sha256: str = ""
    pcm_sha256: str = ""
    difference: FrameDifference | None = None


def compare(left, right):
    """Compare two opened traces; stop at the first frame that differs.

    A differing frame is reported with the first differing pixel and the first
    differing PCM sample in that frame, whichever of the two differ.
    """
    result = Result()
    video, pcm = hashlib.sha256(), hashlib.sha256()
    right_frames = iter(right)
    for frame, left_raster, left_pcm in left:
        _, right_raster, right_pcm = next(right_frames)
        if left_raster != right_raster or left_pcm != right_pcm:
            result.difference = FrameDifference(frame,
                                                pixel_difference(frame, left_raster, right_raster,
                                                                 left.raster_tick),
                                                sample_difference(frame, left_pcm, right_pcm,
                                                                  left.sample_tick))
            return result
        video.update(left_raster)
        pcm.update(left_pcm)
        result.frames += 1
        result.pixels += RASTER_BYTES // 4
        result.samples += len(left_pcm) // 2
        result.nonzero_pcm_frames += left_pcm.count(0) != len(left_pcm)
    left.finish()
    right.finish()
    result.video_sha256 = video.hexdigest()
    result.pcm_sha256 = pcm.hexdigest()
    return result


def run(left_executable, candidate, assets, frames):
    """Frame-state mode: two Native --trace-frame-state runs."""
    with FrameStateTrace(left_executable, assets, frames, "left Native") as left, \
         FrameStateTrace(candidate, assets, frames, "right Native") as right:
        return compare(left, right)


def run_master(native, assets, frames, mame=MAME, rom_path=ROOT, left_native=None):
    """Master mode: unmodified MAME (or `left_native`) on the left, Native --trace-av on the right."""
    left_side = (NativeTrace(left_native, assets, frames, "left Native") if left_native
                 else MameTrace(mame, rom_path, frames))
    with left_side as left, NativeTrace(native, assets, frames) as right:
        return compare(left, right)


def peak_rss_kib():
    return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss  # KiB on Linux


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--frames", type=int, default=7800,
                        help="frames to request from cold boot (default: 7800)")
    parser.add_argument("--assets", type=Path, default=ASSETS)
    parser.add_argument("--native", type=Path, default=NATIVE,
                        help="Native executable for the right side (default: build/mappy)")
    left = parser.add_mutually_exclusive_group()
    left.add_argument("--mame", type=Path, default=MAME,
                      help="MAME master for the left side (default: third_party/mame/mappy)")
    left.add_argument("--left-native", type=Path,
                      help="Native executable for the left side instead of MAME, with --trace-av")
    left.add_argument("--frame-state", type=Path, metavar="LEFT",
                      help="frame-state mode: LEFT and --native both run with --trace-frame-state")
    parser.add_argument("--rom-path", type=Path, default=ROOT,
                        help="directory holding mappy.zip for MAME (default: project root)")
    args = parser.parse_args()
    if args.frames < 1:
        parser.error("--frames must be positive")

    try:
        if args.frame_state:
            result = run(args.frame_state, args.native, args.assets, args.frames)
        else:
            result = run_master(args.native, args.assets, args.frames, args.mame, args.rom_path,
                                args.left_native)
    except (TraceError, OSError) as error:
        print(error, file=sys.stderr)
        return 2
    except Exception as error:  # An uncaught exception would exit 1, the code for a difference.
        print(f"Comparator failed: {error!r}", file=sys.stderr)
        return 2
    if result.difference:
        print(result.difference, file=sys.stderr)
        return 1
    print(f"Matched {result.frames} frames: {result.pixels} pixels, {result.samples} samples, "
          f"{result.nonzero_pcm_frames} frames with nonzero PCM")
    print(f"raster SHA-256: {result.video_sha256}")
    print(f"PCM SHA-256:    {result.pcm_sha256}")
    print(f"comparator peak RSS: {peak_rss_kib()} KiB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
