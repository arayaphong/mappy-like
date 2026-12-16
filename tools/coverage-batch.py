#!/usr/bin/env python3
"""coverage-batch: find runs that cover what the test cases miss, check them, keep them.

Coverage plan, phase 4 (docs/coverage-plan.md). Each round:

1. tools/play-search.py --goals coverage searches on MAME from a start point (an input
   file and a frame) for button presses that run the branch outcomes and write sites no
   case in tests/cases runs yet. It writes the best path, plus the other paths that ran a
   goal first (OUT-wN.inputs).
2. Each path goes through tools/replay-check.py --accept --skip-bug-e: MAME and reimpl/
   frame by frame, then coverage over the compared frames. Only a verified one-frame
   roof-corner colour difference is skipped automatically, with its reason written in the case.
3. A case that adds to counter 5 or 6 is kept (tests/cases/replay-NAME.yaml and its files);
   one that adds nothing is removed again.
4. A path whose frames differ is a bug report in build/coverage-batch/bugs.md: the first
   differing frame, its picture, and the goals the search ran in the frames before it,
   grouped by routine (so two runs that go wrong in the same routine read as one bug).

The goals of a round are computed from the cases as they are when it starts, so a later
round looks for what is still missing. Every step is deterministic (the search, MAME and
reimpl/), so the same command on the same tree gives the same result.

    python3 tools/coverage-batch.py --rounds 3
    python3 tools/coverage-batch.py --start tests/masters/coin-start.inputs:1300 --beam 8 --max-steps 300
    python3 tools/coverage-batch.py --start case:bonus-secret-r11:2000

A start is FILE:FRAME (an input file, searched from FRAME) or case:NAME:FRAME: the input file,
RAM pokes (mame_poke) and reimpl/ change (reimpl_poke) of the test case NAME, whose compared
frames show the two make the same game, so the deep states of phase 2 can be searched from.
FRAME must come after the case's last poke. The case's skipped frames before FRAME (known
differences, such as bug E, in the part both runs share) are skipped in the new case too, with
the same reasons.

Then: look at build/coverage-batch/summary.md, run
`python3 tools/coverage-report.py report --update-baseline`, and commit the kept cases.
A long run that differs near its end is better kept as a short poke run (coverage plan,
phase 4 item 4): see the bug report for where it starts to differ.

Exit status: 0 the batch ran (whatever it found); 2 setup or usage error.
"""

import argparse
import importlib.util
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "build" / "coverage-batch"
CASES = ROOT / "tests" / "cases"
MASTERS = ROOT / "tests" / "masters"
NEAR = 120   # goals run this many frames before a first difference are listed with it


def _load(name, file):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def parse_start(text):
    """(inputs path, frame, mame pokes, reimpl poke, skips) from FILE:FRAME or case:NAME:FRAME."""
    path, _, frame = text.rpartition(":")
    if not path or not frame.isdigit():
        raise argparse.ArgumentTypeError(f"{text!r}: give FILE:FRAME or case:NAME:FRAME")
    if path.startswith("case:"):
        cases = _load("cases_lib", "lib/cases.py")
        try:
            case = cases.load_case(CASES / f"{path[5:]}.yaml")
        except (OSError, cases.CaseError) as exc:
            raise argparse.ArgumentTypeError(f"{text!r}: {exc}")
        last_poke = max([int(p.split(":", 1)[0]) for p in case["mame_poke"]] or [0])
        if int(frame) < last_poke:
            raise argparse.ArgumentTypeError(f"{text!r}: start before the case's poke at {last_poke}")
        # The case's own skipped frames before FRAME (the run is the case's up to there: known
        # differences, with their reasons) are skipped too; later ones belong to its own game.
        skips = [f"{item['frame']}={item['reason']}" for item in case.get("skip") or []
                 if int(str(item["frame"]).split("-")[-1]) < int(frame)]
        return (MASTERS / f"{case['scenario']}.inputs", int(frame), list(case["mame_poke"]),
                case.get("reimpl_poke") or "", skips)
    return Path(path), int(frame), [], "", []


