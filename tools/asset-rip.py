#!/usr/bin/env python3
"""asset-rip: extract upright graphics, palette, waveforms and keyframe boot-sprite steps.

    python3 tools/asset-rip.py              extract to assets/ and check digests
    python3 tools/asset-rip.py --update     extract and record digests in tests/masters/assets.sha256

Active runtime assets for `reimpl/` are written to grouped folders in `assets/` (only the font and TSVs are tracked):
  sprites/mappy.png          320 x 16 RGBA full Mappy animation sheet (20 frames of 16x16)
  sprites/microwave.png      48 x 32 RGBA microwave wave ($32 over $33) in its 3 colours
  sprites/goro.png           208 x 16 RGBA full Goro (boss cat) sheet (13 frames of 16x16, 10-12 the item bonus)
  sprites/meowky.png         128 x 16 RGBA full Meowky animation sheet (8 frames of 16x16)
  sprites/items.png           80 x 16 RGBA 5 collectible items (Radio, TV, Computer, Painting, Safe; 16x16 each)
  sprites/item_scores.png     80 x 16 RGBA 5 item score popups (100, 200, 300, 400, 500; 16x16 each)
  sprites/bell.png            48 x 16 RGBA rounds 8-10 bell (2 swing pictures) and the 1000 sign of a Goro it hits
  sprites/multipliers.png    240 x 16 RGBA multiplier badges x2..x6 across 3 color palettes (15 frames of 16x16)
  ui/mappy_logo.png          176 x 48 RGBA full assembled MAPPY title logo (opaque black curtain)
  ui/namco_logo.png           56 x  8 RGBA full assembled red NAMCO mark (transparent background)
  ui/round_rose.png            8 x 16 RGBA bottom-right Round 1 rose flag ($E068 tiles $21/$22)
  ui/life_badge.png           16 x 16 RGBA bottom-left MP reserve life shield ($D0AB tiles $FC..$FF)
  ui/game_over.png            32 x 16 RGBA fixed GAME OVER banner ($37/$35 pal 0)
  house/roof.png             480 x 40 RGBA full foreground mansion roof (shared across rounds)
  house/roof_bell_*.png      480 x 40 RGBA rounds 8-10 roof with the bell tower (blue, red, green)
  house/roof_twin_*.png      480 x 40 RGBA rounds 12-14 roof with two towers (blue, red, green)
  house/roof_twin_*_top.png  480 x  8 RGBA the row above it (uy 16..24): the tips of its towers
  house/extra_tiles.png       64 x 8 RGBA trampoline posts above the ground floor and wall-edge tiles (8 frames)
  house/trap_floor.png        88 x 8 RGBA rounds 12-14 trap floor (8 blink colours, redraw colour, closed, hole)
  house/top5_roof.png        216 x 40 RGBA compact blue TOP 5 mansion roof (ROM $D524/$D9FB, group 4)
  house/credit_roof.png      216 x 40 RGBA compact red PUSH START mansion roof (ROM $D524/$D9FB, group 5)
  house/walls.png             16 x 208 RGBA outer left & right walls strip (2 frames of 8x208)
  house/beam.png              40 x  8 RGBA wood beam strip (5 frames of 8x8: left, mid, notch, right, power)
  house/foundation.png       384 x 16 RGBA tiled brick foundation strip (crop width to fit room)
  house/foundation_caps.png   16 x 16 RGBA brick foundation endcaps (2 frames of 8x16: left, right)
  house/door_normal.png       96 x 48 RGBA normal wooden door (row 0 opens right, row 1 opens left)
  house/door_power.png        40 x 48 RGBA power/microwave door (row 0 opens left, row 1 opens right)
  house/door_power_open.png   72 x 384 RGBA open cyan power door, a pair of rows per palette 0..7
                             (row 2p opens left, row 2p+1 opens right; the leaf in group 16+p)
  fonts/mappy.ttf            TrueType 8x8 pixel-outline font extracted from monochrome glyphs in mp1_5.3b
  data/boot_sprite_test.tsv  keyframe sprite placements (STEP hold_sec + SPRITE in [0..1] screen coords)
                             for the boot sprite-test stretch, verified bit-for-bit against master
  data/demo_play_inputs.tsv relative timed input steps (seconds) for Round 1 demo-play
                             extracted from mpx_3.1d table $A88E-$A8F5 (entries 1..51)
  data/demo_cat_decisions.tsv every Meowky/Goro direction decision in the full-house demo,
                             recorded from unmodified MAME by tools/cat-choices.py --demo-trace

Unused raw hardware reference dumps stay outside Git in `tmp/` at the project root:
  sprites.png            2048 x 256 RGBA raw upright sprite reference (128 sprites x 16 palettes)
  tiles.png              2048 x 512 RGBA raw upright tile reference (256 tiles x 64 color groups)
  palette.json           32 master RGB colors and character/sprite color lookup tables
  waveforms.wav          8 x 32-step wavetable reference from sound PROM mp1-3.3m

Sprites and tiles are rotated 90 degrees clockwise (ROTATE_270) from the raw
288x224 arcade raster so Mappy stands upright on a standard 224x288 portrait
screen. Digests are checked against `tests/masters/assets.sha256`; a PNG's
digest covers its decoded pixels, not its compressed bytes.
"""

import argparse
import array
import hashlib
import json
import os
import struct
import subprocess
import sys
import tempfile
import wave
import zipfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))

from master import MASTERS, Master, MasterError, mame_revision  # noqa: E402

MAME = ROOT / "third_party" / "mame" / "mappy"
ASSETS_DIR = ROOT / "assets"
TMP_DIR = ROOT / "tmp"
DIGESTS_PATH = MASTERS / "assets.sha256"
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"

SCREEN_W = 224  # upright portrait width in pixels
SCREEN_H = 288  # upright portrait height in pixels
FRAME_SEC = 0.0165  # 25,344 ticks / 1,536,000 Hz = exact 16.5 ms per VBlank

EXPECTED_ROMS = {
    "mpx_3.1d": (0x2000, 0x52E6C708),
    "mp1_2.1c": (0x2000, 0xA958A61C),
    "mpx_1.1b": (0x2000, 0x203766D4),
    "mp1_4.1k": (0x2000, 0x8182DD5B),
    "mp1_5.3b": (0x1000, 0x16498B9F),
    "mp1_6.3m": (0x2000, 0xF2D9647A),
    "mp1_7.3n": (0x2000, 0x757CF2B6),
    "mp1-5.5b": (0x0020, 0x56531268),
    "mp1-6.4c": (0x0100, 0x50765082),
    "mp1-7.5k": (0x0100, 0x5396BD78),
    "mp1-3.3m": (0x0100, 0x16A9166A),
}

BOOT_SPRITE_FIRST = 410
BOOT_SPRITE_LAST = 746
HOWTO_HOUSE_FRAME = 1975


class AssetError(Exception):
    """Raised when ROM verification, asset decoding, or MAME trace fails."""


def read_romset(zip_path):
    if not Path(zip_path).exists():
        raise AssetError(f"ROM archive not found: {zip_path}")
    roms = {}
    with zipfile.ZipFile(zip_path, "r") as archive:
        names = {Path(info.filename).name: info for info in archive.infolist()}
        for name, (size, crc) in EXPECTED_ROMS.items():
            if name not in names:
                raise AssetError(f"{zip_path}: missing ROM file {name}")
            data = archive.read(names[name])
            actual_crc = zlib.crc32(data) & 0xFFFFFFFF
            if len(data) != size or actual_crc != crc:
                raise AssetError(
                    f"{zip_path}:{name}: expected {size} bytes CRC {crc:08x}, "
                    f"got {len(data)} bytes CRC {actual_crc:08x}"
                )
            roms[name] = data
    return roms


def compute_resistor_weights(networks):
    """Match MAME's compute_resistor_weights(0, 255, -1.0, ...) in video/resnet.cpp."""
    raw_weights = []
    max_out = 0.0
    for resistors in networks:
        w = []
        for idx in range(len(resistors)):
            r0 = 1e-12 + sum(1.0 / r for j, r in enumerate(resistors) if j != idx)
            r1 = 1e-12 + 1.0 / resistors[idx]
            inv_r0, inv_r1 = 1.0 / r0, 1.0 / r1
            w.append(255.0 * inv_r0 / (inv_r1 + inv_r0))
        raw_weights.append(w)
        max_out = max(max_out, sum(w))
    scale = 255.0 / max_out
    return [[val * scale for val in w] for w in raw_weights]


def decode_palette(prom_pal, prom_chr, prom_spr):
    """Return (ind_rgb_list, ind_argb_list, char_lut, sprite_lut)."""
    rw, gw, bw = compute_resistor_weights([[1000, 470, 220], [1000, 470, 220], [470, 220]])
    rgb_list = []
    argb_list = []
    for b in prom_pal:
        r = int(rw[0] * ((b >> 0) & 1) + rw[1] * ((b >> 1) & 1) + rw[2] * ((b >> 2) & 1) + 0.5)
        g = int(gw[0] * ((b >> 3) & 1) + gw[1] * ((b >> 4) & 1) + gw[2] * ((b >> 5) & 1) + 0.5)
        bl = int(bw[0] * ((b >> 6) & 1) + bw[1] * ((b >> 7) & 1) + 0.5)
        rgb_list.append((r, g, bl))
        argb_list.append(0xFF000000 | (r << 16) | (g << 8) | bl)
    char_lut = [((b & 0x0F) + 0x10) for b in prom_chr]
    sprite_lut = [(b & 0x0F) for b in prom_spr]
    return rgb_list, argb_list, char_lut, sprite_lut


def _get_bit(buf, bitpos):
    return (buf[bitpos >> 3] >> (7 - (bitpos & 7))) & 1


def _rotate_cell_cw90(raw_grid, size):
    """Rotate a size x size grid 90 degrees clockwise (ROTATE_270) so characters stand upright.

    Raw pixel (px, py) maps to upright pixel (upx = size - 1 - py, upy = px).
    """
    return [[raw_grid[size - 1 - upx][upy] for upx in range(size)] for upy in range(size)]


def decode_sprites_upright(rom_even, rom_odd):
    """Decode all 128 upright 16x16 4bpp sprites from mp1_6.3m + mp1_7.3n."""
    interleaved = bytearray(0x4000)
    interleaved[0::2] = rom_even
    interleaved[1::2] = rom_odd
    xoffs = [0, 1, 2, 3, 128, 129, 130, 131, 256, 257, 258, 259, 384, 385, 386, 387]
    yoffs = [y * 16 for y in range(8)] + [512 + y * 16 for y in range(8)]
    planes = (0, 4, 8, 12)
    sprites = []
    for idx in range(128):
        base = idx * 1024
        raw_grid = []
        for y in range(16):
            row = []
            for x in range(16):
                pos = base + yoffs[y] + xoffs[x]
                pen = ((_get_bit(interleaved, pos + planes[0]) << 3)
                       | (_get_bit(interleaved, pos + planes[1]) << 2)
                       | (_get_bit(interleaved, pos + planes[2]) << 1)
                       | _get_bit(interleaved, pos + planes[3]))
                row.append(pen)
            raw_grid.append(row)
        sprites.append(_rotate_cell_cw90(raw_grid, 16))
    return sprites


