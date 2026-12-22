#!/usr/bin/env python3
"""still-diff: compare the Defold game's pictures with reimpl/, pixel for pixel.

For each step S, reimpl/mappy --dump-frames gives its picture of step S. The Defold game build
(defold/build/default/) runs in still mode: it plays steps 0..S itself, exactly like the headless
runner (same input, cat choices, round and test pokes), then keeps drawing that picture in a
224x288 window under Xvfb, which is captured with ImageMagick `import`. The headless engine draws
nothing and Lua cannot read pixels back, hence the capture (docs/defold-port-plan.md, phase 5).

    python3 tools/defold/still-diff.py [--case NAME] --steps 600,900 [--pause ITEM] [--out DIR]
    python3 tools/defold/still-diff.py --set        # the whole sample set of phase 5

--case runs a case of tests/cases/ the way its intent baseline does (tools/lib/intent_baseline.py),
with steps counted like the baseline's; without it the game runs from the reset with no input.
--pause ITEM opens the pause menu over the picture with item ITEM (0-2) selected; reimpl draws no
pause menu in --dump-frames, so its picture comes from tools/defold/pause-check.cpp, which runs
reimpl's own session, PauseMenu and SdlRenderer (cases with pokes or --round are refused there).

Writes reimpl-*.png, defold-*.png and, when they differ, diff-*.png into --out
(default build/defold-still/). Pictures named in the "still" list of an entry of
defold/divergences.yaml differ from reimpl on purpose: they must differ (else the entry is stale)
and are not counted as failures. Exit status 0 when every other picture matches, 1 otherwise.
Needs: make reimpl, tools/defold/build.sh, xvfb-run, import.
"""

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(ROOT / "tools" / "defold"))
from lib import intent_baseline  # noqa: E402
import pause_tool  # noqa: E402
import divergences  # noqa: E402

REIMPL = ROOT / "reimpl" / "mappy"
PROJECTC = ROOT / "defold" / "build" / "default" / "game.projectc"
ENGINE = Path(os.environ.get("DEFOLD_DIR", "/opt/defold")) / "dmengine"
W, H = 224, 288

# The sample set: (label, case or None, steps, pause item or None). At least one picture per
# scene and per kind of draw command found in the game's traces (docs/defold-port-plan.md, phase 5).
SAMPLE_SET = [
    ("boot", None, [40, 300], None),
    ("title-starring", None, [600, 1100], None),
    # how-to: trampoline dipping down (1739) and up (1745), doors at keyframes of both kinds
    # (normal opening right 1981, power opening left 2197)
    ("howto", None, [1600, 1739, 1745, 1981, 2197, 2500, 2800, 3100], None),
    # demo: normal door opening left (3526), power door opening right closed (4022) and open (4201)
    ("demo", None, [3400, 3526, 3800, 4015, 4022, 4201, 4700], None),
    ("top5", None, [5200, 5800], None),
    ("play", "round8", None, None),
    ("torn-trampoline", "bonus-life-20000", [2001], None),
    ("bonus", "bonus-r3", None, None),
    ("name-entry", "name-entry-tail", None, None),
    ("pause", "replay-wander", [1500], 0),
    ("pause", "replay-wander", [1500], 1),
    ("pause", "replay-wander", [1500], 2),
]

