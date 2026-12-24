#!/usr/bin/env python3
"""sync-assets: build defold/generated/ from assets/ for the Defold port.

Defold can only use files inside its project folder, and the game's assets stay in assets/ (the
local source directory), so this tool makes the derived files the Defold project reads:

    defold/generated/atlas.png       every image of assets/{sprites,house,ui} packed on one texture,
                                     a white block, 8x8 reference cells and 48x48 coverage masks per glyph
                                     of assets/fonts/PatrickHand-Regular.ttf, drawn by SDL_ttf like reimpl does
                                     (tools/defold/glyph-cells.cpp)
    defold/generated/atlas_map.lua   where each image and glyph sits on atlas.png
    defold/generated/audio/*.wav     copies of assets/audio/*.wav
    defold/generated/audio.go        a game object with two sound components per sound: NAME
                                     (plays once) and NAME_loop (loops until stopped), for the
                                     game's "NAME" and "loop:NAME" commands (main/audio.lua)
    defold/generated/data/*.tsv      copies of the data files of assets/data/ the game reads,
                                     bundled through custom_resources in game.project
    defold/generated/icon/           the app icon, defold/icon/police_mouse.png on light blue:
                                     Android's sizes, mappy.ico (Windows), mappy.icns (macOS)
    defold/generated/bundle/         files for the Android package (bundle_resources): the adaptive
                                     icon, which each phone cuts to its own shape
    defold/generated/gamecontrollerdb.txt  Defold's SDL database plus project gamepad mappings

The sources are checked against tests/masters/{assets,sounds}.sha256. Files are rewritten
only when their contents change. tools/defold/build.sh runs this before every build.

    python3 tools/defold/sync-assets.py [--quiet]
"""

import argparse
import io
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "assets"
OUT = ROOT / "defold" / "generated"
sys.path.insert(0, str(ROOT / "tools/lib"))
import runtime_assets  # noqa: E402

IMAGE_DIRS = ("sprites", "house", "ui")
AUDIO_DIR = ASSETS / "audio"
FONT = runtime_assets.FONT
GLYPH_TOOL_SRC = ROOT / "tools" / "defold" / "glyph-cells.cpp"
GLYPH_HEADER = ROOT / "reimpl/src/platform/font_cell.hpp"
GLYPH = 8  # fixed grid shared with the SDL renderer
FONT_SCALE = 6
PAD = 2            # empty pixels around every packed piece, so nearest sampling never bleeds
ATLAS_W = 1024
# Code points tried for glyphs; a glyph is kept when the font provides it and it draws at least
# one pixel (the space is always kept).
GLYPH_RANGES = ((0x20, 0x5B), (0xA9, 0xAA), (0xD7, 0xD8), (0x221E, 0x221F), (0x2500, 0x2501))


class SyncError(Exception):
    pass


def glyph_tool():
    # Built into build/ (outside Git) and rebuilt whenever its source is newer.
    exe = ROOT / "build" / "defold-tools" / "glyph-cells"
    if exe.exists() and exe.stat().st_mtime >= max(GLYPH_TOOL_SRC.stat().st_mtime, GLYPH_HEADER.stat().st_mtime):
        return exe
    exe.parent.mkdir(parents=True, exist_ok=True)
    try:
        flags = subprocess.run(["pkg-config", "--cflags", "--libs", "SDL2_ttf"], check=True,
                               capture_output=True, text=True).stdout.split()
        subprocess.run(["g++", "-std=c++17", "-O1", "-o", str(exe), str(GLYPH_TOOL_SRC)] + flags,
                       check=True, capture_output=True, text=True)
    except (OSError, subprocess.CalledProcessError) as exc:
        detail = getattr(exc, "stderr", "") or str(exc)
        raise SyncError(f"cannot build {GLYPH_TOOL_SRC.relative_to(ROOT)} (needs g++ and SDL2_ttf, "
                        f"as for make reimpl):\n{detail}")
    return exe


