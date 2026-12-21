#!/usr/bin/env python3
"""still-diff: compare the Defold renderer with reimpl/ on still pictures, pixel for pixel.

For each step S: reimpl/mappy gives the draw list of step S (--trace-intent) and its picture
(--dump-frames). The Defold game build (defold/build/default/) then draws that same draw list in
its still mode, in a 224x288 window under Xvfb; the window is captured with ImageMagick `import`
and compared with the reimpl picture. The headless engine draws nothing, and Lua cannot read
pixels back, hence the capture (docs/defold-port-plan.md, sections 3 and 11).

    python3 tools/defold/still-diff.py --steps 600 [--input FILE] [--out DIR]

Steps count from reimpl's first step (master frame 410 of the idle scenario with no input).
Writes reimpl-S.png, defold-S.png and, when they differ, diff-S.png into --out
(default build/defold-still/). Exit status 0 when every picture matches, 1 otherwise.
Needs: make reimpl, tools/defold/build.sh, xvfb-run, import.
"""

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[2]
REIMPL = ROOT / "reimpl" / "mappy"
PROJECTC = ROOT / "defold" / "build" / "default" / "game.projectc"
ENGINE = Path(os.environ.get("DEFOLD_DIR", "/opt/defold")) / "dmengine"
W, H = 224, 288

CAPTURE_SH = r"""
set -u
"$MAPPY_STILL_ENGINE" --config=display.width=224 --config=display.height=288 \
    --config=mappy.args_file="$MAPPY_STILL_ARGS" "$MAPPY_STILL_PROJECTC" >"$MAPPY_STILL_LOG" 2>&1 &
pid=$!
for _ in $(seq 1 300); do
    [ -f "$MAPPY_STILL_READY" ] && break
    kill -0 $pid 2>/dev/null || break
    sleep 0.1
done
status=1
if [ -f "$MAPPY_STILL_READY" ]; then
    import -window root "png:$MAPPY_STILL_OUT" && status=0
fi
kill $pid 2>/dev/null
wait $pid 2>/dev/null
exit $status
"""


def reimpl_step(step, input_path, tmp):
    trace = tmp / "intent.jsonl"
    subprocess.run([str(REIMPL), "--headless", str(step + 1), "--trace-intent", str(trace),
                    "--input", str(input_path)], check=True, cwd=ROOT)
    row = json.loads(trace.read_text().splitlines()[step])
    raw = subprocess.run([str(REIMPL), "--headless", str(step + 1), "--dump-frames",
                          "--input", str(input_path)], check=True, cwd=ROOT, capture_output=True).stdout
    frame = raw[step * W * H * 4:(step + 1) * W * H * 4]
    picture = Image.frombuffer("RGBA", (W, H), frame, "raw", "BGRA", 0, 1).convert("RGB")
    return row["draw"], picture


def defold_still(draw, tmp):
    still = tmp / "still.json"
    still.write_text(json.dumps(draw, ensure_ascii=False))
    ready = tmp / "ready"
    out = tmp / "capture.png"
    args = tmp / "args.tsv"
    # tmp is shared by all steps: a ready file left by the last step would start the capture early.
    for stale in (ready, out):
        stale.unlink(missing_ok=True)
    args.write_text(f"still\t{still}\nstill_ready\t{ready}\n")
    # xvfb-run uses ARGS and other short names itself, hence the prefix.
    env = dict(os.environ, MAPPY_STILL_ENGINE=str(ENGINE), MAPPY_STILL_ARGS=str(args),
               MAPPY_STILL_PROJECTC=str(PROJECTC), MAPPY_STILL_READY=str(ready),
               MAPPY_STILL_OUT=str(out), MAPPY_STILL_LOG=str(tmp / "engine.log"),
               DM_SERVICE_PORT="dynamic")
    proc = subprocess.run(["xvfb-run", "-a", "-s", f"-screen 0 {W}x{H}x24", "bash", "-c", CAPTURE_SH],
                          env=env, cwd=PROJECTC.parent)
    if proc.returncode != 0 or not out.exists():
        log = (tmp / "engine.log").read_text(errors="replace") if (tmp / "engine.log").exists() else ""
        raise RuntimeError("capture failed:\n" + "\n".join(log.splitlines()[-15:]))
    picture = Image.open(out).convert("RGB")
    if picture.size != (W, H):
        raise RuntimeError(f"capture is {picture.size[0]}x{picture.size[1]}, expected {W}x{H}")
    return picture


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--steps", required=True, help="comma-separated reimpl steps")
    ap.add_argument("--input", type=Path, help="input events file (default: none pressed)")
    ap.add_argument("--out", type=Path, default=ROOT / "build" / "defold-still")
    args = ap.parse_args()

    for tool in ("xvfb-run", "import"):
        if shutil.which(tool) is None:
            print(f"still-diff: {tool} not found", file=sys.stderr)
            return 2
    for path, how in ((REIMPL, "make reimpl"), (PROJECTC, "tools/defold/build.sh"), (ENGINE, "tools/defold/setup.sh")):
        if not path.exists():
            print(f"still-diff: missing {path}; run {how}", file=sys.stderr)
            return 2

    args.out.mkdir(parents=True, exist_ok=True)
    failed = 0
    with tempfile.TemporaryDirectory(prefix="still-diff-") as tmp:
        tmp = Path(tmp)
        input_path = args.input or (tmp / "empty.inputs")
        if not args.input:
            input_path.write_text("")
        for step in (int(s) for s in args.steps.split(",")):
            draw, ref = reimpl_step(step, input_path, tmp)
            got = defold_still(draw, tmp)
            ref.save(args.out / f"reimpl-{step}.png")
            got.save(args.out / f"defold-{step}.png")
            diff = ImageChops.difference(ref, got)
            bbox = diff.getbbox()
            if bbox is None:
                print(f"[ok] step {step}: pictures match ({W}x{H})")
                continue
            failed += 1
            count = sum(1 for p in diff.get_flattened_data() if p != (0, 0, 0))
            mask = diff.point(lambda v: 255 if v else 0).convert("L")
            marked = ref.copy()
            marked.paste((255, 0, 255), mask=mask)
            marked.save(args.out / f"diff-{step}.png")
            print(f"[FAIL] step {step}: {count} pixels differ in box {bbox}; see {args.out}/diff-{step}.png")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