def decode_tiles_upright(rom_tiles_raw):
    """Decode 256 upright 8x8 2bpp tiles."""
    inverted = bytes(b ^ 0xFF for b in rom_tiles_raw)
    xoffs = [64, 65, 66, 67, 0, 1, 2, 3]
    yoffs = [y * 8 for y in range(8)]
    tiles = []
    for idx in range(256):
        base = idx * 128
        raw_grid = []
        for y in range(8):
            row = []
            for x in range(8):
                pos = base + yoffs[y] + xoffs[x]
                pen = (_get_bit(inverted, pos) << 1) | _get_bit(inverted, pos + 4)
                row.append(pen)
            raw_grid.append(row)
        tiles.append(_rotate_cell_cw90(raw_grid, 8))
    return tiles


def write_rgba_png(path, width, height, rgba_bytes):
    """Write deterministic 8-bit RGBA PNG (filter 0, compression level 9).

    An existing file with the same pixels is left as it is: compressed bytes
    differ between zlib builds, and rewriting them would only churn Git.
    """
    if len(rgba_bytes) != width * height * 4:
        raise ValueError("RGBA buffer size mismatch")
    path = Path(path)
    if path.exists():
        try:
            if read_rgba_png(path.read_bytes()) == (width, height, bytes(rgba_bytes)):
                return
        except (AssetError, zlib.error, struct.error):
            pass
    stride = width * 4
    rows = b"".join(b"\x00" + rgba_bytes[y * stride:(y + 1) * stride] for y in range(height))

    def chunk(kind, body):
        crc = zlib.crc32(kind + body) & 0xFFFFFFFF
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = PNG_SIGNATURE + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_bytes(png)
    tmp.replace(path)


def _paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c


def read_rgba_png(data):
    """Decode an 8-bit RGBA, non-interlaced PNG into (width, height, rgba_bytes)."""
    if not data.startswith(PNG_SIGNATURE):
        raise AssetError("not a PNG file")
    pos = len(PNG_SIGNATURE)
    header = None
    idat = bytearray()
    while pos + 8 <= len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            header = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            idat += body
        elif kind == b"IEND":
            break
    if header is None:
        raise AssetError("PNG without IHDR")
    width, height, depth, color, _, _, interlace = header
    if depth != 8 or color != 6 or interlace != 0:
        raise AssetError(f"PNG is not 8-bit RGBA non-interlaced (depth {depth}, color {color}, interlace {interlace})")
    raw = zlib.decompress(bytes(idat))
    stride = width * 4
    if len(raw) != height * (stride + 1):
        raise AssetError("PNG image data has the wrong size")
    out = bytearray(height * stride)
    prev = bytearray(stride)
    for y in range(height):
        ftype = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            left = line[i - 4] if i >= 4 else 0
            up = prev[i]
            if ftype == 1:
                line[i] = (line[i] + left) & 0xFF
            elif ftype == 2:
                line[i] = (line[i] + up) & 0xFF
            elif ftype == 3:
                line[i] = (line[i] + ((left + up) >> 1)) & 0xFF
            elif ftype == 4:
                upleft = prev[i - 4] if i >= 4 else 0
                line[i] = (line[i] + _paeth(left, up, upleft)) & 0xFF
            elif ftype != 0:
                raise AssetError(f"PNG filter type {ftype} is invalid")
        out[y * stride:(y + 1) * stride] = line
        prev = line
    return width, height, bytes(out)


def asset_digest(path):
    """SHA-256 of an asset as recorded in tests/masters/assets.sha256.

    A PNG is digested by its decoded pixels, not its file bytes, so the digest
    does not depend on which zlib compressed it: SHA-256 of
    b"rgba8 WIDTHxHEIGHT\n" followed by the RGBA bytes, rows top to bottom.
    Every other file is digested by its bytes.
    """
    data = Path(path).read_bytes()
    if Path(path).suffix == ".png":
        width, height, rgba = read_rgba_png(data)
        return hashlib.sha256(f"rgba8 {width}x{height}\n".encode() + rgba).hexdigest()
    return hashlib.sha256(data).hexdigest()


def build_sprite_sheet(sprites, rgb_list, sprite_lut):
    """2048 x 256 RGBA: 128 upright sprites across x 16 palettes down, 16x16 per cell."""
    width, height = len(sprites) * 16, 16 * 16
    rgba = bytearray(width * height * 4)
    for pal in range(16):
        for sp_idx, grid in enumerate(sprites):
            for py in range(16):
                dst_y = pal * 16 + py
                for px in range(16):
                    ctab = sprite_lut[pal * 16 + grid[py][px]]
                    if ctab == 15:
                        continue
                    r, g, b = rgb_list[ctab]
                    off = (dst_y * width + sp_idx * 16 + px) * 4
                    rgba[off:off + 4] = bytes((r, g, b, 255))
    return width, height, rgba


MAPPY_ANIM_SPRITES = (
    # 0..3: stand / walk cycle
    0x00, 0x01, 0x02, 0x03,
    # 4..6: trampoline jump / squash
    0x04, 0x05, 0x06,
    # 7: skid / turn (also cast pose in starring)
    0x07,
    # 8..11: stunned / caught
    0x18, 0x19, 0x1A, 0x1B,
    # 12..19: death spin (8 directions)
    0x58, 0x59, 0x5A, 0x5B, 0x5C, 0x5D, 0x5E, 0x5F,
)

# Goro (boss cat, 8 frames 0x08..0x0F; frame 7 = 0x0F cast pose in starring)
GORO_ANIM_SPRITES = tuple(range(0x08, 0x10))

# Meowky (naughty folks, 8 frames 0x10..0x17; frame 7 = 0x17 cast pose in starring)
MEOWKY_ANIM_SPRITES = tuple(range(0x10, 0x18))


def build_anim_strip(sprites, sprite_ids, rgb_list, sprite_lut, palette=0):
    """Build a horizontal N*16 x 16 RGBA animation strip for a character."""
    width, height = len(sprite_ids) * 16, 16
    rgba = bytearray(width * height * 4)
    for frame_idx, sp_idx in enumerate(sprite_ids):
        grid = sprites[sp_idx]
        for py in range(16):
            for px in range(16):
                ctab = sprite_lut[palette * 16 + grid[py][px]]
                if ctab == 15:
                    continue
                r, g, b = rgb_list[ctab]
                off = (py * width + frame_idx * 16 + px) * 4
                rgba[off:off + 4] = bytes((r, g, b, 255))
    return width, height, rgba


def build_mappy_logo(sprites, rgb_list, sprite_lut, rom_a000):
    """Assemble the 176 x 48 RGBA MAPPY logo from the 11 sprite descriptors at $A275-$A2AD."""
    width, height = 176, 48
    origin_ux, origin_uy = 25, 64
    rgba = bytearray(width * height * 4)
    gfx_offs = ((0, 1), (2, 3))
    off = 0x0275  # $A275 in mpx_3.1d
    while True:
        b0, b1 = rom_a000[off], rom_a000[off + 1]
        off += 2
        if b0 == 0 and b1 == 0:
            break
        b2, b3, b4 = rom_a000[off], rom_a000[off + 1], rom_a000[off + 2]
        off += 3
        sp = b0 & 0x7F
        col = b1 & 0x0F
        raw_sx = b3 - 40
        raw_sy = 256 - b2 + 1
        sizex = (b4 >> 2) & 1
        sizey = (b4 >> 3) & 1
        sp &= ~sizex
        sp &= ~(sizey << 1)
        raw_sy = ((raw_sy - 16 * sizey) & 0xFF) - 32
        cols, rows = sizey + 1, sizex + 1
        ux = SCREEN_W - 16 * cols - raw_sy
        uy = raw_sx
        for r in range(rows):
            for c in range(cols):
                by = (cols - 1) - c
                bx = r
                sub = (sp + gfx_offs[by][bx]) & 0x7F
                grid = sprites[sub]
                for py in range(16):
                    dst_y = (uy - origin_uy) + r * 16 + py
                    if not (0 <= dst_y < height):
                        continue
                    for px in range(16):
                        dst_x = (ux - origin_ux) + c * 16 + px
                        if not (0 <= dst_x < width):
                            continue
                        ctab = sprite_lut[col * 16 + grid[py][px]]
                        if ctab == 15:
                            continue
                        # Preserve opaque black (ctab == 0): Namco intentionally uses it as a
                        # sliding curtain behind the MAPPY letters in the `starring` cast intro.
                        d_off = (dst_y * width + dst_x) * 4
                        rc, gc, bc = rgb_list[ctab]
                        rgba[d_off:d_off + 4] = bytes((rc, gc, bc, 255))
    return width, height, rgba


def build_namco_logo(tiles, rgb_list, char_lut, rom_a000):
    """Assemble the 56 x 8 RGBA red NAMCO logo from tiles $12..$18 at $A254-$A25A (group 3)."""
    tile_ids = []
    off = 0x0254  # $A254 in mpx_3.1d, '/' (0x2F) terminated
    while rom_a000[off] != 0x2F:
        tile_ids.append(rom_a000[off])
        off += 1
    width, height = len(tile_ids) * 8, 8
    rgba = bytearray(width * height * 4)
    group = 3  # red
    for idx, tid in enumerate(tile_ids):
        grid = tiles[tid]
        for py in range(8):
            for px in range(8):
                ind = char_lut[group * 4 + grid[py][px]]
                if ind == 31:
                    continue
                rc, gc, bc = rgb_list[ind]
                d_off = (py * width + idx * 8 + px) * 4
                rgba[d_off:d_off + 4] = bytes((rc, gc, bc, 255))
    return width, height, rgba


def build_round_rose(tiles, rgb_list, char_lut):
    """Assemble the 8 x 16 RGBA Round 1 rose flag (tiles $21/$22, group $18 = 24)."""
    width, height = 8, 16
    rgba = bytearray(width * height * 4)
    for row_idx, tid in enumerate((0x21, 0x22)):
        _blit_tile_rgba(rgba, width, 0, row_idx * 8, tiles[tid], 0x18, rgb_list, char_lut)
    return width, height, rgba


def build_round_five(tiles, rgb_list, char_lut):
    """Assemble the 16 x 16 RGBA Round 5 emblem ($E0C3: tiles $23..$26, group $19 = 25)."""
    width, height = 16, 16
    rgba = bytearray(width * height * 4)
    layout = ((0x23, 0x24), (0x25, 0x26))
    for r in range(2):
        for c in range(2):
            _blit_tile_rgba(rgba, width, c * 8, r * 8, tiles[layout[r][c]], 0x19, rgb_list, char_lut)
    return width, height, rgba


def build_round_ten(tiles, rgb_list, char_lut):
    """Assemble the 16 x 16 RGBA Round 10 emblem ($E092: tiles $27..$2A, group $1A = 26)."""
    width, height = 16, 16
    rgba = bytearray(width * height * 4)
    layout = ((0x27, 0x28), (0x29, 0x2A))
    for r in range(2):
        for c in range(2):
            _blit_tile_rgba(rgba, width, c * 8, r * 8, tiles[layout[r][c]], 0x1A, rgb_list, char_lut)
    return width, height, rgba


