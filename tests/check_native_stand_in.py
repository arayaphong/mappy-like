#!/usr/bin/env python3
"""Task 2.1 with the emulated board standing in for the Native game.

build/native-inject --trace-av runs the emulated board and writes its frames
through native::TraceWriter, with the frame number and the ticks taken from the
running machine. compare_av.py --native must match it with --trace-frame-state over 7,800
frames, reject wrong frame numbers and ticks, and locate differences injected
while it runs. The Native game replaces this stand-in once it exists.
"""

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NATIVE = ROOT / "build" / "mappy"
INJECTED = ROOT / "build" / "native-inject"
ASSETS = ROOT / "build" / "mappy.assets"
FRAMES = 7800
REFERENCE = (
    "Matched 7800 frames: 503193600 pixels, 6177600 samples, 898 frames with nonzero PCM",
    "raster SHA-256: 9253a08087a4847cd20f32b00ee075bb02964516a7550358a0ad1c553dad9b99",
    "PCM SHA-256:    ec82e52a8df12eb167eb9760f843d6de78039f33980e1ac633963c04a34f86af",
)

# (description, injected arguments, status, text in the first report line)
CASES = (
    ("unchanged run", [], 0, REFERENCE[0]),
    ("frames 2 and 3 swapped", ["--swap-frames", "2"], 2,
     "Native: frame 2: header carries frame number 3"),
    ("raster tick of frame 4 one tick late", ["--raster-tick-offset", "4:1"], 2,
     "Native: frame 4: raster tick 122881, expected 122880"),
    ("PCM tick of frame 4 one sample late", ["--audio-tick-offset", "4:32"], 2,
     "Native: frame 4: PCM sample 0 tick 101408, expected 101376"),
    ("data ends inside the header of frame 3", ["--cut", "3:10"], 2,
     "Native: stream ended in header of frame 3 (10 of 32 bytes)"),
    ("one extra frame", ["--extra-frame"], 2, "Native: data continues after frame 7799"),
    ("output: sample 689 of frame 2152 from 2304 to 2305", ["--set-sample", "2152:689:2305"], 1,
     "Frame 2152: PCM sample j=689, tick 54562336: left=2304, right=2305"),
    ("board: Video RAM 0x0400 written at the start of frame 1000",
     ["--write", f"{25_344 * 1000}:main:0x0400:0x41"], 1,
     "Frame 1000: raster at (x=18, y=1), VBlank tick 25365504"),
    ("board: voice 0 volume written 1,000 ticks into frame 2300",
     ["--write", f"{25_344 * 2300 + 1000}:main:0x4003:0x0f"], 1,
     "Frame 2300: PCM sample j=32, tick 58292224: left=0, right=2880"),
)


def main():
    failures = 0
    with tempfile.TemporaryDirectory() as directory:
        for index, (name, arguments, expected, text) in enumerate(CASES):
            script = Path(directory) / f"native-{index}"
            quoted = " ".join(f"'{argument}'" for argument in arguments)
            script.write_text(f"#!/bin/sh\nexec '{INJECTED}' \"$@\" {quoted}\n")
            script.chmod(0o755)
            run = subprocess.run(
                [sys.executable, str(ROOT / "tools" / "compare_av.py"), "--frames", str(FRAMES),
                 "--left", str(NATIVE), "--assets", str(ASSETS), "--native", str(script)],
                capture_output=True, text=True, timeout=600)
            report = (run.stderr.strip() or run.stdout.strip()).splitlines()
            first = report[0] if report else ""
            passed = run.returncode == expected and text in first
            if expected == 0:
                passed = passed and all(line in run.stdout for line in REFERENCE)
            failures += not passed
            print(f"[{'ok' if passed else 'FAIL'}] {name}: exit {run.returncode} "
                  f"(expected {expected}) - {first}")
    if failures:
        raise SystemExit(f"{failures} of {len(CASES)} cases did not report as expected")
    print(f"All {len(CASES)} cases passed through the Native trace path.")


if __name__ == "__main__":
    main()
