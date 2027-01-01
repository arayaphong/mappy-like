"""Verify artwork in the built atlas, including frames outside still captures."""
import base64
import io
import json
import re
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
GENERATED = ROOT / "defold/generated"
sys.path.insert(0, str(ROOT / "tools/defold"))
import motion_svg  # noqa: E402


def texels(*units):
    """Atlas map entries remain logical. All output images have four texels per unit."""
    return tuple(4 * n for n in units)


def render_svg(path):
    png = subprocess.check_output([
        "node", "-e", "const {Resvg} = require('@resvg/resvg-js');"
        "const options = {fitTo: {mode: 'zoom', value: 4}};"
        "process.stdout.write(new Resvg(require('fs').readFileSync(process.argv[1]), options).render().asPng())",
        path,
    ], cwd=path.parent)
    return Image.open(io.BytesIO(png)).convert("RGBA")


def check_atlas_image(layout, atlas, key, expected):
    entry = re.search(r'\["' + re.escape(key) + r'"\] = \{ x = (\d+), y = (\d+), w = (\d+), h = (\d+)', layout)
    assert entry, key
    x, y, w, h = texels(*map(int, entry.groups()))
    assert (w, h) == expected.size and atlas.crop((x, y, x+w, y+h)) == expected, key


def check_static_sheet(sheets, layout, atlas, key, expected):
    rendered = io.BytesIO(base64.b64decode(sheets.pop(key)))
    assert Image.open(rendered).convert("RGBA") == expected, key
    check_atlas_image(layout, atlas, key, expected)


def check_signs(sheets, layout, atlas):
    # The logo must still come from the original ripped image.
    logo = Image.open(ROOT / "assets/local/game/ui/namco_logo.png").convert("RGBA")
    assert "ui/namco_logo" not in sheets
    check_atlas_image(layout, atlas, "ui/namco_logo", logo.resize(texels(*logo.size), Image.Resampling.NEAREST))

    signs = ROOT / "assets/svg/signs"
    placards = render_svg(signs / "goro-score.svg")
    assert placards.size == texels(32, 16)
    check_static_sheet(sheets, layout, atlas, "sprites/goro_signs", placards)
    # Only the offscreen grip has a paw. The loose placard keeps its bare staff.
    assert placards.crop(texels(0, 0, 16, 8)) == placards.crop(texels(16, 0, 32, 8))

    def sample(x, y):
        return placards.getpixel((4*x + 2, 4*y + 2))

    assert sample(7, 14)[3] and not sample(23, 14)[3]
    assert sample(7, 11)[3] and sample(23, 11)[3]
    for x in (5, 9, 13):
        assert sample(x, 3)[0] > 200 and sample(x-1, 3)[0] < 60
    demo = render_svg(signs / "SVG032-A.svg")
    hurry = render_svg(signs / "SVG033-B.svg")
    assert demo.size == texels(32, 16) and demo.getbbox()
    assert hurry.size == texels(96, 16)
    check_static_sheet(sheets, layout, atlas, "ui/game_over", demo)
    check_static_sheet(sheets, layout, atlas, "ui/hurry", hurry)
    # The banner changes colour only. Its edges must not flicker between frames.
    frames = [hurry.crop(texels(x, 0, x+32, 16)) for x in (0, 32, 64)]
    assert len({frame.tobytes() for frame in frames}) == 3
    assert len({frame.getchannel("A").tobytes() for frame in frames}) == 1
    print("ok: original namco logo, two detached Goro placards, SVG032 A and three SVG033 B colours")


def check_hud(sheets, layout, atlas):
    # The one-round icon keeps its legacy key and its half-width slot.
    keys = ("life_badge", "round_rose", "round_five", "round_ten", "music_note")
    for number, name in enumerate(keys, start=26):
        expected = render_svg(ROOT / "assets/svg/hud" / f"SVG{number:03}-B.svg")
        assert expected.size == texels(8 if name == "round_rose" else 16, 16) and expected.getbbox(), name
        check_static_sheet(sheets, layout, atlas, "ui/" + name, expected)
    print("ok: all five approved SVG026–030 B icons match the HUD, pause and bonus artwork")


