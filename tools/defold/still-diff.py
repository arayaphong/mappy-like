#!/usr/bin/env python3
"""Capture Defold frames and verify the sample set against locked RGB digests."""

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(ROOT / "tools" / "defold"))
from lib import intent_baseline  # noqa: E402
import divergences  # noqa: E402
import hashlib  # noqa: E402
import locks  # noqa: E402

PROJECTC = ROOT / "defold" / "build" / "default" / "game.projectc"
LEGACY_DIR = Path("/opt/defold")
DEFAULT_DIR = LEGACY_DIR if (LEGACY_DIR / "VERSION").is_file() else Path(
    os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")
) / "defold"
ENGINE = Path(os.environ.get("DEFOLD_DIR", DEFAULT_DIR)) / "dmengine"
W, H = 224, 288
NATIVE = (4 * W, 4 * H)

# The sample set: (label, case or None, steps, pause item or None). At least one picture per
# scene and per kind of draw command found in the game's traces (docs/defold-port-plan.md, phase 5).
SAMPLE_SET = [
    ("boot", None, [40, 300], None),
    ("title-starring", None, [600, 1100], None),
    ("title-sign", None, [454, 658, 686, 793, 801, 820, 865, 889, 972, 1041, 1125, 1210, 1269, 1277, 1340, 1520], None),
    # how-to: trampoline dipping down (1739) and up (1745), doors at keyframes of both kinds
    # (normal opening right 1981, power opening left 2197)
    ("howto", None, [1600, 1739, 1745, 1981, 2197, 2500, 2800, 3100], None),
    # Demo on the repeatable test seed. Retain the original labels for historical locks.
    ("demo", None, [3400, 3526, 3800, 4015, 4022, 4201, 4700], None),
    ("top5", None, [5200, 5800], None),
    ("play", "round8", None, None),
    ("torn-trampoline", "bonus-life-20000", [2001], None),
    # doors between two pictures (divergence D006): normal and power opening, normal closing
    ("door-opening", None, [1980, 2196, 3528, 4203], None),
    ("door-closing", "replay-search-name-entry-2500-r1", [1407], None),
    ("bonus", "bonus-r3", None, None),
    # D037: the leftmost bonus shaft, a falling bell and the two wave directions.
    ("balloon-goro", "replay-pilot-s5-bonus-goro", [2400], None),
    ("bell-drop", "replay-pilot-s5-bell", [1660], None),
    ("power-wave", None, [2253, 4260], None),
    # D038: item pairs at x2, x3 and x4, then a complete Power Door score with Goro.
    ("item-score", None, [2618, 2825, 3015], None),
    ("wave-score", None, [4485], None),
    # D039: the bonus hint and a two-digit round with a castle and two balloons.
    ("bonus-hint", "bonus-r3", [1432], None),
    ("round-icons", "round12", [1695], None),
    # D040: the demo already covers GAME OVER. Sample all three HURRY colours in motion.
    ("hurry", "hurry", [1093, 1097, 1101], None),
    # D041: M05 with the door open, then the M06 shock, kick and final hold.
    ("mappy-door-hit", "replay-pilot-r8-knock-hop", [1514], None),
    ("mappy-caught", "round8", [1660, 1783, 1880], None),
    # D042: side step, door impact and blink, hiding, the raised sign and bonus release.
    ("goro-walk", "wave-clear", [1820, 1822], None),
    ("goro-door", "wave-clear", [1603, 1607, 3705], None),
    ("goro-hide", "wave-clear", [3540], None),
    ("goro-sign", "wave-clear", [3638], None),
    ("goro-bonus", "replay-pilot-s5-bonus-goro", [2640], None),
    # D048: tilted leap, flight, tumbling edge, ground face and edge, and capture behind M06.
    ("gosenzo", "replay-pilot-s4-gosenzo-chase", [1506, 1533, 1537, 1714, 1718, 1828], None),
    ("name-entry", "name-entry-tail", None, None),
    ("pause", "replay-wander", [1500], 0),
    ("pause", "replay-wander", [1500], 1),
    ("pause", "replay-wander", [1500], 2),
]

