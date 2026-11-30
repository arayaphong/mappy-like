#!/usr/bin/env python3
"""Task 1.3: the comparator's exit status must reflect the whole run.

0: every frame matches and both processes end normally after exactly the
requested frames. 1: a fully read frame differs, and stays 1 once the processes
are stopped. 2: data is malformed, missing or extra, or a process fails before
any difference is found. Each fault is injected into one running Native
(build/native-inject); compare_av.py runs as a separate process.
"""

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from av_trace import (PCM_BYTES, RASTER_BYTES, SHARED_RAM_BYTES,  # noqa: E402
                      FrameStateTrace)

NATIVE = ROOT / "build" / "mappy"
INJECTED = ROOT / "build" / "native-inject"
ASSETS = ROOT / "build" / "mappy.assets"
FRAMES = 400  # Ends inside the black, silent stretch of frames 287-410.
RASTER = SHARED_RAM_BYTES
PCM = SHARED_RAM_BYTES + RASTER_BYTES
MID_PIXEL = RASTER + 4 * 1000 + 2
MID_SAMPLE = PCM + 2 * 100 + 1
assert MID_SAMPLE < PCM + PCM_BYTES

# (description, side, injected arguments, status, text in the report, frames)
CASES = (
    ("unchanged run", "right", [], 0, "Matched 400 frames", FRAMES),
    ("shared RAM changed, raster and PCM intact", "right", ["--flip-ram", "10:5"], 0,
     "Matched 400 frames", FRAMES),
    ("data ends in the middle of a pixel", "right", ["--cut", f"200:{MID_PIXEL}"], 2,
     "right Native: stream ended in raster of frame 200", FRAMES),
    ("data ends in the middle of a PCM sample", "right", ["--cut", f"200:{MID_SAMPLE}"], 2,
     "right Native: stream ended in PCM of frame 200", FRAMES),
    ("data ends inside shared RAM", "right", ["--cut", "200:512"], 2,
     "right Native: stream ended in shared RAM of frame 200", FRAMES),
    ("last frame missing on the right", "right", ["--cut", f"{FRAMES - 1}:0"], 2,
     f"right Native: stream ended in shared RAM of frame {FRAMES - 1} (0 of", FRAMES),
    ("last frame missing on the left", "left", ["--cut", f"{FRAMES - 1}:0"], 2,
     f"left Native: stream ended in shared RAM of frame {FRAMES - 1} (0 of", FRAMES),
    ("one extra frame", "right", ["--extra-frame"], 2,
     f"right Native: data continues after frame {FRAMES - 1}", FRAMES),
    ("complete trace, then exit status 3", "right", ["--exit", "3"], 2,
     "right Native: process exited with status 3", FRAMES),
    ("complete trace, then killed by SIGSEGV", "left", ["--signal", "SEGV"], 2,
     "left Native: process exited with status -11", FRAMES),
    ("exits with status 1 after frame 99", "right", ["--cut", "100:0", "--exit", "1"], 2,
     "right Native: stream ended in shared RAM of frame 100 (0 of 1024 bytes); exit status 1",
     FRAMES),
    ("difference in frame 50, then the process fails", "right",
     ["--flip-pixel", "50:2:0", "--cut", "120:500", "--exit", "3"], 1,
     "Frame 50: raster at (x=2, y=0)", FRAMES),
    ("difference in frame 50, but its PCM is cut short", "right",
     ["--flip-pixel", "50:2:0", "--cut", f"50:{MID_SAMPLE}"], 2,
     "right Native: stream ended in PCM of frame 50", FRAMES),
    # Frame 1000 shows this write (see check_first_difference.py); the black frames do not.
    ("Video RAM written in frame 1000, then the process fails", "right",
     ["--write", f"{25_344 * 1000}:main:0x0400:0x41", "--exit", "3"], 1,
     "Frame 1000: raster at (x=18, y=1)", 1100),
    ("difference in frame 5 of 7,800; processes are stopped", "right",
     ["--set-sample", "5:1:-256"], 1, "Frame 5: PCM sample j=1", 7800),
)


def check_last_frames_repeat():
    """The dropped-frame cases matter only if the frames before them look alike."""
    previous = None
    with FrameStateTrace(NATIVE, ASSETS, FRAMES) as trace:
        for frame, raster, pcm in trace:
            if frame == FRAMES - 2:
                previous = bytes(raster), bytes(pcm)
        trace.finish()
    if previous != (bytes(raster), bytes(pcm)) or any(pcm):
        raise SystemExit(f"Frames {FRAMES - 2} and {FRAMES - 1} should be the same silent frame")
    print(f"Frames {FRAMES - 2} and {FRAMES - 1} are identical, with silent PCM.")


def compare(frames, left=NATIVE, right=NATIVE):
    command = [sys.executable, str(ROOT / "tools" / "compare_av.py"), "--frames", str(frames),
               "--assets", str(ASSETS), "--frame-state", str(left), "--native", str(right)]
    return subprocess.run(command, capture_output=True, text=True, timeout=300)


def injected(directory, index, arguments):
    """compare_av.py takes an executable, so pass the injections through a script."""
    script = Path(directory) / f"injected-{index}"
    quoted = " ".join(f"'{argument}'" for argument in arguments)
    script.write_text(f"#!/bin/sh\nexec '{INJECTED}' \"$@\" {quoted}\n")
    script.chmod(0o755)
    return script


def main():
    check_last_frames_repeat()
    failures = 0
    with tempfile.TemporaryDirectory() as directory:
        cases = [(name, side, injected(directory, i, arguments), expected, text, frames)
                 for i, (name, side, arguments, expected, text, frames) in enumerate(CASES)]
        cases.append(("missing executable", "right", Path(directory) / "missing", 2,
                      "No such file or directory", FRAMES))
        for name, side, executable, expected, text, frames in cases:
            run = compare(frames, **{side: executable})
            report = (run.stderr.strip() or run.stdout.strip()).splitlines()
            first = report[0] if report else ""
            passed = run.returncode == expected and text in first
            failures += not passed
            print(f"[{'ok' if passed else 'FAIL'}] {name}: exit {run.returncode} "
                  f"(expected {expected}) - {first}")
    if failures:
        raise SystemExit(f"{failures} of {len(cases)} cases did not report as expected")
    print(f"All {len(cases)} cases returned the expected status and report.")


if __name__ == "__main__":
    main()
