#!/usr/bin/env python3
"""sync-assets: build defold/generated/ from assets/ for the Defold port.

Defold can only use files inside its project folder, and the game's assets stay in assets/ (the
local source directory), so this tool makes the derived files the Defold project reads:

    defold/generated/{mappy,goro,meowky}.glb        skinned actors with their Act Lab clips
    defold/generated/{mappy,goro,meowky}_clips.lua  clip names and durations in simulation steps
    defold/generated/gosenzo.{glb,png}             coin mesh and enamel for shader-driven motion
    defold/generated/atlas.png       sprite, house and UI sheets, including SVG art and sampled animation
    defold/generated/atlas_map.lua   positions of the images
    defold/generated/mappy.ttf   unmodified source for Defold's Font resource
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

    python3 tools/defold/sync-assets.py [--quiet] [--render-scale {1,2,4}] [--output-dir PATH]
"""

import argparse
import base64
import io
import json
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

AUDIO_DIR = ASSETS / "audio"
FONT = runtime_assets.FONT
PAD = 2            # empty pixels around every packed piece, so nearest sampling never bleeds
ATLAS_W = 1024

# Logical dimensions consumed by Lua. Validate the generated sheets even on
# machines with no reference PNGs. Names without a prefix come from house-svg.
SVG_SIZES = {
    "beam": (40, 8), "walls": (16, 208), "extra_tiles": (64, 8),
    "foundation": (384, 16), "foundation_caps": (16, 16),
    "bonus_stage": (480, 256), "credit_roof": (216, 40), "top5_roof": (216, 40),
    "roof": (480, 40), "roof_blue": (480, 40), "roof_green": (480, 40),
    "sprites/item_scores": (80, 16), "sprites/multipliers": (240, 16),
    "sprites/wave_scores": (576, 16), "ui/life_badge": (16, 16),
    "ui/round_rose": (8, 16), "ui/round_five": (16, 16), "ui/round_ten": (16, 16),
    "ui/music_note": (16, 16), "ui/game_over": (32, 16), "ui/hurry": (96, 16),
}
for tone in ("red", "blue", "green"):
    for style in ("attic", "bell", "twin"):
        SVG_SIZES[f"roof_{style}_{tone}"] = (480, 40)
    SVG_SIZES[f"roof_twin_{tone}_top"] = (480, 8)


class SyncError(Exception):
    pass


def pack(pieces):
    """Pack the longest sides first. Reuse gaps below tall sheets before adding rows."""
    order = sorted(pieces, key=lambda n: (-max(pieces[n]), -pieces[n][0], n))
    placed = {}
    occupied = []  # padded bounds, sorted by left edge
    bottoms = {0}
    for name in order:
        w, h = (size + 2 * PAD for size in pieces[name])
        if w > ATLAS_W:
            raise SyncError(f"{name} is wider than the atlas")
        for y in sorted(bottoms):
            x = 0
            for left, top, right, bottom in occupied:
                if left >= x + w:
                    break
                if top < y + h and y < bottom:
                    x = max(x, right)
            if x + w <= ATLAS_W:
                placed[name] = (x + PAD, y + PAD)
                occupied.append((x, y, x + w, y + h))
                occupied.sort()
                bottoms.add(y + h)
                break
    height = 1
    while height < max(bottoms):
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


