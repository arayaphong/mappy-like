#!/usr/bin/env python3
"""Stand in for Legacy and pass its frame trace through with injected faults.

Usage: trace_faults.py LEGACY [fault options] -- LEGACY ARGUMENTS...

The real Legacy runs with the given arguments; its stdout is copied one frame
at a time with the requested changes. Used by check_run_integrity.py.
"""

import argparse
import os
import signal
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))

from av_trace import FRAME_BYTES  # noqa: E402


def frame_and_offset(text):
    frame, offset = text.split(":")
    return int(frame), int(offset)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("legacy")
    parser.add_argument("--flip", type=frame_and_offset, metavar="FRAME:OFFSET",
                        help="invert one byte, counted from the start of the frame record")
    parser.add_argument("--cut", type=frame_and_offset, metavar="FRAME:OFFSET",
                        help="stop after OFFSET bytes of FRAME (0 drops the whole frame)")
    parser.add_argument("--extra", action="store_true", help="repeat the last frame once")
    parser.add_argument("--exit", type=int, default=0, metavar="STATUS",
                        help="exit status after the output ends")
    parser.add_argument("--signal", choices=("SEGV", "ABRT"),
                        help="die from this signal after the output ends")
    if "--" not in sys.argv:
        parser.error("separate the Legacy arguments with --")
    split = sys.argv.index("--")
    args = parser.parse_args(sys.argv[1:split])
    arguments = sys.argv[split + 1:]

    out = sys.stdout.buffer
    with subprocess.Popen([args.legacy, *arguments], stdout=subprocess.PIPE) as legacy:
        frame, record = 0, b""
        while chunk := legacy.stdout.read(FRAME_BYTES):
            record = bytearray(chunk)
            if args.flip and args.flip[0] == frame:
                record[args.flip[1]] ^= 0xFF
            if args.cut and args.cut[0] == frame:
                out.write(record[:args.cut[1]])
                legacy.kill()
                break
            out.write(record)
            frame += 1
        else:
            if args.extra:
                out.write(record)
        legacy.stdout.close()
    out.flush()
    if args.signal:
        os.kill(os.getpid(), getattr(signal, "SIG" + args.signal))
    sys.exit(args.exit)


if __name__ == "__main__":
    main()
