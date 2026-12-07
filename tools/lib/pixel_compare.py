"""Frame-by-frame raster and PCM comparison, used by tools/pixel-diff.py.

See tools/pixel-diff.py for the modes, the report and the exit status.
"""

import hashlib
import resource
import tempfile
from dataclasses import dataclass
from pathlib import Path

from av_trace import (RASTER_BYTES, RASTER_WIDTH, MameTrace, ReimplTrace, TraceError,
                      master_sample_tick, master_vblank_tick)
from master import MASTERS, STORE, Master, MasterError

ROOT = Path(__file__).resolve().parents[2]
MAME = ROOT / "third_party" / "mame" / "mappy"
SEARCH_CHUNK = 4096  # bytes; a multiple of the pixel and sample sizes


@dataclass(frozen=True)
class PixelDifference:
    x: int
    y: int
    vblank_tick: int
    left: int  # 0xAARRGGBB
    right: int

    def __str__(self):
        return (f"raster at (x={self.x}, y={self.y}), VBlank tick {self.vblank_tick}: "
                f"left=0x{self.left:08X}, right=0x{self.right:08X}")


@dataclass(frozen=True)
class SampleDifference:
    sample: int  # j, counted from zero within the frame
    tick: int
    left: int  # signed 16-bit PCM
    right: int

    def __str__(self):
        return (f"PCM sample j={self.sample}, tick {self.tick}: "
                f"left={self.left}, right={self.right}")


@dataclass(frozen=True)
class FrameDifference:
    frame: int
    pixel: PixelDifference | None
    sample: SampleDifference | None

    def __str__(self):
        parts = [str(part) for part in (self.pixel, self.sample) if part]
        return f"Frame {self.frame}: " + "; ".join(parts)


def first_difference(left, right, item_size):
    """Index of the first `item_size`-byte item that differs, or None."""
    left, right = memoryview(left), memoryview(right)
    for start in range(0, len(left), SEARCH_CHUNK):
        stop = start + SEARCH_CHUNK
        if left[start:stop] != right[start:stop]:
            offset = next(i for i in range(start, min(stop, len(left))) if left[i] != right[i])
            return offset // item_size
    return None


def pixel_difference(frame, left, right, tick=master_vblank_tick):
    index = first_difference(left, right, 4)
    if index is None:
        return None
    value = lambda raster: int.from_bytes(raster[4 * index:4 * index + 4], "little")
    y, x = divmod(index, RASTER_WIDTH)
    return PixelDifference(x, y, tick(frame), value(left), value(right))


def sample_difference(frame, left, right, tick=master_sample_tick):
    index = first_difference(left, right, 2)
    if index is None:
        return None
    value = lambda pcm: int.from_bytes(pcm[2 * index:2 * index + 2], "little", signed=True)
    return SampleDifference(index, tick(frame, index), value(left), value(right))


@dataclass(frozen=True)
class DigestDifference:
    """A stored-master frame differs, and its image is not on this machine."""
    frame: int
    left: str
    right: str
    scenario: str

    def __str__(self):
        return (f"Frame {self.frame}: raster SHA-256 left={self.left}, right={self.right} "
                f"(no master image to locate the pixel; run tools/master-record.py {self.scenario})")


@dataclass
class Result:
    frames: int = 0
    first_frame: int = 0
    last_frame: int = -1
    pixels: int = 0
    samples: int = 0
    nonzero_pcm_frames: int = 0
    video_sha256: str = ""
    pcm_sha256: str = ""
    difference: FrameDifference | None = None


def compare(left, right, first_frame=0, last_frame=None, master_start=0):
    """Compare two opened traces over master [first_frame, last_frame]; stop at the first difference.

    `master_start` aligns frame 0 of `right` with frame `master_start` of `left`.
    Frames outside [first_frame, last_frame] are still read and header-checked.
    A differing frame inside the window is reported with the first differing
    pixel and the first differing PCM sample in that frame.
    """
    result = Result(first_frame=first_frame,
                    last_frame=(left.frames - 1) if last_frame is None else last_frame)
    video, pcm = hashlib.sha256(), hashlib.sha256()
    right_frames = iter(right)
    for frame, left_raster, left_pcm in left:
        if frame < master_start:
            continue
        _, right_raster, right_pcm = next(right_frames)
        if frame < result.first_frame or frame > result.last_frame:
            continue
        if left_raster != right_raster or left_pcm != right_pcm:
            result.difference = FrameDifference(frame,
                                                pixel_difference(frame, left_raster, right_raster,
                                                                 left.raster_tick),
                                                sample_difference(frame, left_pcm, right_pcm,
                                                                  left.sample_tick))
            return result
        video.update(left_raster)
        pcm.update(left_pcm)
        result.frames += 1
        result.pixels += RASTER_BYTES // 4
        result.samples += len(left_pcm) // 2
        result.nonzero_pcm_frames += left_pcm.count(0) != len(left_pcm)
    left.finish()
    right.finish()
    result.video_sha256 = video.hexdigest()
    result.pcm_sha256 = pcm.hexdigest()
    return result


