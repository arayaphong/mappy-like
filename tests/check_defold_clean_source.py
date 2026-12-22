#!/usr/bin/env python3
"""The clean-source rules of reimpl/src applied to the Defold port (docs/defold-port-plan.md, rule 6).

1. No hardware terms: the forbidden-word pattern, its allowed literals ("RAM OK", "ROM OK", ...)
   and the `*_frames` rule of the game layers are read from check_reimpl_clean_source() in
   tests/check_range_and_assets.py, so both checks stay the same rule. Scanned: every hand-written
   file of defold/ (Lua, scripts, shaders, project files), and the game layers are
   defold/mappy/{core,world,scenes}.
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


def extract_call(src, start):
    """The text of the balanced (...) call that begins at src[start] == '('."""
    depth = 0
    for k in range(start, len(src)):
        if src[k] == "(":
            depth += 1
        elif src[k] == ")":
            depth -= 1
            if depth == 0:
                return src[start:k + 1]
    raise SystemExit("check_defold_clean_source: unbalanced call in check_range_and_assets.py")


def reimpl_rules():
    src = (ROOT / "tests" / "check_range_and_assets.py").read_text()
    body = src[src.index("def check_reimpl_clean_source"):]
    patterns = {}
    for name in ("forbidden", "frame_var", "allowed_literals"):
        at = body.index(f"{name} = re.compile")
        call = extract_call(body, body.index("(", at))
        patterns[name] = eval("re.compile" + call, {"re": re})
    return patterns["forbidden"], patterns["frame_var"], patterns["allowed_literals"]


def strip_lua_comment(line):
    # Enough for this code base: "--" never appears inside a string in defold/mappy.
    return line.split("--", 1)[0]


def main():
    forbidden, frame_var, allowed = reimpl_rules()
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