def collect_glyphs():
    # The cells come from SDL_ttf itself (see glyph-cells.cpp), so they match reimpl pixel for pixel.
    ranges = [str(v) for r in GLYPH_RANGES for v in r]
    try:
        out = subprocess.run([str(glyph_tool()), str(FONT)] + ranges, check=True,
                             capture_output=True, text=True).stdout
    except subprocess.CalledProcessError as exc:
        raise SyncError(f"glyph-cells failed:\n{exc.stderr}")
    glyphs = {}
    for line in out.splitlines():
        cp, w, h, bits, coverage = line.split()
        cp, w, h = int(cp), int(w), int(h)
        if (w, h) != (GLYPH, GLYPH):
            raise SyncError(f"glyph U+{cp:04X} is {w}x{h}, expected {GLYPH}x{GLYPH}")
        if cp != 0x20 and "1" not in bits:
            continue
        glyphs[cp] = (Image.frombytes("L", (GLYPH, GLYPH), bytes(255 if b == "1" else 0 for b in bits)),
                      Image.frombytes("L", (GLYPH * FONT_SCALE,) * 2, bytes.fromhex(coverage)))
    for char in " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!#-./=?©×∞─":
        if ord(char) not in glyphs:
            raise SyncError(f"Missing game glyph: {char!r}")
    return glyphs


def pack(pieces):
    """Shelf packing, tallest first then by name. pieces: name -> (w, h). Returns name -> (x, y), height."""
    order = sorted(pieces, key=lambda n: (-pieces[n][1], n))
    x = y = shelf_h = 0
    placed = {}
    for name in order:
        w, h = pieces[name]
        if w + 2 * PAD > ATLAS_W:
            raise SyncError(f"{name} is wider than the atlas")
        if x + w + 2 * PAD > ATLAS_W:
            y += shelf_h
            x = shelf_h = 0
        placed[name] = (x + PAD, y + PAD)
        x += w + 2 * PAD
        shelf_h = max(shelf_h, h + 2 * PAD)
    height = 1
    while height < y + shelf_h:
        height *= 2
    return placed, height


def lua_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def write_if_changed(path, data):
    if path.exists() and path.read_bytes() == data:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    return True