def apply_svg_art(images, scale):
    # Render from the generator directly, never from stale local gallery files.
    try:
        result = subprocess.run(["node", str(ROOT / "tools/house-svg/build.mjs"), "--atlas",
                                 "--render-scale", str(scale)],
                                check=True, stdout=subprocess.PIPE)
    except (FileNotFoundError, subprocess.CalledProcessError) as exc:
        raise SyncError("Check Node.js and run npm ci --prefix tools/house-svg") from exc
    sheets = json.loads(result.stdout)
    # Average the 6x source in premultiplied RGBA to preserve the halo.
    sign = Image.open(io.BytesIO(base64.b64decode(sheets.pop("ui/neon", ""), validate=True))).convert("RGBA")
    if sign.size != (1344, 432) or not sign.getbbox():
        raise SyncError("Invalid or empty neon artwork")
    images["ui/neon"] = sign.resize((224 * scale, 72 * scale), Image.Resampling.BOX)

    frames = sheets.pop("sprites/items", [])
    cell = 16 * scale
    items = Image.new("RGBA", (5 * cell, cell))
    if len(frames) != 5:
        raise SyncError("Expected five 16x16 pickup frames")
    for index, data in enumerate(frames):
        frame = Image.open(io.BytesIO(base64.b64decode(data, validate=True))).convert("RGBA")
        if frame.size != (cell, cell) or not frame.getbbox():
            raise SyncError(f"Invalid or empty pickup SVG frame {index}")
        items.paste(frame, (index * cell, 0))
    images["sprites/items"] = items

    # Preserve the frame indices used by replay commands. Only the two detached
    # placards are drawn from this strip. Goro himself uses a model.
    signs = Image.open(io.BytesIO(base64.b64decode(sheets.pop("sprites/goro_signs"), validate=True))).convert("RGBA")
    if signs.size != (2 * cell, cell) or not signs.getbbox():
        raise SyncError("Expected two 16x16 signs at the end of Goro's strip")
    images["sprites/goro"] = Image.new("RGBA", (13 * cell, cell))
    images["sprites/goro"].paste(signs, (11 * cell, 0))

    if sheets.keys() != SVG_SIZES.keys():
        raise SyncError(f"Unexpected or missing SVG sheets: {sorted(sheets.keys() ^ SVG_SIZES.keys())}")
    for name, data in sheets.items():
        key = name if "/" in name else "house/" + name
        sheet = Image.open(io.BytesIO(base64.b64decode(data, validate=True))).convert("RGBA")
        expected = tuple(n * scale for n in SVG_SIZES[name])
        if sheet.size != expected or not sheet.getbbox():
            raise SyncError(f"Invalid or empty SVG sheet: {key}, expected {expected}")
        images[key] = sheet


def build_actor(name, prefix, count):
    try:
        data = json.loads(subprocess.check_output(["node", str(ROOT / f"tools/{name}-3d/build.mjs"), "--defold"]))
    except (FileNotFoundError, subprocess.CalledProcessError) as exc:
        raise SyncError("Check Node.js, LuaJIT and npm ci --prefix tools/meowky-3d") from exc
    clips = data["actions"]
    if len(clips) != count or any(not c["name"].startswith(f"{prefix}{i:02} ") or c["ticks"] <= 0
                                  for i, c in enumerate(clips, 1)):
        raise SyncError(f"Expected {name} clips {prefix}01–{prefix}{count:02} in order")
    lines = [f"-- Generated with {name}.glb by sync-assets.py.", "return {"]
    for clip in clips:
        lines.append(f'    {{ name = {lua_string(clip["name"])}, ticks = {clip["ticks"]} }},')
    lines.append("}")
    changed = write_if_changed(OUT / f"{name}.glb", base64.b64decode(data["glb"], validate=True))
    changed |= write_if_changed(OUT / f"{name}_clips.lua", ("\n".join(lines) + "\n").encode())
    return changed


def build_gosenzo():
    try:
        data = json.loads(subprocess.check_output(["node", str(ROOT / "tools/gosenzo-3d/build.mjs"), "--defold"]))
    except (FileNotFoundError, subprocess.CalledProcessError) as exc:
        raise SyncError("Check Node.js and run npm ci --prefix tools/house-svg") from exc
    changed = write_if_changed(OUT / "gosenzo.glb", base64.b64decode(data["glb"], validate=True))
    changed |= write_if_changed(OUT / "gosenzo.png", base64.b64decode(data["png"], validate=True))
    return changed