def run(cmd, log):
    proc = subprocess.run(cmd, capture_output=True, text=True)
    log.write("$ " + " ".join(str(c) for c in cmd) + "\n" + proc.stdout + proc.stderr + "\n")
    log.flush()
    return proc


def case_files(name):
    case = f"replay-{name}"
    return [CASES / f"{case}.yaml", MASTERS / "pokes" / f"{case}.sha256", MASTERS / f"{case}.cat-choices",
            CASES / "coverage" / f"{case}.cov", MASTERS / "replays" / f"{name}.inputs"]


def check_path(path, name, log, pokes=(), env_poke="", skips=()):
    """replay-check --accept on one path; {name, gain5, gain6, first_bad, kept}."""
    proc = run([sys.executable, str(ROOT / "tools" / "replay-check.py"), str(path), "--name", name,
                "--accept", "--force", "--skip-bug-e"] + [x for p in pokes for x in ("--poke", p)]
               + (["--env-poke", env_poke] if env_poke else [])
               + [x for k in skips for x in ("--skip", k)], log)
    out = proc.stdout
    res = {"name": name, "path": path, "gain5": 0, "gain6": 0, "first_bad": None, "kept": False,
           "error": proc.returncode == 2}
    m = re.search(r"counter 5 \+(\d+) .*counter 6 \+(\d+)", out)
    if m:
        res["gain5"], res["gain6"] = int(m.group(1)), int(m.group(2))
    m = re.search(r"(\d+) frames differ: (\d+)", out)
    if m:
        res["first_bad"] = int(m.group(2))
    if res["error"] or res["gain5"] + res["gain6"] == 0:
        for f in case_files(name):
            if f.exists():
                f.unlink()
    else:
        res["kept"] = True
    return res


def free_name(base):
    """base, or base-2, base-3, ... when a case of that name is already kept (never overwrite one)."""
    name, n = base, 1
    while (CASES / f"replay-{name}.yaml").exists() or (MASTERS / "replays" / f"{name}.inputs").exists():
        n += 1
        name = f"{base}-{n}"
    return name