# D105-D107: pictures of the round map. label: (player, first scene, input, step, test pokes).
PUSH_DOOR = "25 p1_button press\n27 p1_button release\n"
MAP_FIXTURES = {
    "name-letter": ("new", "player-name", "10 p1_button press\n12 p1_button release\n20 p1_right press\n72 p1_right release\n76 p1_down press\n78 p1_down release\n", 90, ""),
    "name-ask": ("new", "player-name", "".join(
        f"{s} p1_button press\n{s + 2} p1_button release\n" for s in (10, 20, 30)), 50, ""),
    "map-new": ("ZED:0:0:0", "world-map", "", 10, ""),
    "map-middle": ("ZED:6:4010:1", "world-map", "", 60, ""),
    "map-walk": ("ZED:6:4010:1", "world-map", "25 p1_right press\n", 45, ""),
    "map-all-clear": ("ZED:16:6550:4", "world-map", "", 10, ""),
    "name-story": ("ZED:0:0:0", "world-map", PUSH_DOOR, 160, ""),
    "name-ready": ("ZED:13:7000:2", "world-map", PUSH_DOOR, 660, "281:caught=0,0,0"),
    "name-over": ("ZED:13:7000:2", "world-map", PUSH_DOOR, 660, "280:hudpoke=1200,0,0;281:caught=0,0,0"),
    "bottom-line": ("ZED:13:9000:2", "world-map", PUSH_DOOR, 280, ""),
    "skill-run": ("ZED:12:7000:3", "world-map", PUSH_DOOR, 296, "272:m=300,240,-1;272:cat0=306,240,-1;272:cat1=320,48,1;272:cat2=340,80,1;272:cat3=340,112,1;272:cat4=340,144,1;272:cat5=20,112,1;272:cat6=20,144,1"),
    "skill-run-door": ("ZED:12:7000:3", "world-map", PUSH_DOOR, 300, "272:m=312,240,1;272:cat0=306,240,1;272:cat1=320,48,1;272:cat2=340,80,1;272:cat3=340,112,1;272:cat4=340,144,1;272:cat5=20,112,1;272:cat6=20,144,1"),
    "skill-luck": ("ZED:12:7000:3", "world-map", PUSH_DOOR + "292 p1_right press\n", 312,
                   "272:leap=4,240,1;278:leap=4,240,3;286:leap=4,240,4;272:cat0=340,80,1;272:cat3=340,112,1;272:cat4=20,144,1;272:cat5=20,112,1;272:cat6=20,144,1"),
    "bonus-under": ("ZED:6:4010:1", "world-map", PUSH_DOOR, 758, "740:bonusrise=412,166,0;746:bonusrise=412,166,0"),
    "demo-card": ("ZED:6:4010:1", "demo-play", "", 30, ""),
    "demo-burst": ("ZED:6:4010:1", "demo-play", "", 616, ""),
    "skill-won": ("ZED:6:4010:1", "world-map", PUSH_DOOR, 1494 + 500, "1460:pops=16,1,0"),
    "skill-burst": ("ZED:12:7000:1", "world-map", PUSH_DOOR, 286, "272:m=320,240,1;272:cat0=314,240,1;272:cat1=338,240,-1"),
    "skill-dazed": ("ZED:12:7000:3", "world-map", PUSH_DOOR, 330, "272:m=320,240,1;272:cat0=314,240,1;272:cat1=338,240,-1"),
    "skill-twice": ("ZED:16:7000:4", "world-map", PUSH_DOOR, 330, "272:m=320,240,1;272:cat0=314,240,1;272:cat1=338,240,-1"),
    "ending-cast": ("ZED:16:6550:4", "ending", "", 700, ""),
    "ending-makers": ("ZED:16:6550:4", "ending", "", 900, ""),
    "title-no-credit": ("ZED:6:4010:1", "title", "", 200, ""),
}
# The demo of seed 1 holds the cats off with a power burst at step 608 (D116).
MAP_DEMO_SEEDS = {"demo-card": 1, "demo-burst": 1}
SAMPLE_SET += [(label, None, [spec[3]], None) for label, spec in MAP_FIXTURES.items()]

