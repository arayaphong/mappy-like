"""Stream raster and PCM frames from a fresh MAME or reimpl process.

Both write MPNF version 2 records, all little-endian: a 40-byte header (magic
"MPNF", u32 version 2, u64 frame, u64 raster tick, u64 tick of PCM sample 0,
u32 sample rate, u32 samples in the frame), the 288 x 224 raster as
0xAARRGGBB (unrotated, row-major), and 3,168 signed 16-bit PCM samples of the
15XX stream at 192,000 Hz in units of 1/1,024. Ticks of 1,536,000 Hz count on
the MAME master's timeline, where tick 0 is the start of a VBlank: the raster
of frame n is captured at VBlank n, tick 25,344 (n + 1), and its samples run
from VBlank n - 1, tick 25,344 n. The reader checks every header field against
the frame's arrival order; it never shifts frames.

MAME runs tools/mame/trace.lua and is read through a FIFO the reader creates.
The program under test (reimpl) runs as `PROGRAM --headless N --trace-av` from
cold boot with every button released and writes the records to stdout.

Every reader exposes only the raster and PCM. Every buffer is allocated once,
so memory does not grow with the number of frames.
"""

import os
import select
import struct
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

RASTER_WIDTH = 288
RASTER_HEIGHT = 224
RASTER_BYTES = RASTER_WIDTH * RASTER_HEIGHT * 4  # 0xAARRGGBB, row-major
TRACE_HEADER = struct.Struct("<4sIQQQII")
TRACE_MAGIC = b"MPNF"
TRACE_VERSION = 2
TRACE_SAMPLE_RATE = 192_000  # the 15XX stream before mixing or resampling
TRACE_SAMPLES = 3_168  # 192,000 Hz x 16.5 ms
TRACE_BYTES = TRACE_HEADER.size + RASTER_BYTES + 2 * TRACE_SAMPLES

CLOCKS_PER_FRAME = 25_344  # 1,536,000 ticks per second, 16.5 ms per frame
TRACE_CLOCKS_PER_SAMPLE = CLOCKS_PER_FRAME // TRACE_SAMPLES  # 8 at 192,000 Hz


def master_vblank_tick(frame):
    """Tick 0 is the start of a VBlank, so VBlank n is at 25,344 (n + 1)."""
    return CLOCKS_PER_FRAME * (frame + 1)


def master_sample_tick(frame, sample):
    """192 kHz sample j of frame n, counted from VBlank n - 1."""
    return CLOCKS_PER_FRAME * frame + TRACE_CLOCKS_PER_SAMPLE * sample


class TraceError(Exception):
    """A trace was malformed, incomplete, too long, or its process failed."""


class _ProcessTrace:
    """One process started from cold boot with every button released.

    Use as a context manager. Iterating yields `(frame, raster, pcm)` for exactly
    `frames` frames; `raster` and `pcm` are reused between frames, so copy them
    to keep them. Call `finish()` after the last frame to check that the stream
    ends there and that the process exited normally. Leaving the context early
    stops the process.
    """

    raster_tick = staticmethod(master_vblank_tick)
    sample_tick = staticmethod(master_sample_tick)

    audio = True  # False: records carry no PCM (0 Hz, 0 samples)

    def _buffers(self):
        self.raster = bytearray(RASTER_BYTES)
        self.pcm = bytearray(2 * TRACE_SAMPLES if self.audio else 0)
        self._header = bytearray(TRACE_HEADER.size)

    first = 0  # frame number of the first record
    open_ended = False  # the stream may end cleanly before `frames` (a ceiling then)

    def __iter__(self):
        for frame in range(self.first, self.frames):
            if self.open_ended and not self._fill(self._header, frame, "header", may_end=True):
                self.frames = frame  # the producer stopped here
                return
            if not self.open_ended:
                self._fill(self._header, frame, "header")
            self._check_header(frame)
            self._fill(self.raster, frame, "raster")
            if self.pcm:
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
        expected = (TRACE_SAMPLE_RATE, TRACE_SAMPLES) if self.audio else (0, 0)
        if (rate, samples) != expected:
            raise TraceError(f"{where}: {samples} samples at {rate} Hz, expected "
                             f"{expected[1]} at {expected[0]} Hz")

    def _fill(self, buffer, frame, what, may_end=False):
        view = memoryview(buffer)
        filled = 0
        while filled < len(buffer):
            count = self._stream.readinto(view[filled:])
            if not count and may_end and filled == 0:
                return False
            if not count:
                raise TraceError(f"{self.name}: stream ended in {what} of frame {frame} "
                                 f"({filled} of {len(buffer)} bytes)"
                                 f"{self._status_note()}")
            filled += count
        return True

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


