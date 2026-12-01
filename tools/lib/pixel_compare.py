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
    pixels: int = 0
    samples: int = 0
    nonzero_pcm_frames: int = 0
    video_sha256: str = ""
    pcm_sha256: str = ""
    difference: FrameDifference | None = None


def compare(left, right):
    """Compare two opened traces; stop at the first frame that differs.

    A differing frame is reported with the first differing pixel and the first
    differing PCM sample in that frame, whichever of the two differ.
    """
    result = Result()
    video, pcm = hashlib.sha256(), hashlib.sha256()
    right_frames = iter(right)
    for frame, left_raster, left_pcm in left:
        _, right_raster, right_pcm = next(right_frames)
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


def compare_stored(master, right):
    """Check each right raster against the stored master; stop at the first difference."""
    result = Result()
    video = hashlib.sha256()
    for frame, raster, _ in right:
        if frame < master.first:  # before the recording: read and header-checked only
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


def run_stored(scenario, program, frames=None, store=STORE, directory=MASTERS):
    """Stored master on the left, the program under test on the right, raster only.

    The program runs from cold boot with the master's applied input events
    (--input FILE) and frames before the recording are read but not compared.
    The scenario file must still be the one the master was recorded from.
    """
    master = Master(scenario, directory, store)
    path = master.directory / f"{scenario}.yaml"
    if not path.exists() or hashlib.sha256(path.read_bytes()).hexdigest() != master.digests.scenario_sha256:
        raise MasterError(f"{path} changed since its master was recorded; "
                          f"run tools/master-record.py {scenario} --update")
    frames = master.end if frames is None else frames
    if not master.first < frames <= master.end:
        raise MasterError(f"Master {scenario} records frames {master.first}-{master.end - 1}; "
                          f"cannot compare {frames} frames from cold boot")
    with tempfile.TemporaryDirectory(prefix="pixel-diff-") as directory:
        inputs = Path(directory) / "inputs.txt"
        inputs.write_text(master.inputs_text())
        with ReimplTrace(program, frames, arguments=["--input", str(inputs)]) as right:
            return compare_stored(master, right), master


def run_live(program, frames, mame=MAME, rom_path=ROOT):
    """Unmodified MAME on the left, the program under test on the right, raster and PCM."""
    with MameTrace(mame, rom_path, frames) as left, ReimplTrace(program, frames) as right:
        return compare(left, right)


def peak_rss_kib():
    return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss  # KiB on Linux