CAPTURE_SH = r"""
set -u
"$MAPPY_STILL_ENGINE" --config=display.width="$MAPPY_STILL_W" --config=display.height="$MAPPY_STILL_H" \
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
        self.after_catch = False
        self.world_map = self.scene = self.demo_seed = None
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


def defold_picture(run, step, pause, tmp, size=NATIVE, *, unfiltered=False, fraction=1.0):
    """Sample the window between step - 1 and step, defaulting to the full step."""
    if not 0 <= fraction <= 1:
        raise ValueError("fraction must be between 0 and 1")
    ready = tmp / "ready"
    out = tmp / "capture.png"
    args = tmp / "args.tsv"
    for stale in (ready, out):
        stale.unlink(missing_ok=True)
    lines = [("still_step", step), ("still_ready", ready), ("input", run.input), ("assets", ROOT / "assets"),
             ("boot_scenes", 1)]  # steps count from the boot scenes (divergence D001)
    if run.after_catch:
        # The default demo clears. Seed 22 ends in a catch on round 8 (D095).
        lines.append(("demo_seed", 22))
        lines.append(("still_after_demo_catch", 1))
    if run.world_map:
        lines += [("world_map", run.world_map), ("scene", run.scene)]
    if run.demo_seed:
        lines.append(("demo_seed", run.demo_seed))
    if run.cat_choices:
        lines.append(("cat_choices", run.cat_choices))
    if run.round:
        lines.append(("round", run.round))
    if run.poke:
        lines.append(("poke", run.poke))
    if pause is not None:
        lines.append(("still_pause", pause))
    if unfiltered:
        lines.append(("still_unfiltered", 1))
    if fraction != 1:
        lines.append(("still_fraction", fraction))
    args.write_text("".join(f"{k}\t{v}\n" for k, v in lines))
    # xvfb-run uses ARGS and other short names itself, hence the prefix.
    env = dict(os.environ, MAPPY_STILL_ENGINE=str(ENGINE), MAPPY_STILL_ARGS=str(args),
               MAPPY_STILL_PROJECTC=str(PROJECTC), MAPPY_STILL_READY=str(ready),
               MAPPY_STILL_OUT=str(out), MAPPY_STILL_LOG=str(tmp / "engine.log"),
               MAPPY_STILL_W=str(size[0]), MAPPY_STILL_H=str(size[1]), DM_SERVICE_PORT="dynamic")
    proc = subprocess.run(["xvfb-run", "-a", "-s", f"-screen 0 {size[0]}x{size[1]}x24", "bash", "-c", CAPTURE_SH],
                          env=env, cwd=PROJECTC.parent)
    if proc.returncode != 0 or not out.exists():
        log = (tmp / "engine.log").read_text(errors="replace") if (tmp / "engine.log").exists() else ""
        raise RuntimeError("capture failed:\n" + "\n".join(log.splitlines()[-15:]))
    picture = Image.open(out).convert("RGB")
    if picture.size != tuple(size):
        raise RuntimeError(f"capture is {picture.size[0]}x{picture.size[1]}, expected {size[0]}x{size[1]}")
    return picture


def picture_digest(picture):
    return hashlib.sha256(picture.tobytes()).hexdigest()


def reduced_digests(picture):
    """Digests of copies with 32 levels per channel, on two grids half a level apart.

    A colour one step away from its lock can cross a boundary of one grid, never of both.
    Only the check uses these copies. The game and the saved picture keep every colour.
    """
    return tuple(picture_digest(picture.point([(v + shift) // 8 for v in range(256)] * 3)) for shift in (0, 4))


def verify_picture(picture, full, reduced):
    """Return "exact", "reduced" (renderer rounding) or None for a changed picture."""
    if picture_digest(picture) == full:
        return "exact"
    # A reduced entry made for another full digest is stale.
    if full and reduced and reduced[0] == full and any(
            a == b for a, b in zip(reduced_digests(picture), reduced[1:])):
        return "reduced"
    return None


def picture_label(prefix, step, pause):
    return f"{prefix}-{step}" + (f"-pause{pause}" if pause is not None else "")


def set_labels(tmp):
    """The labels of every picture of the sample set (--set)."""
    labels = set()
    for prefix, case, steps, pause in SAMPLE_SET:
        for step in steps or Run(case, tmp).default_steps():
            labels.add(picture_label(prefix, step, pause))
    return labels


# Keep the public lock labels. Those moments used to depend on the recorded demo.
# Check the actual swing, beam and points in deterministic normal-play fixtures.
LIVE_FIXTURES = {
    "door-opening-3528": ("replay-search-name-entry-2500-r1", 1311),
    "door-opening-4203": ("wave-clear", 5183),
    "power-wave-4260": ("wave-clear", 5239),
    "wave-score-4485": ("wave-clear", 4666),
}


def run_group(case, steps, pause, out_dir, tmp, meant_labels, still_locks, reduced_locks, new_locks, prefix=None):
    run = Run(case, tmp)
    if prefix == "top5":
        # Match the score-table fixture without relying on when the AI finishes.
        run.poke = "4894:top5start=0,0,0"
    if prefix in MAP_FIXTURES:
        run.world_map, run.scene, events, _, run.poke = MAP_FIXTURES[prefix]
        run.demo_seed = MAP_DEMO_SEEDS.get(prefix)
        run.input.write_text(events)
    steps = steps or run.default_steps()
    ok = 0
    for step in steps:
        label = picture_label(prefix or run.name, step, pause)
        source, at = run, step
        if label in LIVE_FIXTURES:
            fixture, at = LIVE_FIXTURES[label]
            source = Run(fixture, tmp)
        if label == "demo-4700":
            # The old picture was 76 steps into the catch animation.
            source.after_catch, at = True, 76
        picture = defold_picture(source, at, pause, tmp, unfiltered=True)
        picture.save(out_dir / f"defold-{label}.png")
        digest = picture_digest(picture)
        if prefix is None:
            print(f"[capture] {label}: {digest}")
        elif new_locks is not None and label in meant_labels:
            new_locks[label] = (digest, *reduced_digests(picture))
        else:
            match = verify_picture(picture, still_locks.get(label), reduced_locks.get(label))
            if match is None:
                print(f"[FAIL] {label}: missing or changed RGB digest, see {out_dir}/defold-{label}.png")
                continue
            if match == "reduced":
                print(f"[reduced] {label}: matches its lock only with reduced colours, see {out_dir}/defold-{label}.png")
        ok += 1
    return ok, len(steps)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--case", help="a case of tests/cases/ (default: from the reset, no input)")
    ap.add_argument("--steps", help="comma-separated steps (default for a case: three in its compared range)")
    ap.add_argument("--pause", type=int, choices=(0, 1, 2), help="open the pause menu on this item")
    ap.add_argument("--set", action="store_true", help="the whole sample set")
    ap.add_argument("--out", type=Path, default=ROOT / "build" / "defold-still")
    ap.add_argument("--lock-meant", action="store_true",
                    help="record tests/still-defold.sha256 from this run's pictures listed in defold/divergences.yaml "
                         "(only once the owner accepts them)")
    args = ap.parse_args()
    if not args.set and not args.steps and not args.case:
        ap.error("give --steps, --case or --set")

    for tool in ("xvfb-run", "import"):
        if shutil.which(tool) is None:
            print(f"still-diff: {tool} not found", file=sys.stderr)
            return 2
    for path, how in ((PROJECTC, "tools/defold/build.sh"), (ENGINE, "tools/defold/setup.sh")):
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
        still_locks = locks.read_still_locks()
        reduced_locks = locks.read_reduced_locks()
        new_locks = {} if args.lock_meant else None
        if args.set:
            for label in sorted(set(still_locks) - set_labels(tmp)):
                print(f"[FAIL] tests/still-defold.sha256: lock of {label}, outside the sample set; remove it")
                return 1
        groups = [(label, case, steps, pause) for label, case, steps, pause in SAMPLE_SET] if args.set else \
            [(None, args.case, [int(s) for s in args.steps.split(",")] if args.steps else None, args.pause)]
        for label, case, steps, pause in groups:
            ok, n = run_group(case, steps, pause, args.out, tmp, meant_labels, still_locks, reduced_locks, new_locks,
                              prefix=label)
            matched += ok
            total += n
    if new_locks:
        still_locks.update({label: digests[0] for label, digests in new_locks.items()})
        reduced_locks.update(new_locks)
        locks.write_still_locks(still_locks)
        locks.write_reduced_locks(reduced_locks)
        print(f"locked {len(new_locks)} pictures in tests/still-defold.sha256")
    print(f"{matched} / {total} Defold pictures " + ("verified" if args.set else "captured"))
    return 0 if matched == total else 1


if __name__ == "__main__":
    sys.exit(main())
