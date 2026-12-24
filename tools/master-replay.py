#!/usr/bin/env python3
"""master-replay: stand-in program under test that replays a stored master as a --trace-av stream.

    master-replay.py --headless N --trace-av [--input FILE] [--scenario NAME] [faults]

Writes MPNF version 2 records whose rasters are the stored master's images
(build/master/NAME) and whose PCM is silent, so the comparator can be tested
over the whole scenario before a game implementation exists. --input is accepted
and ignored: the master already contains the effect of its inputs. Frames
before the master's first recorded frame are black. Faults change one
frame or the stream:

  --flip-pixel FRAME:X:Y        flip the low bit of one pixel
  --swap-frames FRAME           write FRAME + 1 before FRAME
  --raster-tick-offset FRAME:T  add T to the raster tick of FRAME
  --audio-tick-offset FRAME:T   add T to the PCM tick of FRAME
  --cut FRAME:BYTES             stop after BYTES of FRAME's record
  --extra-frame                 repeat the last record once more
  --exit STATUS                 exit with STATUS after writing
  --signal SEGV                 die by SIGSEGV after writing
"""

import argparse
import os
import signal
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))

from av_trace import (TRACE_HEADER, TRACE_MAGIC, TRACE_SAMPLE_RATE, TRACE_SAMPLES,  # noqa: E402
                      TRACE_VERSION, master_sample_tick, master_vblank_tick)
from master import WIDTH, Master  # noqa: E402


def numbers(count):
    def parse(text):
        values = [int(part) for part in text.split(":")]
        if len(values) != count:
            raise argparse.ArgumentTypeError(f"expected {count} numbers separated by ':'")
        return values
    return parse


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--headless", type=int, required=True)
    parser.add_argument("--trace-av", action="store_true", required=True)
    parser.add_argument("--scenario", default="idle")
    parser.add_argument("--input")
    parser.add_argument("--flip-pixel", type=numbers(3))
    parser.add_argument("--swap-frames", type=int)
    parser.add_argument("--raster-tick-offset", type=numbers(2))
    parser.add_argument("--audio-tick-offset", type=numbers(2))
    parser.add_argument("--cut", type=numbers(2))
    parser.add_argument("--extra-frame", action="store_true")
    parser.add_argument("--exit", type=int, default=0)
    parser.add_argument("--signal", choices=["SEGV"])
    args = parser.parse_args()

    master = Master(args.scenario)
    silence = bytes(2 * TRACE_SAMPLES)
    cached, cached_digest = None, None

    black = bytes([0, 0, 0, 0xFF]) * (WIDTH * 224)

    def record(frame):
        nonlocal cached, cached_digest
        if frame < master.first:
            cached, cached_digest = black, None
        elif master.digest(frame) != cached_digest:  # consecutive frames often repeat
            cached, cached_digest = master.raster(frame), master.digest(frame)
            if cached is None:
                raise SystemExit(f"No stored image for frame {frame}; run tools/master-record.py")
        raster = bytearray(cached)
        if args.flip_pixel and args.flip_pixel[0] == frame:
            raster[4 * (args.flip_pixel[2] * WIDTH + args.flip_pixel[1])] ^= 1
        raster_tick, audio_tick = master_vblank_tick(frame), master_sample_tick(frame, 0)
        if args.raster_tick_offset and args.raster_tick_offset[0] == frame:
            raster_tick += args.raster_tick_offset[1]
        if args.audio_tick_offset and args.audio_tick_offset[0] == frame:
            audio_tick += args.audio_tick_offset[1]
        return TRACE_HEADER.pack(TRACE_MAGIC, TRACE_VERSION, frame, raster_tick, audio_tick,
                                 TRACE_SAMPLE_RATE, TRACE_SAMPLES) + raster + silence

    order = list(range(args.headless))
    if args.swap_frames is not None and args.swap_frames + 1 < args.headless:
        order[args.swap_frames], order[args.swap_frames + 1] = args.swap_frames + 1, args.swap_frames
    out = sys.stdout.buffer
    data = b""
    for frame in order:
        data = record(frame)
        if args.cut and args.cut[0] == frame:
            out.write(data[:args.cut[1]])
            out.flush()
            return args.exit
        out.write(data)
    if args.extra_frame:
        out.write(data)
    out.flush()
    if args.signal:
        os.kill(os.getpid(), signal.SIGSEGV)
    return args.exit


if __name__ == "__main__":
    sys.exit(main())