def goal_pcs(goals_file):
    """[(id, frame, path)] of the search's goals file."""
    out = []
    if goals_file.exists():
        for line in goals_file.read_text().splitlines():
            w = line.split()
            if len(w) >= 5 and w[0] == "goal":
                out.append((int(w[1]), int(w[3]), w[5].split(",") if len(w) > 5 else []))
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--start", type=parse_start, action="append",
                        help="FILE:FRAME to search from (repeat; the rounds take them in turn; "
                             "default tests/masters/coin-start.inputs:1300)")
    parser.add_argument("--rounds", type=int, default=1)
    parser.add_argument("--beam", type=int, default=8)
    parser.add_argument("--max-steps", type=int, default=300)
    parser.add_argument("--stall", type=int, default=60)
    parser.add_argument("--max-paths", type=int, default=6, help="paths checked per round (best first)")
    parser.add_argument("--reuse-search", action="store_true",
                        help="use build/coverage-batch/rN.* of an earlier batch instead of searching again "
                             "(same --start; only the checks run)")
    args = parser.parse_args()
    starts = args.start or [(MASTERS / "coin-start.inputs", 1300, [], "", [])]
    for path, _frame, _p, _e, _s in starts:
        if not path.exists():
            print(f"coverage-batch: no {path}", file=sys.stderr)
            return 2
    OUT.mkdir(parents=True, exist_ok=True)
    report = _load("coverage_report", "coverage-report.py")
    cmap = report.CodeMap()
    log = open(OUT / "batch.log", "w")
    summary = ["# coverage-batch", "", "| round | path | goals found in the round | counter 5 | counter 6 | frames differ from | kept |",
               "|---|---|---|---|---|---|---|"]
    bugs = []
    for rnd in range(1, args.rounds + 1):
        prefix, frame, pokes, env_poke, skips = starts[(rnd - 1) % len(starts)]
        stem = f"r{rnd}"
        start_tag = re.sub(r"[^a-z0-9]+", "-", (f"{prefix.stem}-{frame}" + ("-poke" if pokes else "")).lower()).strip("-")
        out = OUT / f"{stem}.inputs"
        print(f"round {rnd}: search from {prefix.name} frame {frame}"
              f"{''.join(' poke ' + p for p in pokes)} ...", flush=True)
        if args.reuse_search and out.exists() and out.with_suffix(".goals").exists():
            print("  the search of an earlier batch is used (--reuse-search)")
        else:
            proc = run([sys.executable, str(ROOT / "tools" / "play-search.py"), "--prefix", str(prefix),
                        "--start", str(frame), "--goals", "coverage", "--beam", str(args.beam),
                        "--max-steps", str(args.max_steps), "--stall", str(args.stall), "--out", str(out)]
                       + [x for p in pokes for x in ("--poke", p)], log)
            if proc.returncode == 2 or not out.exists():
                print(f"  search failed (see {(OUT / 'batch.log').relative_to(ROOT)})")
                continue
            for line in proc.stdout.splitlines():
                if "goals found" in line:
                    print("  " + line.split(": ", 1)[1])
        found = goal_pcs(out.with_suffix(".goals"))
        paths = [out] + sorted(OUT.glob(f"{stem}-w*.inputs"), key=lambda p: int(p.stem.rsplit("w", 1)[1]))
        for k, path in enumerate(paths[:args.max_paths]):
            name = free_name(f"search-{start_tag}-{stem}" + ("" if k == 0 else f"-w{k}"))
            print(f"  replay-check {name} ...", flush=True)
            res = check_path(path, name, log, pokes, env_poke, skips)
            print(f"    counter 5 +{res['gain5']}, counter 6 +{res['gain6']}"
                  + (f", frames differ from {res['first_bad']}" if res["first_bad"] else ", every compared frame matches")
                  + (", kept" if res["kept"] else ", not kept"))
            summary.append(f"| {rnd} | `{path.name}` | {len(found) if k == 0 else '-'} | +{res['gain5']} | +{res['gain6']} | "
                           f"{res['first_bad'] or '-'} | {'yes' if res['kept'] else 'no'} |")
            if res["first_bad"]:
                # Goals the search ran shortly before the first difference (search frames are
                # callback indices: input-file frame = index + 2).
                near = [(i, f) for i, f, _p in found if res["first_bad"] - NEAR <= f + 2 <= res["first_bad"]]
                bugs.append((name, res["first_bad"], near))
    # Bug reports by routine.
    goals_text = {}
    lines = ["# coverage-batch: runs that differ from MAME", "",
             f"Each run: the first differing frame (picture in build/replay-check/NAME/FRAME.png) and the "
             f"coverage goals the search ran in the {NEAR} frames before it, by routine.", ""]
    by_routine = {}
    goal_file = OUT / "goals-labels.txt"
    play = _load("play_search", "play-search.py")
    labels = play.coverage_goals(goal_file) if bugs else {}
    for name, first_bad, near in bugs:
        routines = set()
        for gid, _f in near:
            m = re.search(r"\$([0-9A-F]{4})", labels.get(gid, ""))
            if m:
                r = cmap.routine(int(m.group(1), 16))
                routines.add(r)
                goals_text.setdefault((name, r), []).append(labels[gid])
        for r in sorted(routines) or [None]:
            by_routine.setdefault(r, []).append((name, first_bad))
    for r in sorted(by_routine, key=lambda x: (x is None, x or 0)):
        title = f"routine ${r:04X} {cmap.symbol(r)}".rstrip() if r is not None else "no goal near the difference"
        lines += [f"## {title}", ""]
        for name, first_bad in by_routine[r]:
            extra = ", ".join(goals_text.get((name, r), []))
            lines.append(f"- `{name}`: frame {first_bad} (`build/replay-check/{name}/{first_bad}.png`)"
                         + (f"; goals {extra}" if extra else ""))
        lines.append("")
    (OUT / "bugs.md").write_text("\n".join(lines))
    (OUT / "summary.md").write_text("\n".join(summary + ["", f"Bug reports: `build/coverage-batch/bugs.md` "
                                                         f"({len(bugs)} run(s))", ""]))
    print(f"coverage-batch: {(OUT / 'summary.md').relative_to(ROOT)}, {(OUT / 'bugs.md').relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
