"""Negative control for D018. Run from the repository root after sync-assets."""
from pathlib import Path
import subprocess
import tempfile

# Load the real loop and add garbage only to the bonus scene and the layout pair.
# The temporary module is first on the benchmark's search path for this run only.
FAULT = """
local game = dofile("defold/main/game_loop.lua")
local touch = require "main.touch"
local update, picture = game.update, touch.picture_rect
local function waste()
    for _ = 1, 32 do local temporary = {} end
end
function game.update(state, dt)
    if state.session.start_round_ == 3 then waste() end
    return update(state, dt)
end
function touch.picture_rect(w, h)
    waste()
    return picture(w, h)
end
return game
"""


def main():
    with tempfile.TemporaryDirectory() as source:
        module = Path(source) / "main/game_loop.lua"
        module.parent.mkdir()
        module.write_text(FAULT)
        result = subprocess.run(
            ["luajit", "-joff", "tests/defold_allocations.lua", "--check", source],
            text=True, capture_output=True,
        )
    failures = [line.split(":")[0] for line in result.stderr.splitlines() if "exceeds limit" in line]
    if result.returncode != 1 or failures != ["FAIL B3", "FAIL layout"]:
        raise SystemExit(f"unexpected guard result ({result.returncode})\n{result.stdout}{result.stderr}")
    print("ok: injected allocations rejected only in B3 and layout")


if __name__ == "__main__":
    main()
