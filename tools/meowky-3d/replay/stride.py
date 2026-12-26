"""Pack D053/D054 wave-clear captures into one offline comparison page."""
import argparse
import json
import os
from pathlib import Path
from string import Template
import subprocess
from tempfile import TemporaryDirectory

from build import HERE, ROOT, capture, encode, stills

# Keep the frames at either end of the freeze, including the resume at 1990.
SCENES = {
    "walk": list(range(1854, 1878)),
    "hurry": [*range(1854, 1866), *range(1986, 2006)],
}


def record(folder, projects, jobs):
    scenes = {}
    for name, steps in SCENES.items():
        folders = [folder/name/take for take in ("before", "after")]
        if projects:
            run = stills.Run("wave-clear", folder)
            if name == "hurry":
                run.poke = ";".join(filter(None, (run.poke, "1862:hurry=1,0,0")))
            for project, output in zip(projects, folders):
                capture(run, project, output, jobs, steps)
        scenes[name] = dict(steps=steps, **encode(folders, steps))
    return scenes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--input", type=Path, default=ROOT/"build/d054",
                        help="root containing {walk,hurry}/{before,after}/STEP.png")
    source.add_argument("--capture", type=Path, nargs=2, metavar=("BEFORE_PROJECT_DIR", "AFTER_PROJECT_DIR"),
                        help="capture both scenes from two compiled window builds")
    parser.add_argument("--jobs", default=2, type=int, help="parallel workers for --capture")
    parser.add_argument("--output", type=Path, default=ROOT/"build/web-preview/meowky-stride-fix/index.html")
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
            scenes = record(Path(tmp), args.capture, args.jobs)
    else:
        scenes = record(args.input, None, args.jobs)

    page = Template((HERE/"stride.html").read_text(encoding="utf-8"))
    data = dict(ms=float(tick), scenes=scenes)
    result = page.substitute(recording=json.dumps(data, separators=(",", ":")),
                             player=(HERE/"stride.js").read_text(encoding="utf-8"))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(result, encoding="utf-8")
    print(args.output, args.output.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
