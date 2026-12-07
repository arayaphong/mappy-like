"""Stored MAME master: per-frame raster digests in Git, images outside it.

For each scenario `NAME` (see tools/lib/play.py):

  tests/masters/NAME.yaml       what to run (in Git)
  tests/masters/NAME.sha256     what the MAME master showed (in Git)
  tests/masters/NAME.inputs     the button events that were applied (in Git;
                                scripted-play scenarios only)
  build/master/NAME/HASH.png    each distinct raster as a lossless PNG (not in Git)

The digest file holds the SHA-256 of every recorded frame's raster (288 x 224
0xAARRGGBB, little-endian, unrotated), written as ranges of consecutive frames
with the same raster, with frame numbers counted from cold boot. Its header
gives the MAME revision, the first recorded frame (`from`), the number of
frames, the SHA-256 of all rasters in order (`stream`), of the scenario file
(`scenario`) and of the applied input events (`inputs`). That is enough to tell
which frame differs without any image, and to refuse a scenario or input that
no longer matches the recording. The images come from the game's ROM, so they
stay on the test machine; tools/master-record.py regenerates them from MAME
and checks them against the digests. A PNG is named by the SHA-256 of the
raster it holds, and loading one checks that again.
"""

import hashlib
import struct
import zlib
from dataclasses import dataclass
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
class Digests:
    name: str
    mame: str            # tag and commit of the MAME master
    first: int           # first recorded frame, counted from cold boot
    stream_sha256: str   # SHA-256 of every recorded raster in frame order
    per_frame: list      # one hex digest per recorded frame
    scenario_sha256: str  # SHA-256 of tests/masters/NAME.yaml as recorded
    inputs_sha256: str    # SHA-256 of the applied input events (see play.events_text)

    @property
    def end(self):
        """One past the last recorded frame: the frames to run from cold boot."""
        return self.first + len(self.per_frame)

    def write(self, directory=MASTERS):
        lines = [DIGEST_HEADER.format(name=self.name), f"mame {self.mame}\n",
                 f"from {self.first}\n", f"frames {len(self.per_frame)}\n",
                 f"stream {self.stream_sha256}\n", f"scenario {self.scenario_sha256}\n",
                 f"inputs {self.inputs_sha256}\n"]
        count, start = len(self.per_frame), 0
        for index in range(1, count + 1):
            if index == count or self.per_frame[index] != self.per_frame[start]:
                a, b = self.first + start, self.first + index - 1
                lines.append(f"{a if a == b else f'{a}-{b}'} {self.per_frame[start]}\n")
                start = index
        (Path(directory) / f"{self.name}.sha256").write_text("".join(lines))


HEADER_FIELDS = ("mame", "from", "frames", "stream", "scenario", "inputs")


def load_digests(name, directory=MASTERS):
    path = Path(directory) / f"{name}.sha256"
    if not path.exists():
        raise MasterError(f"No master digests {path}; run tools/master-record.py {name}")
    fields, per_frame = {}, []
    for number, line in enumerate(path.read_text().splitlines(), 1):
        words = line.split("#", 1)[0].split()
        if not words:
            continue
        if words[0] in HEADER_FIELDS:
            fields[words[0]] = " ".join(words[1:])
            continue
        if "from" not in fields:
            raise MasterError(f"{path}:{number}: frame lines must follow the header")
        a, _, b = words[0].partition("-")
        try:
            a, b = int(a), int(b or a)
        except ValueError:
            raise MasterError(f"{path}:{number}: cannot read {line!r}") from None
        expected = int(fields["from"]) + len(per_frame)
        if a != expected or b < a or len(words) != 2 or len(words[1]) != 64:
            raise MasterError(f"{path}:{number}: expected frames from {expected}: {line!r}")
        per_frame.extend([words[1]] * (b - a + 1))
    missing = set(HEADER_FIELDS) - fields.keys()
    if missing:
        raise MasterError(f"{path}: missing {', '.join(sorted(missing))}; "
                          f"run tools/master-record.py {name} --update")
    if int(fields["frames"]) != len(per_frame):
        raise MasterError(f"{path}: lists {len(per_frame)} frames, header says {fields['frames']}")
    return Digests(name, fields["mame"], int(fields["from"]), fields["stream"], per_frame,
                   fields["scenario"], fields["inputs"])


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
    """A scenario's digests, inputs, and images when they have been generated."""

    def __init__(self, name, directory=MASTERS, store=STORE):
        self.digests = load_digests(name, directory)
        self.name = name
        self.directory = Path(directory)
        self.store = Path(store) / name

    @property
    def first(self):
        return self.digests.first

    @property
    def end(self):
        return self.digests.end

    @property
    def frames(self):
        """Frames to run from cold boot to cover the recording."""
        return self.digests.end

    def digest(self, frame):
        if not self.first <= frame < self.end:
            raise MasterError(f"Master {self.name} records frames {self.first}-{self.end - 1}, "
                              f"not {frame}")
        return self.digests.per_frame[frame - self.first]

    def inputs_path(self):
        return self.directory / f"{self.name}.inputs"

    def inputs_text(self):
        """The applied input events, checked against the digest file."""
        path = self.inputs_path()
        text = path.read_text() if path.exists() else ""
        if hashlib.sha256(text.encode()).hexdigest() != self.digests.inputs_sha256:
            raise MasterError(f"{path} does not match the inputs recorded with the master; "
                              f"run tools/master-record.py {self.name}")
        return text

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