def build():
    image_paths = sorted(p for d in IMAGE_DIRS for p in (ASSETS / d).glob("*.png"))
    try:
        media = runtime_assets.check()
    except (runtime_assets.AssetError, OSError) as exc:
        raise SyncError(f"{exc}. Run make rip-assets from the repository root (see docs/setup.md).") from exc
    expected = {ASSETS / p for p in media}
    unexpected = (set(image_paths) | set(AUDIO_DIR.glob("*.wav"))) - expected
    if unexpected:
        raise SyncError(f"Unlisted asset: {min(unexpected)}")

    images = {p.relative_to(ASSETS).with_suffix("").as_posix(): Image.open(p).convert("RGBA")
              for p in image_paths}
    glyphs = collect_glyphs()

    pieces = {name: img.size for name, img in images.items()}
    pieces["@white"] = (4, 4)
    stride = GLYPH + 1
    glyph_cols = 8  # fit beside the tallest sprite sheets on the 1024px atlas
    glyph_rows = (len(glyphs) + glyph_cols - 1) // glyph_cols
    pieces["@glyphs"] = (glyph_cols * stride, glyph_rows * stride)
    pieces["@smooth"] = tuple(side * FONT_SCALE for side in pieces["@glyphs"])
    placed, height = pack(pieces)

    atlas = Image.new("RGBA", (ATLAS_W, height), (0, 0, 0, 0))
    for name, img in images.items():
        atlas.paste(img, placed[name])
    wx, wy = placed["@white"]
    atlas.paste(Image.new("RGBA", (4, 4), (255, 255, 255, 255)), (wx, wy))
    gx0, gy0 = placed["@glyphs"]
    hx, hy = placed["@smooth"]
    glyph_pos = {}
    white_glyph = Image.new("RGBA", (GLYPH, GLYPH), (255, 255, 255, 255))
    smooth_white = Image.new("RGBA", (GLYPH * FONT_SCALE,) * 2, (255, 255, 255, 255))
    for i, cp in enumerate(sorted(glyphs)):
        gx = gx0 + (i % glyph_cols) * stride
        gy = gy0 + (i // glyph_cols) * stride
        atlas.paste(white_glyph, (gx, gy), glyphs[cp][0])
        atlas.paste(smooth_white, (hx + (gx - gx0) * FONT_SCALE, hy + (gy - gy0) * FONT_SCALE), glyphs[cp][1])
        glyph_pos[cp] = (gx, gy)

    png = io.BytesIO()
    atlas.save(png, format="PNG", optimize=False, compress_level=9)

    lines = [
        "-- Generated by tools/defold/sync-assets.py from assets/: do not edit.",
        "-- Where each image of assets/ and each glyph of PatrickHand-Regular.ttf sits on atlas.png (pixels, top-left origin).",
        "return {",
        f"\twidth = {ATLAS_W},",
        f"\theight = {height},",
        f"\tglyph_size = {GLYPH},",
        f"\tfont_scale = {FONT_SCALE},",
        f"\tfont_u = {(hx - FONT_SCALE * gx0) / ATLAS_W},",
        f"\tfont_v = {1 - FONT_SCALE + (FONT_SCALE * gy0 - hy) / height},",
        f"\twhite = {{ x = {wx + 1}, y = {wy + 1}, w = 2, h = 2 }},",
        "\timages = {",
    ]
    for name in sorted(images):
        x, y = placed[name]
        w, h = images[name].size
        lines.append(f"\t\t[{lua_string(name)}] = {{ x = {x}, y = {y}, w = {w}, h = {h} }},")
    lines.append("\t},")
    lines.append("\tglyphs = {")
    for cp in sorted(glyph_pos):
        x, y = glyph_pos[cp]
        lines.append(f"\t\t[{cp}] = {{ x = {x}, y = {y} }},")
    lines.append("\t},")
    lines.append("}")

    changed = write_if_changed(OUT / "atlas.png", png.getvalue())
    changed |= write_if_changed(OUT / "atlas_map.lua", ("\n".join(lines) + "\n").encode())
    n_sounds, sounds_changed = build_audio()
    data_changed = build_data()
    data_changed |= build_icons()
    return len(images), len(glyphs), n_sounds, (ATLAS_W, height), changed or sounds_changed or data_changed


def build_gamepads():
    # Setting input.gamepad_database replaces the built-in database, not just one device.
    directory = subprocess.check_output(
        ["bash", "-c", "source tools/defold/common.sh && defold_default_dir"], cwd=ROOT, text=True
    ).rstrip("\n")
    bob = Path(directory) / "bob.jar"
    try:
        with zipfile.ZipFile(bob) as jar:
            defaults = jar.read("builtins/input/gamecontrollerdb.txt")
    except (OSError, zipfile.BadZipFile, KeyError) as exc:
        raise SyncError(f"cannot read gamepad database from {bob}; run bash tools/defold/setup.sh: {exc}") from exc
    extra = (ROOT / "defold" / "input" / "gamecontrollerdb.txt").read_bytes()
    return write_if_changed(OUT / "gamecontrollerdb.txt", defaults.rstrip(b"\n") + b"\n" + extra)


ICON = ROOT / "defold" / "icon" / "police_mouse.png"   # 1024x1024, from the owner; clear background
ICON_BACK = "#8FD3F4"
ICON_CIRCLE = (500, 524, 564)                 # the smallest circle around the figure: x, y, radius
ANDROID_ICON_SIZES = (36, 48, 72, 96, 144, 192)
ADAPTIVE_ICON = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/icon_back"/>
    <foreground android:drawable="@drawable/icon_mappy"/>
</adaptive-icon>
"""


def ico(images):
    """A Windows icon of uncompressed 32-bit pictures, each with its (empty) 1-bit mask, in the
    sizes of the engine's own icon: bob puts it in the program only in that form."""
    entries, blobs, offset = b"", b"", 6 + 16 * len(images)
    for image in images:
        n = image.width
        mask = bytes((n + 31) // 32 * 4 * n)
        pixels = image.transpose(Image.FLIP_TOP_BOTTOM).tobytes("raw", "BGRA")
        blob = struct.pack("<IiiHHIIiiII", 40, n, 2 * n, 1, 32, 0, len(pixels) + len(mask), 0, 0, 0, 0) + pixels + mask
        entries += struct.pack("<BBBBHHII", n % 256, n % 256, 0, 0, 1, 32, len(blob), offset)
        blobs += blob
        offset += len(blob)
    return struct.pack("<HHH", 0, 1, len(images)) + entries + blobs


def build_icons():
    figure = Image.open(ICON).convert("RGBA")
    # The picture was cut out of a green background: no pixel may be greener than it is red or blue.
    red, green, blue, alpha = figure.split()
    green = ImageChops.darker(green, ImageChops.lighter(red, blue))
    figure = Image.merge("RGBA", (red, green, blue, alpha))

    # Android's adaptive icon is 432 pixels at the largest density, of which a phone shows at most
    # the middle 288 and always the middle circle of 264, where the whole figure goes. Drawn here
    # at four times that.
    big = 4 * 432
    scale = 4 * 132 / ICON_CIRCLE[2]
    size = round(figure.width * scale)
    figure = figure.resize((size, size), Image.LANCZOS)
    front = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    front.paste(figure, (round(big / 2 - ICON_CIRCLE[0] * scale), round(big / 2 - ICON_CIRCLE[1] * scale)))
    # The plain icon: what a phone shows, with rounded corners.
    tile = Image.new("RGBA", front.size, ICON_BACK)
    tile.alpha_composite(front)
    tile = tile.crop((4 * 72, 4 * 72, 4 * 360, 4 * 360))
    front = front.resize((432, 432), Image.LANCZOS)
    corners = Image.new("L", tile.size, 0)
    ImageDraw.Draw(corners).rounded_rectangle((0, 0, 1151, 1151), 230, fill=255)
    tile.putalpha(corners)

    def scaled(size):
        return tile.resize((size, size), Image.LANCZOS)

    def packed(image, fmt, **options):
        out = io.BytesIO()
        image.save(out, format=fmt, **options)
        return out.getvalue()

    res = OUT / "bundle" / "android" / "res"
    files = {OUT / "icon" / f"icon_{n}.png": packed(scaled(n), "PNG") for n in ANDROID_ICON_SIZES}
    files[OUT / "icon" / "mappy.ico"] = ico([scaled(n) for n in (16, 24, 32, 48, 64, 96, 128, 256)])
    files[OUT / "icon" / "mappy.icns"] = packed(scaled(1024), "ICNS")
    files[res / "drawable-xxxhdpi" / "icon_mappy.png"] = packed(front, "PNG")
    files[res / "drawable-anydpi-v26" / "icon.xml"] = ADAPTIVE_ICON.encode()
    files[res / "values" / "icon_back.xml"] = (
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        f'    <color name="icon_back">{ICON_BACK}</color>\n</resources>\n').encode()
    changed = False
    for path, data in files.items():
        changed |= write_if_changed(path, data)
    return changed


DATA_FILES = ("demo_cat_decisions.tsv", "demo_play_inputs.tsv")


def build_data():
    """The data files the game reads (attract_sequence.lua), copied to generated/data/ so that
    game.project bundles them (custom_resources) and main/game_loop.lua loads them with
    sys.load_resource; checked against assets.sha256 like the images."""
    paths = [ROOT / "assets" / "data" / name for name in DATA_FILES]
    paths.append(FONT.with_name("OFL.txt"))
    changed = False
    for stale in sorted((OUT / "data").glob("*")) if (OUT / "data").exists() else []:
        if stale.name not in {p.name for p in paths}:
            stale.unlink()
            changed = True
    for path in paths:
        changed |= write_if_changed(OUT / "data" / path.name, path.read_bytes())
    return changed


def build_audio():
    wavs = sorted(AUDIO_DIR.glob("*.wav"))
    changed = False
    for stale in sorted((OUT / "audio").glob("*.wav")) if (OUT / "audio").exists() else []:
        if not (AUDIO_DIR / stale.name).exists():
            stale.unlink()
            changed = True
    go = []
    for wav in wavs:
        changed |= write_if_changed(OUT / "audio" / wav.name, wav.read_bytes())
        for suffix, looping in (("", 0), ("_loop", 1)):
            data = (f'sound: "/generated/audio/{wav.name}"\nlooping: {looping}\n'
                    'group: "master"\ngain: 1.0\n')
            go.append("embedded_components {\n"
                      f'  id: "{wav.stem}{suffix}"\n'
                      '  type: "sound"\n'
                      f"  data: {go_string(data)}\n"
                      "}\n")
    changed |= write_if_changed(OUT / "audio.go", "".join(go).encode())
    return len(wavs), changed


def go_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--quiet", action="store_true", help="print nothing unless something fails")
    ap.add_argument("--skip-gamepads", action="store_true", help="skip bob.jar for Lua-only tests")
    args = ap.parse_args()
    try:
        n_images, n_glyphs, n_sounds, size, changed = build()
        if not args.skip_gamepads:
            changed |= build_gamepads()
    except SyncError as exc:
        print(f"sync-assets: {exc}", file=sys.stderr)
        return 1
    if not args.quiet:
        state = "updated" if changed else "unchanged"
        print(f"sync-assets: {n_images} images and {n_glyphs} glyphs on a {size[0]}x{size[1]} atlas, "
              f"{n_sounds} sounds, {len(DATA_FILES)} data files ({state})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
