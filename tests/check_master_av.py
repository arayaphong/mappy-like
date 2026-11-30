#!/usr/bin/env python3
"""Tasks 1.2 and 1.3 against the master: MAME unmodified on the left, Native on the right.

MAME always runs unmodified. Faults are injected into Native only, through
build/native-inject --trace-av, which writes the same MPNF version 2 records as
build/mappy --trace-av and matches them byte for byte without fault options.

Native matches MAME exactly over frames 0-12 and first differs at frame 13
(task M2 of docs/mame-master-plan.md), and the comparator stops at the first
difference. So:

1. The unchanged run is checked over all 7,800 frames: exit 1 at frame 13, with
   the pixel and both colours confirmed independently from each program's
   own screenshot path (MAME screen:snapshot(), Native --snapshot), not from
   the trace.
2. Each injected fault is checked over 13 frames, inside the stretch that
   matches: the report must name the injected frame and nothing earlier, and
   the exit status must be 0, 1 or 2 by the comparator's rules. Faults that
   need later frames or sound are covered with Native on both sides by
   check_first_difference.py and check_run_integrity.py.

Needs third_party/mame/mappy (make mame), mappy.zip, and build/mappy,
build/native-inject and build/mappy.assets. The screenshot check uses Pillow.
"""

import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from av_trace import RASTER_BYTES, RASTER_HEIGHT, RASTER_WIDTH, TRACE_HEADER  # noqa: E402

MAME = ROOT / "third_party" / "mame" / "mappy"
NATIVE = ROOT / "build" / "mappy"
INJECTED = ROOT / "build" / "native-inject"
ASSETS = ROOT / "build" / "mappy.assets"
COMPARE = ROOT / "tools" / "compare_av.py"
MATCHING = 13  # frames 0-12 match the master
FIRST_DIFFERENCE = "Frame 13: raster at (x=120, y=24), VBlank tick 354816: left=0xFFDE9751, right=0xFF000000"
MATCHED = ("Matched 13 frames: 838656 pixels, 41184 samples, 0 frames with nonzero PCM",
           "raster SHA-256: 4f252aa066876595be36e8b9b0b0216cff312c361bd09bc2791534d0e4fdeaf7",
           "PCM SHA-256:    b7430930ad4ea66fd17a19fadd9d823080a883960da1404d03a7f3786eabde14")
HEADER = TRACE_HEADER.size
MID_PIXEL = HEADER + 4 * 1000 + 2
MID_SAMPLE = HEADER + RASTER_BYTES + 2 * 100 + 1
BEFORE_VBLANK_5 = 25_344 * 5 + 21_500  # Native board tick, 4 ticks before VBlank 5

