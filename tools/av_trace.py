"""Stream raster and PCM frames from a fresh Native or MAME process.

Version 2 traces (MPNF): MAME running `tools/mame/trace.lua` and Native running
`EXE --assets FILE --headless N --trace-av` write the same records, all
little-endian: a 40-byte header (magic "MPNF", u32 version 2, u64 frame, u64
raster tick, u64 tick of PCM sample 0, u32 sample rate, u32 samples in the
frame), the 288 x 224 raster as 0xAARRGGBB, and 3,168 signed 16-bit PCM samples
of the 15XX stream at 192,000 Hz in units of 1/1,024. Ticks of 1,536,000 Hz
count on the MAME master's timeline, where tick 0 is the start of a VBlank: the
raster of frame n is captured at VBlank n, tick 25,344 (n + 1), and its samples
run from VBlank n - 1, tick 25,344 n. The reader checks every header field
against the frame's arrival order; it never shifts frames. MAME is read
through a FIFO the reader creates, Native through its stdout.

Frame state: `mappy --headless N --trace-frame-state` writes, for each frame
and with no header, shared RAM, the VBlank raster and the frame's 48 kHz PCM in
host byte order, on the emulated board's own clock (power-on at tick 0, VBlank
f at 25,344 f + 21,504). It is Native's regression trace. The reader skips the
shared RAM and numbers frames by arrival.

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
# Frame-state trace: 48 kHz PCM on the emulated board's clock.
PCM_SAMPLES = 792
PCM_BYTES = PCM_SAMPLES * 2  # mono signed 16-bit
FRAME_BYTES = SHARED_RAM_BYTES + RASTER_BYTES + PCM_BYTES
# Version 2 trace (MAME master and Native --trace-av).
TRACE_HEADER = struct.Struct("<4sIQQQII")
TRACE_MAGIC = b"MPNF"
TRACE_VERSION = 2
TRACE_SAMPLE_RATE = 192_000  # the 15XX stream before mixing or resampling
TRACE_SAMPLES = 3_168  # 192,000 Hz x 16.5 ms
TRACE_BYTES = TRACE_HEADER.size + RASTER_BYTES + 2 * TRACE_SAMPLES

# Virtual clock at 1,536,000 ticks per second.
CLOCKS_PER_FRAME = 25_344
VBLANK_OFFSET = 21_504  # The emulated board's VBlank starts at line 224.
CLOCKS_PER_SAMPLE = CLOCKS_PER_FRAME // PCM_SAMPLES  # 32 at 48,000 Hz
TRACE_CLOCKS_PER_SAMPLE = CLOCKS_PER_FRAME // TRACE_SAMPLES  # 8 at 192,000 Hz


def vblank_tick(frame):
    """Frame-state trace: VBlank of frame f on the emulated board's clock."""
    return CLOCKS_PER_FRAME * frame + VBLANK_OFFSET


def sample_tick(frame, sample):
    """Frame-state trace: 48 kHz sample j of frame f on the emulated board's clock."""
    return CLOCKS_PER_FRAME * frame + CLOCKS_PER_SAMPLE * sample


def master_vblank_tick(frame):
    """Version 2: tick 0 is the start of a VBlank, so VBlank n is at 25,344 (n + 1)."""
    return CLOCKS_PER_FRAME * (frame + 1)


def master_sample_tick(frame, sample):
    """Version 2: 192 kHz sample j of frame n, counted from VBlank n - 1."""
    return CLOCKS_PER_FRAME * frame + TRACE_CLOCKS_PER_SAMPLE * sample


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


class _VersionTwo:
    """Reading and checking MPNF version 2 records, shared by MAME and Native."""

    raster_tick = staticmethod(master_vblank_tick)
    sample_tick = staticmethod(master_sample_tick)

    def _buffers(self):
        self.raster = bytearray(RASTER_BYTES)
        self.pcm = bytearray(2 * TRACE_SAMPLES)
        self._header = bytearray(TRACE_HEADER.size)

    def __iter__(self):
        for frame in range(self.frames):
            self._fill(self._header, frame, "header")
            self._check_header(frame)
            self._fill(self.raster, frame, "raster")
            self._fill(self.pcm, frame, "PCM")
            yield frame, self.raster, self.pcm

    def _check_header(self, frame):
        magic, version, number, raster_tick, audio_tick, rate, samples = \
            TRACE_HEADER.unpack(self._header)
        where = f"{self.name}: frame {frame}"
        if magic != TRACE_MAGIC:
            raise TraceError(f"{where}: header magic is {magic!r}, expected {TRACE_MAGIC!r}")
        if version != TRACE_VERSION:
            raise TraceError(f"{where}: trace version {version}, expected {TRACE_VERSION}")
        if number != frame:
            raise TraceError(f"{where}: header carries frame number {number}")
        if raster_tick != master_vblank_tick(frame):
            raise TraceError(f"{where}: raster tick {raster_tick}, "
                             f"expected {master_vblank_tick(frame)}")
        if audio_tick != master_sample_tick(frame, 0):
            raise TraceError(f"{where}: PCM sample 0 tick {audio_tick}, "
                             f"expected {master_sample_tick(frame, 0)}")
        if (rate, samples) != (TRACE_SAMPLE_RATE, TRACE_SAMPLES):
            raise TraceError(f"{where}: {samples} samples at {rate} Hz, expected "
                             f"{TRACE_SAMPLES} at {TRACE_SAMPLE_RATE} Hz")


class NativeTrace(_VersionTwo, _ProcessTrace):
    """`EXE --assets FILE --headless N --trace-av`: version 2 on stdout."""

    TRACE_OPTION = "--trace-av"

    def __init__(self, executable, assets, frames, name="Native", arguments=()):
        super().__init__(executable, assets, frames, name, arguments)
        self._buffers()


class MameTrace(_VersionTwo, _ProcessTrace):
    """MAME running tools/mame/trace.lua, read through a FIFO.

    Every run gets a new temporary directory for the FIFO and for MAME's home,
    cfg and nvram directories, so each run is a cold boot with default DIP
    settings: MAME writes cfg/mappy.cfg on exit even with -noreadconfig. MAME
    is stopped with SIGKILL, since it can ignore SIGTERM after a Lua error.
    `script_frames` overrides the frame count given to the script, to test
    traces that end early or run long.
    """

    SCRIPT = ROOT / "tools" / "mame" / "trace.lua"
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
        self._buffers()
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
