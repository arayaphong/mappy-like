#!/usr/bin/env python3
"""Task 1.3: the comparator's exit status must reflect the whole run.

0: every frame matches and both processes end normally after exactly the
requested frames. 1: a fully read frame differs, and stays 1 once the processes
are stopped. 2: data is malformed, missing or extra, or a process fails before
any difference is found. Faults are injected by trace_faults.py on one side.
"""

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from av_trace import (PCM_BYTES, RASTER_BYTES, SHARED_RAM_BYTES,  # noqa: E402
                      LegacyTrace)

LEGACY = ROOT / "build" / "mappy"
ASSETS = ROOT / "build" / "mappy.assets"
FRAMES = 400  # Ends inside the black, silent stretch of frames 287-410.
RASTER = SHARED_RAM_BYTES
PCM = SHARED_RAM_BYTES + RASTER_BYTES
MID_PIXEL = RASTER + 4 * 1000 + 2
MID_SAMPLE = PCM + 2 * 100 + 1

# (description, side, trace_faults.py options, status, text in the report, frames)
CASES = (
    ("unchanged run", "right", [], 0, "Matched 400 frames", FRAMES),
    ("shared RAM changed, raster and PCM intact", "right", ["--flip", "10:5"], 0,
     "Matched 400 frames", FRAMES),
    ("data ends in the middle of a pixel", "right", ["--cut", f"200:{MID_PIXEL}"], 2,
     "right Legacy: stream ended in raster of frame 200", FRAMES),
    ("data ends in the middle of a PCM sample", "right", ["--cut", f"200:{MID_SAMPLE}"], 2,
     "right Legacy: stream ended in PCM of frame 200", FRAMES),
    ("data ends inside shared RAM", "right", ["--cut", "200:512"], 2,
     "right Legacy: stream ended in shared RAM of frame 200", FRAMES),
    ("last frame missing on the right", "right", ["--cut", f"{FRAMES - 1}:0"], 2,
     f"right Legacy: stream ended in shared RAM of frame {FRAMES - 1} (0 of", FRAMES),
    ("last frame missing on the left", "left", ["--cut", f"{FRAMES - 1}:0"], 2,
     f"left Legacy: stream ended in shared RAM of frame {FRAMES - 1} (0 of", FRAMES),
    ("one extra frame", "right", ["--extra"], 2,
     f"right Legacy: data continues after frame {FRAMES - 1}", FRAMES),
    ("complete trace, then exit status 3", "right", ["--exit", "3"], 2,
     "right Legacy: process exited with status 3", FRAMES),
    ("complete trace, then killed by SIGSEGV", "left", ["--signal", "SEGV"], 2,
     "left Legacy: process exited with status -11", FRAMES),
    ("exits with status 1 after frame 99", "right", ["--cut", "100:0", "--exit", "1"], 2,
     "right Legacy: stream ended in shared RAM of frame 100 (0 of 1024 bytes); exit status 1",
     FRAMES),
    ("difference in frame 50, then the process fails", "right",
     ["--flip", f"50:{RASTER + 8}", "--cut", "120:500", "--exit", "3"], 1,
     "Frame 50: raster at (x=2, y=0)", FRAMES),
    ("difference in frame 50, but its PCM is cut short", "right",
     ["--flip", f"50:{RASTER + 8}", "--cut", f"50:{MID_SAMPLE}"], 2,
     "right Legacy: stream ended in PCM of frame 50", FRAMES),
    ("difference in frame 5 of 7,800; processes are stopped", "right",
     ["--flip", f"5:{PCM + 3}"], 1, "Frame 5: PCM sample j=1", 7800),
)


def check_last_frames_repeat():
    """The dropped-frame cases matter only if the frames before them look alike."""
    previous = None
    with LegacyTrace(LEGACY, ASSETS, FRAMES) as trace:
        for frame, raster, pcm in trace:
            if frame == FRAMES - 2:
                previous = bytes(raster), bytes(pcm)
        trace.finish()
    if previous != (bytes(raster), bytes(pcm)) or any(pcm):
        raise SystemExit(f"Frames {FRAMES - 2} and {FRAMES - 1} should be the same silent frame")
    print(f"Frames {FRAMES - 2} and {FRAMES - 1} are identical, with silent PCM.")


def compare(frames, left=LEGACY, right=LEGACY):
    command = [sys.executable, str(ROOT / "tools" / "compare_av.py"), "--frames", str(frames),
               "--assets", str(ASSETS), "--legacy", str(left), "--candidate-legacy", str(right)]
    return subprocess.run(command, capture_output=True, text=True, timeout=300)


def faulty(directory, index, options):
    """An executable that runs Legacy and alters its trace as `options` say."""
    script = Path(directory) / f"faulty-{index}"
    arguments = " ".join(f"'{option}'" for option in options)
    script.write_text(f"#!/bin/sh\nexec '{sys.executable}' '{ROOT / 'tests' / 'trace_faults.py'}' "
                      f"'{LEGACY}' {arguments} -- \"$@\"\n")
    script.chmod(0o755)
    return script


def main():
    check_last_frames_repeat()
    failures = 0
    with tempfile.TemporaryDirectory() as directory:
        cases = [(name, side, faulty(directory, i, options), expected, text, frames)
                 for i, (name, side, options, expected, text, frames) in enumerate(CASES)]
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
