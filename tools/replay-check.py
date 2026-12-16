#!/usr/bin/env python3
"""replay-check: a recorded game against MAME, frame by frame, and a test case from it.

Coverage plan, phase 3 (docs/coverage-plan.md).

    reimpl/mappy --record-input my-game.inputs           play; the switches are written down
    python3 tools/replay-check.py my-game.inputs           compare, report, measure
    python3 tools/replay-check.py my-game.inputs --accept  ... and keep it as a test case

The input file has the format of tests/masters/*.inputs (`FRAME BUTTON press|release`,
FRAME = reimpl/ step + 410). It becomes the scenario `replays/NAME`
(tests/masters/replays/NAME.inputs, NAME from the file name or --name), and then:

1. MAME plays it from power-on: the Meowkies' random picks and the chaser's sides
   (tools/cat-choices.py --chaser) are taken from that run.
2. MAME and reimpl/ (the same inputs, the same cat picks) run side by side; every frame's
   raster is hashed (nothing stored but the hashes). The frames that differ are listed by
   run, and the first frame of each run (up to --images) is saved as master | reimpl/
   pictures with the differing pixels boxed, upright, in build/replay-check/NAME/.
3. The compared frames: from the start to the first difference. With --skip-short N, a
   run of at most N differing frames after which the frames match again is skipped instead
   (each such run is listed with its picture: look at it before keeping the case; a known
   one is bug E, the house drawn in two frames at the start of each round), and the
   comparison goes on to the first longer run. --skip-bug-e is narrower: it automatically
   skips only a verified one-frame, whole-block roof-corner colour difference.
4. Coverage: MAME is traced over the compared frames (tools/coverage-report.py collect_run)
   and the write sites and branch outcomes no test case runs yet are counted (counters 5
   and 6). --no-coverage skips this; it takes about 10 minutes per 3000 frames.
5. build/replay-check/NAME/report.md says it all. With --accept, the compared frames
   become tests/cases/replay-NAME.yaml (compare: poke-master), with
   tests/masters/pokes/replay-NAME.sha256, its cat picks and its .cov file, ready to commit
   (write the reason of each skipped frame in the case before committing).

A run can also start from a changed state, as the cases of coverage plan phase 2 do:
--poke F:ADDR=VAL (repeatable) writes RAM on MAME before frame F, and --env-poke gives
reimpl/ the same change its own way (MAPPY_TEST_POKE). Take both from an existing case
(its mame_poke and reimpl_poke), whose frames show they make the same game.

Remember that what the person saw while playing reimpl/ is not what MAME plays: the cats
decide from the original's random numbers, so the game on MAME can go another way. That is
fine: the inputs are only the material; the comparison always follows MAME.

Exit status: 0 every frame matches; 1 some frame differs; 2 setup or usage error.
"""

import argparse
import hashlib
import importlib.util
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools" / "lib"))
from av_trace import MameTrace, ReimplTrace, TraceError  # noqa: E402
from master import MasterError  # noqa: E402
from play import read_events  # noqa: E402

MASTERS = ROOT / "tests" / "masters"
REPLAYS = MASTERS / "replays"
POKES = MASTERS / "pokes"
CASES = ROOT / "tests" / "cases"
OUT = ROOT / "build" / "replay-check"
MAME = ROOT / "third_party" / "mame" / "mappy"
PROGRAM = ROOT / "reimpl" / "mappy"
MASTER_START = 410
W, H = 288, 224


def _load(name, file):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def runs_of(frames):
    out = []
    for f in frames:
        if out and f == out[-1][1] + 1:
            out[-1][1] = f
        else:
            out.append([f, f])
    return out


def range_text(a, b):
    return str(a) if a == b else f"{a}-{b}"


def upright(raster):
    from PIL import Image
    img = Image.frombuffer("RGBA", (W, H), bytes(raster), "raw", "BGRA", 0, 1).convert("RGB")
    return img.transpose(Image.ROTATE_270)


