"""Build an offline, frame-accurate comparison from Defold 4x captures."""
import argparse
import base64
from concurrent.futures import ThreadPoolExecutor
import importlib.util
import io
import json
import os
from pathlib import Path
from string import Template
import subprocess
from tempfile import TemporaryDirectory

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
KNOCKDOWN = range(1644, 2004)
WALK = range(1758, 1886)
WIDTH, HEIGHT, BLOCK, COLUMNS = 896, 1152, 32, 64
spec = importlib.util.spec_from_file_location("stills", ROOT / "tools/defold/still-diff.py")
stills = importlib.util.module_from_spec(spec)
spec.loader.exec_module(stills)


def track(run, steps, target):
    result = subprocess.check_output(["luajit", HERE / "track.lua", run.input, run.cat_choices,
                                      run.poke, str(steps[0]), str(steps[-1]), str(target)], cwd=ROOT, text=True)
    interval, *rows = result.splitlines()
    positions = [list(map(int, row.split())) for row in rows]
    if len(positions) != len(steps):
        raise ValueError("Expected one position per simulation step")
    return float(interval), positions


def capture(run, project, folder, workers, steps, *, samples=1):
    stills.PROJECTC = project.resolve() / "game.projectc"
    if not stills.PROJECTC.is_file():
        raise FileNotFoundError(stills.PROJECTC)
    folder.mkdir(parents=True, exist_ok=True)

    def shot(frame):
        # The renderer interpolates from the previous simulation tick to the requested one.
        tick, substep = divmod(frame - 1, samples)
        with TemporaryDirectory(dir=folder) as tmp:
            image = stills.defold_picture(run, tick + 1, None, Path(tmp), (WIDTH, HEIGHT),
                                          unfiltered=True, fraction=(substep + 1) / samples)
            image.save(folder / f"{frame}.png", compress_level=2)

    with ThreadPoolExecutor(workers) as pool:
        list(pool.map(shot, steps))


def encode(folders, steps):
    # Identical blocks share one entry across both takes. Store changed cells
    # per tick, then expand the small index tables in the player for seeking.
    tiles = {}
    previous = [None] * ((WIDTH // BLOCK) * (HEIGHT // BLOCK))
    changes = []
    for step in steps:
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
    parser.add_argument("before", type=Path, help="earlier compiled window build directory")
    parser.add_argument("after", type=Path, help="updated compiled window build directory")
    actor = parser.add_mutually_exclusive_group()
    actor.add_argument("--walk", action="store_true", help="MK01 D052/D053 instead of MK04 D051/D052")
    actor.add_argument("--mappy", action="store_true", help="M06 with face A and the seated D057 clip")
    parser.add_argument("--png", action="store_true", help="use existing numbered PNG directories instead")
    parser.add_argument("--jobs", default=2, type=int)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    case = "wave-clear"
    if args.mappy:
        case = "replay-wander"
        steps, target, folder = range(2343, 2687), "mappy", "mappy-m06-4x"
        labels = dict(act="M06", title="แมปปี้หน้า A · ตกใจจนตาย", before="ท่านอนเดิม", after="หน้า A · ท่านั่งใหม่",
                      download="Mappy-M06-4x")
        chapters = [(2343, "หน้า A"), (2391, "ยืนช็อก"), (2425, "ทรุดนั่ง"), (2437, "เตะข้างแรก"),
                    (2443, "สลับขา"), (2571, "หมดแรง"), (2597, "ตาขด")]
    elif args.walk:
        steps, target, folder = WALK, 1, "meowky-walk"
        labels = dict(act="MK01", title="เท้าเหมียวกี้ตอนเดิน", before="D052", after="D053", download="Meowky-Walk")
        chapters = [(1766, "ลงพื้น"), (1862, "สองเท้า"), (1864, "ยกเท้า"), (1868, "สลับข้าง"), (1884, "กระโดด")]
    else:
        steps, target, folder = KNOCKDOWN, 2, "meowky-replay"
        labels = dict(act="MK04", title="เหมียวกี้โดนประตูชน", before="D051", after="D052", download="Meowky-Replay")
        chapters = [(1681, "เดิน"), (1710, "โดนชน"), (1820, "นอนหงาย"), (1905, "ก่อนกะพริบ"), (1951, "ลุกขึ้น")]
    destination = args.output or ROOT/"build/web-preview"/folder/"index.html"
    destination.parent.mkdir(parents=True, exist_ok=True)
    os.environ.setdefault("LP_NUM_THREADS", "2")
    with TemporaryDirectory(dir=ROOT/"build") as tmp:
        run = stills.Run(case, Path(tmp))
        interval, positions = track(run, steps, target)
        folders = [args.before, args.after]
        if not args.png:
            output = [Path(tmp)/name for name in ("before", "after")]
            for project, folder in zip(folders, output):
                capture(run, project, folder, args.jobs, steps)
            folders = output
        data = dict(ms=interval, track=positions, first=steps[0], walk=args.walk, mappy=args.mappy, **encode(folders, steps))
    page = Template((HERE/"index.html").read_text(encoding="utf-8"))
    result = page.substitute(**labels, player=(HERE/"player.js").read_text(encoding="utf-8"),
                             recording=json.dumps(data, separators=(",", ":")),
                             chapters="".join(f'<button data-step="{n}">{label}</button>' for n, label in chapters))
    destination.write_text(result, encoding="utf-8")
    print(destination, destination.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
