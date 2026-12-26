"""Pack D053/D054 wave-clear captures into one offline comparison page."""
import argparse
import json
import os
from pathlib import Path
from string import Template
import subprocess
from tempfile import TemporaryDirectory

from PIL import Image

from build import HERE, ROOT, capture, encode, stills

# The D053 front paw touches columns 782–787 at step 1862.
VIEW = dict(case="wave-clear", crop=[700, 688, 192, 96], guide=784.5)
SCENES = {
    "walk": dict(
        **VIEW, title="เดินปกติ", frames=range(1854, 1878),
        chapters=[(1862, "ลงสองเท้า"), (1864, "ยกเท้า"), (1865, "ดูระยะไถล"), (1866, "สลับข้าง")],
        note="เส้นประตรงกับจุดลงเท้าหน้าก่อนแก้ที่เฟรม 1862 ลองเลื่อนทีละเฟรมถึง 1866 แล้วดูว่าเท้าเลื่อนจากเส้นไปแค่ไหน",
        cues=[(1854, "เดินปกติ"), (1862, "ดูเท้าที่แตะพื้น"), (1866, "ถ่ายน้ำหนัก"), (1867, "เดินปกติ")],
        focus=[1862, 1866],
    ),
    "hurry": dict(
        **VIEW, title="เร่งหลัง HURRY", frames=[*range(1854, 1866), *range(1986, 2006)],
        chapters=[(1861, "ก่อนหยุด"), (1989, "ก่อนออกตัว"), (1990, "เริ่มเร่ง"), (1993, "ก้าวถัดไป")],
        note="ตั้งให้ป้าย HURRY ขึ้นขณะเดิน ข้ามช่วงหยุดนิ่ง 1866–1985 กด “ก่อนออกตัว” แล้วเลื่อนไปเฟรม 1990 เพื่อดูจังหวะเร่ง",
        cues=[(1854, "เดินปกติ"), (1862, "ป้าย HURRY"), (1986, "ใกล้ออกตัว"),
              (1990, "เริ่มเร่งหลัง HURRY"), (1991, "เดินเร็วขึ้น")],
        focus=[1990, 1990],
    ),
}


def check_half_steps(folder, frames):
    # An older test collection silently renders every half-step at the next whole tick.
    for frame in frames:
        if frame % 2 and frame + 1 in frames:
            with Image.open(folder/f"{frame}.png") as a, Image.open(folder/f"{frame+1}.png") as b:
                if a.convert("RGB").tobytes() != b.convert("RGB").tobytes():
                    return
    raise ValueError(f"{folder}: no distinct half-steps. Both builds need D055 test/window.script.")


def record(folder, projects, jobs, scenes, samples):
    result = {}
    for name, scene in scenes.items():
        meta = scene.copy()
        frames = meta.pop("frames")
        prepare = meta.pop("prepare", None)
        folders = [folder/name/take for take in ("before", "after")]
        if projects:
            run = stills.Run(scene["case"], folder)
            if prepare:
                prepare(run)
            if name == "hurry":
                run.poke = ";".join(filter(None, (run.poke, "1862:hurry=1,0,0")))
            for project, output in zip(projects, folders):
                capture(run, project, output, jobs, frames, samples=samples)
        if samples == 2:
            for output in folders:
                check_half_steps(output, frames)
        result[name] = dict(**meta, steps=[f / samples for f in frames], **encode(folders, frames))
    return result


def build_page(description, scenes, *, source_dir, destination, samples, **labels):
    parser = argparse.ArgumentParser(description=description)
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--input", type=Path, default=ROOT/"build"/source_dir,
                        help="root containing SCENE/{before,after}/FRAME.png")
    source.add_argument("--capture", type=Path, nargs=2, metavar=("BEFORE_PROJECT_DIR", "AFTER_PROJECT_DIR"),
                        help="capture the scenes from two compiled window builds")
    parser.add_argument("--jobs", default=2, type=int, help="parallel workers for --capture")
    parser.add_argument("--output", type=Path, default=ROOT/"build/web-preview"/destination/"index.html")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be positive")
    tick = subprocess.check_output([
        "luajit", "-e", 'package.path="defold/?.lua;"..package.path;print(require("mappy.core.constants").kSimStepSec*1000)'
    ], cwd=ROOT, text=True)
    if args.capture:
        os.environ.setdefault("LP_NUM_THREADS", "2")
        (ROOT/"build").mkdir(exist_ok=True)
        with TemporaryDirectory(dir=ROOT/"build") as tmp:
            recordings = record(Path(tmp), args.capture, args.jobs, scenes, samples)
    else:
        recordings = record(args.input, None, args.jobs, scenes, samples)

    page = Template((HERE/"stride.html").read_text(encoding="utf-8"))
    data = dict(ms=float(tick)/samples, scenes=recordings)
    tabs = "".join(f'<button data-scene="{name}">{scene["title"]}</button>' for name, scene in scenes.items())
    result = page.substitute(**labels, tabs=tabs, recording=json.dumps(data, separators=(",", ":")),
                             player=(HERE/"stride.js").read_text(encoding="utf-8"))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(result, encoding="utf-8")
    print(args.output, args.output.stat().st_size, "bytes")


if __name__ == "__main__":
    build_page(__doc__, SCENES, source_dir="d054", destination="meowky-stride-fix", samples=1,
               act="MK01", title="จังหวะก้าวของเหมียวกี้", before="D053", after="D054", download="Meowky-Stride")
