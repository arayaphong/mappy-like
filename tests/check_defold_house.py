"""Verify every house sheet in the built atlas, including frames outside still captures."""
import base64
import io
import json
import re
import subprocess
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
GENERATED = ROOT / "defold/generated"
ORIGINALS = {"door_normal", "door_power", "door_power_open", "trap_floor"}


def main():
    sheets = json.loads(subprocess.check_output([
        "node", ROOT / "tools/house-svg/build.mjs", "--atlas",
    ]))
    sources = {p.stem: p for p in (ROOT / "assets/house").glob("*.png")}
    assert len(sheets) == 23 and set(sheets) == sources.keys() - ORIGINALS
    layout = (GENERATED / "atlas_map.lua").read_text()
    atlas = Image.open(GENERATED / "atlas.png").convert("RGBA")
    for name, source in sources.items():
        if name not in ORIGINALS:
            source = io.BytesIO(base64.b64decode(sheets[name]))
        expected = Image.open(source).convert("RGBA")
        entry = re.search(r'\["house/' + re.escape(name) +
                          r'"\] = \{ x = (\d+), y = (\d+), w = (\d+), h = (\d+)', layout)
        assert entry, name
        x, y, w, h = map(int, entry.groups())
        assert atlas.crop((x, y, x+w, y+h)) == expected, name
    print("ok: atlas matches 23 rendered SVG sheets and all 4 original door and trap sheets")


if __name__ == "__main__":
    main()
