#!/usr/bin/env python3
"""Tasks 1.2 and 1.3 against the stored MAME master (raster only).

The left side is the idle scenario recorded by tools/make_master.py:
tests/masters/idle.sha256 and the images in build/master/idle. MAME does not
run here. Faults are injected into the right side only.

1. Unchanged Native over 7,800 frames stops at frame 13 with exit 1. The pixel
   and both colours are confirmed independently: the stored image is decoded
   with Pillow, Native's frame comes from its own --snapshot path, and both
   are turned back to 288 x 224.
2. Faults injected into Native (build/native-inject --trace-av) are checked
   over frames 0-12, the stretch where Native matches the master: the report
   must name the injected frame, with exit 0, 1 or 2 by the comparator's rules.
3. tests/master_replay.py replays the master itself as a --trace-av stream, so
   the whole scenario can be checked where Native does not match yet: a full
   match with the master's stream digest, late faults, and a report from the
   digests alone when the images are missing.

Needs build/mappy, build/native-inject, build/mappy.assets and the stored
images (python3 tools/make_master.py idle). The screenshot check uses Pillow.
"""

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from av_trace import RASTER_BYTES, RASTER_HEIGHT, RASTER_WIDTH, TRACE_HEADER  # noqa: E402
from master import Master  # noqa: E402

NATIVE = ROOT / "build" / "mappy"
INJECTED = ROOT / "build" / "native-inject"
REPLAY = ROOT / "tests" / "master_replay.py"
ASSETS = ROOT / "build" / "mappy.assets"
COMPARE = ROOT / "tools" / "compare_av.py"
FRAMES = 7800
MATCHING = 13  # Native matches the master over frames 0-12
FIRST_DIFFERENCE = "Frame 13: raster at (x=120, y=24), VBlank tick 354816: left=0xFFDE9751, right=0xFF000000"
MATCHED = ("Matched 13 frames with master idle", "838656 pixels, raster only",
           "raster SHA-256: 4f252aa066876595be36e8b9b0b0216cff312c361bd09bc2791534d0e4fdeaf7")
HEADER = TRACE_HEADER.size
MID_PIXEL = HEADER + 4 * 1000 + 2
MID_SAMPLE = HEADER + RASTER_BYTES + 2 * 100 + 1
BEFORE_VBLANK_5 = 25_344 * 5 + 21_500  # Native board tick, 4 ticks before VBlank 5

# Native with faults, over frames 0-12: (description, arguments, status, text in the first line)
NATIVE_CASES = (
    ("unchanged run", [], 0, MATCHED[0]),
    ("output: last pixel of frame 0 flipped", ["--flip-pixel", "0:287:223"], 1,
     "Frame 0: raster at (x=287, y=223), VBlank tick 25344: left=0xFF000000, right=0xFF000001"),
    ("board: tile code at Video RAM 0x0040", ["--write", f"{BEFORE_VBLANK_5}:main:0x0040:0x41"], 1,
     "Frame 5: raster at (x=21, y=16), VBlank tick 152064: left=0xFF000000, right=0xFF00FF00"),
    ("board: tile colour at Video RAM 0x0800", ["--write", f"{BEFORE_VBLANK_5}:main:0x0800:0x41"], 1,
     "Frame 5: raster at (x=18, y=0), VBlank tick 152064: left=0xFF00FF00, right=0xFF2168FF"),
    ("frames 2 and 3 swapped", ["--swap-frames", "2"], 2,
     "Native: frame 2: header carries frame number 3"),
    ("raster tick of frame 4 one tick late", ["--raster-tick-offset", "4:1"], 2,
     "Native: frame 4: raster tick 126721, expected 126720"),
    ("PCM tick of frame 4 one sample late", ["--audio-tick-offset", "4:8"], 2,
     "Native: frame 4: PCM sample 0 tick 101384, expected 101376"),
    ("data ends inside the header of frame 3", ["--cut", "3:10"], 2,
     "Native: stream ended in header of frame 3 (10 of 40 bytes)"),
    ("data ends in the middle of a pixel", ["--cut", f"6:{MID_PIXEL}"], 2,
     "Native: stream ended in raster of frame 6 (4002 of 258048 bytes)"),
    ("data ends in the middle of a PCM sample", ["--cut", f"6:{MID_SAMPLE}"], 2,
     "Native: stream ended in PCM of frame 6 (201 of 6336 bytes)"),
    ("last frame missing", ["--cut", "12:0"], 2,
     "Native: stream ended in header of frame 12 (0 of 40 bytes)"),
    ("one extra frame", ["--extra-frame"], 2, "Native: data continues after frame 12"),
    ("exit status 3 after every frame", ["--exit", "3"], 2, "Native: process exited with status 3"),
    ("killed by SIGSEGV after every frame", ["--signal", "SEGV"], 2,
     "Native: process exited with status -11"),
    ("difference, then a failing exit", ["--flip-pixel", "2:0:0", "--exit", "3"], 1,
     "Frame 2: raster at (x=0, y=0), VBlank tick 76032"),
)


def compare(native, frames=None, store=None):
    command = [sys.executable, str(COMPARE), "--assets", str(ASSETS), "--native", str(native)]
    if frames:
        command += ["--frames", str(frames)]
    if store:
        command += ["--store", str(store)]
    run = subprocess.run(command, capture_output=True, text=True, timeout=600)
    report = (run.stderr.strip() or run.stdout.strip()).splitlines()
    return run, report[0] if report else ""


