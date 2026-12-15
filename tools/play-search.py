#!/usr/bin/env python3
"""play-search: find a button script that plays Mappy well, by a deterministic search on MAME.

State catalog plan, phase 4 (task 4.4: a real-play script that reaches the name entry).

    python3 tools/play-search.py --prefix tests/masters/coin-start.inputs --start 1300 \\
        --target 10330 --out build/play-search/name-entry.inputs

No randomness: tools/mame/play-search.lua runs a beam search inside one MAME
session. From each kept node it tries every action (nothing, left, right, the
door button, button + left, button + right) for one segment of frames, in the
same order every time; the children are ranked by a fixed value (score, goods
taken, round reached, closeness to the next good; a lost life drops the child)
and the best --beam with distinct positions are kept. Nodes are MAME state
files, so a step costs only the segments it tries. The search stops when the
score reaches --target. The result is written as an input file in the format
of tests/masters/*.inputs (prefix events, then the actions as press/release
events), then replayed from power-on with tools/mame/probe.lua to check that
the plain run reaches the same score at the same frame.

Coverage mode (coverage plan, phase 4): with --goals coverage the value also counts the
branch outcomes and write sites that no case in tests/cases runs yet (tools/coverage-report.py).
Each one is a MAME debugger breakpoint (a branch outcome is a condition on the flags at the
branch); a node gains --goal-weight for every goal its path ran first. The search stops after
--stall steps without a new goal. Besides --out (the best path), each goal is written to
OUT.goals with the path that ran it first, and the longest such paths that --out does not
already contain are written as OUT-w1.inputs, OUT-w2.inputs, ... for tools/replay-check.py.

The script it writes is an authoring result: freeze it under tests/ with a
header comment saying how it was made. The search itself is not a test.

Exit status: 0 target reached (with --goals coverage: the search ended) and the replay agrees; 1 search failed or the
replay disagrees; 2 setup or usage error.
"""

import argparse
import importlib.util
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LUA = ROOT / "tools" / "mame" / "play-search.lua"
MAME = ROOT / "third_party" / "mame" / "mappy"
OUT_DIR = ROOT / "build" / "play-search"
BUTTONS = {"L": ("p1_left",), "R": ("p1_right",), "B": ("p1_button",), "BL": ("p1_button", "p1_left"),
           "BR": ("p1_button", "p1_right"), "N": ()}
BUTTON_FRAMES = 4  # the door button is held for the first 4 frames of a segment
# Breakpoint conditions for a conditional branch being taken (6809 CC: C=1, V=2, Z=4, N=8).
TAKEN = {"BNE": "(cc&4)==0", "BEQ": "(cc&4)!=0", "BCC": "(cc&1)==0", "BCS": "(cc&1)!=0",
         "BHI": "(cc&5)==0", "BLS": "(cc&5)!=0", "BPL": "(cc&8)==0", "BMI": "(cc&8)!=0",
         "BVC": "(cc&2)==0", "BVS": "(cc&2)!=0",
         "BGE": "(((cc>>3)^(cc>>1))&1)==0", "BLT": "(((cc>>3)^(cc>>1))&1)!=0",
         "BGT": "((((cc>>3)^(cc>>1))|(cc>>2))&1)==0", "BLE": "((((cc>>3)^(cc>>1))|(cc>>2))&1)!=0"}


def _load(name, file):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def read_events(path):
    events = []
    for line in Path(path).read_text().splitlines():
        words = line.split("#", 1)[0].split()
        if len(words) == 3:
            events.append((int(words[0]), words[1], words[2]))
    return events


def parse_result(path):
    """(start, seg, [actions], end frame, score, reason)"""
    lines = Path(path).read_text().splitlines()
    head = lines[0].split()
    start, seg = int(head[1]), int(head[3])
    tail = lines[-1].split()
    return start, seg, lines[1:-1], int(tail[1]), int(tail[3]), tail[5]


def held_after(events):
    """{button: down} after the events (the buttons a prefix leaves held)."""
    held = {"p1_left": False, "p1_right": False, "p1_button": False}
    for _f, b, a in sorted(events, key=lambda e: e[0]):
        if b in held:
            held[b] = a == "press"
    return held


