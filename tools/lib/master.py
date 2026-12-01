"""Stored MAME master: per-frame raster digests in Git, images outside it.

A scenario is a cold boot run for a number of frames with a set of inputs.
For each scenario `NAME`:

  tests/masters/NAME.scenario   what to run (in Git)
  tests/masters/NAME.sha256     what the MAME master showed (in Git)
  build/master/NAME/HASH.png    each distinct raster as a lossless PNG (not in Git)

The digest file holds the SHA-256 of every frame's raster (288 x 224
0xAARRGGBB, little-endian, unrotated), written as ranges of consecutive frames
with the same raster. That is enough to tell which frame differs without any
image. The images come from the game's ROM, so they stay on the test machine;
tools/master-record.py regenerates them from MAME and checks them against the
digests. A PNG is named by the SHA-256 of the raster it holds, and loading one
checks that again.

Scenario file: `frames N` and, later, input events. Lines starting with # are
comments.
"""

import hashlib
import struct
import zlib
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MASTERS = ROOT / "tests" / "masters"
STORE = ROOT / "build" / "master"
WIDTH, HEIGHT = 288, 224
RASTER_BYTES = WIDTH * HEIGHT * 4
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
DIGEST_HEADER = ("# Raster SHA-256 of each frame from the MAME master (288 x 224 0xAARRGGBB,\n"
                 "# little-endian, unrotated). Regenerate with: python3 tools/master-record.py {name}\n")


class MasterError(Exception):
    """A scenario, digest file or stored image is missing or inconsistent."""


@dataclass
class Scenario:
    name: str
    frames: int
    inputs: list = field(default_factory=list)


def load_scenario(name, directory=MASTERS):
    path = Path(directory) / f"{name}.scenario"
    if not path.exists():
        raise MasterError(f"No scenario {path}")
    frames, inputs = None, []
    for number, line in enumerate(path.read_text().splitlines(), 1):
        words = line.split("#", 1)[0].split()
        if not words:
            continue
        if words[0] == "frames" and len(words) == 2 and words[1].isdigit() and int(words[1]) > 0:
            frames = int(words[1])
        else:
            inputs.append((number, line.strip()))
    if frames is None:
        raise MasterError(f"{path}: needs a line 'frames N'")
    return Scenario(name, frames, inputs)


@dataclass
class Digests:
    name: str
    mame: str            # tag and commit of the MAME master
    frames: int
    stream_sha256: str   # SHA-256 of every raster in frame order
    per_frame: list      # one hex digest per frame

    def write(self, directory=MASTERS):
        lines = [DIGEST_HEADER.format(name=self.name), f"mame {self.mame}\n",
                 f"frames {self.frames}\n", f"stream {self.stream_sha256}\n"]
        start = 0
        for frame in range(1, self.frames + 1):
            if frame == self.frames or self.per_frame[frame] != self.per_frame[start]:
                span = f"{start}" if frame - 1 == start else f"{start}-{frame - 1}"
                lines.append(f"{span} {self.per_frame[start]}\n")
                start = frame
        (Path(directory) / f"{self.name}.sha256").write_text("".join(lines))


def load_digests(name, directory=MASTERS):
    path = Path(directory) / f"{name}.sha256"
    if not path.exists():
        raise MasterError(f"No master digests {path}; run tools/master-record.py {name}")
    fields, per_frame = {}, []
    for number, line in enumerate(path.read_text().splitlines(), 1):
        words = line.split("#", 1)[0].split()
        if not words:
            continue
        if words[0] in ("mame", "frames", "stream"):
            fields[words[0]] = " ".join(words[1:])
            continue
        first, _, last = words[0].partition("-")
        try:
            first, last = int(first), int(last or first)
        except ValueError:
            raise MasterError(f"{path}:{number}: cannot read {line!r}") from None
        if first != len(per_frame) or last < first or len(words) != 2 or len(words[1]) != 64:
            raise MasterError(f"{path}:{number}: expected frames from {len(per_frame)}: {line!r}")
        per_frame.extend([words[1]] * (last - first + 1))
    missing = {"mame", "frames", "stream"} - fields.keys()
    if missing:
        raise MasterError(f"{path}: missing {', '.join(sorted(missing))}")
    if int(fields["frames"]) != len(per_frame):
        raise MasterError(f"{path}: lists {len(per_frame)} frames, header says {fields['frames']}")
    return Digests(name, fields["mame"], len(per_frame), fields["stream"], per_frame)


