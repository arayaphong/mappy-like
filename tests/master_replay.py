#!/usr/bin/env python3
"""Stand-in Native that replays a stored master as a --trace-av stream.

    master_replay.py [--assets FILE] --headless N --trace-av [faults]

Writes MPNF version 2 records whose rasters are the stored master's images
(build/master/idle) and whose PCM is silent, so the comparator can be tested
over the whole scenario, where the real Native does not match yet. Faults:
--flip-pixel FRAME:X:Y, --cut FRAME:BYTES (stop after that many bytes of the
record), --exit STATUS.
"""

import argparse
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from av_trace import (TRACE_HEADER, TRACE_MAGIC, TRACE_SAMPLE_RATE, TRACE_SAMPLES,  # noqa: E402
                      TRACE_VERSION, master_sample_tick, master_vblank_tick)
from master import WIDTH, Master  # noqa: E402


def pair(text, count):
    values = [int(part) for part in text.split(":")]
    if len(values) != count:
        raise argparse.ArgumentTypeError(f"expected {count} numbers separated by ':'")
    return values


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--assets")
    parser.add_argument("--headless", type=int, required=True)
    parser.add_argument("--trace-av", action="store_true", required=True)
    parser.add_argument("--scenario", default="idle")
    parser.add_argument("--flip-pixel", type=lambda text: pair(text, 3))
    parser.add_argument("--cut", type=lambda text: pair(text, 2))
    parser.add_argument("--exit", type=int, default=0)
    args = parser.parse_args()

    master = Master(args.scenario)
    silence = bytes(2 * TRACE_SAMPLES)
    out = sys.stdout.buffer
    cached, cached_digest = None, None
    for frame in range(args.headless):
        if master.digest(frame) != cached_digest:  # consecutive frames often repeat
            cached, cached_digest = master.raster(frame), master.digest(frame)
            if cached is None:
                raise SystemExit(f"No stored image for frame {frame}; run tools/make_master.py")
        raster = bytearray(cached)
        if args.flip_pixel and args.flip_pixel[0] == frame:
            raster[4 * (args.flip_pixel[2] * WIDTH + args.flip_pixel[1])] ^= 1
        record = TRACE_HEADER.pack(TRACE_MAGIC, TRACE_VERSION, frame, master_vblank_tick(frame),
                                   master_sample_tick(frame, 0), TRACE_SAMPLE_RATE,
                                   TRACE_SAMPLES) + raster + silence
        if args.cut and args.cut[0] == frame:
            out.write(record[:args.cut[1]])
            out.flush()
            return args.exit
        out.write(record)
    out.flush()
    return args.exit


if __name__ == "__main__":
    sys.exit(main())
