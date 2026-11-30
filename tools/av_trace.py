"""Stream raster and PCM frames from a fresh Legacy process.

`mappy --headless N --trace-frame-state` writes, for each frame and with no
header, shared RAM, the VBlank raster and the frame's PCM. The reader skips the
shared RAM and exposes only the raster and PCM, numbered by the order in which
frames arrive. Every buffer is allocated once, so memory does not grow with the
number of frames.
"""

import subprocess
import sys
import tempfile
from array import array
from pathlib import Path

SHARED_RAM_BYTES = 1024
RASTER_WIDTH = 288
RASTER_HEIGHT = 224
RASTER_BYTES = RASTER_WIDTH * RASTER_HEIGHT * 4  # 0xAARRGGBB, row-major
PCM_SAMPLES = 792
PCM_BYTES = PCM_SAMPLES * 2  # mono signed 16-bit
FRAME_BYTES = SHARED_RAM_BYTES + RASTER_BYTES + PCM_BYTES

# Virtual clock at 1,536,000 ticks per second (src/legacy/machine.hpp).
CLOCKS_PER_FRAME = 25_344
VBLANK_OFFSET = 21_504  # The raster is captured at the start of VBlank.
CLOCKS_PER_SAMPLE = CLOCKS_PER_FRAME // PCM_SAMPLES  # 32 at 48,000 Hz


def vblank_tick(frame):
    return CLOCKS_PER_FRAME * frame + VBLANK_OFFSET


def sample_tick(frame, sample):
    return CLOCKS_PER_FRAME * frame + CLOCKS_PER_SAMPLE * sample


class TraceError(Exception):
    """A trace was malformed, incomplete, too long, or its process failed."""


def _little_endian(buffer, typecode, size):
    """Legacy writes host byte order; references are stored little-endian."""
    if sys.byteorder == "little":
        return
    words = array(typecode)
    if words.itemsize != size:
        raise TraceError(f"No {size}-byte array type for byte-order conversion")
    words.frombytes(buffer)
    words.byteswap()
    buffer[:] = words.tobytes()


class LegacyTrace:
    """One Legacy process started from cold boot with every button released.

    Use as a context manager. Iterating yields `(frame, raster, pcm)` for exactly
    `frames` frames; `raster` and `pcm` are reused between frames, so copy them
    to keep them. Call `finish()` after the last frame to check that the stream
    ends there and that the process exited normally. Leaving the context early
    stops the process.
    """

    def __init__(self, executable, assets, frames, name="Legacy"):
        if frames < 1:
            raise ValueError("frames must be positive")
        self.name = name
        self.frames = frames
        self.command = [str(Path(executable)), "--assets", str(Path(assets)),
                        "--headless", str(frames), "--trace-frame-state"]
        self._ram = bytearray(SHARED_RAM_BYTES)
        self.raster = bytearray(RASTER_BYTES)
        self.pcm = bytearray(PCM_BYTES)
        self._process = None
        self._stderr = None

    def __enter__(self):
        # stderr goes to a file so a chatty process can never block on a full pipe.
        self._stderr = tempfile.TemporaryFile()
        try:
            self._process = subprocess.Popen(self.command, stdin=subprocess.DEVNULL,
                                             stdout=subprocess.PIPE, stderr=self._stderr)
        except BaseException:
            self._stderr.close()
            raise
        return self

    def __exit__(self, *_):
        # Stopping a process after a difference must not change the result.
        try:
            if self._process.poll() is None:
                self._process.kill()
            self._process.stdout.close()
            self._process.wait()
        finally:
            self._stderr.close()

    def _fill(self, buffer, frame, what):
        view = memoryview(buffer)
        filled = 0
        while filled < len(buffer):
            count = self._process.stdout.readinto(view[filled:])
            if not count:
                raise TraceError(f"{self.name}: stream ended in {what} of frame {frame} "
                                 f"({filled} of {len(buffer)} bytes)"
                                 f"{self._status_note()}")
            filled += count

    def __iter__(self):
        for frame in range(self.frames):
            self._fill(self._ram, frame, "shared RAM")
            self._fill(self.raster, frame, "raster")
            self._fill(self.pcm, frame, "PCM")
            _little_endian(self.raster, "I", 4)
            _little_endian(self.pcm, "h", 2)
            yield frame, self.raster, self.pcm

    def finish(self):
        if self._process.stdout.read(1):
            raise TraceError(f"{self.name}: data continues after frame {self.frames - 1}")
        status = self._process.wait()
        if status:
            raise TraceError(f"{self.name}: process exited with status {status}"
                             f"{self._status_note(with_status=False)}")

    def _status_note(self, with_status=True):
        try:  # The stream has ended, so the process is normally exiting.
            status = self._process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            status = None
        self._stderr.seek(0)
        message = self._stderr.read(4096).decode(errors="replace").strip()
        note = "" if status is None or not with_status else f"; exit status {status}"
        return f"{note}; stderr: {message}" if message else note
