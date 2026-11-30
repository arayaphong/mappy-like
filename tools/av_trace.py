"""Stream raster and PCM frames from a fresh Native or MAME process.

Frame state: `mappy --headless N --trace-frame-state` writes, for each frame and
with no header, shared RAM, the VBlank raster and the frame's PCM. The reader
skips the shared RAM and numbers frames by the order in which they arrive; the
ticks follow from the verified Native clock formula.

Native: `EXE --assets FILE --headless N --trace-av` writes, for each frame, a
32-byte header (magic "MPNF", u32 version, u64 frame, u64 raster tick, u64 tick
of PCM sample 0) and then the raster and PCM, all little-endian. The reader
checks that the frame number matches the arrival order and that both ticks are
the ones the shared clock gives for that frame (src/native/frame_output.hpp).

MAME: `tools/mame/trace.lua` runs inside a fresh MAME process and writes
MPNF version 2 records to a FIFO the reader creates. The 40-byte header adds the
sample rate and the number of samples in the frame (u32 each) to the version 1
fields. PCM is the 15XX stream at 192,000 Hz before MAME mixes or resamples
it, 3,168 signed 16-bit samples per frame in units of 1/1,024 (one internal
step: the sum over voices of waveform x volume). Ticks count from MAME's time
zero, which is the start of a VBlank, so VBlank n is at tick 25,344 (n + 1) and
the frame's samples run from VBlank n - 1; the reader checks the frame number,
both ticks, the rate and the sample count. MAME VBlank n pairs with Native frame n (checked in
task M2 of docs/mame-master-plan.md); the reader does not shift frames.

Every reader exposes only the raster and PCM. Every buffer is allocated once,
so memory does not grow with the number of frames.
"""

import os
import select

import struct
import subprocess
import sys
import tempfile
import time
from array import array
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

SHARED_RAM_BYTES = 1024
RASTER_WIDTH = 288
RASTER_HEIGHT = 224
RASTER_BYTES = RASTER_WIDTH * RASTER_HEIGHT * 4  # 0xAARRGGBB, row-major
PCM_SAMPLES = 792
PCM_BYTES = PCM_SAMPLES * 2  # mono signed 16-bit
FRAME_BYTES = SHARED_RAM_BYTES + RASTER_BYTES + PCM_BYTES
NATIVE_HEADER = struct.Struct("<4sIQQQ")  # magic, version, frame, raster tick, audio tick
NATIVE_MAGIC = b"MPNF"
NATIVE_VERSION = 1
NATIVE_FRAME_BYTES = NATIVE_HEADER.size + RASTER_BYTES + PCM_BYTES
# Version 2 adds the sample rate and the number of samples in the frame.
TRACE_V2_HEADER = struct.Struct("<4sIQQQII")
TRACE_V2_VERSION = 2
MAME_SAMPLE_RATE = 192_000  # the 15XX stream before MAME mixes or resamples it
MAME_SAMPLES = 3_168  # 192,000 Hz x 16.5 ms
MAME_CLOCKS_PER_SAMPLE = 8  # 1,536,000 / 192,000 ticks per 15XX sample

# Virtual clock at 1,536,000 ticks per second (src/native/machine.hpp).
CLOCKS_PER_FRAME = 25_344
VBLANK_OFFSET = 21_504  # The raster is captured at the start of VBlank.
CLOCKS_PER_SAMPLE = CLOCKS_PER_FRAME // PCM_SAMPLES  # 32 at 48,000 Hz


def vblank_tick(frame):
    return CLOCKS_PER_FRAME * frame + VBLANK_OFFSET


def sample_tick(frame, sample):
    return CLOCKS_PER_FRAME * frame + CLOCKS_PER_SAMPLE * sample


def mame_vblank_tick(frame):
    """MAME's time zero is the start of a VBlank, so its VBlank n ends frame n + 1."""
    return CLOCKS_PER_FRAME * (frame + 1)


def mame_sample_tick(frame, sample):
    """15XX sample j of MAME frame n, at 192,000 Hz from VBlank n - 1."""
    return CLOCKS_PER_FRAME * frame + MAME_CLOCKS_PER_SAMPLE * sample


class TraceError(Exception):
    """A trace was malformed, incomplete, too long, or its process failed."""


def _little_endian(buffer, typecode, size):
    """The frame-state trace is in host byte order; references are little-endian."""
    if sys.byteorder == "little":
        return
    words = array(typecode)
    if words.itemsize != size:
        raise TraceError(f"No {size}-byte array type for byte-order conversion")
    words.frombytes(buffer)
    words.byteswap()
    buffer[:] = words.tobytes()


