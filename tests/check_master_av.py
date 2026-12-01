#!/usr/bin/env python3
"""The comparator against the stored MAME master (raster only).

The left side is the idle scenario recorded by tools/master-record.py:
tests/masters/idle.sha256 and the images in build/master/idle. MAME does not
run here. The right side is tools/master-replay.py, which replays the master
itself as a program under test, with one fault injected at a time. Expected
pixel values are read from the stored images with Pillow, not with the
comparator's own PNG reader.

Short cases run 13 frames; whole-scenario cases run all 6,312. Every report
must name the injected frame and nothing earlier, with exit 0 when everything
matches, 1 for a fully read frame that differs (kept even if the process then
fails), and 2 for a malformed, short or long stream or a failed process.

Needs the stored images (python3 tools/master-record.py idle) and Pillow.
"""

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))

from av_trace import RASTER_BYTES, TRACE_HEADER, master_vblank_tick  # noqa: E402
from master import Master  # noqa: E402

REPLAY = ROOT / "tools" / "master-replay.py"
COMPARE = ROOT / "tools" / "pixel-diff.py"
SHORT = 13
HEADER = TRACE_HEADER.size
MID_PIXEL = HEADER + 4 * 1000 + 2
MID_SAMPLE = HEADER + RASTER_BYTES + 2 * 100 + 1


def stored_pixel(frame, x, y):
    """A stored master pixel as 0xAARRGGBB, decoded with Pillow."""
    from PIL import Image
    r, g, b, a = Image.open(Master("idle").image_path(frame)).convert("RGBA").getpixel((x, y))
    return a << 24 | r << 16 | g << 8 | b


def flipped(frame, x, y):
    left = stored_pixel(frame, x, y)
    return (f"Frame {frame}: raster at (x={x}, y={y}), VBlank tick {master_vblank_tick(frame)}: "
            f"left=0x{left:08X}, right=0x{left ^ 1:08X}")


def cases():
    master = Master("idle")
    # (description, frames, replay arguments, empty store, status, text in the first line)
    return (
        ("unchanged, 13 frames", SHORT, [], False, 0, "Matched 13 frames (frames 0-12) with master idle"),
        ("unchanged, whole scenario", None, [], False, 0, "Matched 6312 frames (frames 0-6311) with master idle"),
        ("first pixel of frame 0 flipped", SHORT, ["--flip-pixel", "0:0:0"], False, 1,
         flipped(0, 0, 0)),
        ("last pixel of frame 12 flipped", SHORT, ["--flip-pixel", "12:287:223"], False, 1,
         flipped(12, 287, 223)),
        ("pixel flipped in frame 5000", None, ["--flip-pixel", "5000:100:50"], False, 1,
         flipped(5000, 100, 50)),
        ("last pixel of the last frame flipped", None, ["--flip-pixel", "6311:287:223"], False, 1,
         flipped(6311, 287, 223)),
        ("no images: the digests alone name the frame", None, ["--flip-pixel", "5000:100:50"],
         True, 1, f"Frame 5000: raster SHA-256 left={master.digest(5000)}, right="),
        ("frames 2 and 3 swapped", SHORT, ["--swap-frames", "2"], False, 2,
         "reimpl: frame 2: header carries frame number 3"),
        ("raster tick of frame 4 one tick late", SHORT, ["--raster-tick-offset", "4:1"], False, 2,
         "reimpl: frame 4: raster tick 126721, expected 126720"),
        ("PCM tick of frame 4 one sample late", SHORT, ["--audio-tick-offset", "4:8"], False, 2,
         "reimpl: frame 4: PCM sample 0 tick 101384, expected 101376"),
        ("data ends inside the header of frame 3", SHORT, ["--cut", "3:10"], False, 2,
         "reimpl: stream ended in header of frame 3 (10 of 40 bytes)"),
        ("data ends in the middle of a pixel", SHORT, ["--cut", f"6:{MID_PIXEL}"], False, 2,
         "reimpl: stream ended in raster of frame 6 (4002 of 258048 bytes)"),
        ("data ends in the middle of a PCM sample", SHORT, ["--cut", f"6:{MID_SAMPLE}"], False, 2,
         "reimpl: stream ended in PCM of frame 6 (201 of 6336 bytes)"),
        ("last frame missing", None, ["--cut", "6311:0"], False, 2,
         "reimpl: stream ended in header of frame 6311 (0 of 40 bytes)"),
        ("one extra frame", SHORT, ["--extra-frame"], False, 2,
         "reimpl: data continues after frame 12"),
        ("exit status 3 after every frame", SHORT, ["--exit", "3"], False, 2,
         "reimpl: process exited with status 3"),
        ("killed by SIGSEGV after every frame", SHORT, ["--signal", "SEGV"], False, 2,
         "reimpl: process exited with status -11"),
        ("difference, then a failing exit", SHORT, ["--flip-pixel", "2:0:0", "--exit", "3"], False,
         1, flipped(2, 0, 0)),
        ("more frames than the master has", 6313, [], False, 2,
         "Master idle records frames 0-6311; cannot compare 6313 frames from cold boot"),
    )


def program(directory, index, arguments):
    """pixel-diff.py takes a program, so pass the faults through a script."""
    script = Path(directory) / f"replay-{index}"
    quoted = " ".join(f"'{argument}'" for argument in arguments)
    script.write_text(f"#!/bin/sh\nexec '{sys.executable}' '{REPLAY}' \"$@\" {quoted}\n")
    script.chmod(0o755)
    return script


def main():
    failures = 0
    all_cases = cases()
    with tempfile.TemporaryDirectory() as directory:
        empty = Path(directory) / "empty"
        empty.mkdir()
        for index, (name, frames, arguments, no_images, status, text) in enumerate(all_cases):
            command = [sys.executable, str(COMPARE), "--program",
                       str(program(directory, index, arguments))]
            if frames:
                command += ["--frames", str(frames)]
            if no_images:
                command += ["--store", str(empty)]
            run = subprocess.run(command, capture_output=True, text=True, timeout=600)
            lines = (run.stderr.strip() or run.stdout.strip()).splitlines()
            first = lines[0] if lines else ""
            passed = run.returncode == status and text in first
            if status == 0 and frames is None:
                passed = passed and "(the master's stream digest)" in run.stdout
            failures += not passed
            print(f"[{'ok' if passed else 'FAIL'}] {name}: exit {run.returncode} "
                  f"(expected {status}) - {first[:150]}")
    if failures:
        raise SystemExit(f"{failures} of {len(all_cases)} cases did not report as expected")
    print(f"All {len(all_cases)} cases reported as expected against the stored master.")


if __name__ == "__main__":
    main()
