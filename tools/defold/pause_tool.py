"""Builds tools/defold/pause-check.cpp against reimpl's objects (shared by
tests/check_defold_pause.py and tools/defold/still-diff.py)."""

import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "tools" / "defold" / "pause-check.cpp"
OBJ_DIR = ROOT / "build" / "reimpl"
EXE = ROOT / "build" / "defold-tools" / "pause-check"


def pkg(*args):
    return subprocess.run(["pkg-config", *args], check=True, capture_output=True, text=True).stdout.split()


def build():
    """make reimpl, then link pause-check with every reimpl object but the two main programs."""
    subprocess.run(["make", "reimpl"], cwd=ROOT, check=True, capture_output=True)
    objs = sorted(p for p in OBJ_DIR.rglob("*.o")
                  if p.name not in ("main.o", "joy_setup_main.o") and "tui" not in p.parts)
    newest = max([SRC.stat().st_mtime] + [p.stat().st_mtime for p in objs])
    if EXE.exists() and EXE.stat().st_mtime >= newest:
        return EXE
    # Same image library choice as reimpl/Makefile.
    has_image = subprocess.run(["pkg-config", "--exists", "SDL2_image"]).returncode == 0
    img = ["SDL2_image"] if has_image else ["libpng"]
    extra = ["-DHAVE_SDL2_IMAGE=1"] if has_image else []
    EXE.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["g++", "-std=c++17", "-O1", f"-I{ROOT / 'reimpl' / 'src'}", *extra,
                    *pkg("--cflags", "sdl2", "SDL2_ttf", *img), "-o", str(EXE), str(SRC),
                    *[str(p) for p in objs], *pkg("--libs", "sdl2", "SDL2_ttf", *img)],
                   check=True)
    return EXE