class _ProcessTrace:
    """One process started from cold boot with every button released.

    Use as a context manager. Iterating yields `(frame, raster, pcm)` for exactly
    `frames` frames; `raster` and `pcm` are reused between frames, so copy them
    to keep them. Call `finish()` after the last frame to check that the stream
    ends there and that the process exited normally. Leaving the context early
    stops the process.
    """

    TRACE_OPTION = None
    raster_tick = staticmethod(vblank_tick)
    sample_tick = staticmethod(sample_tick)

    def __init__(self, executable, assets, frames, name, arguments=()):
        if frames < 1:
            raise ValueError("frames must be positive")
        self.name = name
        self.frames = frames
        self.command = [str(Path(executable)), "--assets", str(Path(assets)),
                        "--headless", str(frames), self.TRACE_OPTION, *arguments]
        self.raster = bytearray(RASTER_BYTES)
        self.pcm = bytearray(PCM_BYTES)
        self._process = None
        self._stderr = None
        self._stream = None

    def __enter__(self):
        # stderr goes to a file so a chatty process can never block on a full pipe.
        self._stderr = tempfile.TemporaryFile()
        try:
            self._process = subprocess.Popen(self.command, stdin=subprocess.DEVNULL,
                                             stdout=subprocess.PIPE, stderr=self._stderr)
        except BaseException:
            self._stderr.close()
            raise
        self._stream = self._process.stdout
        return self

    def __exit__(self, *_):
        # Stopping a process after a difference must not change the result.
        try:
            if self._process.poll() is None:
                self._process.kill()
            self._stream.close()
            self._process.wait()
        finally:
            self._stderr.close()

    def _fill(self, buffer, frame, what):
        view = memoryview(buffer)
        filled = 0
        while filled < len(buffer):
            count = self._stream.readinto(view[filled:])
            if not count:
                raise TraceError(f"{self.name}: stream ended in {what} of frame {frame} "
                                 f"({filled} of {len(buffer)} bytes)"
                                 f"{self._status_note()}")
            filled += count

    def finish(self):
        if self._stream.read(1):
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


class FrameStateTrace(_ProcessTrace):
    """`mappy --trace-frame-state`: shared RAM, raster and PCM in host byte order."""

    TRACE_OPTION = "--trace-frame-state"

    def __init__(self, executable, assets, frames, name="Native", arguments=()):
        super().__init__(executable, assets, frames, name, arguments)
        self._ram = bytearray(SHARED_RAM_BYTES)

    def __iter__(self):
        for frame in range(self.frames):
            self._fill(self._ram, frame, "shared RAM")
            self._fill(self.raster, frame, "raster")
            self._fill(self.pcm, frame, "PCM")
            _little_endian(self.raster, "I", 4)
            _little_endian(self.pcm, "h", 2)
            yield frame, self.raster, self.pcm


class NativeTrace(_ProcessTrace):
    """`--trace-av`: a checked header, then raster and PCM, all little-endian."""

    TRACE_OPTION = "--trace-av"

    def __init__(self, executable, assets, frames, name="Native", arguments=()):
        super().__init__(executable, assets, frames, name, arguments)
        self._header = bytearray(NATIVE_HEADER.size)

    def __iter__(self):
        for frame in range(self.frames):
            self._fill(self._header, frame, "header")
            self._check_header(frame)
            self._fill(self.raster, frame, "raster")
            self._fill(self.pcm, frame, "PCM")
            yield frame, self.raster, self.pcm

    def _check_header(self, frame):
        magic, version, number, raster_tick, audio_tick = NATIVE_HEADER.unpack(self._header)
        where = f"{self.name}: frame {frame}"
        if magic != NATIVE_MAGIC:
            raise TraceError(f"{where}: header magic is {magic!r}, expected {NATIVE_MAGIC!r}")
        if version != NATIVE_VERSION:
            raise TraceError(f"{where}: trace version {version}, expected {NATIVE_VERSION}")
        if number != frame:
            raise TraceError(f"{where}: header carries frame number {number}")
        if raster_tick != vblank_tick(frame):
            raise TraceError(f"{where}: raster tick {raster_tick}, expected {vblank_tick(frame)}")
        if audio_tick != sample_tick(frame, 0):
            raise TraceError(f"{where}: PCM sample 0 tick {audio_tick}, "
                             f"expected {sample_tick(frame, 0)}")