def compare_stored(master, right, first_frame=None, last_frame=None, master_start=0):
    """Check right rasters in master [first_frame, last_frame] against the stored master."""
    cmp_first = max(master.first, master_start) if first_frame is None else first_frame
    cmp_last = (master_start + right.frames - 1) if last_frame is None else last_frame
    result = Result(first_frame=cmp_first, last_frame=cmp_last)
    video = hashlib.sha256()
    for reimpl_frame, raster, _ in right:
        frame = master_start + reimpl_frame
        if frame < cmp_first or frame > cmp_last:  # outside window: read and header-checked only
            continue
        digest = hashlib.sha256(raster).hexdigest()
        if digest != master.digest(frame):
            stored = master.raster(frame)
            result.difference = (
                FrameDifference(frame, pixel_difference(frame, stored, raster, master_vblank_tick),
                                None) if stored is not None
                else DigestDifference(frame, master.digest(frame), digest, master.name))
            return result
        video.update(raster)
        result.frames += 1
        result.pixels += RASTER_BYTES // 4
    right.finish()
    result.video_sha256 = video.hexdigest()
    return result


def shift_inputs_text(text, master_start, scenario):
    """Shift input event frame numbers by `-master_start` for a program starting at `master_start`."""
    if master_start == 0 or not text:
        return text
    shifted = []
    for line in text.splitlines():
        parts = line.split()
        if not parts:
            continue
        ev_frame = int(parts[0])
        if ev_frame < master_start:
            raise MasterError(
                f"Scenario {scenario} applies input at frame {ev_frame}, "
                f"before --master-start {master_start}"
            )
        shifted.append(f"{ev_frame - master_start} {' '.join(parts[1:])}\n")
    return "".join(shifted)


def run_stored(scenario, program, frames=None, store=STORE, directory=MASTERS,
               first_frame=None, last_frame=None, master_start=0, program_args=(), input_file=None):
    """Stored master on the left, the program under test on the right, raster only.

    `master_start` aligns frame 0 of `program` with frame `master_start` of the
    master. Frames outside [first_frame, last_frame] are read and header-checked,
    never compared.
    """
    if master_start < 0:
        raise MasterError("--master-start must be non-negative")
    master = Master(scenario, directory, store)
    path = master.directory / f"{scenario}.yaml"
    if not path.exists() or hashlib.sha256(path.read_bytes()).hexdigest() != master.digests.scenario_sha256:
        raise MasterError(f"{path} changed since its master was recorded; "
                          f"run tools/master-record.py {scenario} --update")
    cmp_first = max(master.first, master_start) if first_frame is None else first_frame
    if frames is None:
        frames = (last_frame + 1) if last_frame is not None else master.end
    cmp_last = (frames - 1) if last_frame is None else last_frame
    if not master.first < frames <= master.end:
        raise MasterError(f"Master {scenario} records frames {master.first}-{master.end - 1}; "
                          f"cannot compare {frames} frames from cold boot")
    if master_start >= frames:
        raise MasterError(f"--master-start {master_start} must be less than end frame {frames}")
    if cmp_first < master_start:
        raise MasterError(f"Comparison range {cmp_first}..{cmp_last} starts before "
                          f"--master-start {master_start}")
    if not (master.first <= cmp_first <= cmp_last < frames):
        raise MasterError(f"Comparison range {cmp_first}..{cmp_last} must lie within "
                          f"recorded frames {master.first}..{frames - 1}")
    reimpl_frames = frames - master_start
    if input_file is not None:
        inputs_data = Path(input_file).read_text()  # already in the program's frame numbers
    else:
        inputs_data = shift_inputs_text(master.inputs_text(), master_start, scenario)
    with tempfile.TemporaryDirectory(prefix="pixel-diff-") as directory:
        inputs = Path(directory) / "inputs.txt"
        inputs.write_text(inputs_data)
        with ReimplTrace(program, reimpl_frames,
                         arguments=["--input", str(inputs), *program_args]) as right:
            return compare_stored(master, right, cmp_first, cmp_last, master_start), master


def run_live(program, frames=None, mame=MAME, rom_path=ROOT, first_frame=None, last_frame=None,
             master_start=0, program_args=()):
    """Unmodified MAME on the left, the program under test on the right, raster and PCM."""
    if master_start < 0:
        raise MasterError("--master-start must be non-negative")
    cmp_first = master_start if first_frame is None else first_frame
    if frames is None:
        frames = (last_frame + 1) if last_frame is not None else 7800
    cmp_last = (frames - 1) if last_frame is None else last_frame
    if frames < 1 or master_start >= frames:
        raise MasterError(f"--master-start {master_start} must be less than end frame {frames}")
    if cmp_first < master_start or not (0 <= cmp_first <= cmp_last < frames):
        raise MasterError(f"Comparison range {cmp_first}..{cmp_last} must lie within "
                          f"{master_start}..{frames - 1}")
    reimpl_frames = frames - master_start
    with MameTrace(mame, rom_path, frames) as left, \
            ReimplTrace(program, reimpl_frames, arguments=list(program_args)) as right:
        return compare(left, right, cmp_first, cmp_last, master_start)


def peak_rss_kib():
    return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss  # KiB on Linux
