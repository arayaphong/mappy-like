#!/usr/bin/env python3
"""Compare a program under test (reimpl) with the MAME master, frame by frame.

    python3 tools/compare_av.py --program PROGRAM [--master NAME] [--frames N]

The right side is PROGRAM run as `PROGRAM --headless N --trace-av` from cold
boot, writing MPNF version 2 records (tools/av_trace.py).

Stored master (the default): the left side is a scenario recorded from the
MAME master by tools/make_master.py (tests/masters/NAME.sha256 and the images
in build/master/NAME). Only the raster is compared so far. Each frame's
SHA-256 is checked against the recorded digest; on the first difference, the
stored image locates the pixel, or the report gives both digests when the
images have not been generated.

Live MAME (--live-mame): MAME runs unmodified with tools/mame/trace.lua on the
left, and raster and PCM are compared.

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

from av_trace import (RASTER_BYTES, RASTER_WIDTH, MameTrace, ReimplTrace, TraceError,
                      master_sample_tick, master_vblank_tick)
from master import STORE, Master, MasterError

ROOT = Path(__file__).resolve().parents[1]
MAME = ROOT / "third_party" / "mame" / "mappy"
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


def pixel_difference(frame, left, right, tick=master_vblank_tick):
    index = first_difference(left, right, 4)
    if index is None:
        return None
    value = lambda raster: int.from_bytes(raster[4 * index:4 * index + 4], "little")
    y, x = divmod(index, RASTER_WIDTH)
    return PixelDifference(x, y, tick(frame), value(left), value(right))


def sample_difference(frame, left, right, tick=master_sample_tick):
    index = first_difference(left, right, 2)
    if index is None:
        return None
    value = lambda pcm: int.from_bytes(pcm[2 * index:2 * index + 2], "little", signed=True)
    return SampleDifference(index, tick(frame, index), value(left), value(right))


@dataclass(frozen=True)
class DigestDifference:
    """A stored-master frame differs, and its image is not on this machine."""
    frame: int
    left: str
    right: str
    scenario: str

    def __str__(self):
        return (f"Frame {self.frame}: raster SHA-256 left={self.left}, right={self.right} "
                f"(no master image to locate the pixel; run tools/make_master.py {self.scenario})")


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


def compare_stored(master, right):
    """Check each right raster against the stored master; stop at the first difference."""
    result = Result()
    video = hashlib.sha256()
    for frame, raster, _ in right:
        digest = hashlib.sha256(raster).hexdigest()
        if digest != master.digest(frame):
            stored = master.raster(frame)
            result.difference = (
                FrameDifference(frame, pixel_difference(frame, stored, raster, master_vblank_tick),
                                None) if stored is not None
                else DigestDifference(frame, master.digest(frame), digest, master.name))
            return result
        video.update(raster)
        result.frames += 1
        result.pixels += RASTER_BYTES // 4
    right.finish()
    result.video_sha256 = video.hexdigest()
    return result


def run_stored(scenario, program, frames=None, store=STORE):
    """Stored master on the left, the program under test on the right, raster only."""
    master = Master(scenario, store=store)
    frames = master.frames if frames is None else frames
    if frames > master.frames:
        raise MasterError(f"Master {scenario} has {master.frames} frames, {frames} requested")
    with ReimplTrace(program, frames) as right:
        return compare_stored(master, right), master


def run_live(program, frames, mame=MAME, rom_path=ROOT):
    """Unmodified MAME on the left, the program under test on the right, raster and PCM."""
    with MameTrace(mame, rom_path, frames) as left, ReimplTrace(program, frames) as right:
        return compare(left, right)


def peak_rss_kib():
    return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss  # KiB on Linux


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--program", type=Path, required=True,
                        help="program under test, run with --headless N --trace-av")
    parser.add_argument("--frames", type=int,
                        help="frames from cold boot (default: the master's, or 7800 live)")
    left = parser.add_mutually_exclusive_group()
    left.add_argument("--master", default="idle",
                      help="stored master scenario for the left side (default: idle)")
    left.add_argument("--live-mame", type=Path, nargs="?", const=MAME, metavar="MAME",
                      help="run MAME on the left instead (default: third_party/mame/mappy)")
    parser.add_argument("--store", type=Path, default=STORE,
                        help="stored master images (default: build/master)")
    parser.add_argument("--rom-path", type=Path, default=ROOT,
                        help="directory holding mappy.zip for live MAME (default: project root)")
    args = parser.parse_args()
    if args.frames is not None and args.frames < 1:
        parser.error("--frames must be positive")
    stored = args.live_mame is None

    try:
        if stored:
            result, master = run_stored(args.master, args.program, args.frames, args.store)
        else:
            result = run_live(args.program, args.frames or 7800, args.live_mame, args.rom_path)
    except (TraceError, MasterError, OSError) as error:
        print(error, file=sys.stderr)
        return 2
    except Exception as error:  # An uncaught exception would exit 1, the code for a difference.
        print(f"Comparator failed: {error!r}", file=sys.stderr)
        return 2
    if result.difference:
        print(result.difference, file=sys.stderr)
        return 1
    if stored:
        whole = result.frames == master.frames
        print(f"Matched {result.frames} frames with master {master.name} ({master.digests.mame}): "
              f"{result.pixels} pixels, raster only")
        print(f"raster SHA-256: {result.video_sha256}"
              + (" (the master's stream digest)" if whole else ""))
        if whole and result.video_sha256 != master.digests.stream_sha256:
            print(f"Stream digest differs from the master's {master.digests.stream_sha256}",
                  file=sys.stderr)
            return 2
    else:
        print(f"Matched {result.frames} frames: {result.pixels} pixels, {result.samples} samples, "
              f"{result.nonzero_pcm_frames} frames with nonzero PCM")
        print(f"raster SHA-256: {result.video_sha256}")
        print(f"PCM SHA-256:    {result.pcm_sha256}")
    print(f"comparator peak RSS: {peak_rss_kib()} KiB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
