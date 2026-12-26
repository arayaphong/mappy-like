"""Build an offline, frame-accurate comparison from Defold wave-clear captures."""
import argparse
import base64
from concurrent.futures import ThreadPoolExecutor
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FIRST, LAST = 1644, 2003
STEPS = range(FIRST, LAST + 1)
WIDTH, HEIGHT, BLOCK, COLUMNS = 896, 1152, 32, 64
spec = importlib.util.spec_from_file_location("stills", ROOT / "tools/defold/still-diff.py")
stills = importlib.util.module_from_spec(spec)
spec.loader.exec_module(stills)


def track(run):
    result = subprocess.check_output(["luajit", HERE / "track.lua", run.input, run.cat_choices,
                                      run.poke, str(FIRST), str(LAST)], cwd=ROOT, text=True)
    interval, *rows = result.splitlines()
    positions = [list(map(int, row.split())) for row in rows]
    if len(positions) != len(STEPS):
        raise ValueError("Expected one position per simulation step")
    return float(interval), positions


def capture(run, project, folder, workers):
    stills.PROJECTC = project.resolve() / "game.projectc"
    if not stills.PROJECTC.is_file():
        raise FileNotFoundError(stills.PROJECTC)
    folder.mkdir(parents=True, exist_ok=True)

    def shot(step):
        with TemporaryDirectory(dir=folder) as tmp:
            image = stills.defold_picture(run, step, None, Path(tmp), (WIDTH, HEIGHT), unfiltered=True)
            image.save(folder / f"{step}.png", compress_level=2)

    with ThreadPoolExecutor(workers) as pool:
        list(pool.map(shot, STEPS))


def encode(folders):
    # Identical blocks share one entry across both takes. Store changed cells
    # per tick, then expand the small index tables in the player for seeking.
    tiles = {}
    previous = [None] * ((WIDTH // BLOCK) * (HEIGHT // BLOCK))
    changes = []
    for step in STEPS:
        pair = []
        for folder in folders:
            with Image.open(folder / f"{step}.png") as picture:
                if picture.size != (WIDTH, HEIGHT):
                    raise ValueError(f"Unexpected resolution at {folder}/{step}.png")
                rgb = np.asarray(picture.convert("RGB"))
            blocks = rgb.reshape(HEIGHT//BLOCK, BLOCK, WIDTH//BLOCK, BLOCK, 3)
            delta = []
            for i, tile in enumerate(blocks.swapaxes(1, 2).reshape(-1, BLOCK, BLOCK, 3)):
                index = tiles.setdefault(tile.tobytes(), len(tiles))
                if index != previous[i]:
                    delta.extend((i, index))
                    previous[i] = index
            pair.append(delta)
        changes.append(pair)

    # WebP lossless keeps every captured RGB value, including antialiasing.
    sheets = []
    unique = list(tiles)
    for start in range(0, len(unique), COLUMNS**2):
        chunk = unique[start:start+COLUMNS**2]
        rows = (len(chunk)+COLUMNS-1)//COLUMNS
        chunk.extend([unique[0]] * (COLUMNS*rows-len(chunk)))
        pixels = np.frombuffer(b"".join(chunk), dtype=np.uint8).reshape(rows, COLUMNS, BLOCK, BLOCK, 3)
        sheet = pixels.swapaxes(1, 2).reshape(rows*BLOCK, COLUMNS*BLOCK, 3)
        output = io.BytesIO()
        Image.fromarray(sheet).save(output, format="WEBP", lossless=True, method=3)
        if not np.array_equal(np.asarray(Image.open(output)), sheet):
            raise ValueError("Lossless recording failed RGB verification")
        sheets.append(base64.b64encode(output.getvalue()).decode("ascii"))
    print(len(tiles), "unique blocks in", len(sheets), "sheets")
    return dict(block=BLOCK, cols=COLUMNS, width=WIDTH, height=HEIGHT, changes=changes, sheets=sheets)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path, help="D051 compiled window build directory")
    parser.add_argument("after", type=Path, help="D052 compiled window build directory")
    parser.add_argument("--png", action="store_true", help="use existing numbered PNG directories instead")
    parser.add_argument("--jobs", default=2, type=int)
    parser.add_argument("--output", type=Path, default=ROOT/"build/web-preview/meowky-replay/index.html")
    args = parser.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    os.environ.setdefault("LP_NUM_THREADS", "2")
    with TemporaryDirectory(dir=ROOT/"build") as tmp:
        run = stills.Run("wave-clear", Path(tmp))
        interval, positions = track(run)
        folders = [args.before, args.after]
        if not args.png:
            output = [Path(tmp)/name for name in ("before", "after")]
            for project, folder in zip(folders, output):
                capture(run, project, folder, args.jobs)
            folders = output
        data = dict(ms=interval, track=positions, first=FIRST, **encode(folders))
    page = (HERE/"index.html").read_text(encoding="utf-8")
    page = page.replace("/* PLAYER */", (HERE/"player.js").read_text(encoding="utf-8"))
    result = page.replace("/* RECORDING */", json.dumps(data, separators=(",", ":")))
    args.output.write_text(result, encoding="utf-8")
    print(args.output, args.output.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