class ReimplTrace(_ProcessTrace):
    """Stream frames from `PROGRAM --headless N`:
    - `reimpl/mappy` runs with `--dump-frames` (raw upright 224x288 ARGB8888 portrait frames)
      and this test-tool adapter rotates them 90 deg CCW to MAME's 288x224 raster layout.
    - Stand-in programs (`master-replay.py` wrappers) run with `--trace-av` (MPNF v2 records).
    """

    def __init__(self, program, frames, name="reimpl", arguments=()):
        if frames < 1:
            raise ValueError("frames must be positive")
        self.name = name
        self.frames = frames
        prog_path = Path(program)
        self._upright_frames = prog_path.name == "mappy"
        flag = "--dump-frames" if self._upright_frames else "--trace-av"
        self.command = [str(prog_path), "--headless", str(frames), flag, *arguments]
        self._buffers()
        if self._upright_frames:
            self._upright_buf = bytearray(RASTER_BYTES)
        self._process = None
        self._stderr = None
        self._stream = None

    def __iter__(self):
        if not self._upright_frames:
            yield from super().__iter__()
            return
        from PIL import Image
        for frame in range(self.first, self.frames):
            self._fill(self._upright_buf, frame, "upright frame")
            img = Image.frombuffer("RGBA", (RASTER_HEIGHT, RASTER_WIDTH), self._upright_buf, "raw", "RGBA", 0, 1)
            rotated = img.transpose(Image.Transpose.ROTATE_90)
            self.raster[:] = rotated.tobytes()
            yield frame, self.raster, self.pcm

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


class MameTrace(_ProcessTrace):
    """MAME running tools/mame/trace.lua, read through a FIFO.

    Every run gets a new temporary directory for the FIFO and for MAME's home,
    cfg and nvram directories, so each run is a cold boot with default DIP
    settings: MAME writes cfg/mappy.cfg on exit even with -noreadconfig. MAME
    is stopped with SIGKILL, since it can ignore SIGTERM after a Lua error.
    `script_frames` overrides the frame count given to the script, to test
    traces that end early or run long. `first` skips writing earlier frames
    (MAPPY_FROM). `environment` passes the other MAPPY_* settings of
    trace.lua (inputs, situations, plan, stop). With `open_ended`, `frames`
    is a ceiling and the trace may end cleanly earlier, at a stop situation;
    `frames` then becomes the number of frames actually produced.
    """

    SCRIPT = ROOT / "tools" / "mame" / "trace.lua"
    START_TIMEOUT = 60  # seconds for MAME to start and open the FIFO

    def __init__(self, executable, rom_path, frames, name="MAME", arguments=(),
                 script_frames=None, script=None, first=0, environment=None,
                 open_ended=False, audio=True):
        if frames < 1 or not 0 <= first < frames:
            raise ValueError("frames must be positive and first within them")
        self.first = first
        self.open_ended = open_ended
        self.audio = audio
        self.environment = dict(environment or {})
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
                           MAPPY_TRACE=str(fifo), MAPPY_FROM=str(self.first),
                           MAPPY_AUDIO="1" if self.audio else "0",
                           **self.environment)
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