def build_hurry_strip(sprites, rgb_list, sprite_lut):
    """Assemble 96 x 16 RGBA HURRY banner strip (3 cycling palettes 0..2 of 32 x 16).
    Each 32 x 16 frame puts sprite $36 ('HU') on the left and sprite $34 ('RRY') on the right.
    """
    palettes = (0, 1, 2)
    width, height = len(palettes) * 32, 16
    rgba = bytearray(width * height * 4)
    for fi, pal in enumerate(palettes):
        for cell_idx, sp_idx in enumerate((0x36, 0x34)):
            grid = sprites[sp_idx]
            x_base = fi * 32 + cell_idx * 16
            for py in range(16):
                for px in range(16):
                    ctab = sprite_lut[pal * 16 + grid[py][px]]
                    if ctab == 15:
                        continue
                    rc, gc, bc = rgb_list[ctab]
                    off = (py * width + x_base + px) * 4
                    rgba[off:off + 4] = bytes((rc, gc, bc, 255))
    return width, height, rgba


def build_gosenzo_strip(sprites, rgb_list, sprite_lut):
    """Assemble 128 x 16 RGBA Gosenzo Coin strip (8 frames $38..$3F in palette 0)."""
    return build_anim_strip(sprites, tuple(range(0x38, 0x40)), rgb_list, sprite_lut, palette=0)


def build_balloon_red_strip(sprites, rgb_list, sprite_lut):
    """Assemble 32 x 16 RGBA Bonus Round red balloon strip (2 bob frames $4C..$4D, palette 0)."""
    return build_anim_strip(sprites, (0x4C, 0x4D), rgb_list, sprite_lut, palette=0)


def build_music_note_sprite(sprites, rgb_list, sprite_lut):
    """Assemble 16 x 16 RGBA Bonus Round music note icon (sprite $4E, palette 0)."""
    return build_anim_strip(sprites, (0x4E,), rgb_list, sprite_lut, palette=0)


def build_balloon_goro_strip(sprites, rgb_list, sprite_lut):
    """Assemble 64 x 32 RGBA Bonus Round Goro Boss Balloon (2 frames of 32 x 32 from $50, $54, pal 0)."""
    gfx_offs = ((0, 1), (2, 3))
    width, height = 64, 32
    rgba = bytearray(width * height * 4)
    for fi, base_sp in enumerate((0x50, 0x54)):
        for r in range(2):
            for c in range(2):
                by = 1 - c
                bx = r
                grid = sprites[base_sp + gfx_offs[by][bx]]
                for py in range(16):
                    for px in range(16):
                        ctab = sprite_lut[grid[py][px]]
                        if ctab == 15:
                            continue
                        rc, gc, bc = rgb_list[ctab]
                        off = ((r * 16 + py) * width + fi * 32 + c * 16 + px) * 4
                        rgba[off:off + 4] = bytes((rc, gc, bc, 255))
    return width, height, bytes(rgba)


def build_game_over_sprite(sprites, rgb_list, sprite_lut):
    """Assemble the 32 x 16 RGBA GAME OVER banner (sprites $37 left, $35 right, pal 0)."""
    width, height = 32, 16
    rgba = bytearray(width * height * 4)
    for col_idx, sp_idx in enumerate((0x37, 0x35)):
        grid = sprites[sp_idx]
        for py in range(16):
            for px in range(16):
                ctab = sprite_lut[grid[py][px]]
                if ctab == 15:
                    continue
                rc, gc, bc = rgb_list[ctab]
                off = (py * width + col_idx * 16 + px) * 4
                rgba[off:off + 4] = bytes((rc, gc, bc, 255))
    return width, height, rgba


def build_tile_sheet(tiles, rgb_list, char_lut):
    """2048 x 512 RGBA: 256 upright tiles across x 64 color groups down, 8x8 per cell."""
    width, height = 256 * 8, 64 * 8
    rgba = bytearray(width * height * 4)
    for group in range(64):
        for t_idx, grid in enumerate(tiles):
            for py in range(8):
                dst_y = group * 8 + py
                for px in range(8):
                    ind = char_lut[group * 4 + grid[py][px]]
                    if ind == 31:
                        continue
                    r, g, b = rgb_list[ind]
                    off = (dst_y * width + t_idx * 8 + px) * 4
                    rgba[off:off + 4] = bytes((r, g, b, 255))
    return width, height, rgba


