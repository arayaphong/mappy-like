#!/usr/bin/env python3
"""The renderer of the Defold game sends the engine only what changed since the last picture
(defold/main/drawlist_renderer.lua): over many pictures the meshes must equal those of a renderer
that draws each one from nothing. The work is in tests/defold_drawlist_check.lua.

    python3 tests/check_defold_drawlist.py        needs luajit, tools/defold/sync-assets.py run once
"""

import subprocess
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
with Image.open(ROOT / "assets/house/trap_floor.png") as trap:
    assert trap.size == (88, 8)
    reference = trap.convert("RGBA").tobytes()
sys.exit(subprocess.run(["luajit", str(ROOT / "tests/defold_drawlist_check.lua"), str(ROOT)],
                        input=reference).returncode)