def actions_to_events(start, seg, actions, prefix_events=()):
    """Input-file events for the actions: frame k of segment i is set in callback
    start + i * seg + 1 + k, which is file frame start + i * seg + k + 3. The search sets
    every button each frame, so a button the prefix leaves held is released when the
    actions say so (without this a plain run keeps it held and leaves the searched path)."""
    held = held_after(prefix_events)
    events = []
    for i, act in enumerate(actions):
        for k in range(seg):
            frame = start + i * seg + k + 3
            want = {b: False for b in held}
            for b in BUTTONS[act]:
                want[b] = (k < BUTTON_FRAMES) if b == "p1_button" else True
            for b in ("p1_left", "p1_right", "p1_button"):
                if want[b] != held[b]:
                    events.append((frame, b, "press" if want[b] else "release"))
                    held[b] = want[b]
    end = start + len(actions) * seg + 3
    for b, down in held.items():
        if down:
            events.append((end, b, "release"))
    return events


def coverage_goals(path):
    """Write the goals file (ID PC CONDITION) for what the cases do not cover; [(id, label)]."""
    cov = _load("coverage_report", "coverage-report.py")
    cmap = cov.CodeMap()
    executed, outcomes, _per_case, _stale = cov.gather(cov.load_cases())
    c = cov.counters(cmap, executed, outcomes, cov.load_unreachable())
    goals = []
    for pc, o in sorted(c["missing_outcomes"]):
        mnem = cmap.romap.ins[pc]["mnem"]
        cond = TAKEN[mnem[1:] if mnem.startswith("LB") else mnem]
        goals.append((pc, cond if o == "T" else f"!({cond})", f"outcome ${pc:04X} {o}"))
    for pc in sorted(c["missing_sites"]):
        goals.append((pc, "1", f"write site ${pc:04X}"))
    path.write_text("".join(f"{i} {pc:04X} {cond}\n" for i, (pc, cond, _l) in enumerate(goals, 1)))
    return {i: label for i, (_pc, _c, label) in enumerate(goals, 1)}


def read_goals(path):
    """[(id, frame, [actions])] from the SEARCH_GOALS_OUT file."""
    out = []
    if not path.exists():
        return out
    for line in path.read_text().splitlines():
        w = line.split()
        if len(w) >= 5 and w[0] == "goal":
            out.append((int(w[1]), int(w[3]), w[5].split(",") if len(w) > 5 and w[5] else []))
    return out


def run_search(args, prefix_path, result_path, log_path, goals_path=None, goals_out=None):
    with tempfile.TemporaryDirectory(prefix="play-search-") as tmp:
        tmp = Path(tmp)
        env = dict(os.environ)
        env.update({
            "SDL_VIDEODRIVER": "dummy", "SDL_AUDIODRIVER": "dummy",
            "SEARCH_PREFIX": str(prefix_path), "SEARCH_START": str(args.start),
            "SEARCH_TARGET": str(args.target), "SEARCH_MAXSTEP": str(args.max_steps),
            "SEARCH_SEG": str(args.seg), "SEARCH_BEAM": str(args.beam), "SEARCH_KEY_PX": str(args.key_px), "SEARCH_DEATH": str(args.death), "SEARCH_ACTIONS": args.actions,
            "SEARCH_STAY": str(args.stay), "SEARCH_STAY_FREE": str(args.stay_free),
            "SEARCH_POKE": ";".join(args.poke),
            "SEARCH_GOALS": str(goals_path or ""), "SEARCH_GOAL_W": str(args.goal_weight),
            "SEARCH_STALL": str(args.stall), "SEARCH_GOALS_OUT": str(goals_out or "/dev/null"),
            "SEARCH_OUT": str(result_path), "SEARCH_LOG": str(log_path), "SEARCH_STATES": str(tmp / "sta"),
        })
        cmd = [str(MAME.resolve()), "mappy", "-rompath", str(ROOT), "-video", "none", "-sound", "none",
               "-nothrottle", "-skip_gameinfo", "-noreadconfig", "-homepath", str(tmp),
               "-cfg_directory", str(tmp / "cfg"), "-nvram_directory", str(tmp / "nvram"),
               "-state_directory", str(tmp / "sta"), "-autoboot_script", str(LUA)]
        if goals_path:
            cmd[1:1] = ["-debug", "-debugger", "none"]   # goals are debugger breakpoints
        proc = subprocess.run(cmd, cwd=tmp, env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True,
                              timeout=args.timeout)
        if not result_path.exists():
            raise RuntimeError(f"search wrote no result (exit {proc.returncode}): {proc.stderr[-400:]}")