def wrapped(directory, name, program, arguments):
    """compare_av.py takes an executable, so pass the faults through a script."""
    script = Path(directory) / name
    quoted = " ".join(f"'{argument}'" for argument in arguments)
    script.write_text(f"#!/bin/sh\nexec {program} \"$@\" {quoted}\n")
    script.chmod(0o755)
    return script


def stored_pixel(frame, x, y):
    """A stored master pixel as 0xAARRGGBB, decoded with Pillow, not tools/master.py."""
    from PIL import Image
    r, g, b, a = Image.open(Master("idle").image_path(frame)).convert("RGBA").getpixel((x, y))
    return a << 24 | r << 16 | g << 8 | b


def check_first_difference_independently():
    from PIL import Image
    run, first = compare(NATIVE)
    if run.returncode != 1 or first != FIRST_DIFFERENCE:
        raise SystemExit(f"unchanged Native over {FRAMES} frames: exit {run.returncode} - {first}; "
                         f"expected 1 - {FIRST_DIFFERENCE}")
    master = Master("idle")
    with tempfile.TemporaryDirectory() as directory:
        rasters = []
        for frame in (MATCHING - 1, MATCHING):
            snapshot = Path(directory) / f"{frame}.ppm"
            subprocess.run([str(NATIVE), "--assets", str(ASSETS), "--headless", str(frame + 1),
                            "--snapshot", str(snapshot)], capture_output=True, timeout=120,
                           check=True)
            native = Image.open(snapshot).convert("RGB").transpose(Image.Transpose.ROTATE_90)
            stored = Image.open(master.image_path(frame)).convert("RGB")
            rasters.append((stored, native))
    (stored, native), (left, right) = rasters
    if stored.tobytes() != native.tobytes():
        raise SystemExit(f"Frame {MATCHING - 1}: stored master and Native snapshot differ")
    left, right = left.load(), right.load()
    x, y = next((x, y) for y in range(RASTER_HEIGHT) for x in range(RASTER_WIDTH)
                if left[x, y] != right[x, y])
    colour = lambda rgb: 0xFF00_0000 | rgb[0] << 16 | rgb[1] << 8 | rgb[2]
    expected = (f"Frame {MATCHING}: raster at (x={x}, y={y}), VBlank tick {25_344 * (MATCHING + 1)}: "
                f"left=0x{colour(left[x, y]):08X}, right=0x{colour(right[x, y]):08X}")
    if expected != FIRST_DIFFERENCE:
        raise SystemExit(f"Stored image and Native snapshot give {expected}; "
                         f"the comparator reported {FIRST_DIFFERENCE}")
    print(f"[ok] unchanged Native over {FRAMES} frames: exit 1 - {FIRST_DIFFERENCE}; stored image "
          f"and Native snapshot agree (frame {MATCHING - 1} equal, frame {MATCHING} differs there)")


def replay_cases():
    master = Master("idle")
    late = (5000, 100, 50)
    late_left = stored_pixel(*late)
    return (
        ("replayed master, whole scenario", [], None, 0,
         "Matched 7800 frames with master idle"),
        ("replayed master: pixel flipped in frame 5000", ["--flip-pixel", "5000:100:50"], None, 1,
         f"Frame 5000: raster at (x=100, y=50), VBlank tick {25_344 * 5001}: "
         f"left=0x{late_left:08X}, right=0x{late_left ^ 1:08X}"),
        ("replayed master: last pixel of the last frame flipped", ["--flip-pixel", "7799:287:223"],
         None, 1, "Frame 7799: raster at (x=287, y=223)"),
        ("replayed master: last frame missing", ["--cut", "7799:0"], None, 2,
         "Native: stream ended in header of frame 7799 (0 of 40 bytes)"),
        ("replayed master: exit status 3 after every frame", ["--exit", "3"], None, 2,
         "Native: process exited with status 3"),
        ("no images: digests alone name the frame", ["--flip-pixel", "5000:100:50"], "empty", 1,
         f"Frame 5000: raster SHA-256 left={master.digest(5000)}, right="),
    )


def main():
    check_first_difference_independently()
    failures = total = 0
    with tempfile.TemporaryDirectory() as directory:
        for index, (name, arguments, status, text) in enumerate(NATIVE_CASES):
            run, first = compare(wrapped(directory, f"native-{index}", f"'{INJECTED}'", arguments),
                                 frames=MATCHING)
            passed = run.returncode == status and text in first
            if status == 0:
                passed = passed and all(line in run.stdout for line in MATCHED)
            failures += not passed
            total += 1
            print(f"[{'ok' if passed else 'FAIL'}] {name}: exit {run.returncode} "
                  f"(expected {status}) - {first}")
        empty = Path(directory) / "empty"
        empty.mkdir()
        for index, (name, arguments, store, status, text) in enumerate(replay_cases()):
            program = f"'{sys.executable}' '{REPLAY}'"
            run, first = compare(wrapped(directory, f"replay-{index}", program, arguments),
                                 store=empty if store else None)
            passed = run.returncode == status and text in first
            if status == 0:
                passed = passed and "(the master's stream digest)" in run.stdout
            failures += not passed
            total += 1
            print(f"[{'ok' if passed else 'FAIL'}] {name}: exit {run.returncode} "
                  f"(expected {status}) - {first[:160]}")
    if failures:
        raise SystemExit(f"{failures} of {total} cases did not report as expected")
    print(f"All {total} cases reported as expected against the stored master.")


if __name__ == "__main__":
    main()