CAPTURE_SH = r"""
set -u
"$MAPPY_STILL_ENGINE" --config=display.width=224 --config=display.height=288 \
    --config=mappy.args_file="$MAPPY_STILL_ARGS" "$MAPPY_STILL_PROJECTC" >"$MAPPY_STILL_LOG" 2>&1 &
pid=$!
for _ in $(seq 1 600); do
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


class Run:
    """How to start the game: input events, test pokes, cat choices, round."""

    def __init__(self, case_name, tmp):
        self.name = case_name or "reset"
        self.input = tmp / f"{self.name}.inputs"
        self.poke = ""
        self.cat_choices = None
        self.round = None
        self.segments = None
        if case_name:
            case = intent_baseline.load_cases_by_names([case_name])[0]
            spec = intent_baseline.build_case_run_spec(case)
            self.input.write_text("".join(f"{line}\n" for _, line in spec["events"]))
            self.poke = spec["poke_str"]
            self.cat_choices = spec["cat_choices"]
            extra = spec["extra_cli"]
            if extra[:1] == ["--round"]:
                self.round = extra[1]
            self.segments = spec["step_segments"]
        else:
            self.input.write_text("")

    def default_steps(self):
        # Three pictures spread over the compared steps of the case.
        first, last = self.segments[0][0], self.segments[-1][1]
        return [first + (last - first) * k // 4 for k in (1, 2, 3)]

    def reimpl_cmd(self, steps):
        cmd = [str(REIMPL), "--headless", str(steps), "--input", str(self.input)]
        if self.cat_choices:
            cmd += ["--cat-choices", str(self.cat_choices)]
        if self.round:
            cmd += ["--round", self.round]
        return cmd

    def env(self):
        env = dict(os.environ)
        env.pop("MAPPY_TEST_POKE", None)
        env.pop("MAPPY_TEST_SUBSTEPS", None)
        if self.poke:
            env["MAPPY_TEST_POKE"] = self.poke
        return env


def raw_to_picture(raw):
    return Image.frombuffer("RGBA", (W, H), raw, "raw", "BGRA", 0, 1).convert("RGB")


def reimpl_pictures(run, steps):
    raw = subprocess.run(run.reimpl_cmd(max(steps) + 1) + ["--dump-frames"], check=True, cwd=ROOT,
                         env=run.env(), capture_output=True).stdout
    size = W * H * 4
    return {s: raw_to_picture(raw[s * size:(s + 1) * size]) for s in steps}


def reimpl_pause_picture(run, step, item):
    if run.poke or run.round:
        raise RuntimeError(f"{run.name}: pause pictures need a case without test pokes or --round")
    exe = pause_tool.build()
    cmd = [str(exe), "frame", str(ROOT / "assets"), str(step + 1), str(run.input), str(item)]
    if run.cat_choices:
        cmd.append(str(run.cat_choices))
    return raw_to_picture(subprocess.run(cmd, check=True, cwd=ROOT, capture_output=True).stdout)


def defold_picture(run, step, pause, tmp):
    ready = tmp / "ready"
    out = tmp / "capture.png"
    args = tmp / "args.tsv"
    for stale in (ready, out):
        stale.unlink(missing_ok=True)
    lines = [("still_step", step), ("still_ready", ready), ("input", run.input), ("assets", ROOT / "assets")]
    if run.cat_choices:
        lines.append(("cat_choices", run.cat_choices))
    if run.round:
        lines.append(("round", run.round))
    if run.poke:
        lines.append(("poke", run.poke))
    if pause is not None:
        lines.append(("still_pause", pause))
    args.write_text("".join(f"{k}\t{v}\n" for k, v in lines))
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


def compare(label, ref, got, out_dir, meant=None):
    """True when the picture is as expected: equal to reimpl's, or different when meant (the ids of
    the defold/divergences.yaml entries that name it) says it differs on purpose."""
    ref.save(out_dir / f"reimpl-{label}.png")
    got.save(out_dir / f"defold-{label}.png")
    diff = ImageChops.difference(ref, got)
    bbox = diff.getbbox()
    if bbox is None:
        if meant:
            print(f"[FAIL] {label}: pictures match, but {', '.join(meant)} says it differs; fix the game or the entry")
            return False
        print(f"[ok] {label}: pictures match ({W}x{H})")
        return True
    pixels = diff.get_flattened_data() if hasattr(diff, "get_flattened_data") else diff.getdata()
    count = sum(1 for p in pixels if p != (0, 0, 0))
    mask = diff.point(lambda v: 255 if v else 0).convert("L")
    marked = ref.copy()
    marked.paste((255, 0, 255), mask=mask)
    marked.save(out_dir / f"diff-{label}.png")
    if meant:
        print(f"[meant] {label}: {count} pixels differ in box {bbox} as {', '.join(meant)} says; "
              f"see {out_dir}/diff-{label}.png")
        return True
    print(f"[FAIL] {label}: {count} pixels differ in box {bbox}; see {out_dir}/diff-{label}.png")
    return False


def picture_label(prefix, step, pause):
    return f"{prefix}-{step}" + (f"-pause{pause}" if pause is not None else "")


def set_labels(tmp):
    """The labels of every picture of the sample set (--set)."""
    labels = set()
    for prefix, case, steps, pause in SAMPLE_SET:
        for step in steps or Run(case, tmp).default_steps():
            labels.add(picture_label(prefix, step, pause))
    return labels


def run_group(case, steps, pause, out_dir, tmp, meant_labels, prefix=None):
    run = Run(case, tmp)
    steps = steps or run.default_steps()
    ok = 0
    refs = None if pause is not None else reimpl_pictures(run, steps)
    for step in steps:
        label = picture_label(prefix or run.name, step, pause)
        ref = reimpl_pause_picture(run, step, pause) if pause is not None else refs[step]
        ok += compare(label, ref, defold_picture(run, step, pause, tmp), out_dir, meant_labels.get(label))
    return ok, len(steps)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--case", help="a case of tests/cases/ (default: from the reset, no input)")
    ap.add_argument("--steps", help="comma-separated steps (default for a case: three in its compared range)")
    ap.add_argument("--pause", type=int, choices=(0, 1, 2), help="open the pause menu on this item")
    ap.add_argument("--set", action="store_true", help="the whole sample set")
    ap.add_argument("--out", type=Path, default=ROOT / "build" / "defold-still")
    args = ap.parse_args()
    if not args.set and not args.steps and not args.case:
        ap.error("give --steps, --case or --set")

    for tool in ("xvfb-run", "import"):
        if shutil.which(tool) is None:
            print(f"still-diff: {tool} not found", file=sys.stderr)
            return 2
    for path, how in ((REIMPL, "make reimpl"), (PROJECTC, "tools/defold/build.sh"), (ENGINE, "tools/defold/setup.sh")):
        if not path.exists():
            print(f"still-diff: missing {path}; run {how}", file=sys.stderr)
            return 2

    args.out.mkdir(parents=True, exist_ok=True)
    matched = total = 0
    with tempfile.TemporaryDirectory(prefix="still-diff-") as tmp:
        tmp = Path(tmp)
        try:
            entries = divergences.load(still_labels=set_labels(tmp) if args.set else None)
        except divergences.RegistryError as exc:
            print(f"still-diff: {exc}", file=sys.stderr)
            return 1
        meant_labels = divergences.still_labels(entries)
        groups = [(label, case, steps, pause) for label, case, steps, pause in SAMPLE_SET] if args.set else \
            [(None, args.case, [int(s) for s in args.steps.split(",")] if args.steps else None, args.pause)]
        for label, case, steps, pause in groups:
            ok, n = run_group(case, steps, pause, args.out, tmp, meant_labels, prefix=label)
            matched += ok
            total += n
    print(f"{matched} / {total} pictures as expected (equal to reimpl, or different as defold/divergences.yaml says)")
    return 0 if matched == total else 1


if __name__ == "__main__":
    sys.exit(main())