def save_pair(path, master_raster, reimpl_raster):
    """master | reimpl/ side by side, 3x, the differing pixels' box drawn on both."""
    from PIL import Image, ImageChops, ImageDraw
    m, r = upright(master_raster), upright(reimpl_raster)
    box = ImageChops.difference(m, r).convert("L").point(lambda v: 255 if v else 0).getbbox()
    w, h = m.size
    pair = Image.new("RGB", (w * 2 + 4, h), (255, 0, 255))
    pair.paste(m, (0, 0))
    pair.paste(r, (w + 4, 0))
    if box:
        draw = ImageDraw.Draw(pair)
        x0, y0, x1, y1 = box
        for dx in (0, w + 4):
            draw.rectangle((x0 + dx - 1, y0 - 1, x1 + dx, y1), outline=(255, 255, 0))
    pair.resize((pair.width * 3, pair.height * 3), Image.NEAREST).save(path)
    return box


BUG_E_ROOF_BOX = (175, 24, 183, 32)  # the leftmost 8 x 8 roof block at scroll 1, upright


def is_bug_e_roof_corner(master_raster, reimpl_raster):
    """The known residual bug E: one whole, solid roof-corner block has the wrong colour."""
    from PIL import ImageChops
    m, r = upright(master_raster), upright(reimpl_raster)
    diff = ImageChops.difference(m, r).convert("L").point(lambda v: 255 if v else 0)
    if diff.getbbox() != BUG_E_ROOF_BOX:
        return False
    mt, rt = m.crop(BUG_E_ROOF_BOX), r.crop(BUG_E_ROOF_BOX)
    mc, rc = mt.getcolors(64), rt.getcolors(64)
    return (mc is not None and rc is not None and len(mc) == 1 and len(rc) == 1
            and all(mt.getpixel((x, y)) != rt.getpixel((x, y))
                    for y in range(8) for x in range(8)))


def bug_e_frames(bad, candidates, last):
    """Only isolated candidate frames with a subsequent frame may be skipped."""
    return [a for a, b in runs_of(bad) if a == b and b < last and a in candidates]