def mame_revision():
    tag, commit = (ROOT / "third_party" / "mame.revision").read_text().split()[:2]
    return f"{tag} {commit}"


# --- PNG: 8-bit RGBA, no interlace, filter 0 on every row ------------------------------

def _chunk(kind, data):
    return (struct.pack(">I", len(data)) + kind + data +
            struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF))


def write_png(path, raster):
    """Store a 0xAARRGGBB little-endian raster (B, G, R, A in memory) as RGBA."""
    if len(raster) != RASTER_BYTES:
        raise ValueError("raster must be 288 x 224 x 4 bytes")
    rgba = bytearray(RASTER_BYTES)
    rgba[0::4], rgba[1::4], rgba[2::4], rgba[3::4] = (raster[2::4], raster[1::4],
                                                      raster[0::4], raster[3::4])
    stride = WIDTH * 4
    rows = b"".join(b"\x00" + rgba[y * stride:(y + 1) * stride] for y in range(HEIGHT))
    header = struct.pack(">IIBBBBB", WIDTH, HEIGHT, 8, 6, 0, 0, 0)
    data = (PNG_SIGNATURE + _chunk(b"IHDR", header) + _chunk(b"IDAT", zlib.compress(rows, 9)) +
            _chunk(b"IEND", b""))
    temporary = Path(path).with_suffix(".tmp")
    temporary.write_bytes(data)
    temporary.replace(path)


def read_png(path):
    """Read a PNG written by write_png back into a 0xAARRGGBB little-endian raster."""
    data = Path(path).read_bytes()
    if not data.startswith(PNG_SIGNATURE):
        raise MasterError(f"{path}: not a PNG")
    position, header, compressed = len(PNG_SIGNATURE), None, []
    while position < len(data):
        length, kind = struct.unpack_from(">I4s", data, position)
        body = data[position + 8:position + 8 + length]
        crc = struct.unpack_from(">I", data, position + 8 + length)[0]
        if zlib.crc32(kind + body) & 0xFFFFFFFF != crc:
            raise MasterError(f"{path}: bad CRC in {kind.decode(errors='replace')} chunk")
        if kind == b"IHDR":
            header = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            compressed.append(body)
        elif kind == b"IEND":
            break
        position += 12 + length
    if header != (WIDTH, HEIGHT, 8, 6, 0, 0, 0):
        raise MasterError(f"{path}: expected a 288 x 224 RGBA PNG, got header {header}")
    rows = zlib.decompress(b"".join(compressed))
    stride = WIDTH * 4
    if len(rows) != HEIGHT * (stride + 1) or any(rows[y * (stride + 1)] for y in range(HEIGHT)):
        raise MasterError(f"{path}: rows must all use filter 0")
    rgba = b"".join(rows[y * (stride + 1) + 1:(y + 1) * (stride + 1)] for y in range(HEIGHT))
    raster = bytearray(RASTER_BYTES)
    raster[0::4], raster[1::4], raster[2::4], raster[3::4] = (rgba[2::4], rgba[1::4],
                                                              rgba[0::4], rgba[3::4])
    return raster


class Master:
    """A scenario's digests, and its images when they have been generated."""

    def __init__(self, name, directory=MASTERS, store=STORE):
        self.digests = load_digests(name, directory)
        self.name = name
        self.store = Path(store) / name

    @property
    def frames(self):
        return self.digests.frames

    def digest(self, frame):
        return self.digests.per_frame[frame]

    def image_path(self, frame):
        return self.store / f"{self.digest(frame)}.png"

    def raster(self, frame):
        """The stored raster of `frame`, or None when the images were not generated."""
        path = self.image_path(frame)
        if not path.exists():
            return None
        raster = read_png(path)
        if hashlib.sha256(raster).hexdigest() != self.digest(frame):
            raise MasterError(f"{path}: image does not match its digest; "
                              f"run tools/master-record.py {self.name}")
        return raster
