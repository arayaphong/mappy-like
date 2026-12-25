"""Verify house sheets and collectible frames in the built atlas, including frames outside still captures."""
import base64
import io
import json
import re
import struct
import subprocess
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
GENERATED = ROOT / "defold/generated"
ORIGINALS = {"door_normal", "door_power", "door_power_open"}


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


def main():
    for door in ("b.glb", "d.glb"):
        check_knob(ROOT / "defold/doors" / door)
    print("ok: ordinary and power doors have a knob only on the opening side")
    sheets = json.loads(subprocess.check_output([
        "node", ROOT / "tools/house-svg/build.mjs", "--atlas",
    ]))
    items = sheets.pop("sprites/items")
    neon = Image.open(io.BytesIO(base64.b64decode(sheets.pop("ui/neon")))).convert("RGBA")
    sources = {p.stem: p for p in (ROOT / "assets/house").glob("*.png")}
    sources.pop("trap_floor")
    assert len(sheets) == 23 and set(sheets) == sources.keys() - ORIGINALS
    layout = (GENERATED / "atlas_map.lua").read_text()
    assert "house/trap_floor" not in layout
    atlas = Image.open(GENERATED / "atlas.png").convert("RGBA")
    entry = re.search(r'\["ui/neon"\] = \{ x = (\d+), y = (\d+), w = 224, h = 72', layout)
    assert entry and neon.size == (1344, 432)
    x, y = map(int, entry.groups())
    assert atlas.crop((x, y, x+224, y+72)) == neon.resize((224, 72), Image.Resampling.BOX)
    print("ok: neon sign baked into the atlas at 224x72")
    for name, source in sources.items():
        if name not in ORIGINALS:
            source = io.BytesIO(base64.b64decode(sheets[name]))
        expected = Image.open(source).convert("RGBA")
        entry = re.search(r'\["house/' + re.escape(name) +
                          r'"\] = \{ x = (\d+), y = (\d+), w = (\d+), h = (\d+)', layout)
        assert entry, name
        x, y, w, h = map(int, entry.groups())
        assert atlas.crop((x, y, x+w, y+h)) == expected, name
    entry = re.search(r'\["sprites/items"\] = \{ x = (\d+), y = (\d+), w = 80, h = 16', layout)
    assert entry and len(items) == 5
    x, y = map(int, entry.groups())
    # Render the approved files in score order independently of the packing code.
    for i, name in enumerate(("radio", "tv", "computer", "painting", "safe")):
        path = ROOT / "tools/house-svg/items" / f"SVG{13+i:03}-{name}.svg"
        png = subprocess.check_output([
            "node", "-e", "const {Resvg} = require('@resvg/resvg-js');"
            "process.stdout.write(new Resvg(require('fs').readFileSync(process.argv[1])).render().asPng())",
            path,
        ], cwd=path.parent)
        expected = Image.open(io.BytesIO(png)).convert("RGBA")
        left = x + i * 16
        assert atlas.crop((left, y, left+16, y+16)) == expected, name
    print("ok: SVG013–017 in score order, 16x16 each")
    print("ok: atlas matches 23 rendered SVG sheets and 3 door sheets, no trap sprite")


if __name__ == "__main__":
    main()