# (description, injected arguments, status, text in the first report line)
CASES = (
    ("unchanged run", [], 0, MATCHED[0]),
    # 1.2: output
    ("output: last pixel of frame 0 flipped", ["--flip-pixel", "0:287:223"], 1,
     "Frame 0: raster at (x=287, y=223), VBlank tick 25344: left=0xFF000000, right=0xFF000001"),
    ("output: sample 100 of frame 3 set to 5", ["--set-sample", "3:100:5"], 1,
     "Frame 3: PCM sample j=100, tick 76832: left=0, right=5"),
    # 1.2: board, written just before VBlank 5 so the boot RAM test cannot erase it first
    ("board: tile code at Video RAM 0x0040", ["--write", f"{BEFORE_VBLANK_5}:main:0x0040:0x41"], 1,
     "Frame 5: raster at (x=21, y=16), VBlank tick 152064: left=0xFF000000, right=0xFF00FF00"),
    ("board: tile colour at Video RAM 0x0800", ["--write", f"{BEFORE_VBLANK_5}:main:0x0800:0x41"], 1,
     "Frame 5: raster at (x=18, y=0), VBlank tick 152064: left=0xFF00FF00, right=0xFF2168FF"),
    # 1.3: stream and process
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


def compare(frames, native):
    run = subprocess.run([sys.executable, str(COMPARE), "--frames", str(frames),
                          "--assets", str(ASSETS), "--native", str(native)],
                         capture_output=True, text=True, timeout=600)
    report = (run.stderr.strip() or run.stdout.strip()).splitlines()
    return run, report[0] if report else ""


def injected(directory, index, arguments):
    """compare_av.py takes an executable, so pass the injections through a script."""
    script = Path(directory) / f"native-{index}"
    quoted = " ".join(f"'{argument}'" for argument in arguments)
    script.write_text(f"#!/bin/sh\nexec '{INJECTED}' \"$@\" {quoted}\n")
    script.chmod(0o755)
    return script


def raster_from_screen(image):
    """Undo the ROT90 both programs apply to their screenshots: back to 288 x 224."""
    from PIL import Image
    return image.convert("RGB").transpose(Image.Transpose.ROTATE_90)


def screenshots(frame, directory):
    """The master's and Native's own screenshot of `frame`, without the trace path."""
    from PIL import Image
    script = Path(directory) / "snapshot.lua"
    script.write_text(
        "local screen, frame, seen = manager.machine.screens[':screen'], "
        f"{frame}, 0\n"
        "sub = emu.add_machine_frame_notifier(function ()\n"
        "    if seen == frame then screen:snapshot('master.png'); manager.machine:exit() end\n"
        "    seen = seen + 1\n"
        "end)\n")
    home = Path(directory) / "mame"
    subprocess.run([str(MAME), "mappy", "-rompath", str(ROOT), "-video", "none", "-sound", "none",
                    "-nothrottle", "-skip_gameinfo", "-noreadconfig", "-homepath", str(home),
                    "-cfg_directory", str(home / "cfg"), "-nvram_directory", str(home / "nvram"),
                    "-snapshot_directory", str(home / "snap"), "-autoboot_script", str(script)],
                   cwd=directory, capture_output=True, timeout=120, check=True,
                   env=dict(os.environ))
    native = Path(directory) / "native.ppm"
    subprocess.run([str(NATIVE), "--assets", str(ASSETS), "--headless", str(frame + 1),
                    "--snapshot", str(native)], capture_output=True, timeout=120, check=True)
    master = next((home / "snap").rglob("master.png"))
    return raster_from_screen(Image.open(master)), raster_from_screen(Image.open(native))


def check_first_difference_independently():
    """The unchanged run's report must match the screenshots of frames 12 and 13."""
    run, first = compare(7800, NATIVE)
    if run.returncode != 1 or first != FIRST_DIFFERENCE:
        raise SystemExit(f"unchanged Native over 7800 frames: exit {run.returncode} - {first}; "
                         f"expected 1 - {FIRST_DIFFERENCE}")
    with tempfile.TemporaryDirectory() as directory:
        master, native = screenshots(MATCHING - 1, directory)
        if master.tobytes() != native.tobytes():
            raise SystemExit(f"Screenshots of frame {MATCHING - 1} differ")
        master, native = screenshots(MATCHING, directory)
    left, right = master.load(), native.load()
    first = next(((x, y) for y in range(RASTER_HEIGHT) for x in range(RASTER_WIDTH)
                  if left[x, y] != right[x, y]), None)
    colour = lambda rgb: 0xFF00_0000 | rgb[0] << 16 | rgb[1] << 8 | rgb[2]
    x, y = first
    expected = f"raster at (x={x}, y={y}), VBlank tick {25_344 * (MATCHING + 1)}: " \
               f"left=0x{colour(left[x, y]):08X}, right=0x{colour(right[x, y]):08X}"
    if FIRST_DIFFERENCE != f"Frame {MATCHING}: {expected}":
        raise SystemExit(f"Screenshots give frame {MATCHING} {expected}; "
                         f"the comparator reported {FIRST_DIFFERENCE}")
    print(f"[ok] unchanged Native over 7800 frames: exit 1 - {FIRST_DIFFERENCE}; "
          f"screenshots agree (frame {MATCHING - 1} equal, frame {MATCHING} first differs there)")


def main():
    check_first_difference_independently()
    failures = 0
    with tempfile.TemporaryDirectory() as directory:
        for index, (name, arguments, expected, text) in enumerate(CASES):
            run, first = compare(MATCHING, injected(directory, index, arguments))
            passed = run.returncode == expected and text in first
            if expected == 0:
                passed = passed and all(line in run.stdout for line in MATCHED)
            failures += not passed
            print(f"[{'ok' if passed else 'FAIL'}] {name}: exit {run.returncode} "
                  f"(expected {expected}) - {first}")
    if failures:
        raise SystemExit(f"{failures} of {len(CASES)} cases did not report as expected")
    print(f"All {len(CASES)} cases reported as expected against the unmodified master.")


if __name__ == "__main__":
    main()