class MameTrace(_ProcessTrace):
    """MAME running tools/mame/trace.lua, read through a FIFO.

    Every run gets a new temporary directory for the FIFO and for MAME's home,
    cfg and nvram directories, so each run is a cold boot with default DIP
    settings: MAME writes cfg/mappy.cfg on exit even with -noreadconfig. MAME
    is stopped with SIGKILL, since it can ignore SIGTERM after a Lua error.
    `script_frames` overrides the frame count given to the script, to test
    traces that end early or run long.
    """

    SCRIPT = ROOT / "tools" / "mame" / "trace.lua"
    SAMPLE_RATE = MAME_SAMPLE_RATE
    SAMPLES = MAME_SAMPLES
    raster_tick = staticmethod(mame_vblank_tick)
    sample_tick = staticmethod(mame_sample_tick)
    START_TIMEOUT = 60  # seconds for MAME to start and open the FIFO

    def __init__(self, executable, rom_path, frames, name="MAME", arguments=(),
                 script_frames=None, script=None):
        if frames < 1:
            raise ValueError("frames must be positive")
        self.name = name
        self.frames = frames
        self.executable = Path(executable).resolve()
        self.rom_path = Path(rom_path).resolve()
        self.script = Path(script or self.SCRIPT).resolve()
        self.script_frames = frames if script_frames is None else script_frames
        self.arguments = list(arguments)
        self.raster = bytearray(RASTER_BYTES)
        self.pcm = bytearray(2 * self.SAMPLES)
        self._header = bytearray(TRACE_V2_HEADER.size)
        self._directory = None
        self._process = None
        self._stderr = None
        self._stream = None

    def __enter__(self):
        self._directory = tempfile.TemporaryDirectory(prefix="mame-trace-")
        try:
            self._start(Path(self._directory.name))
        except BaseException:
            self.__exit__()
            raise
        return self

    def _start(self, directory):
        fifo = directory / "trace.fifo"
        os.mkfifo(fifo)
        self.command = [str(self.executable), "mappy", "-rompath", str(self.rom_path),
                        "-video", "none", "-sound", "none", "-nothrottle",
                        "-skip_gameinfo", "-noreadconfig", "-homepath", str(directory),
                        "-cfg_directory", str(directory / "cfg"),
                        "-nvram_directory", str(directory / "nvram"),
                        "-snapshot_directory", str(directory / "snap"),
                        "-state_directory", str(directory / "sta"),
                        "-autoboot_script", str(self.script), *self.arguments]
        environment = dict(os.environ, MAPPY_FRAMES=str(self.script_frames),
                           MAPPY_TRACE=str(fifo))
        # Opening for reading without O_NONBLOCK would wait forever if MAME never
        # opened the FIFO, so wait for data or for MAME to end.
        descriptor = os.open(fifo, os.O_RDONLY | os.O_NONBLOCK)
        self._stream = open(descriptor, "rb", buffering=0)
        self._stderr = tempfile.TemporaryFile()
        self._process = subprocess.Popen(self.command, cwd=directory, env=environment,
                                         stdin=subprocess.DEVNULL, stdout=self._stderr,
                                         stderr=self._stderr)
        poller = select.poll()
        poller.register(descriptor, select.POLLIN | select.POLLHUP)
        deadline = time.monotonic() + self.START_TIMEOUT
        while not poller.poll(100):
            if self._process.poll() is not None:
                raise TraceError(f"{self.name}: MAME ended before writing a frame"
                                 f"{self._status_note()}")
            if time.monotonic() > deadline:
                raise TraceError(f"{self.name}: no data within {self.START_TIMEOUT} s"
                                 f"{self._status_note()}")
        os.set_blocking(descriptor, True)

    def __exit__(self, *_):
        try:
            if self._process is not None:
                if self._process.poll() is None:
                    self._process.kill()
                self._process.wait()
        finally:
            for item in (self._stream, self._stderr):
                if item is not None:
                    item.close()
            if self._directory is not None:
                self._directory.cleanup()

    def __iter__(self):
        for frame in range(self.frames):
            self._fill(self._header, frame, "header")
            self._check_header(frame)
            self._fill(self.raster, frame, "raster")
            if self.pcm:
                self._fill(self.pcm, frame, "PCM")
            yield frame, self.raster, self.pcm

    def _check_header(self, frame):
        magic, version, number, raster_tick, audio_tick, rate, samples = \
            TRACE_V2_HEADER.unpack(self._header)
        where = f"{self.name}: frame {frame}"
        if magic != NATIVE_MAGIC:
            raise TraceError(f"{where}: header magic is {magic!r}, expected {NATIVE_MAGIC!r}")
        if version != TRACE_V2_VERSION:
            raise TraceError(f"{where}: trace version {version}, expected {TRACE_V2_VERSION}")
        if number != frame:
            raise TraceError(f"{where}: header carries frame number {number}")
        if raster_tick != mame_vblank_tick(frame):
            raise TraceError(f"{where}: raster tick {raster_tick}, "
                             f"expected {mame_vblank_tick(frame)}")
        if audio_tick != CLOCKS_PER_FRAME * frame:
            raise TraceError(f"{where}: PCM sample 0 tick {audio_tick}, "
                             f"expected {CLOCKS_PER_FRAME * frame}")
        if (rate, samples) != (self.SAMPLE_RATE, self.SAMPLES):
            raise TraceError(f"{where}: {samples} samples at {rate} Hz, expected "
                             f"{self.SAMPLES} at {self.SAMPLE_RATE} Hz")