def write_waveforms_wav(path, sound_prom):
    """Write 8 waveforms x 32 steps (256 samples) as deterministic 16-bit mono WAV."""
    samples = array.array("h", (((b & 0x0F) - 8) * 4096 for b in sound_prom))
    if sys.byteorder != "little":
        samples.byteswap()
    tmp = Path(path).with_suffix(".tmp")
    with wave.open(str(tmp), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(24000)
        wav.writeframes(samples.tobytes())
    tmp.replace(path)


def _pack_ttf_glyph(grid):
    """Pack an 8x8 1-bit bitmap into a TrueType simple glyph (64 units per pixel, 512 units/em)."""
    pts, end_pts, xs, ys = [], [], [], []
    for py in range(8):
        for px in range(8):
            if grid[py][px]:
                x0, x1 = px * 64, (px + 1) * 64
                y0, y1 = (7 - py) * 64, (8 - py) * 64
                # Clockwise contour in y-up TrueType space fills the 1x1 pixel square.
                pts.extend(((x0, y0), (x0, y1), (x1, y1), (x1, y0)))
                xs.extend((x0, x1))
                ys.extend((y0, y1))
                end_pts.append(len(pts) - 1)
    if not pts:
        return b"", (0, 0, 0, 0), 0, 0
    xmin, xmax, ymin, ymax = min(xs), max(xs), min(ys), max(ys)
    hdr = struct.pack(">hhhhh", len(end_pts), xmin, ymin, xmax, ymax)
    ends = struct.pack(f">{len(end_pts)}H", *end_pts)
    ins = struct.pack(">H", 0)
    flags = bytes([0x01]) * len(pts)  # on-curve, signed 16-bit delta coordinates
    x_deltas, y_deltas = [], []
    cx = cy = 0
    for x, y in pts:
        x_deltas.append(x - cx)
        y_deltas.append(y - cy)
        cx, cy = x, y
    raw = (
        hdr + ends + ins + flags
        + struct.pack(f">{len(pts)}h", *x_deltas)
        + struct.pack(f">{len(pts)}h", *y_deltas)
    )
    if len(raw) % 4:
        raw += b"\x00" * (4 - (len(raw) % 4))
    return raw, (xmin, ymin, xmax, ymax), len(end_pts), len(pts)


def build_mappy_ttf(tiles):
    """Build a deterministic standard TrueType (.ttf) font from Mappy's 1-bit 8x8 ROM glyphs."""
    unicode_to_tile = {
        0x0020: 0x20,  # ' '
        0x0021: 0x3E,  # '!'
        0x0023: 0x23,  # '#'
        0x002D: 0x85,  # '-'
        0x002E: 0x5F,  # '.'
        0x002F: 0x2B,  # '/'
        0x003D: 0xAB,  # '='
        0x003F: 0x3F,  # '?'
        0x00A9: 0x40,  # '©'
        0x00D7: 0xAA,  # '×'
        0x2500: 0x7C,  # '─' (TOP 5 horizontal rule bar, row 3)
    }
    for d in range(10):
        unicode_to_tile[0x0030 + d] = 0x30 + d
    for c in range(26):
        unicode_to_tile[0x0041 + c] = 0x41 + c
    # Also expose every 1-bit monochrome tile in Private Use Area U+E000..U+E0FF.
    for tid, grid in enumerate(tiles):
        if {px for row in grid for px in row} <= {0, 1}:
            unicode_to_tile[0xE000 + tid] = tid

    custom_glyphs = {
        0x221E: [  # '∞' (U+221E, Free Play credit symbol)
            [0, 0, 0, 0, 0, 0, 0, 0],
            [0, 1, 1, 0, 0, 1, 1, 0],
            [1, 0, 0, 1, 1, 0, 0, 1],
            [1, 0, 0, 1, 1, 0, 0, 1],
            [1, 0, 0, 1, 1, 0, 0, 1],
            [0, 1, 1, 0, 0, 1, 1, 0],
            [0, 0, 0, 0, 0, 0, 0, 0],
            [0, 0, 0, 0, 0, 0, 0, 0],
        ],
    }

    glyph_grids = {cp: tiles[tid] for cp, tid in unicode_to_tile.items()}
    glyph_grids.update(custom_glyphs)

    cps = sorted(glyph_grids)
    ordered = [([[0] * 8 for _ in range(8)], None)] + [(glyph_grids[cp], cp) for cp in cps]
    num_glyphs = len(ordered)

    glyf_parts, loca_offsets, hmtx_parts = [], [0], []
    max_contours = max_points = 0
    for grid, _ in ordered:
        gbytes, (xmin, _ymin, _xmax, _ymax), nc, np_ = _pack_ttf_glyph(grid)
        glyf_parts.append(gbytes)
        loca_offsets.append(loca_offsets[-1] + len(gbytes))
        hmtx_parts.append(struct.pack(">Hh", 512, xmin if gbytes else 0))
        max_contours = max(max_contours, nc)
        max_points = max(max_points, np_)

    glyf = b"".join(glyf_parts)
    loca = struct.pack(f">{len(loca_offsets)}I", *loca_offsets)
    hmtx = b"".join(hmtx_parts)

    head = struct.pack(
        ">IIIIHHQQhhhhHHhhh",
        0x00010000, 0x00010000, 0, 0x5F0F3CF5,
        0x000B, 512, 0, 0,
        0, 0, 512, 512,
        0, 8, 2, 1, 0,
    )
    hhea = struct.pack(
        ">IhhhHhhhhhhHHHHHH",
        0x00010000, 512, 0, 0,
        512, 0, 0, 512,
        1, 0, 0,
        0, 0, 0, 0, 0, num_glyphs,
    )
    maxp = struct.pack(
        ">I" + "H" * 14,
        0x00010000, num_glyphs, max_points, max_contours,
        0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0,
    )

    segs = [(cp, cp, (idx - cp) & 0xFFFF, 0) for idx, (_, cp) in enumerate(ordered[1:], 1)]
    segs.append((0xFFFF, 0xFFFF, 1, 0))
    sc = len(segs)
    sr = 2 * (1 << (sc.bit_length() - 1))
    es = sc.bit_length() - 1
    rs = 2 * sc - sr
    sub4_body = (
        struct.pack(">HHHH", sc * 2, sr, es, rs)
        + struct.pack(f">{sc}H", *(s[1] for s in segs))
        + struct.pack(">H", 0)
        + struct.pack(f">{sc}H", *(s[0] for s in segs))
        + struct.pack(f">{sc}h", *(s[2] if s[2] < 0x8000 else s[2] - 0x10000 for s in segs))
        + struct.pack(f">{sc}H", *(s[3] for s in segs))
    )
    cmap = (
        struct.pack(">HH", 0, 1)
        + struct.pack(">HHI", 3, 1, 12)
        + struct.pack(">HHH", 4, 6 + len(sub4_body), 0)
        + sub4_body
    )

    os2 = struct.pack(
        ">HhHH" + "h" * 11 + "10sIIII4sHHHhhhHHII",
        1, 512, 400, 5, 0,
        256, 256, 0, 0, 256, 256, 0, 0, 64, 192,
        b"\x02\x00\x05\x09\x00\x00\x00\x00\x00\x00",
        1, 0, 0, 0, b"NAMC", 0x0040, cps[0], cps[-1],
        512, 0, 0, 512, 0, 1, 0,
    )
    post = struct.pack(">IiHHIIIII", 0x00030000, 0, 0, 0, 1, 0, 0, 0, 0)

    fam = "Mappy Arcade".encode("utf-16-be")
    subf = "Regular".encode("utf-16-be")
    psname = "MappyArcade-Regular".encode("utf-16-be")
    recs = [(1, fam), (2, subf), (4, fam), (6, psname)]
    str_buf, nrecs = b"", []
    for nid, sbytes in recs:
        nrecs.append(struct.pack(">HHHHHH", 3, 1, 0x0409, nid, len(sbytes), len(str_buf)))
        str_buf += sbytes
    name_tbl = struct.pack(">HHH", 0, len(nrecs), 6 + 12 * len(nrecs)) + b"".join(nrecs) + str_buf

    tables = {
        b"OS/2": os2, b"cmap": cmap, b"glyf": glyf, b"head": head,
        b"hhea": hhea, b"hmtx": hmtx, b"loca": loca, b"maxp": maxp,
        b"name": name_tbl, b"post": post,
    }

    def csum(b):
        if len(b) % 4:
            b = b + b"\x00" * (4 - len(b) % 4)
        return sum(struct.unpack(f">{len(b) // 4}I", b)) & 0xFFFFFFFF

    nt = len(tables)
    tsr = 16 * (1 << (nt.bit_length() - 1))
    tes = nt.bit_length() - 1
    trs = 16 * nt - tsr
    sfnt_hdr = struct.pack(">IHHHH", 0x00010000, nt, tsr, tes, trs)
    offset = 12 + 16 * nt
    dir_entries, bodies, head_offset = [], [], 0
    for tag in sorted(tables):
        body = tables[tag]
        padded = body + (b"\x00" * ((4 - len(body) % 4) % 4))
        if tag == b"head":
            head_offset = offset
        dir_entries.append(struct.pack(">4sIII", tag, csum(body), offset, len(body)))
        bodies.append(padded)
        offset += len(padded)
    full = bytearray(sfnt_hdr + b"".join(dir_entries) + b"".join(bodies))
    struct.pack_into(">I", full, head_offset + 8, (0xB1B0AFBA - csum(bytes(full))) & 0xFFFFFFFF)
    return bytes(full)


def _decode_slot_upright(s1, s2, s3, slot):
    """Convert raw hardware sprite slot (0..63) to upright portrait state tuple:
    (ux_px, uy_px, visible, sprite, color, cols, rows, flip_h, flip_v).
    """
    offs = slot * 2
    visible = ((~s3[offs + 1]) >> 1) & 1
    raw_sp = s1[offs] & 0x7F
    color = s1[offs + 1] & 0x0F
    raw_sx = s2[offs + 1] + 0x100 * (s3[offs + 1] & 1) - 40
    raw_sy = 256 - s2[offs] + 1
    raw_flipx = s3[offs] & 1
    raw_flipy = (s3[offs] >> 1) & 1
    raw_sizex = (s3[offs] >> 2) & 1
    raw_sizey = (s3[offs] >> 3) & 1

    raw_sp &= ~raw_sizex
    raw_sp &= ~(raw_sizey << 1)
    raw_sy = ((raw_sy - 16 * raw_sizey) & 0xFF) - 32

    # Upright 224x288 portrait mapping (ROTATE_270 = 90 deg CW):
    cols = raw_sizey + 1       # horizontal cell count on portrait screen (1 or 2)
    rows = raw_sizex + 1       # vertical cell count on portrait screen (1 or 2)
    ux = SCREEN_W - 16 * cols - raw_sy
    uy = raw_sx
    flip_h = raw_flipy         # horizontal mirror on portrait screen
    flip_v = raw_flipx         # vertical mirror on portrait screen
    return (ux, uy, visible, raw_sp, color, cols, rows, flip_h, flip_v)


def _render_keyframe_sprites_to_raw_raster(sprites, sprites_upright, argb_list, sprite_lut):
    """Simulate rendering upright portrait 224x288 from normalized [0..1] keyframe sprites
    (rel_x, rel_y, frame_index, flip_h, flip_v) with palette 0, then rotate 90 deg CCW back
    to raw 288x224 MAME raster to verify exactness.
    """
    portrait = [0xFF000000] * (SCREEN_W * SCREEN_H)
    for rel_x, rel_y, frame_index, fh, fv in sprites:
        ox = round(rel_x * SCREEN_W)
        oy = round(rel_y * SCREEN_H)
        grid = sprites_upright[frame_index]
        for py in range(16):
            dst_y = oy + py
            if not (0 <= dst_y < SCREEN_H):
                continue
            src_y = (15 - py) if fv else py
            row_g = grid[src_y]
            for px in range(16):
                dst_x = ox + px
                if not (0 <= dst_x < SCREEN_W):
                    continue
                src_x = (15 - px) if fh else px
                ctab = sprite_lut[row_g[src_x]]
                if ctab != 15:
                    portrait[dst_y * SCREEN_W + dst_x] = argb_list[ctab]

    # Inverse of ROTATE_270: raw (rx, ry) corresponds to upright (ux = 223 - ry, uy = rx)
    raw_fb = [0] * (288 * 224)
    for ry in range(224):
        ux = 223 - ry
        row_base = ry * 288
        for rx in range(288):
            raw_fb[row_base + rx] = portrait[rx * SCREEN_W + ux]
    arr = array.array("I", raw_fb)
    if sys.byteorder != "little":
        arr.byteswap()
    return arr.tobytes()


def build_howto_house_images(tiles, rgb_list, char_lut, vram):
    """Assemble whole-layer PNGs for the howto house directly from MAME VRAM at idle frame 1975:
      - house_howto_roof.png: 480 x  40 RGBA foreground roof (playfield rows 1..5, uy 24..64)
      - house_howto_bg.png:   480 x 208 RGBA interior/walls/floors (playfield rows 6..31, uy 64..272)

    Trampoline body tiles ($78) are skipped and green anchor pixels on $6C/$64 are stripped
    so all trampolines are rendered procedurally.
    """
    if len(vram) != 0x1000:
        raise AssetError(f"Expected 4096 VRAM bytes for howto house, got {len(vram)}")

    cols = 60
    width = cols * 8
    roof_row0, roof_rows = 1, 5     # rows 1..5 -> 40 px tall (uy 24..64)
    bg_row0, bg_rows = 6, 26        # rows 6..31 -> 208 px tall (uy 64..272)
    roof_h = roof_rows * 8
    bg_h = bg_rows * 8
    roof_rgba = bytearray(width * roof_h * 4)
    bg_rgba = bytearray(width * bg_h * 4)

    for r in range(32):
        for col in range(cols):
            blk = 59 - col
            a = blk * 32 + r
            tid = vram[a]
            # Omit empty spaces, trampoline body ($78), and closed doors ($88,$8B,$8C,$8D)
            # so trampolines and doors are rendered as dynamic objects.
            if tid in (0x20, 0x78, 0x88, 0x8B, 0x8C, 0x8D):
                continue
            attr = vram[a + 0x800]
            group = attr & 0x3F
            fg = (attr >> 6) & 1
            strip_green = (tid in (0x6C, 0x64))
            g = tiles[tid]

            if fg and roof_row0 <= r < roof_row0 + roof_rows:
                dst_buf = roof_rgba
                base_y = (r - roof_row0) * 8
            elif (not fg) and bg_row0 <= r < bg_row0 + bg_rows:
                dst_buf = bg_rgba
                base_y = (r - bg_row0) * 8
            else:
                continue

            base_x = col * 8
            for py in range(8):
                row_off = (base_y + py) * width + base_x
                for px in range(8):
                    ind = char_lut[group * 4 + g[py][px]]
                    if ind == 31:
                        continue
                    rc, gc, bc = rgb_list[ind]
                    if strip_green and (rc, gc, bc) == (0, 255, 0):
                        continue
                    off = (row_off + px) * 4
                    dst_buf[off:off + 4] = bytes((rc, gc, bc, 255))

    return (width, bg_h, bg_rgba), (width, roof_h, roof_rgba)


def _copy_rgba_rect(src_rgba, src_w, sx, sy, w, h, dst_rgba, dst_w, dx, dy):
    for row in range(h):
        soff = ((sy + row) * src_w + sx) * 4
        doff = ((dy + row) * dst_w + dx) * 4
        dst_rgba[doff:doff + w * 4] = src_rgba[soff:soff + w * 4]


def build_reusable_house_assets(tiles, rgb_list, char_lut, vram):
    """Assemble the 5 reusable architectural house pieces from MAME VRAM 1975:
      - house_roof.png            (480 x 40): foreground mansion roof
      - house_walls.png           ( 16 x 208): left (wx=0..7) & right (wx=448..455) outer walls
      - house_beam.png            ( 40 x 8): left cap, uniform mid, notch, right cap, power notch
      - house_foundation.png      (384 x 16): 48-repeat tiled brick foundation body (8x16 unit)
      - house_foundation_caps.png ( 16 x 16): left (wx=32..39) & right (wx=416..423) brick endcaps
    """
    (bg_w, bg_h, bg_rgba), (rf_w, rf_h, rf_rgba) = build_howto_house_images(
        tiles, rgb_list, char_lut, vram
    )

    walls_w, walls_h = 16, bg_h  # 16 x 208
    walls_rgba = bytearray(walls_w * walls_h * 4)
    _copy_rgba_rect(bg_rgba, bg_w, 0, 0, 8, bg_h, walls_rgba, walls_w, 0, 0)
    _copy_rgba_rect(bg_rgba, bg_w, 448, 0, 8, bg_h, walls_rgba, walls_w, 8, 0)

    beam_w, beam_h = 40, 8
    beam_rgba = bytearray(beam_w * beam_h * 4)
    _copy_rgba_rect(bg_rgba, bg_w, 32, 192 - 64, 8, 8, beam_rgba, beam_w, 0, 0)
    _copy_rgba_rect(bg_rgba, bg_w, 40, 192 - 64, 8, 8, beam_rgba, beam_w, 8, 0)
    _copy_rgba_rect(bg_rgba, bg_w, 80, 192 - 64, 8, 8, beam_rgba, beam_w, 16, 0)
    _copy_rgba_rect(bg_rgba, bg_w, 416, 192 - 64, 8, 8, beam_rgba, beam_w, 24, 0)
    _copy_rgba_rect(bg_rgba, bg_w, 176, 224 - 64, 8, 8, beam_rgba, beam_w, 32, 0)

    found_w, found_h = 384, 16  # 48 * 8 px repeating lattice brick
    found_rgba = bytearray(found_w * found_h * 4)
    for rep in range(48):
        _copy_rgba_rect(bg_rgba, bg_w, 40, 256 - 64, 8, 16, found_rgba, found_w, rep * 8, 0)

    fcaps_w, fcaps_h = 16, 16
    fcaps_rgba = bytearray(fcaps_w * fcaps_h * 4)
    _copy_rgba_rect(bg_rgba, bg_w, 32, 256 - 64, 8, 16, fcaps_rgba, fcaps_w, 0, 0)
    _copy_rgba_rect(bg_rgba, bg_w, 416, 256 - 64, 8, 16, fcaps_rgba, fcaps_w, 8, 0)

    return {
        "house/roof.png": (rf_w, rf_h, rf_rgba),
        "house/walls.png": (walls_w, walls_h, walls_rgba),
        "house/beam.png": (beam_w, beam_h, beam_rgba),
        "house/foundation.png": (found_w, found_h, found_rgba),
        "house/foundation_caps.png": (fcaps_w, fcaps_h, fcaps_rgba),
    }


def _blit_tile_rgba(dst_rgba, dst_w, dst_x, dst_y, tile_grid, group, rgb_list, char_lut):
    for py in range(8):
        row_off = (dst_y + py) * dst_w + dst_x
        for px in range(8):
            ind = char_lut[group * 4 + tile_grid[py][px]]
            if ind == 31:
                continue
            rc, gc, bc = rgb_list[ind]
            off = (row_off + px) * 4
            dst_rgba[off:off + 4] = bytes((rc, gc, bc, 255))


def build_top5_roof(tiles, rgb_list, char_lut, rom_c000, group=4):
    """Assemble 216 x 40 RGBA compact mansion roof from ROM $D524/$D9FB (group 4=blue TOP 5, 5=red PUSH START)."""
    map_off = 0xD524 - 0xC000
    chunks_off = 0xD9FB - 0xC000
    grid = [[0x20] * 60 for _ in range(6)]
    pos = map_off
    for r in range(6):
        for grp in range(10):
            idx = rom_c000[pos]
            pos += 1
            for k in range(6):
                col = 59 - (grp * 6 + k)
                grid[r][col] = rom_c000[chunks_off + idx * 6 + k]

    c0, c1 = 30, 56
    w = (c1 - c0 + 1) * 8  # 216
    h = 5 * 8              # 40
    rgba = bytearray(w * h * 4)
    for r in range(1, 6):
        for c in range(c0, c1 + 1):
            tid = grid[r][c]
            if tid == 0x20:
                continue
            _blit_tile_rgba(rgba, w, (c - c0) * 8, (r - 1) * 8, tiles[tid], group, rgb_list, char_lut)
    return w, h, bytes(rgba)


def build_full_roof(tiles, rgb_list, char_lut, rom_c000, map_addr, group, top_row=False):
    """Assemble 480 x 40 RGBA full-width mansion roof from ROM $D51C/$D9FB (map rows 1..5, uy 24..64).
    With top_row, the 480 x 8 map row 0 above it instead (uy 16..24: the twin roof's tower tips)."""
    map_off = map_addr - 0xC000
    chunks_off = 0xD9FB - 0xC000
    grid = [[0x20] * 60 for _ in range(6)]
    pos = map_off
    for r in range(6):
        for grp in range(10):
            idx = rom_c000[pos]
            pos += 1
            for k in range(6):
                col = 59 - (grp * 6 + k)
                grid[r][col] = rom_c000[chunks_off + idx * 6 + k]

    w = 60 * 8  # 480
    rows = range(0, 1) if top_row else range(1, 6)
    first = rows[0]
    h = len(rows) * 8   # 8 or 40
    rgba = bytearray(w * h * 4)
    for r in rows:
        for c in range(60):
            tid = grid[r][c]
            if tid == 0x20:
                continue
            _blit_tile_rgba(rgba, w, c * 8, (r - first) * 8, tiles[tid], group, rgb_list, char_lut)
    return w, h, bytes(rgba)


def build_bonus_stage_bg(tiles, rgb_list, char_lut, rom_c000):
    """Assemble 480 x 256 RGBA static Bonus Round obstacle course (uy 16..272) from ROM
    $B13D-$B1EB, wall gaps $D9EA, the trampolines of $D897 drawn as $E278 does (posts only,
    body $78 and the posts' green anchor pixels left out) and the brackets of the four in slots 8-11.
    """
    vram = [0x20] * 0x800
    x = 0x007C
    while x < 0x0780:
        for _ in range(4):
            vram[x] = 0x1E
            x += 1
        x += 1
        vram[x] = 0x5B
        x += 1
        for _ in range(25):
            vram[x] = 0x1D
            x += 1
        vram[x] = 0xAC
        x += 1
        for _ in range(4):
            vram[x] = 0x5C
            x += 1
        x += 0x1C
        for _ in range(4):
            vram[x] = 0x1F
            x += 1
        if x < 0x0780:
            x += 0x7C

    vram[0x0081] = 0xA7
    vram[0x0741] = 0xA8
    x = 0x00A1
    while x < 0x0740:
        for _ in range(5):
            vram[x] = 0x19
            x += 0x20
        x += 0x20

    p = 0xD9EA - 0xC000
    while rom_c000[p] != 0xFF:
        b = rom_c000[p]
        p += 1
        u = (b >> 4) * 0xC0 + (b & 0x0F) * 4 + 0x0146
        for k in range(5):
            vram[u + k] = 0x20

    # Trampolines ($BE64 list $D897, drawn by $E278 with the shapes of $DE09): the two posts,
    # the body (left out: reimpl draws the line) and the row below cleared.
    shapes = {}
    for kind in range(4):
        q = ((rom_c000[0xDE09 - 0xC000 + kind * 2] << 8) | rom_c000[0xDE09 - 0xC000 + kind * 2 + 1]) - 0xC000
        shapes[kind] = rom_c000[q:q + 8]
    p = 0xD897 - 0xC000
    slots = []
    while rom_c000[p] != 0xFF:
        kind = rom_c000[p]
        u = (rom_c000[p + 1] << 8) | rom_c000[p + 2]
        p += 3
        slots.append(u)
        shape = shapes[kind]
        vram[u] = shape[0]
        for i in (1, 2, 3):
            vram[u - 32 * i] = 0x20
        vram[u - 128] = shape[4]
        for i in range(3):
            vram[u - 31 - 32 * i] = shape[5 + i]
    # Brackets $AC/$A9 on the trampolines of slots 8-11 ($B1C8, table $20E0).
    for u in slots[8:]:
        vram[u + 0x1F] = 0xAC
        vram[u - 0xA1] = 0xAC
        vram[u + 0x20] = 0xA9
        vram[u - 0xA0] = 0xA9

    width, height = 480, 256
    rgba = bytearray(width * height * 4)
    for blk in range(60):
        col = 59 - blk
        for r in range(32):
            tid = vram[blk * 32 + r]
            if tid == 0x20:
                continue
            _blit_tile_rgba(rgba, width, col * 8, r * 8, tiles[tid], 0, rgb_list, char_lut)
    # The posts' green anchor pixels are the ends of the flat body, drawn with it (as the
    # house posts of build_extra_tiles_strip): a dipped shape has no green there.
    for k in range(0, len(rgba), 4):
        if rgba[k:k + 4] == bytes((0, 255, 0, 255)):
            rgba[k:k + 4] = bytes(4)
    return width, height, bytes(rgba)


def build_life_badge(tiles, rgb_list, char_lut):
    """Assemble 16 x 16 RGBA reserve life shield badge ($D0AB tiles $FC..$FF, group 15)."""
    layout = ((0xFC, 0xFD), (0xFE, 0xFF))
    rgba = bytearray(16 * 16 * 4)
    for r in range(2):
        for c in range(2):
            _blit_tile_rgba(rgba, 16, c * 8, r * 8, tiles[layout[r][c]], 15, rgb_list, char_lut)
    return 16, 16, bytes(rgba)


def build_trap_floor_strip(tiles, rgb_list, char_lut):
    """Assemble 88 x 8 RGBA trap floor strip of rounds 12-14 ($CE3C): 11 frames of 8x8:
      0-7: floor tile $19 in colour groups $10-$17 (the blink while armed)
      8: tile $19 in group $1B (the house redraw $E25C)
      9: tile $19 in group 0 (the floor once it closed again)
      10: the hole (tile $20), opaque black
    """
    width, height = 11 * 8, 8
    rgba = bytearray(width * height * 4)
    for i, grp in enumerate(list(range(0x10, 0x18)) + [0x1B, 0x00]):
        _blit_tile_rgba(rgba, width, i * 8, 0, tiles[0x19], grp, rgb_list, char_lut)
    for py in range(8):
        for px in range(8):
            off = (py * width + 80 + px) * 4
            rgba[off:off + 4] = bytes((0, 0, 0, 255))
    _blit_tile_rgba(rgba, width, 80, 0, tiles[0x20], 0, rgb_list, char_lut)
    return width, height, rgba


def build_extra_tiles_strip(tiles, rgb_list, char_lut):
    """Assemble 64 x 8 RGBA house tiles that the round-1 pieces lack, colour group 0, green
    anchor pixels stripped (the trampoline body is drawn procedurally):
      0: trampoline left post $68, 1: right post $60 ($E278, shapes $DE09),
      2: left post on the left wall $70, 3: right post on the right wall $71,
      4: left wall joint $A8, 5: right wall joint $A7 (floor map $D650),
      6: plain wall $1D, 7: rounds 8-10 attic hatch $AF
    """
    width, height = 8 * 8, 8
    rgba = bytearray(width * height * 4)
    for i, tid in enumerate((0x68, 0x60, 0x70, 0x71, 0xA8, 0xA7, 0x1D, 0xAF)):
        _blit_tile_rgba(rgba, width, i * 8, 0, tiles[tid], 0, rgb_list, char_lut)
    for k in range(0, len(rgba), 4):
        if rgba[k:k + 4] == bytes((0, 255, 0, 255)):
            rgba[k:k + 4] = bytes(4)
    return width, height, rgba


def build_door_normal_strip(tiles, rgb_list, char_lut):
    """Assemble 96 x 48 RGBA normal wooden door strip (2 rows x 4 frames of 24x24):
      Row 0 (opens_right=True, $DF15-$DF38):
        0: closed ($8C/$88/$8C g0), 1: swing1 ($9A/$9B g10), 2: swing2 ($9A/$95-$96/$99),
        3: open ($98/$95-$96/$97 g10)
      Row 1 (opens_right=False, $DEF1-$DF14):
        0: closed right post ($8C/$89/$8C g0), 1: swing1 ($94/$93 g10),
        2: swing2 ($92/$8E-$8F/$93 g10), 3: open ($90/$8E-$8F/$91 g10)
    """
    rows_variants = (
        (
            (((0x8C, 0), None, None), ((0x88, 0), None, None), ((0x8C, 0), None, None)),
            (((0x9A, 10), (0x9B, 10), None),) * 3,
            (((0x9A, 10), (0x95, 10), (0x99, 0)),
             ((0x9A, 10), (0x96, 10), (0x99, 0)),
             ((0x9A, 10), (0x95, 10), (0x99, 0))),
            (((0x98, 10), (0x95, 10), (0x97, 10)),
             ((0x98, 10), (0x96, 10), (0x97, 10)),
             ((0x98, 10), (0x95, 10), (0x97, 10))),
        ),
        (
            ((None, None, (0x8C, 0)), (None, None, (0x89, 0)), (None, None, (0x8C, 0))),
            ((None, (0x94, 10), (0x93, 10)),) * 3,
            (((0x92, 10), (0x8E, 10), (0x93, 10)),
             ((0x92, 10), (0x8F, 10), (0x93, 10)),
             ((0x92, 10), (0x8E, 10), (0x93, 10))),
            (((0x90, 10), (0x8E, 10), (0x91, 10)),
             ((0x90, 10), (0x8F, 10), (0x91, 10)),
             ((0x90, 10), (0x8E, 10), (0x91, 10))),
        ),
    )
    width, height = 4 * 24, 2 * 24
    rgba = bytearray(width * height * 4)
    for vi, frames_spec in enumerate(rows_variants):
        y_off = vi * 24
        for fi, rows in enumerate(frames_spec):
            for r, cols in enumerate(rows):
                for c, cell in enumerate(cols):
                    if cell is None:
                        continue
                    tid, grp = cell
                    _blit_tile_rgba(rgba, width, fi * 24 + c * 8, y_off + r * 8,
                                    tiles[tid], grp, rgb_list, char_lut)
    return width, height, rgba


def build_door_power_strip(tiles, rgb_list, char_lut):
    """Assemble 40 x 48 RGBA power/microwave door strip (5 colors x 2 orientations of 8x24):
      Colors: 0: cream (group 0), 1: cyan (22), 2: red (16), 3: gold (18), 4: pink (19)
      Row 0: opens_right=False ($8D/$8B/$8D); Row 1: opens_right=True ($8D/$8A/$8D).
    """
    groups = (0, 22, 16, 18, 19)
    variants = (
        (0x8D, 0x8B, 0x8D),
        (0x8D, 0x8A, 0x8D),
    )
    width, height = len(groups) * 8, len(variants) * 24
    rgba = bytearray(width * height * 4)
    for vi, row_tids in enumerate(variants):
        y_off = vi * 24
        for fi, grp in enumerate(groups):
            for r, tid in enumerate(row_tids):
                _blit_tile_rgba(rgba, width, fi * 8, y_off + r * 8,
                                tiles[tid], grp, rgb_list, char_lut)
    return width, height, rgba


def build_door_power_open_strip(tiles, rgb_list, char_lut):
    """Assemble 72 x 384 RGBA open power door strip (8 palettes x 2 rows x 3 frames of 24x24):
      Row 2p   (opens_right=False, $DF39-$DF5C): swing1 ($9D/$9C), swing2 ($9F/$A6/$9E), open ($A6/$A6/$A0)
      Row 2p+1 (opens_right=True,  $DF5D-$DF80): swing1 ($A1/$A2), swing2 ($A3/$A6/$A4), open ($A5/$A6/$A6)
    The cyan body is group 14; the leaf takes the power door's flashing group 16+p.
    """
    variants = (
        (
            (None, (0x9D, 14), (0x9C, None)),
            ((0x9F, 14), (0xA6, 14), (0x9E, None)),
            ((0xA6, 14), (0xA6, 14), (0xA0, 14)),
        ),
        (
            ((0xA1, None), (0xA2, 14), None),
            ((0xA3, None), (0xA6, 14), (0xA4, 14)),
            ((0xA5, 14), (0xA6, 14), (0xA6, 14)),
        ),
    )
    width, height = 3 * 24, 8 * 2 * 24
    rgba = bytearray(width * height * 4)
    for pal in range(8):
        for vi, frames_spec in enumerate(variants):
            y_off = (pal * 2 + vi) * 24
            for fi, cols in enumerate(frames_spec):
                for r in range(3):
                    for c, cell in enumerate(cols):
                        if cell is None:
                            continue
                        tid, grp = cell
                        _blit_tile_rgba(rgba, width, fi * 24 + c * 8, y_off + r * 8,
                                        tiles[tid], 16 + pal if grp is None else grp, rgb_list, char_lut)
    return width, height, rgba


def build_multipliers_strip(sprites, rgb_list, sprite_lut):
    """Assemble 240 x 16 RGBA multiplier badges (x2=$2D .. x6=$31) x 3 palettes (0..2).
    Frame index = badge_idx * 3 + pal (15 frames of 16x16).
    """
    badges = (0x2D, 0x2E, 0x2F, 0x30, 0x31)
    width, height = len(badges) * 3 * 16, 16
    rgba = bytearray(width * height * 4)
    for bi, sp_idx in enumerate(badges):
        grid = sprites[sp_idx]
        for pal in range(3):
            fi = bi * 3 + pal
            for py in range(16):
                for px in range(16):
                    ctab = sprite_lut[pal * 16 + grid[py][px]]
                    if ctab == 15:
                        continue
                    rc, gc, bc = rgb_list[ctab]
                    off = (py * width + fi * 16 + px) * 4
                    rgba[off:off + 4] = bytes((rc, gc, bc, 255))
    return width, height, rgba


def extract_boot_sprite_test(mame_bin, rom_dir, sprites_upright, argb_list, sprite_lut, masters_dir=MASTERS):
    """Trace hardware sprite RAM for idle frames 410..746 AND playfield VRAM at frame 1975
    in a single MAME run, encode boot sprites as relative timed steps with normalized [0..1]
    deltas, and verify playback matches all 337 master frames.
    """
    if not Path(mame_bin).exists():
        raise AssetError(f"MAME executable not found: {mame_bin}; run `make mame`")
    master = Master("idle", masters_dir)
    with tempfile.TemporaryDirectory(prefix="asset-rip-") as tmp:
        tmp_path = Path(tmp)
        spr_bin = tmp_path / "spr.bin"
        vram_bin = tmp_path / "vram_1975.bin"
        lua = tmp_path / "dump_boot_sprites.lua"
        lua.write_text(f"""
local mem = manager.machine.devices[":maincpu"].spaces["program"]
local out, err = io.open({str(spr_bin)!r}, "wb")
if not out then io.stderr:write(tostring(err)); os.exit(3) end
local cb = 0
sub = emu.add_machine_frame_notifier(function()
    local idx = cb
    cb = cb + 1
    if idx >= {BOOT_SPRITE_FIRST} and idx <= {BOOT_SPRITE_LAST} then
        local bytes = {{}}
        for a = 0x1780, 0x17ff do bytes[#bytes + 1] = string.char(mem:read_u8(a)) end
        for a = 0x1f80, 0x1fff do bytes[#bytes + 1] = string.char(mem:read_u8(a)) end
        for a = 0x2780, 0x27ff do bytes[#bytes + 1] = string.char(mem:read_u8(a)) end
        out:write(table.concat(bytes))
    end
    if idx == {HOWTO_HOUSE_FRAME} then
        local vout, verr = io.open({str(vram_bin)!r}, "wb")
        if not vout then io.stderr:write(tostring(verr)); os.exit(3) end
        local vbytes = {{}}
        for a = 0x0000, 0x0fff do vbytes[#vbytes + 1] = string.char(mem:read_u8(a)) end
        vout:write(table.concat(vbytes))
        vout:close()
        out:close()
        manager.machine:exit()
    end
end)
""")
        env = dict(os.environ)
        env.setdefault("SDL_VIDEODRIVER", "dummy")
        env.setdefault("SDL_AUDIODRIVER", "dummy")
        proc = subprocess.run(
            [str(Path(mame_bin).resolve()), "mappy",
             "-rompath", str(Path(rom_dir).resolve()),
             "-video", "none", "-sound", "none", "-nothrottle",
             "-skip_gameinfo", "-noreadconfig",
             "-homepath", str(tmp_path),
             "-cfg_directory", str(tmp_path / "cfg"),
             "-nvram_directory", str(tmp_path / "nvram"),
             "-autoboot_script", str(lua)],
            cwd=tmp_path, env=env, stdin=subprocess.DEVNULL,
            capture_output=True, text=True, timeout=120,
        )
        if proc.returncode != 0:
            raise AssetError(f"MAME failed while tracing boot sprites: {proc.stderr.strip()}")
        raw = spr_bin.read_bytes()
        vram_1975 = vram_bin.read_bytes()

    total_frames = BOOT_SPRITE_LAST - BOOT_SPRITE_FIRST + 1
    if len(raw) != total_frames * 384:
        raise AssetError(f"Expected {total_frames * 384} sprite RAM bytes, got {len(raw)}")

    # Unroll visible on-screen 16x16 sprites per frame in draw order and group consecutive
    # identical frames into keyframe steps.
    gfx_offs = ((0, 1), (2, 3))
    per_frame_sprites = []
    for i in range(total_frames):
        chunk = raw[i * 384:(i + 1) * 384]
        s1, s2, s3 = chunk[0:128], chunk[128:256], chunk[256:384]
        frame_sprites = []
        for slot in range(64):
            ux, uy, vis, sp, col, cols, rows, fh, fv = _decode_slot_upright(s1, s2, s3, slot)
            if not vis:
                continue
            for r in range(rows):
                for c in range(cols):
                    ox = ux + 16 * c
                    oy = uy + 16 * r
                    if ox + 16 <= 0 or ox >= SCREEN_W or oy + 16 <= 0 or oy >= SCREEN_H:
                        continue
                    by = ((cols - 1) - c) ^ ((cols - 1) * fh)
                    bx = r ^ ((rows - 1) * fv)
                    sub_sp = (sp + gfx_offs[by][bx]) & 0x7F
                    if col != 0 or not (0 <= sub_sp < 20):
                        raise AssetError(
                            f"Unexpected boot sprite at idle frame {BOOT_SPRITE_FIRST + i}: "
                            f"col={col}, sub_sp={sub_sp}"
                        )
                    frame_sprites.append((ox, oy, sub_sp, fh, fv))
        per_frame_sprites.append(tuple(frame_sprites))

    runs = []
    start_idx = 0
    for i in range(1, total_frames + 1):
        if i == total_frames or per_frame_sprites[i] != per_frame_sprites[start_idx]:
            runs.append((per_frame_sprites[start_idx], i - start_idx))
            start_idx = i

    lines = [
        f"# Boot sprite-parade keyframe animation extracted by asset-rip ({mame_revision()}).\n",
        "# Screen space: upright portrait [0..1] x [0..1] (reference 224 x 288 px).\n",
        "# Time unit: real seconds (1 step = 0.0165 s).\n",
        "# Format:\n",
        "#   STEP <hold_seconds> <sprite_count>\n",
        "#   SPRITE <rel_x> <rel_y> <frame_index> <flip_h> <flip_v>\n",
    ]

    for sprites, frame_span in runs:
        hold_sec = frame_span * FRAME_SEC
        lines.append(f"STEP {hold_sec:.9f} {len(sprites)}\n")
        for ox, oy, frame_idx, fh, fv in sprites:
            rel_x = ox / SCREEN_W
            rel_y = oy / SCREEN_H
            lines.append(f"SPRITE {rel_x:+.12f} {rel_y:+.12f} {frame_idx} {fh} {fv}\n")

    # Self-verify: play back the parsed keyframe STEP/SPRITE strings using dt=0.0165s.
    parsed_steps = []
    it = iter(lines)
    for ln in it:
        if ln.startswith("STEP "):
            _, hold_s, cnt_s = ln.split()
            sp_list = []
            for _ in range(int(cnt_s)):
                parts = next(it).split()
                sp_list.append((
                    float(parts[1]), float(parts[2]),
                    int(parts[3]), int(parts[4]), int(parts[5]),
                ))
            parsed_steps.append((float(hold_s), sp_list))

    step_idx = 0
    step_elapsed = 0.0
    cached_step = -1
    cached_digest = None
    for i in range(total_frames):
        frame = BOOT_SPRITE_FIRST + i
        while step_idx < len(parsed_steps) and step_elapsed + 1e-9 >= parsed_steps[step_idx][0]:
            step_elapsed -= parsed_steps[step_idx][0]
            step_idx += 1
        if step_idx >= len(parsed_steps):
            raise AssetError(f"Boot sprite keyframes ended early at idle frame {frame}")
        if step_idx != cached_step:
            raw_bytes = _render_keyframe_sprites_to_raw_raster(
                parsed_steps[step_idx][1], sprites_upright, argb_list, sprite_lut
            )
            cached_digest = hashlib.sha256(raw_bytes).hexdigest()
            cached_step = step_idx
        if cached_digest != master.digest(frame):
            raise AssetError(
                f"Keyframe step playback mismatch at idle frame {frame}: "
                f"got {cached_digest[:16]}…, expected {master.digest(frame)[:16]}…"
            )
        step_elapsed += FRAME_SEC

    return "".join(lines), vram_1975


def extract_demo_play_inputs(rom_3_1d):
    """Extract relative demo-play input steps from mpx_3.1d $A88E-$A8F5 (terminated by $FF at $A8F6).

    Entry [0] ($A88E: 00 01) is consumed on the final intro frame (idle 3767).
    Entries [1..N] ($A890-$A8F5) drive Round 1 demo-play from idle 3768 onward.
    Per $A82F-$A83A: (cmd & 1) != 0 pulses door open ($1408) while preserving
    previous move_x ($1405); otherwise bit 3 = LEFT (-1), bit 1 = RIGHT (+1).
    Duration byte 0 means 256 frames.
    """
    base = 0x088E
    end = 0x08F6
    if len(rom_3_1d) <= end or rom_3_1d[end] != 0xFF:
        raise AssetError("mpx_3.1d missing expected $FF terminator at $A8F6")

    lines = [
        "# Relative demo-play input steps extracted from mpx_3.1d $A890-$A8F5 (after intro step 0)\n",
        "# Format: STEP\tdur_sec\tmove_x\taction_door\n",
    ]
    cur_move_x = 0
    for idx, off in enumerate(range(base, end, 2)):
        cmd = rom_3_1d[off]
        dur = rom_3_1d[off + 1]
        frames = 256 if dur == 0 else dur
        action_door = 1 if (cmd & 0x01) else 0
        if not action_door:
            if cmd & 0x08:
                cur_move_x = -1
            elif cmd & 0x02:
                cur_move_x = 1
            else:
                cur_move_x = 0
        if idx == 0:
            continue
        dur_sec = frames * FRAME_SEC
        lines.append(f"STEP\t{dur_sec:.9f}\t{cur_move_x}\t{action_door}\n")
    return "".join(lines)


def record_demo_cat_decisions(out_dir, mame_bin, rom_dir):
    output = Path(out_dir) / "data/demo_cat_decisions.tsv"
    cmd = [sys.executable, str(ROOT / "tools" / "cat-choices.py"), "idle",
           "--from", "3632", "--to", "5265", "--demo-trace",
           "--mame", str(mame_bin), "--rom-path", str(rom_dir), "--out", str(output)]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise AssetError("demo cat decision recording failed: " + proc.stdout + proc.stderr)
    decisions = [line for line in output.read_text().splitlines()
                 if line.startswith(("M ", "G "))]
    if not decisions:
        raise AssetError("demo cat decision recording produced no decisions")


def load_recorded_digests(path):
    if not Path(path).exists():
        raise AssetError(f"No recorded asset digests at {path}; run with --update")
    mame_rev = None
    digests = {}
    for line in Path(path).read_text().splitlines():
        words = line.split("#", 1)[0].split()
        if not words:
            continue
        if words[0] == "mame":
            mame_rev = " ".join(words[1:])
        elif len(words) == 2 and len(words[0]) == 64:
            digests[words[1]] = words[0]
        else:
            raise AssetError(f"{path}: malformed line: {line!r}")
    return mame_rev, digests


def write_recorded_digests(path, mame_rev, digests):
    lines = [
        "# SHA-256 digests of active runtime assets generated in assets/.\n",
        "# A PNG is digested by its decoded pixels (b\"rgba8 WxH\\n\" + RGBA rows), not its\n",
        "# file bytes, so the digest does not depend on the zlib that compressed it;\n",
        "# other files by their bytes. See asset_digest() in tools/asset-rip.py.\n",
        "# Regenerate and verify with: python3 tools/asset-rip.py\n",
        f"mame {mame_rev}\n",
    ]
    for name in sorted(digests):
        lines.append(f"{digests[name]}  {name}\n")
    Path(path).write_text("".join(lines))


def concat_strips_16(strips):
    total_w = sum(w for w, _, _ in strips)
    out = bytearray(total_w * 16 * 4)
    x_off = 0
    for w, h, rgba in strips:
        assert h == 16
        row_bytes = w * 4
        for y in range(16):
            dst = (y * total_w + x_off) * 4
            src = y * row_bytes
            out[dst:dst + row_bytes] = rgba[src:src + row_bytes]
        x_off += w
    return total_w, 16, bytes(out)


def build_goro_strip(sprites, rgb_list, sprite_lut):
    # 0..7: standard walk/jump/stunned (pal 0)
    # 8: front sit / hiding behind item (0x27, pal 0)
    # 9: wave-swept blink (0x0E, pal 15)
    # 10: surprised, Mappy took the item he hid behind (0x7E, pal 0)
    # 11: the 1000 sign he holds up (0x7F, pal 0); 12: the same sign once he walks (pal 3)
    return concat_strips_16([
        build_anim_strip(sprites, GORO_ANIM_SPRITES, rgb_list, sprite_lut, palette=0),
        build_anim_strip(sprites, (0x27,), rgb_list, sprite_lut, palette=0),
        build_anim_strip(sprites, (0x0E,), rgb_list, sprite_lut, palette=15),
        build_anim_strip(sprites, (0x7E, 0x7F), rgb_list, sprite_lut, palette=0),
        build_anim_strip(sprites, (0x7F,), rgb_list, sprite_lut, palette=3),
    ])


def build_meowky_strip(sprites, rgb_list, sprite_lut):
    # 0..7: standard walk/jump/stunned (pal 0)
    # 8: pancake / door-crushed (0x7B, pal 0)
    # 9: wave-swept blink (0x16, pal 15)
    # 10: pancake blink (0x7B, pal 15)
    return concat_strips_16([
        build_anim_strip(sprites, MEOWKY_ANIM_SPRITES, rgb_list, sprite_lut, palette=0),
        build_anim_strip(sprites, (0x7B,), rgb_list, sprite_lut, palette=0),
        build_anim_strip(sprites, (0x16,), rgb_list, sprite_lut, palette=15),
        build_anim_strip(sprites, (0x7B,), rgb_list, sprite_lut, palette=15),
    ])


def build_microwave_strip(sprites, rgb_list, sprite_lut):
    """48 x 32 RGBA microwave wave: $32 over $33 in palettes 0, 1, 2 (one 16 x 32 frame each)."""
    width, height = 48, 32
    rgba = bytearray(width * height * 4)
    for pal in (0, 1, 2):
        for half, sid in enumerate((0x32, 0x33)):
            _, _, part = build_anim_strip(sprites, (sid,), rgb_list, sprite_lut, palette=pal)
            for py in range(16):
                src = py * 16 * 4
                dst = ((half * 16 + py) * width + pal * 16) * 4
                rgba[dst:dst + 64] = part[src:src + 64]
    return width, height, rgba


def build_wave_scores_strip(sprites, rgb_list, sprite_lut):
    # 0x40..0x4B (00, 2, 4, 8, 12, 16, 20, 30, 40, 50, 60, x2) x palettes 0..2 = 36 frames
    strips = []
    for sid in range(0x40, 0x4C):
        for pal in (0, 1, 2):
            strips.append(build_anim_strip(sprites, (sid,), rgb_list, sprite_lut, palette=pal))
    return concat_strips_16(strips)


def rip_all(rom_dir, out_dir, mame_bin, masters_dir=MASTERS, tmp_dir=TMP_DIR):
    roms = read_romset(Path(rom_dir) / "mappy.zip")
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    tmp_dir = Path(tmp_dir)
    tmp_dir.mkdir(parents=True, exist_ok=True)

    rgb_list, argb_list, char_lut, sprite_lut = decode_palette(
        roms["mp1-5.5b"], roms["mp1-6.4c"], roms["mp1-7.5k"]
    )
    sprites = decode_sprites_upright(roms["mp1_6.3m"], roms["mp1_7.3n"])
    tiles = decode_tiles_upright(roms["mp1_5.3b"])

    # Active runtime assets in grouped subdirectories of assets/:
    mw, mh, m_rgba = build_anim_strip(sprites, MAPPY_ANIM_SPRITES, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/mappy.png", mw, mh, m_rgba)

    gw, gh, g_rgba = build_goro_strip(sprites, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/goro.png", gw, gh, g_rgba)

    kw, kh, k_rgba = build_meowky_strip(sprites, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/meowky.png", kw, kh, k_rgba)

    lw, lh, l_rgba = build_mappy_logo(sprites, rgb_list, sprite_lut, roms["mpx_3.1d"])
    write_rgba_png(out_dir / "ui/mappy_logo.png", lw, lh, l_rgba)

    nw, nh, n_rgba = build_namco_logo(tiles, rgb_list, char_lut, roms["mpx_3.1d"])
    write_rgba_png(out_dir / "ui/namco_logo.png", nw, nh, n_rgba)

    rr_w, rr_h, rr_rgba = build_round_rose(tiles, rgb_list, char_lut)
    write_rgba_png(out_dir / "ui/round_rose.png", rr_w, rr_h, rr_rgba)

    rf_w, rf_h, rf_rgba = build_round_five(tiles, rgb_list, char_lut)
    write_rgba_png(out_dir / "ui/round_five.png", rf_w, rf_h, rf_rgba)

    rt_w, rt_h, rt_rgba = build_round_ten(tiles, rgb_list, char_lut)
    write_rgba_png(out_dir / "ui/round_ten.png", rt_w, rt_h, rt_rgba)

    hr_w, hr_h, hr_rgba = build_hurry_strip(sprites, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "ui/hurry.png", hr_w, hr_h, hr_rgba)

    lb_w, lb_h, lb_rgba = build_life_badge(tiles, rgb_list, char_lut)
    write_rgba_png(out_dir / "ui/life_badge.png", lb_w, lb_h, lb_rgba)

    go_w, go_h, go_rgba = build_game_over_sprite(sprites, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "ui/game_over.png", go_w, go_h, go_rgba)

    ttf_path = out_dir / "fonts/mappy.ttf"
    ttf_path.parent.mkdir(parents=True, exist_ok=True)
    ttf_tmp = ttf_path.with_suffix(".ttf.tmp")
    ttf_tmp.write_bytes(build_mappy_ttf(tiles))
    ttf_tmp.replace(ttf_path)

    boot_tsv, vram_1975 = extract_boot_sprite_test(
        mame_bin, rom_dir, sprites, argb_list, sprite_lut, masters_dir
    )
    tsv_path = out_dir / "data/boot_sprite_test.tsv"
    tsv_path.parent.mkdir(parents=True, exist_ok=True)
    tsv_path.write_text(boot_tsv)

    demo_tsv = extract_demo_play_inputs(roms["mpx_3.1d"])
    demo_tsv_path = out_dir / "data/demo_play_inputs.tsv"
    demo_tsv_path.parent.mkdir(parents=True, exist_ok=True)
    demo_tsv_path.write_text(demo_tsv)
    record_demo_cat_decisions(out_dir, mame_bin, rom_dir)

    house_parts = build_reusable_house_assets(tiles, rgb_list, char_lut, vram_1975)
    for fname, (pw, ph, prgba) in house_parts.items():
        write_rgba_png(out_dir / fname, pw, ph, prgba)

    t5_w, t5_h, t5_rgba = build_top5_roof(tiles, rgb_list, char_lut, roms["mp1_2.1c"], group=4)
    write_rgba_png(out_dir / "house/top5_roof.png", t5_w, t5_h, t5_rgba)

    cr_w, cr_h, cr_rgba = build_top5_roof(tiles, rgb_list, char_lut, roms["mp1_2.1c"], group=5)
    write_rgba_png(out_dir / "house/credit_roof.png", cr_w, cr_h, cr_rgba)

    for rname, maddr, grp in (
        ("house/roof_green.png", 0xD560, 6),
        ("house/roof_blue.png", 0xD560, 4),
        ("house/roof_attic_blue.png", 0xD5D8, 4),
        ("house/roof_attic_red.png", 0xD5D8, 5),
        ("house/roof_attic_green.png", 0xD5D8, 6),
        ("house/roof_bell_blue.png", 0xD614, 4),
        ("house/roof_bell_red.png", 0xD614, 5),
        ("house/roof_bell_green.png", 0xD614, 6),
        ("house/roof_twin_blue.png", 0xD59C, 4),
        ("house/roof_twin_red.png", 0xD59C, 5),
        ("house/roof_twin_green.png", 0xD59C, 6),
    ):
        rw, rh, r_rgba = build_full_roof(tiles, rgb_list, char_lut, roms["mp1_2.1c"], maddr, grp)
        write_rgba_png(out_dir / rname, rw, rh, r_rgba)
        if "roof_twin" in rname:
            # Only the twin roof has tiles in the row above (map row 0: the tips of its towers).
            tw, th, t_rgba = build_full_roof(tiles, rgb_list, char_lut, roms["mp1_2.1c"], maddr, grp, top_row=True)
            write_rgba_png(out_dir / rname.replace(".png", "_top.png"), tw, th, t_rgba)

    gs_w, gs_h, gs_rgba = build_gosenzo_strip(sprites, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/gosenzo.png", gs_w, gs_h, gs_rgba)

    br_w, br_h, br_rgba = build_balloon_red_strip(sprites, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/balloon_red.png", br_w, br_h, br_rgba)

    bg_w, bg_h, bg_rgba = build_balloon_goro_strip(sprites, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/balloon_goro.png", bg_w, bg_h, bg_rgba)

    mn_w, mn_h, mn_rgba = build_music_note_sprite(sprites, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "ui/music_note.png", mn_w, mn_h, mn_rgba)

    bs_w, bs_h, bs_rgba = build_bonus_stage_bg(tiles, rgb_list, char_lut, roms["mp1_2.1c"])
    write_rgba_png(out_dir / "house/bonus_stage.png", bs_w, bs_h, bs_rgba)

    tf_w, tf_h, tf_rgba = build_trap_floor_strip(tiles, rgb_list, char_lut)
    write_rgba_png(out_dir / "house/trap_floor.png", tf_w, tf_h, tf_rgba)

    tp_w, tp_h, tp_rgba = build_extra_tiles_strip(tiles, rgb_list, char_lut)
    write_rgba_png(out_dir / "house/extra_tiles.png", tp_w, tp_h, tp_rgba)

    dn_w, dn_h, dn_rgba = build_door_normal_strip(tiles, rgb_list, char_lut)
    write_rgba_png(out_dir / "house/door_normal.png", dn_w, dn_h, dn_rgba)

    dp_w, dp_h, dp_rgba = build_door_power_strip(tiles, rgb_list, char_lut)
    write_rgba_png(out_dir / "house/door_power.png", dp_w, dp_h, dp_rgba)

    dpo_w, dpo_h, dpo_rgba = build_door_power_open_strip(tiles, rgb_list, char_lut)
    write_rgba_png(out_dir / "house/door_power_open.png", dpo_w, dpo_h, dpo_rgba)

    it_w, it_h, it_rgba = build_anim_strip(sprites, (0x20, 0x21, 0x22, 0x23, 0x24), rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/items.png", it_w, it_h, it_rgba)

    sc_w, sc_h, sc_rgba = build_anim_strip(sprites, (0x28, 0x29, 0x2A, 0x2B, 0x2C), rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/item_scores.png", sc_w, sc_h, sc_rgba)

    # Bell of rounds 8-10: two swing pictures, then the 1000 sign of a Goro it hits (pal 0).
    bl_w, bl_h, bl_rgba = build_anim_strip(sprites, (0x25, 0x26, 0x4F), rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/bell.png", bl_w, bl_h, bl_rgba)

    mul_w, mul_h, mul_rgba = build_multipliers_strip(sprites, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/multipliers.png", mul_w, mul_h, mul_rgba)

    ws_w, ws_h, ws_rgba = build_wave_scores_strip(sprites, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/wave_scores.png", ws_w, ws_h, ws_rgba)

    mw_w, mw_h, mw_rgba = build_microwave_strip(sprites, rgb_list, sprite_lut)
    write_rgba_png(out_dir / "sprites/microwave.png", mw_w, mw_h, mw_rgba)

    # Unused raw reference dumps in tmp/:
    sw, sh, s_rgba = build_sprite_sheet(sprites, rgb_list, sprite_lut)
    write_rgba_png(tmp_dir / "sprites.png", sw, sh, s_rgba)

    tw, th, t_rgba = build_tile_sheet(tiles, rgb_list, char_lut)
    write_rgba_png(tmp_dir / "tiles.png", tw, th, t_rgba)

    pal_doc = {
        "master_argb": [f"0x{c:08X}" for c in argb_list],
        "char_clut": [char_lut[i * 4:(i + 1) * 4] for i in range(64)],
        "sprite_clut": [sprite_lut[i * 16:(i + 1) * 16] for i in range(16)],
    }
    (tmp_dir / "palette.json").write_text(json.dumps(pal_doc, indent=2) + "\n")

    write_waveforms_wav(tmp_dir / "waveforms.wav", roms["mp1-3.3m"])

    produced = (
        "sprites/mappy.png",
        "sprites/goro.png",
        "sprites/meowky.png",
        "sprites/gosenzo.png",
        "sprites/balloon_red.png",
        "sprites/balloon_goro.png",
        "sprites/items.png",
        "sprites/item_scores.png",
        "sprites/bell.png",
        "sprites/multipliers.png",
        "sprites/wave_scores.png",
        "sprites/microwave.png",
        "ui/mappy_logo.png",
        "ui/namco_logo.png",
        "ui/round_rose.png",
        "ui/round_five.png",
        "ui/round_ten.png",
        "ui/hurry.png",
        "ui/music_note.png",
        "ui/life_badge.png",
        "ui/game_over.png",
        "house/bonus_stage.png",
        "house/trap_floor.png",
        "house/roof.png",
        "house/roof_green.png",
        "house/roof_blue.png",
        "house/roof_attic_blue.png",
        "house/roof_attic_red.png",
        "house/roof_attic_green.png",
        "house/roof_bell_blue.png",
        "house/roof_bell_red.png",
        "house/roof_bell_green.png",
        "house/roof_twin_blue.png",
        "house/roof_twin_red.png",
        "house/roof_twin_green.png",
        "house/roof_twin_blue_top.png",
        "house/roof_twin_red_top.png",
        "house/roof_twin_green_top.png",
        "house/extra_tiles.png",
        "house/top5_roof.png",
        "house/credit_roof.png",
        "house/walls.png",
        "house/beam.png",
        "house/foundation.png",
        "house/foundation_caps.png",
        "house/door_normal.png",
        "house/door_power.png",
        "house/door_power_open.png",
        "fonts/mappy.ttf",
        "data/boot_sprite_test.tsv",
        "data/demo_play_inputs.tsv",
        "data/demo_cat_decisions.tsv",
    )
    return {name: asset_digest(out_dir / name) for name in produced}


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--update", action="store_true",
                        help="record generated SHA-256 digests in tests/masters/assets.sha256")
    parser.add_argument("--rom-path", type=Path, default=ROOT)
    parser.add_argument("--out-dir", type=Path, default=ASSETS_DIR)
    parser.add_argument("--tmp-dir", type=Path, default=TMP_DIR)
    parser.add_argument("--mame", type=Path, default=MAME)
    parser.add_argument("--digests", type=Path, default=DIGESTS_PATH)
    parser.add_argument("--masters", type=Path, default=MASTERS, help=argparse.SUPPRESS)
    args = parser.parse_args()

    try:
        mame_rev = mame_revision()
        digests = rip_all(args.rom_path, args.out_dir, args.mame, args.masters, args.tmp_dir)
        for name, digest in sorted(digests.items()):
            size = (args.out_dir / name).stat().st_size
            print(f"  {name:22s} {size:8d} B  {digest[:16]}…")

        if args.update or not args.digests.exists():
            write_recorded_digests(args.digests, mame_rev, digests)
            print(f"Recorded {args.digests}")
            return 0

        rec_rev, rec_digests = load_recorded_digests(args.digests)
        if rec_rev != mame_rev:
            print(f"Differs from {args.digests}: MAME {mame_rev}, recorded {rec_rev}", file=sys.stderr)
            return 1
        if set(rec_digests) != set(digests):
            print(f"Differs from {args.digests}: file list {sorted(digests)} != {sorted(rec_digests)}",
                  file=sys.stderr)
            return 1
        for name in sorted(digests):
            if digests[name] != rec_digests[name]:
                print(f"Differs from {args.digests}: {name} SHA-256 {digests[name]}, "
                      f"recorded {rec_digests[name]}", file=sys.stderr)
                return 1
        print(f"Matches {args.digests}")
        return 0
    except (AssetError, MasterError, OSError) as error:
        print(f"asset-rip: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
