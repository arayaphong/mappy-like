#!/usr/bin/env python3
"""Defold source rules.

1. Keep hardware terms and frame counters out of gameplay code.
2. The game logic in defold/mappy/ is plain Lua: no calls into the engine's modules, so that it
   runs unchanged in luajit and dmengine_headless. The one way in for the host is
   mappy/support/files.lua's set_reader.

    python3 tests/check_defold_clean_source.py
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFOLD = ROOT / "defold"
SUFFIXES = {".lua", ".script", ".render_script", ".gui_script", ".fp", ".vp", ".material", ".collection",
            ".go", ".input_binding", ".project", ".mesh", ".render", ".settings", ".buffer", ".md"}
GAME_LAYERS = ("core", "world", "scenes")
ENGINE_CALL = re.compile(r"\b(?:go|msg|sys|render|sound|vmath|resource|buffer|gui|timer|window|profiler|"
                         r"graphics|particlefx|label|sprite|factory|collectionfactory|physics|http|json|"
                         r"image|crash|html5|liveupdate|socket|model|camera|mesh)\.[a-z_]+\s*\(|\bhash\s*\(")


# The web version runs plain Lua 5.1, which has no goto (LuaJIT, on every other platform, does).
GOTO = re.compile(r"\bgoto\s+\w+|::\w+::")


def source_rules():
    forbidden = re.compile(
        r"(\b(?:mame|vblank|vblanks|tilemap|tiles?|palettes?|rom|ram|vram|prom|6809|15xx|lfsr|spriteram|cpu|master|arcade)\b"
        r"|\bdip\s+switch(?:es)?\b"
        r"|\bpower-on\b"
        r"|\bstates\.yaml\b"
        r"|\bknowledge/"
        r"|\bsprite_slot\b"
        r"|\b(?:same_frame|take_same_frame_tiles|DoorClock|ChimneyClock|g_attract_hud|stale_score|stale_badges|bg_clip_w|HouseBuild|portrait_to_raw_raster)\b"
        r"|&\s*0xff\b"
        r"|\b(?:25344|192000)\b"
        r"|\battr\s+bit\b"
        r"|\bram_x\b"
        r"|\$[0-9A-Fa-f]{2,4}\b"
        r"|\bmp[x1]_[0-9a-z.]+\b"
        r"|\b\d+-frame\b"
        r"|\b\d+\s*frames?\b"
        r"|\bframes?\s+\d{3,4}\b"
        r"|\b\d{3,4}-\d{3,4}\b"
        r"|\(\d{3,4}\+\)"
        r"|\(\d+f\)"
        r"|\bpx/frame\b"
        r"|\bslots?\s+\d+\b"
        r"|\b(?:kClocksPerFrame|SlotDelta|SpriteSlotState|kGfxOffsets|num_slots_)\b)",
        re.IGNORECASE,
    )
    frame_var = re.compile(r"\b\w+_frames\b")
    allowed_literals = re.compile(r'"(?:RAM OK|ROM OK|ROM|house/extra_tiles)"')

    return forbidden, frame_var, allowed_literals


def strip_lua_comment(line):
    # Enough for this code base: "--" never appears inside a string in defold/mappy.
    return line.split("--", 1)[0]


def main():
    forbidden, frame_var, allowed = source_rules()
    files = sorted(p for p in DEFOLD.rglob("*")
                   if p.is_file() and p.suffix in SUFFIXES
                   and not {"build", "generated"} & set(p.relative_to(DEFOLD).parts))
    violations = []
    engine_calls = []
    gotos = []
    for path in files:
        rel = path.relative_to(ROOT)
        parts = path.relative_to(DEFOLD).parts
        in_logic = parts[0] == "mappy"
        in_game_layer = in_logic and len(parts) > 2 and parts[1] in GAME_LAYERS
        for lineno, raw in enumerate(path.read_text(errors="replace").splitlines(), 1):
            masked = allowed.sub('""', raw)
            match = forbidden.search(masked) or (in_game_layer and frame_var.search(masked))
            if match:
                violations.append(f"{rel}:{lineno}: [{match.group(0)}]")
            if path.suffix in (".lua", ".script", ".render_script") and GOTO.search(strip_lua_comment(raw)):
                gotos.append(f"{rel}:{lineno}: [{raw.strip()}]")
            if in_logic and path.suffix == ".lua":
                call = ENGINE_CALL.search(strip_lua_comment(raw))
                if call:
                    engine_calls.append(f"{rel}:{lineno}: [{call.group(0)}]")

    ok = True
    for title, found in (("hardware terms", violations), ("engine calls in defold/mappy", engine_calls),
                         ("goto, which the web version's Lua refuses", gotos)):
        if found:
            ok = False
            print(f"[FAIL] {title}: {len(found)} found", file=sys.stderr)
            for line in found[:20]:
                print(f"  {line}", file=sys.stderr)
    if not ok:
        return 1
    print(f"ok: {len(files)} files of defold/ have no hardware terms, defold/mappy calls no engine module, and none uses goto")
    return 0


if __name__ == "__main__":
    sys.exit(main())