def check_scores(sheets, layout, atlas):
    # Verify the approved files independently, including colours absent from the stills.
    for number, name, count in ((23, "item_scores", 5), (24, "multipliers", 15), (25, "wave_scores", 36)):
        key = "sprites/" + name
        path = ROOT / "assets/svg/scores" / f"SVG{number:03}-{name}.svg"
        expected = render_svg(path)
        assert expected.size == texels(count * 16, 16)
        check_static_sheet(sheets, layout, atlas, key, expected)
        frames = [expected.crop(texels(i*16, 0, (i+1)*16, 16)) for i in range(count)]
        assert all(frame.getbbox() for frame in frames), key
        assert len({frame.tobytes() for frame in frames}) == count, key
    # Sample one complete colour cycle from the actual Lua draw commands.
    cycle = json.loads(subprocess.check_output(
        ["luajit", "tools/house-svg/scores/sample.lua"], cwd=ROOT))
    assert cycle["step"] == 16.5
    assert cycle["badges"] == cycle["waves"] == [0] * 4 + [1] * 4 + [2] * 4
    print("ok: SVG023–025 in the atlas, 56 distinct nonempty score frames, 66 ms per colour")


def check_world_map(sheets, layout, atlas):
    # Each house has a locked, an open and a lit picture. All parts must reach their cells.
    parts = {key: Image.open(io.BytesIO(base64.b64decode(sheets.pop(key)))).convert("RGBA")
             for key in [k for k in sheets if k.startswith("map/") or k.startswith(("fx/", "ui/skills", "ui/charges"))]}
    assert len(parts) == 26
    for key, sheet in parts.items():
        check_atlas_image(layout, atlas, key, sheet)
    for key, w, h, count in (("map/houses", 36, 32, 33), ("map/castle", 66, 50, 3), ("map/balloons", 32, 28, 2),
                             ("map/marks", 22, 12, 5), ("map/road", 8, 8, 6), ("map/name-box", 36, 44, 2), ("map/skills", 12, 12, 4),
                             ("ui/skills", 16, 16, 8), ("ui/skills_small", 14, 14, 6), ("ui/charges", 3, 3, 2),
                             ("fx/stars", 4, 4, 2), ("fx/sparks", 6, 6, 4), ("fx/blast", 40, 40, 3)):
        sheet = parts[key]
        cells = [sheet.crop(texels(x, y, x + w, y + h)) for y in range(0, sheet.height // 4, h)
                 for x in range(0, sheet.width // 4, w)]
        assert len(cells) == count and len({c.tobytes() for c in cells}) == count, key
        assert all(c.getbbox() for c in cells), key
    print("ok: eleven map sheets, every house locked, open and lit, and eight of the skills")


def check_motion(layout, atlas):
    # Check the entire packed sheet, including the partial last row of the wave.
    for name, (sheet, count, period) in motion_svg.render().items():
        check_atlas_image(layout, atlas, name, sheet)
        w, h = sheet.size
        if name == "sprites/score_1000":
            assert count == 1 and period == 0 and (w, h) == texels(16, 16)
        else:
            assert abs(period / count - .00825) < 1e-9
            cols = motion_svg.COLUMNS
            cw, ch = w // cols, h // ((count + cols - 1) // cols)
            x0, y0 = (count // 4 % cols) * cw, (count // 4 // cols) * ch
            assert sheet.crop((0, 0, cw, ch)) != sheet.crop((x0, y0, x0+cw, y0+ch)), name
    print("ok: animated SVG019–022 and static score in the 4096x4096 atlas")


def check_knob(model):
    # The closed hinge projects local +Z onto the opening side (door.vp).
    # Read the two tightly packed float streams of the single door primitive.
    raw = model.read_bytes()
    end = 20 + struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:end])
    attrs = doc["meshes"][0]["primitives"][0]["attributes"]

    def stream(name, fmt):
        acc = doc["accessors"][attrs[name]]
        view = doc["bufferViews"][acc["bufferView"]]
        start = end + 8 + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        assert acc["componentType"] == 5126 and "byteStride" not in view
        return struct.iter_unpack(fmt, raw[start:start + acc["count"] * struct.calcsize(fmt)])

    # At handle height, exclude the frame (U < 4) and look beyond the wood.
    depths = [z for (x, y, z), (u, _) in zip(stream("POSITION", "<3f"), stream("TEXCOORD_0", "<2f"))
              if u >= 4 and 1.2 < x < 1.55 and 0.95 < y < 1.25]
    assert depths and max(depths) > 0.25, f"{model.name}: missing pull-side knob"
    assert min(depths) > -0.2, f"{model.name}: knob on the opposite side"


def check_fixed_resolution():
    # The direct generators must reject the same retired choices as rebuild.sh.
    with tempfile.TemporaryDirectory() as out:
        for command in ([sys.executable, ROOT / "tools/defold/sync-assets.py", "--output-dir", out],
                        ["node", ROOT / "tools/house-svg/build.mjs", "--atlas"]):
            for scale in ("1", "2", "4"):
                result = subprocess.run([*command, "--render-scale", scale], capture_output=True)
                assert result.returncode == 2 and not result.stdout, (command, scale, result.stderr)


def main():
    check_fixed_resolution()
    for door in ("b.glb", "d.glb"):
        check_knob(ROOT / "defold/doors" / door)
    print("ok: ordinary and power doors have a knob only on the opening side")
    sheets = json.loads(subprocess.check_output([
        "node", ROOT / "tools/house-svg/build.mjs", "--atlas",
    ]))
    items = sheets.pop("sprites/items")
    neon = Image.open(io.BytesIO(base64.b64decode(sheets.pop("ui/neon")))).convert("RGBA")
    layout = (GENERATED / "atlas_map.lua").read_text()
    for unused in ("house/trap_floor", "house/door_normal", "house/door_power", "house/door_power_open",
                   "sprites/goro", "sprites/gosenzo", "sprites/meowky", "ui/mappy_logo"):
        assert f'["{unused}"]' not in layout, unused
    atlas = Image.open(GENERATED / "atlas.png").convert("RGBA")
    assert atlas.size == (4096, 4096)
    assert "render_scale = 4," in layout
    check_scores(sheets, layout, atlas)
    check_hud(sheets, layout, atlas)
    check_signs(sheets, layout, atlas)
    check_world_map(sheets, layout, atlas)
    assert len(sheets) == 23 and set(sheets) == set(re.findall(r'\["house/([^"]+)"\]', layout))
    check_motion(layout, atlas)
    assert neon.size == (1344, 432)
    check_atlas_image(layout, atlas, "ui/neon", neon.resize(texels(224, 72), Image.Resampling.BOX))
    print("ok: neon sign baked into the atlas at 896x288")
    for name, data in sheets.items():
        expected = Image.open(io.BytesIO(base64.b64decode(data))).convert("RGBA")
        check_atlas_image(layout, atlas, "house/" + name, expected)
    entry = re.search(r'\["sprites/items"\] = \{ x = (\d+), y = (\d+), w = 80, h = 16', layout)
    assert entry and len(items) == 5
    x, y = map(int, entry.groups())
    # Render the approved files in score order independently of the packing code.
    for i, name in enumerate(("radio", "tv", "computer", "painting", "safe")):
        path = ROOT / "assets/svg/items" / f"SVG{13+i:03}-{name}.svg"
        expected = render_svg(path)
        left = x + i * 16
        assert atlas.crop(texels(left, y, left+16, y+16)) == expected, name
    print("ok: SVG013–017 in score order, 64x64 each")
    print("ok: 23 house sheets match the SVGs, no door, trap or curtain sprite")


if __name__ == "__main__":
    main()
