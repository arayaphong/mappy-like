#!/usr/bin/env python3
"""pixel-diff: compare a program under test with the MAME master, pixel by pixel.

The main comparator: a reimplementation passes when its frames match the
master's exactly. This shows exactly where frames differ.

    python3 tools/pixel-diff.py --program PROGRAM [--master NAME] [--frames N]
    python3 tools/pixel-diff.py --program PROGRAM [--from A] [--to B]
    python3 tools/pixel-diff.py --program PROGRAM [--master-start M] --checkpoint boot-sprite-test

The right side is PROGRAM run as `PROGRAM --headless N --trace-av --input FILE`,
writing MPNF version 2 records (tools/lib/av_trace.py). By default both sides
start at cold-boot frame 0; `--master-start M` aligns frame 0 of PROGRAM with
frame M of the MAME master (for example when PROGRAM skips the arcade power-on
self-test) and shifts input event frame numbers in FILE by `-M`. FILE holds the
button events the master applied, one per line `FRAME BUTTON press|release`
(empty for a scenario without input); the program must apply each from the input
read of that frame. Frames outside `--from .. --to` are read and header-checked
without pixel comparison, and a scenario file changed since recording is refused.

Stored master (the default): the left side is a scenario recorded from the
MAME master by tools/master-record.py (tests/masters/NAME.sha256 and the images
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
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))

from av_trace import TraceError  # noqa: E402
from master import MASTERS, STORE, MasterError  # noqa: E402
from pixel_compare import MAME, ROOT, peak_rss_kib, run_live, run_stored  # noqa: E402
from play import resolve_checkpoint  # noqa: E402


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--program", type=Path, required=True,
                        help="program under test, run with --headless N --trace-av")
    parser.add_argument("--program-arg", dest="program_args", action="append", default=[],
                        metavar="ARG",
                        help="one more argument for --program, after its own (repeatable; "
                             "use --program-arg=VALUE for one that starts with -)")
    parser.add_argument("--frames", type=int,
                        help="end frame on the master timeline, exclusive (default: --to + 1, the master's, or 7800 live)")
    parser.add_argument("--master-start", type=int, default=0, metavar="FRAME",
                        help="master frame aligned with frame 0 of --program (default: 0)")
    parser.add_argument("--from", dest="from_frame", type=int,
                        help="first master frame to compare (earlier frames are read and header-checked)")
    parser.add_argument("--to", dest="to_frame", type=int,
                        help="last master frame to compare (inclusive)")
    parser.add_argument("--checkpoint",
                        help="named frame span from NAME.yaml or NAME.timeline.yaml")
    left = parser.add_mutually_exclusive_group()
    left.add_argument("--master", default="idle",
                      help="stored master scenario for the left side (default: idle)")
    left.add_argument("--live-mame", type=Path, nargs="?", const=MAME, metavar="MAME",
                      help="run MAME on the left instead (default: third_party/mame/mappy)")
    parser.add_argument("--input", dest="input_file", type=Path,
                        help="stored master only: give the program this input file (its own frame "
                             "numbers) instead of the master's events, for a program that reaches the "
                             "master's state another way (a test poke, --round)")
    parser.add_argument("--masters", type=Path, default=MASTERS, help=argparse.SUPPRESS)
    parser.add_argument("--store", type=Path, default=STORE,
                        help="stored master images (default: build/master)")
    parser.add_argument("--rom-path", type=Path, default=ROOT,
                        help="directory holding mappy.zip for live MAME (default: project root)")
    args = parser.parse_args()
    stored = args.live_mame is None

    try:
        if args.frames is not None and args.frames < 1:
            raise MasterError("--frames must be positive")
        if args.master_start < 0:
            raise MasterError("--master-start must be non-negative")
        from_frame, to_frame = args.from_frame, args.to_frame
        if args.checkpoint is not None:
            if from_frame is not None or to_frame is not None:
                raise MasterError("--checkpoint cannot be combined with --from or --to")
            from_frame, to_frame = resolve_checkpoint(args.master, args.checkpoint, args.masters)
        if stored:
            result, master = run_stored(args.master, args.program, args.frames, args.store,
                                        args.masters, from_frame, to_frame, args.master_start,
                                        args.program_args, args.input_file)
        else:
            if args.input_file is not None:
                raise MasterError("--input goes with a stored master")
            result = run_live(args.program, args.frames, args.live_mame, args.rom_path,
                              from_frame, to_frame, args.master_start, args.program_args)
    except (TraceError, MasterError, OSError) as error:
        print(error, file=sys.stderr)
        return 2
    except Exception as error:  # An uncaught exception would exit 1, the code for a difference.
        print(f"Comparator failed: {error!r}", file=sys.stderr)
        return 2
    if result.difference:
        print(result.difference, file=sys.stderr)
        return 1
    span = f"frames {result.first_frame}-{result.last_frame}"
    if stored:
        whole = result.first_frame == master.first and result.last_frame == master.end - 1
        print(f"Matched {result.frames} frames ({span}) with master {master.name} ({master.digests.mame}): "
              f"{result.pixels} pixels, raster only")
        print(f"raster SHA-256: {result.video_sha256}"
              + (" (the master's stream digest)" if whole else ""))
        if whole and result.video_sha256 != master.digests.stream_sha256:
            print(f"Stream digest differs from the master's {master.digests.stream_sha256}",
                  file=sys.stderr)
            return 2
    else:
        print(f"Matched {result.frames} frames ({span}): {result.pixels} pixels, {result.samples} samples, "
              f"{result.nonzero_pcm_frames} frames with nonzero PCM")
        print(f"raster SHA-256: {result.video_sha256}")
        print(f"PCM SHA-256:    {result.pcm_sha256}")
    print(f"comparator peak RSS: {peak_rss_kib()} KiB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