def write_digests(path, name, scenario, first, digests, command, pokes=()):
    lines = ["# Raster SHA-256 of each frame of a MAME run (288 x 224 0xAARRGGBB, little-endian,",
             f"# unrotated). Regenerate with: {command}",
             f"scenario {scenario}"] + (["poke " + " ".join(pokes)] if pokes else []) + [
             f"from {first}", f"to {first + len(digests) - 1}"]
    start = 0
    for i in range(1, len(digests) + 1):
        if i == len(digests) or digests[i] != digests[start]:
            lines.append(f"{range_text(first + start, first + i - 1)} {digests[start]}")
            start = i
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("inputs", type=Path, help="input file (reimpl/mappy --record-input)")
    parser.add_argument("--name", help="scenario name under tests/masters/replays (default: the file name)")
    parser.add_argument("--tail", type=int, default=300, help="frames to run after the last event (default 300)")
    parser.add_argument("--to", dest="to_frame", type=int, help="last frame (instead of --tail)")
    parser.add_argument("--images", type=int, default=8, help="differing runs to save pictures of (default 8)")
    parser.add_argument("--skip-short", type=int, default=0, metavar="N",
                        help="skip differing runs of at most N frames that match again after (default 0)")
    parser.add_argument("--skip-bug-e", action="store_true",
                        help="skip only automatically verified one-frame roof-corner colour differences (bug E)")
    parser.add_argument("--no-coverage", action="store_true", help="skip the coverage trace")
    parser.add_argument("--accept", action="store_true",
                        help="keep the matching frames as the test case tests/cases/replay-NAME.yaml")
    parser.add_argument("--force", action="store_true",
                        help="replace tests/masters/replays/NAME.inputs when it holds other events")
    parser.add_argument("--skip", action="append", default=[], metavar="FRAMES=REASON",
                        help="frames (F or A-B) left out of the comparison and the case, with the reason "
                             "written in the case (repeatable): known differences, such as a case's own skips")
    parser.add_argument("--poke", action="append", default=[], metavar="F:ADDR=VAL[,ADDR=VAL]",
                        help="RAM poke on MAME before frame F (repeatable; with --env-poke)")
    parser.add_argument("--env-poke", default="", help="the same change on reimpl/ (MAPPY_TEST_POKE)")
    parser.add_argument("--mame", type=Path, default=MAME)
    parser.add_argument("--program", type=Path, default=PROGRAM)
    args = parser.parse_args()

    name = args.name or args.inputs.stem
    if not name.replace("-", "").replace("_", "").isalnum():
        print(f"replay-check: name {name!r}: use letters, digits, - and _", file=sys.stderr)
        return 2
    try:
        events = read_events(args.inputs)
    except (MasterError, OSError) as exc:
        print(f"replay-check: {exc}", file=sys.stderr)
        return 2
    if not events:
        print("replay-check: the input file has no events", file=sys.stderr)
        return 2
    last = args.to_frame if args.to_frame is not None else events[-1][0] + args.tail
    if last <= MASTER_START:
        print(f"replay-check: the run must go past frame {MASTER_START}", file=sys.stderr)
        return 2
    early = [e for e in events if e[0] < MASTER_START]
    if early:
        print(f"replay-check: {len(early)} event(s) before frame {MASTER_START}, where reimpl/ starts; "
              "they would be lost on its side", file=sys.stderr)
        return 2

    scenario = f"replays/{name}"
    dest = REPLAYS / f"{name}.inputs"
    text = "".join(f"{f} {b} {a}\n" for f, b, a in events)
    if dest.exists() and dest.read_text() != text and not args.force:
        print(f"replay-check: {dest.relative_to(ROOT)} holds other events (give --name or --force)", file=sys.stderr)
        return 2
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(text)
    out = OUT / name
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    print(f"replay-check {name}: {len(events)} events, frames {MASTER_START}-{last} ({scenario})", flush=True)

    # 1. The cats' picks on MAME.
    cat_file = out / "cat-choices"
    print("  cat picks on MAME ...", flush=True)
    proc = subprocess.run([sys.executable, str(ROOT / "tools" / "cat-choices.py"), scenario, "--from", "0",
                           "--to", str(last), "--chaser", "--out", str(cat_file)]
                          + [x for p in args.poke for x in ("--poke", p)],
                          capture_output=True, text=True)
    if proc.returncode != 0:
        sys.stderr.write(proc.stdout + proc.stderr)
        return 2

    # 2. MAME and reimpl/ side by side.
    print("  comparing MAME and reimpl/ frame by frame ...", flush=True)
    steps = out / "reimpl.inputs"
    steps.write_text("".join(f"{f - MASTER_START} {b} {a}\n" for f, b, a in events))
    digests, bad, saved = [], [], []
    bug_e_candidates = set()
    mame_env = {"MAPPY_INPUT": str(dest.resolve())}
    if args.poke:
        mame_env["MAPPY_POKE"] = ";".join(args.poke)
    if args.env_poke:
        os.environ["MAPPY_TEST_POKE"] = args.env_poke
    try:
        with MameTrace(args.mame, ROOT, last + 1, first=MASTER_START, audio=False,
                       environment=mame_env) as mame, \
             ReimplTrace(args.program, last - MASTER_START + 1,
                         arguments=["--input", str(steps), "--cat-choices", str(cat_file)]) as reimpl:
            for (frame, m_raster, _), (step, r_raster, _) in zip(mame, reimpl):
                assert frame == step + MASTER_START
                m_hash = hashlib.sha256(m_raster).hexdigest()
                digests.append(m_hash)
                if hashlib.sha256(r_raster).hexdigest() == m_hash:
                    continue
                starts_run = not bad or bad[-1] != frame - 1
                bad.append(frame)
                if starts_run and args.skip_bug_e and is_bug_e_roof_corner(m_raster, r_raster):
                    bug_e_candidates.add(frame)
                if starts_run and len(saved) < args.images:
                    box = save_pair(out / f"{frame}.png", m_raster, r_raster)
                    saved.append((frame, box))
            mame.finish()
    except TraceError as exc:
        print(f"replay-check: {exc}", file=sys.stderr)
        return 2

    known = {}   # frame -> reason, from --skip
    for item in args.skip:
        frames, _, reason = item.partition("=")
        a, _, b = frames.partition("-")
        if not a.isdigit() or (b and not b.isdigit()) or not reason.strip():
            print(f"replay-check: --skip {item!r}: give F=REASON or A-B=REASON", file=sys.stderr)
            return 2
        for f in range(int(a), int(b or a) + 1):
            known[f] = reason.strip().replace('"', "'")
    automatic_bug_e = []
    if args.skip_bug_e:
        for f in bug_e_frames(bad, bug_e_candidates, last):
            if f not in known:
                known[f] = "บั๊ก E: บล็อกมุมหลังคาผิดสีหนึ่งเฟรมระหว่างสร้างบ้าน (ตรวจ raster อัตโนมัติ)"
                automatic_bug_e.append(f)
    known_bad = [f for f in bad if f in known and f not in automatic_bug_e]
    bad = [f for f in bad if f not in known]
    bad_runs = runs_of(bad)
    # The compared frames: up to the first run that is long, or that the run ends in.
    skipped, stop = [], None
    for a, b in bad_runs:
        if b - a + 1 <= args.skip_short and b < last:
            skipped.append((a, b))
        else:
            stop = a
            break
    match_end = (stop - 1) if stop is not None else last
    # Known frames are skipped whether they differ or not (the case lists them with their reason).
    skipped = sorted(skipped + [tuple(r) for r in runs_of(sorted(f for f in known if MASTER_START <= f <= match_end))])
    segments, at = [], MASTER_START
    for a, b in skipped:
        if a > at:
            segments.append((at, a - 1))
        at = b + 1
    if at <= match_end:
        segments.append((at, match_end))
    first_bad = bad[0] if bad else None
    command = (f"python3 tools/replay-check.py {dest.relative_to(ROOT)} --name {name}"
               + "".join(f" --poke {p}" for p in args.poke)
               + (f" --env-poke '{args.env_poke}'" if args.env_poke else "")
               + (" --skip-bug-e" if args.skip_bug_e else ""))
    if known_bad:
        print(f"  {len(known_bad)} known frames differ and are skipped (--skip): "
              + ",".join(range_text(a, b) for a, b in runs_of(known_bad)))
    if automatic_bug_e:
        print("  automatically skipped verified bug E roof-corner frames: "
              + ",".join(str(f) for f in automatic_bug_e))
    if bad:
        print(f"  {len(bad)} frames differ: " + ",".join(range_text(a, b) for a, b in bad_runs[:16])
              + (" ..." if len(bad_runs) > 16 else ""))
    elif known_bad or automatic_bug_e:
        compared_count = sum(b - a + 1 for a, b in segments)
        print(f"  all {compared_count} compared frames match")
    else:
        print(f"  all {len(digests)} frames match")

    # 3. Coverage of the matching frames from the start.
    new_sites = new_outcomes = None
    cov = None
    seg_text = ", ".join(range_text(a, b) for a, b in segments)
    if segments and not args.no_coverage:
        print(f"  tracing MAME for coverage, frames {seg_text} ...", flush=True)
        report = _load("coverage_report", "coverage-report.py")
        cmap = report.CodeMap()
        try:
            executed, outcomes, stats = report.collect_run(scenario, args.poke, segments, cmap.branches)
        except report.CoverageError as exc:
            print(f"replay-check: coverage: {exc}", file=sys.stderr)
            return 2
        have_x, have_e, _per, _stale = report.gather(report.load_cases())
        unreachable = report.load_unreachable()
        before = report.counters(cmap, have_x, have_e, unreachable)
        after = report.counters(cmap, have_x | executed, have_e | outcomes, unreachable)
        new_sites = after["c5"][0] - before["c5"][0]
        new_outcomes = after["c6"][0] - before["c6"][0]
        cov = (executed, outcomes, stats, before, after)
        print(f"  coverage: counter 5 +{new_sites} ({before['c5'][0]} -> {after['c5'][0]}), "
              f"counter 6 +{new_outcomes} ({before['c6'][0]} -> {after['c6'][0]})")

    # 4. The report, and the case.
    lines = [f"# replay-check {name}", "",
             f"- inputs: `{dest.relative_to(ROOT)}` ({len(events)} events), frames {MASTER_START}-{last}",
             f"- regenerate: `{command}`", ""]
    if automatic_bug_e:
        lines += ["## Automatically skipped verified bug E", "",
                  "One whole solid 8 x 8 roof-corner block differed for one frame, with a matching frame after: "
                  + ", ".join(str(f) for f in automatic_bug_e), ""]
    if bad:
        lines += [f"## Differences: {len(bad)} frames, first {first_bad}", "",
                  "Frames that differ, by run: " + ", ".join(range_text(a, b) for a, b in bad_runs), "",
                  "Pictures (MAME left, reimpl/ right, the differing pixels boxed; x, y upright 224 x 288):", ""]
        lines += [f"- `{f}.png`: box {box}" for f, box in saved]
        if skipped:
            lines += ["", f"Skipped in the case (--skip-short {args.skip_short}): "
                      + ", ".join(range_text(a, b) for a, b in skipped)
                      + ". Look at each picture: only a known difference may be skipped."]
        elif any(b - a + 1 <= 2 and b < last for a, b in bad_runs):
            lines += ["", "Some runs are 1-2 frames and match again after (bug E, the house drawn in two "
                      "frames at the start of a round, looks like this): check the pictures, then "
                      "`--skip-short 2` compares past them."]
        lines += ["", "To look closer: `python3 tools/rom-probe.py ram --scenario "
                  f"{scenario} --frames {first_bad} --no-verify` (RAM and the raster at that frame).", ""]
    else:
        lines += ["## Every compared frame matches", ""]
    if new_outcomes is not None:
        lines += ["## Coverage", "",
                  f"Frames {seg_text}, against the current test cases:",
                  f"- counter 5 (write sites): +{new_sites}", f"- counter 6 (branch outcomes): +{new_outcomes}", ""]
    worth = bool(segments) and (new_outcomes is None or new_outcomes > 0 or new_sites > 0)
    case_name = f"replay-{name}"
    if args.accept and segments:
        cases_lib = _load("cases_lib", "lib/cases.py")
        write_digests(POKES / f"{case_name}.sha256", case_name, scenario, MASTER_START,
                      digests[:match_end - MASTER_START + 1], command, args.poke)
        shutil.copy(cat_file, MASTERS / f"{case_name}.cat-choices")
        why = f"frames from {stop} differ (build/replay-check/{name}/report.md)" if stop is not None else ""
        skip_lines = "".join(
            f'  - {{frame: "{range_text(a, b)}", reason: "{known[a]}"}}\n' if a in known else
            f'  - {{frame: "{range_text(a, b)}", reason: "TODO: ดูภาพ build/replay-check/{name}/{a}.png '
            f'แล้วเขียนเหตุผล"}}\n' for a, b in skipped)
        case_text = (f"# A recorded game (tools/replay-check.py){': ' + why if why else ''}\n"
                     f"name: {case_name}\nscenario: {scenario}\n"
                     + ("mame_poke:\n" + "".join(f'  - "{p}"\n' for p in args.poke) if args.poke else "mame_poke: []\n")
                     + "compare: poke-master\n"
                     f"compared: [{', '.join(range_text(a, b) for a, b in segments)}]\n"
                     + (f"skip:\n{skip_lines}" if skipped else "skip: []\n")
                     + f"cat_choices: tests/masters/{case_name}.cat-choices\n"
                     + (f'reimpl_poke: "{args.env_poke}"\n' if args.env_poke else ""))
        case_path = CASES / f"{case_name}.yaml"
        case_path.write_text(case_text)
        if cov:
            case = cases_lib.load_case(case_path)
            report.write_cov(CASES / "coverage" / f"{case_name}.cov",
                             {"source": f"tests/cases/{case_name}.yaml", "sha256": case["run_key"],
                              "segments": case["segments"],
                              "command": f"python3 tools/coverage-report.py collect {case_name}"},
                             cov[0], cov[1], cov[2])
        lines += ["## Case", "", f"Kept as `tests/cases/{case_name}.yaml` (frames {seg_text})."
                  + ("" if cov else " Run `python3 tools/coverage-report.py collect " + case_name + "`."),
                  "Then `python3 tools/coverage-report.py report --update-baseline`.", ""]
        print(f"  case: {case_path.relative_to(ROOT)}")
    elif worth:
        lines += ["## Case", "", f"Worth keeping: run again with `--accept` to write tests/cases/{case_name}.yaml.", ""]
    (out / "report.md").write_text("\n".join(lines))
    print(f"  report: {(out / 'report.md').relative_to(ROOT)}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
