#!/usr/bin/env python3
"""Compare raster and PCM from two cold-boot runs, frame by frame.

Both sides are fresh Legacy processes with every button released. Frames are
paired by arrival order and compared as exact integers. The SHA-256 digests
cover the raw little-endian raster and PCM bytes in frame order, without shared
RAM, so they can be checked against the recorded reference.

Exit status: 0 when every frame matches and both runs end normally, 1 when a
frame differs, 2 when a trace is malformed or a process fails.
"""

import argparse
import hashlib
import resource
import sys
from dataclasses import dataclass
from pathlib import Path

from av_trace import PCM_BYTES, PCM_SAMPLES, RASTER_BYTES, LegacyTrace, TraceError

ROOT = Path(__file__).resolve().parents[1]
SILENCE = bytes(PCM_BYTES)


@dataclass
class Result:
    frames: int = 0
    pixels: int = 0
    samples: int = 0
    nonzero_pcm_frames: int = 0
    video_sha256: str = ""
    pcm_sha256: str = ""
    difference: str | None = None


def compare(left, right):
    """Compare two opened traces; stop at the first frame that differs."""
    result = Result()
    video, pcm = hashlib.sha256(), hashlib.sha256()
    right_frames = iter(right)
    for frame, left_raster, left_pcm in left:
        _, right_raster, right_pcm = next(right_frames)
        differs = [name for name, a, b in (("raster", left_raster, right_raster),
                                           ("PCM", left_pcm, right_pcm)) if a != b]
        if differs:
            verb = "differ" if len(differs) > 1 else "differs"
            result.difference = f"Frame {frame}: {' and '.join(differs)} {verb}"
            return result
        video.update(left_raster)
        pcm.update(left_pcm)
        result.frames += 1
        result.pixels += RASTER_BYTES // 4
        result.samples += PCM_SAMPLES
        result.nonzero_pcm_frames += left_pcm != SILENCE
    left.finish()
    right.finish()
    result.video_sha256 = video.hexdigest()
    result.pcm_sha256 = pcm.hexdigest()
    return result


def run(legacy, candidate, assets, frames):
    with LegacyTrace(legacy, assets, frames, "left Legacy") as left, \
         LegacyTrace(candidate, assets, frames, "right Legacy") as right:
        return compare(left, right)


def peak_rss_kib():
    return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss  # KiB on Linux


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--frames", type=int, default=7800,
                        help="frames to request from cold boot (default: 7800)")
    parser.add_argument("--legacy", type=Path, default=ROOT / "build" / "mappy",
                        help="Legacy executable for the left side")
    parser.add_argument("--candidate-legacy", type=Path,
                        help="Legacy executable for the right side (default: --legacy)")
    parser.add_argument("--assets", type=Path, default=ROOT / "build" / "mappy.assets")
    args = parser.parse_args()
    if args.frames < 1:
        parser.error("--frames must be positive")

    try:
        result = run(args.legacy, args.candidate_legacy or args.legacy, args.assets, args.frames)
    except (TraceError, OSError) as error:
        print(error, file=sys.stderr)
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