def build(render_scale=1, boot_sprites=False):
    try:
        media = runtime_assets.check()
    except (runtime_assets.AssetError, OSError) as exc:
        raise SyncError(f"{exc}. Run make rip-assets from the repository root (see docs/setup.md).") from exc
    expected = {ASSETS / p for p in media}
    unexpected = set(AUDIO_DIR.glob("*.wav")) - expected
    if unexpected:
        raise SyncError(f"Unlisted asset: {min(unexpected)}")

    # Reference PNGs left by an earlier checkout must never change a game build.
    images = {"ui/namco_logo": Image.open(ASSETS / runtime_assets.NAMCO_LOGO).convert("RGBA")}
    if boot_sprites:
        # Only the window test exercises the original start-up parade (D001).
        try:
            path = runtime_assets.reference_image("sprites/mappy.png")
        except (runtime_assets.AssetError, OSError) as exc:
            raise SyncError(str(exc)) from exc
        images["sprites/mappy"] = Image.open(path).convert("RGBA")

    # Keep original artwork pixel-exact. Vector sheets render at the target resolution.
    def scaled(pair):
        return pair[0] * render_scale, pair[1] * render_scale

    if render_scale != 1:
        images = {name: img.resize(scaled(img.size), Image.Resampling.NEAREST) for name, img in images.items()}
    apply_svg_art(images, render_scale)
    import motion_svg
    try:
        motion = motion_svg.render(render_scale)
    except (OSError, subprocess.CalledProcessError, ValueError) as exc:
        raise SyncError(f"Could not render SVG019–022: {exc}") from exc
    for name, (sheet, _, _) in motion.items():
        images[name] = sheet
    # Pack in game units. UV coordinates are normalized, so the same Lua map
    # addresses both densities, including the animation strips and white texels.
    pieces = {name: (img.width // render_scale, img.height // render_scale) for name, img in images.items()}
    pieces["@white"] = (4, 4)
    placed, height = pack(pieces)

    atlas = Image.new("RGBA", scaled((ATLAS_W, height)), (0, 0, 0, 0))
    for name, img in images.items():
        atlas.paste(img, scaled(placed[name]))
    wx, wy = placed["@white"]
    atlas.paste(Image.new("RGBA", scaled(pieces["@white"]), (255, 255, 255, 255)), scaled((wx, wy)))
    png = io.BytesIO()
    atlas.save(png, format="PNG", optimize=False, compress_level=9)

    lines = [
        "-- Generated by tools/defold/sync-assets.py from assets/: do not edit.",
        "-- Sheet positions on atlas.png (game units, top-left origin).",
        "return {",
        f"\twidth = {ATLAS_W},",
        f"\theight = {height},",
        f"\twhite = {{ x = {wx + 1}, y = {wy + 1}, w = 2, h = 2 }},",
        "\timages = {",
    ]
    for name in sorted(images):
        x, y = placed[name]
        w, h = pieces[name]
        extra = ""
        if name in motion:
            _, count, period = motion[name]
            if count > 1:
                rows = (count + motion_svg.COLUMNS - 1) // motion_svg.COLUMNS
                extra = f", frames = {count}, period = {period}, frame_h = {h // rows}"
        lines.append(f"\t\t[{lua_string(name)}] = {{ x = {x}, y = {y}, w = {w}, h = {h}{extra} }},")
    lines.append("\t},")
    if render_scale != 1:
        lines.append(f"\trender_scale = {render_scale},")
    lines.append("}")

    changed = write_if_changed(OUT / "atlas.png", png.getvalue())
    changed |= write_if_changed(OUT / "atlas_map.lua", ("\n".join(lines) + "\n").encode())
    changed |= write_if_changed(OUT / FONT.name, FONT.read_bytes())
    changed |= build_actor("mappy", "M", 6)
    changed |= build_actor("goro", "G", 6)
    changed |= build_actor("meowky", "MK", 4)
    changed |= build_gosenzo()
    n_sounds, sounds_changed = build_audio()
    data_changed = build_data()
    data_changed |= build_icons()
    return len(images), n_sounds, atlas.size, changed or sounds_changed or data_changed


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
    global OUT
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--quiet", action="store_true", help="print nothing unless something fails")
    ap.add_argument("--skip-gamepads", action="store_true", help="skip bob.jar for Lua-only tests")
    ap.add_argument("--boot-sprites", action="store_true", help="include the start-up parade for window tests")
    ap.add_argument("--render-scale", type=int, choices=(1, 2, 4), default=1,
                    help="atlas texels per game unit (default: 1)")
    ap.add_argument("--output-dir", type=Path, default=OUT,
                    help="dedicated generated asset directory (default: defold/generated)")
    args = ap.parse_args()
    # build_audio and build_data remove stale outputs. Never point that cleanup
    # at the source assets or an unrelated audio/data collection by accident.
    if args.output_dir != OUT and not (args.output_dir / "atlas_map.lua").is_file():
        if any((args.output_dir / subdir).exists() for subdir in ("audio", "data")):
            ap.error("--output-dir already contains audio or data outside a generated atlas")
    OUT = args.output_dir
    try:
        n_images, n_sounds, size, changed = build(args.render_scale, args.boot_sprites)
        if not args.skip_gamepads:
            changed |= build_gamepads()
    except SyncError as exc:
        print(f"sync-assets: {exc}", file=sys.stderr)
        return 1
    if not args.quiet:
        state = "updated" if changed else "unchanged"
        print(f"sync-assets: {n_images} images on a {size[0]}x{size[1]} atlas, "
              f"{n_sounds} sounds, {len(DATA_FILES)} data files ({state})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
