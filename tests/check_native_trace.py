#!/usr/bin/env python3
"""Task 2.1 receiving side: read known Native frames back exactly.

build/native-trace-synthetic writes frames through the Native TraceWriter
(src/native/frame_output.cpp) with values computed below as well. The check
covers row order, channel order, PCM sign, frame order and the sample boundary
3167 -> 0, and confirms that swapped frames or wrong ticks are rejected. It does
not involve the Native game, which is checked once it exists.
"""

import subprocess
import sys
import tempfile
from array import array
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from av_trace import (RASTER_HEIGHT, RASTER_WIDTH, TRACE_SAMPLES, NativeTrace,  # noqa: E402
                      TraceError, master_sample_tick, master_vblank_tick)
from compare_av import (FrameDifference, PixelDifference, SampleDifference,  # noqa: E402
                        compare, first_difference)

SYNTHETIC = ROOT / "build" / "native-trace-synthetic"
NATIVE = ROOT / "build" / "mappy"
ASSETS = ROOT / "build" / "mappy.assets"
FRAMES = 6


def pixel(x, y, frame):
    return 0xFF00_0000 | y << 16 | (x & 0xFF) << 8 | (frame & 0x7F) << 1 | (x >> 8 & 1)


def tone(sample):
    return 200 * abs(sample % 400 - 200) - 20_000


def expected_frame(frame):
    raster = array("I", (pixel(x, y, frame) for y in range(RASTER_HEIGHT)
                         for x in range(RASTER_WIDTH)))
    pcm = array("h", (tone(frame * TRACE_SAMPLES + j) for j in range(TRACE_SAMPLES)))
    if sys.byteorder != "little":
        raster.byteswap()
        pcm.byteswap()
    return raster.tobytes(), pcm.tobytes()


def value(data, index, size, signed=False):
    return int.from_bytes(data[size * index:size * (index + 1)], "little", signed=signed)


def synthetic(*faults, name="Native"):
    return NativeTrace(SYNTHETIC, ASSETS, FRAMES, name) if not faults else \
        _Faulty(faults, name)


class _Faulty(NativeTrace):
    def __init__(self, faults, name):
        super().__init__(SYNTHETIC, ASSETS, FRAMES, name)
        self.command += list(faults)


def check_known_values():
    boundary = None
    with synthetic() as trace:
        for frame, raster, pcm in trace:
            want_raster, want_pcm = expected_frame(frame)
            if raster != want_raster:
                index = first_difference(raster, want_raster, 4)
                y, x = divmod(index, RASTER_WIDTH)
                raise SystemExit(f"Frame {frame}: pixel ({x},{y}) is 0x{value(raster, index, 4):08X}, "
                                 f"expected 0x{value(want_raster, index, 4):08X}")
            if pcm != want_pcm:
                j = first_difference(pcm, want_pcm, 2)
                raise SystemExit(f"Frame {frame}: PCM j={j} is {value(pcm, j, 2, True)}, "
                                 f"expected {value(want_pcm, j, 2, True)}")
            if frame == 1:
                # Row order: (0, 1) follows the whole first row; channel order: AARRGGBB.
                checks = [(value(raster, RASTER_WIDTH, 4), 0xFF01_0002, "pixel (0,1)"),
                          (bytes(raster[-4:]), bytes([0x03, 0x1F, 0xDF, 0xFF]),
                           "bytes of pixel (287,223)"),
                          (value(pcm, 232, 2, True), -20_000, "PCM sign at j=232")]
                for got, want, what in checks:
                    if got != want:
                        raise SystemExit(f"Frame 1 {what}: {got!r}, expected {want!r}")
                boundary = (boundary, value(pcm, 0, 2, True))
            if frame == 0:
                boundary = value(pcm, TRACE_SAMPLES - 1, 2, True)
        trace.finish()
    if boundary != (13_400, 13_600):
        raise SystemExit(f"Samples 3167 -> 0 across frames 0 -> 1: {boundary}, expected 13400 -> 13600")
    print(f"Read {FRAMES} synthetic frames exactly: row and channel order, PCM sign, "
          f"and samples 3167 -> 0 continue the tone (13400 -> 13600).")


def check_rejected(faults, message):
    try:
        with synthetic(*faults) as trace:
            for _ in trace:
                pass
            trace.finish()
    except TraceError as error:
        if message not in str(error):
            raise SystemExit(f"{' '.join(faults)}: expected {message!r}, got {error}")
        print(f"Rejected {' '.join(faults)}: {error}")
        return
    raise SystemExit(f"{' '.join(faults)} was not detected")


def check_difference(faults, expected):
    with synthetic(name="left Native") as left, synthetic(*faults) as right:
        difference = compare(left, right).difference
    if difference != expected:
        raise SystemExit(f"{' '.join(faults)}: expected {expected}, got {difference}")
    print(f"Located {' '.join(faults)}: {difference}")


def check_command_line():
    """compare_av.py --native runs the right side with --trace-av and checks headers."""
    command = [sys.executable, str(ROOT / "tools" / "compare_av.py"), "--frames", "3",
               "--left-native", str(NATIVE), "--assets", str(ASSETS)]
    with tempfile.TemporaryDirectory() as directory:
        swapped = Path(directory) / "swapped"
        swapped.write_text(f"#!/bin/sh\nexec '{SYNTHETIC}' \"$@\" --swap-frames 0\n")
        swapped.chmod(0o755)
        # Synthetic pixel (0,0) of frame 0 is 0xFF000000, the same black as the emulated board.
        for executable, status, text in ((SYNTHETIC, 1, "Frame 0: raster at (x=1, y=0)"),
                                         (swapped, 2, "frame 0: header carries frame number 1")):
            run = subprocess.run([*command, "--native", str(executable)], capture_output=True,
                                 text=True, timeout=120)
            if run.returncode != status or text not in run.stderr:
                raise SystemExit(f"compare_av.py --native {executable.name}: exit {run.returncode}, "
                                 f"{run.stderr.strip()!r}; expected {status} and {text!r}")
            print(f"compare_av.py --native {executable.name}: exit {status} - {run.stderr.strip()}")


def main():
    check_known_values()
    check_rejected(["--swap-frames", "2"], "Native: frame 2: header carries frame number 3")
    check_rejected(["--raster-tick-offset", "4:1"],
                   f"frame 4: raster tick {master_vblank_tick(4) + 1}, "
                   f"expected {master_vblank_tick(4)}")
    check_rejected(["--audio-tick-offset", "4:8"],
                   f"frame 4: PCM sample 0 tick {master_sample_tick(4, 0) + 8}")
    check_difference(["--flip-pixel", "3:5:7"],
                     FrameDifference(3, PixelDifference(5, 7, master_vblank_tick(3), pixel(5, 7, 3),
                                                        pixel(5, 7, 3) ^ 1), None))
    check_difference(["--bump-sample", "4:3167"],
                     FrameDifference(4, None, SampleDifference(
                         3167, master_sample_tick(4, 3167), tone(4 * TRACE_SAMPLES + 3167),
                         tone(4 * TRACE_SAMPLES + 3167) + 1)))
    check_command_line()
    print("The comparator is ready to receive Native frames.")


if __name__ == "__main__":
    main()