def replay_state(inputs_path, frame, pokes=()):
    """{address: byte} of $2030-$2038 (lives, round, stage flag, score) at `frame` of a plain run."""
    probe = _load("rom_probe", "rom-probe.py")
    with tempfile.TemporaryDirectory(prefix="play-search-v-") as tmp:
        out = Path(tmp) / "ram.tsv"
        env = {"PROBE_MODE": "ram", "PROBE_CPU": "maincpu", "PROBE_RANGES": "2030:2038",
               "PROBE_FROM": frame, "PROBE_TO": frame, "PROBE_STEP": 1, "PROBE_FRAMES": str(frame),
               "PROBE_OUT": str(out), "PROBE_INPUT": str(Path(inputs_path).resolve()), "PROBE_VERIFY_RASTER": "",
               "PROBE_VERIFY_FRAME": frame}
        if pokes:
            env["PROBE_POKE"] = ";".join(pokes)
        probe.run_mame_probe(env, timeout=1200)
        data = {}
        for line in out.read_text().splitlines():
            parts = line.split("\t")
            if parts[0] == "RAM" and int(parts[1]) == frame:
                first = int(parts[2], 16)
                for i in range(0, len(parts[4]), 2):
                    data[first + i // 2] = int(parts[4][i:i + 2], 16)
        return data


def score_of(ram):
    def bcd(b):
        return (b >> 4) * 10 + (b & 15)
    return (bcd(ram[0x2036]) * 10000 + bcd(ram[0x2037]) * 100 + bcd(ram[0x2038])) * 10


def write_witnesses(args, prefix_events, start, seg, best, goals_out, labels):
    """OUT-wN.inputs: the longest paths that ran a goal first and are not a prefix of best or of each other."""
    found = read_goals(goals_out)
    for old in args.out.parent.glob(args.out.stem + "-w*.inputs"):
        old.unlink()
    paths = sorted({tuple(p) for _id, _f, p in found}, key=lambda p: (-len(p), p))
    def covered(p, by):
        return len(p) <= len(by) and tuple(by[:len(p)]) == p
    kept = []
    for p in paths:
        if covered(p, best) or any(covered(p, k) for k in kept):
            continue
        kept.append(p)
    on_best = sum(1 for _i, _f, p in found if covered(tuple(p), best))
    print(f"play-search: {len(found)} goals found, {on_best} on the best path; "
          f"{len(kept)} other path(s) for the rest")
    for n, p in enumerate(kept, 1):
        mine = [labels.get(i, str(i)) for i, _f, q in found
                if covered(tuple(q), p) and not covered(tuple(q), best)]
        out = args.out.parent / f"{args.out.stem}-w{n}.inputs"
        events = prefix_events + actions_to_events(start, seg, list(p), prefix_events)
        out.write_text(f"# Made by tools/play-search.py --goals coverage: prefix {args.prefix.name}"
                       f"{''.join(' poke ' + q for q in args.poke)}, search from "
                       f"frame {start}, {seg}-frame segments; first runs {', '.join(mine[:12])}"
                       f"{' ...' if len(mine) > 12 else ''}\n"
                       + "".join(f"{f} {b} {a}\n" for f, b, a in sorted(events, key=lambda e: e[0])))
        print(f"  {out.name}: {len(p)} segments, {len(mine)} goal(s)")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--prefix", type=Path, required=True, help="input file played before the search")
    parser.add_argument("--start", type=int, required=True, help="frame where the search starts")
    parser.add_argument("--target", type=int, help="score (points) to reach (default 10330; none with --goals coverage)")
    parser.add_argument("--seg", type=int, default=12, help="frames per segment")
    parser.add_argument("--beam", type=int, default=16)
    parser.add_argument("--key-px", type=int, default=8, help="kept nodes differ by this many px")
    parser.add_argument("--death", type=int, default=30000, help="value lost per life")
    parser.add_argument("--stay", type=int, default=400, help="value lost per segment spent in a shaft "
                        "beyond --stay-free segments in a row")
    parser.add_argument("--stay-free", type=int, default=6)
    parser.add_argument("--actions", default="N,L,R,B,BL,BR")
    parser.add_argument("--max-steps", type=int, default=3000)
    parser.add_argument("--poke", action="append", default=[], metavar="F:ADDR=VAL[,ADDR=VAL]",
                        help="RAM poke on MAME before frame F (F at most --start; repeatable): search from a "
                             "changed state, such as a phase-2 case's mame_poke")
    parser.add_argument("--goals", choices=("none", "coverage"), default="none",
                        help="coverage: also reward branch outcomes and write sites no case runs yet")
    parser.add_argument("--goal-weight", type=int, default=50000, help="value of one goal")
    parser.add_argument("--stall", type=int, default=40, help="with --goals: stop after this many steps "
                        "without a new goal (0: never)")
    parser.add_argument("--timeout", type=int, default=6 * 3600)
    parser.add_argument("--out", type=Path, default=OUT_DIR / "search.inputs")
    parser.add_argument("--from-result", type=Path,
                        help="no search: write --out from this .result of an earlier run with the same --prefix "
                             "and --start (a progress result of a stopped run can be resumed this way)")
    parser.add_argument("--cut", type=int, help="with --from-result: keep only this many segments")
    args = parser.parse_args()

    if args.target is None:
        args.target = 10 ** 9 if args.goals == "coverage" else 10330
    args.out = args.out.resolve()
    args.out.parent.mkdir(parents=True, exist_ok=True)
    prefix_events = [e for e in read_events(args.prefix) if e[0] <= args.start + 1]
    with tempfile.TemporaryDirectory(prefix="play-search-p-") as tmp:
        prefix_path = Path(tmp) / "prefix.inputs"
        prefix_path.write_text("".join(f"{f} {b} {a}\n" for f, b, a in prefix_events))
        result_path = args.out.with_suffix(".result")
        log_path = args.out.with_suffix(".log")
        goals_out = args.out.with_suffix(".goals")
        goals_path, labels = None, {}
        if args.goals == "coverage":
            goals_path = Path(tmp) / "goals.txt"
            labels = coverage_goals(goals_path)
            print(f"play-search: {len(labels)} coverage goals (outcomes and write sites no case runs)")
        if args.from_result:
            result_path = args.from_result.resolve()
        elif result_path.exists():
            result_path.unlink()
        try:
            if not args.from_result:
                if goals_out.exists():
                    goals_out.unlink()
                run_search(args, prefix_path, result_path, log_path, goals_path, goals_out)
        except (RuntimeError, subprocess.TimeoutExpired) as exc:
            print(f"play-search: {exc}", file=sys.stderr)
            return 2
    start, seg, actions, end, score, reason = parse_result(result_path)
    if args.cut is not None:
        actions = actions[:args.cut]
        end, score, reason = start + len(actions) * seg, None, "cut"
    events = prefix_events + actions_to_events(start, seg, actions, prefix_events)
    header = (f"# Made by tools/play-search.py (deterministic beam search on MAME, no randomness): "
              f"prefix {args.prefix.name}{''.join(' poke ' + p for p in args.poke)}, search from frame {start}, {seg}-frame segments, beam {args.beam}, "
              f"actions {args.actions}; score {score} at frame {end} ({reason}).\n")
    args.out.write_text(header + "".join(f"{f} {b} {a}\n" for f, b, a in sorted(events, key=lambda e: e[0])))
    print(f"play-search: {reason}: score {score} at frame {end} after {len(actions)} segments; wrote {args.out}")
    if args.goals == "coverage" and not args.from_result:
        write_witnesses(args, prefix_events, start, seg, actions, goals_out, labels)
    ram = replay_state(args.out, end, args.poke)
    replayed = score_of(ram)
    print(f"play-search: plain replay from power-on: score {replayed} at frame {end}, lives {ram[0x2030]}, "
          f"round index {ram[0x2031]} ({'agrees' if score in (None, replayed) else 'DISAGREES'})")
    if score is not None and replayed != score:
        return 1
    if args.goals == "coverage":
        return 0 if reason in ("goals", "maxstep", "target") else 1
    return 0 if reason == "target" else 1


if __name__ == "__main__":
    sys.exit(main())
