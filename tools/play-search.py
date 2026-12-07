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

The script it writes is an authoring result: freeze it under tests/ with a
header comment saying how it was made. The search itself is not a test.

Exit status: 0 target reached and the replay agrees; 1 search failed or the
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


def actions_to_events(start, seg, actions):
    """Input-file events for the actions: frame k of segment i is set in callback
    start + i * seg + 1 + k, which is file frame start + i * seg + k + 3."""
    held = {"p1_left": False, "p1_right": False, "p1_button": False}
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


def run_search(args, prefix_path, result_path, log_path):
    with tempfile.TemporaryDirectory(prefix="play-search-") as tmp:
        tmp = Path(tmp)
        env = dict(os.environ)
        env.update({
            "SDL_VIDEODRIVER": "dummy", "SDL_AUDIODRIVER": "dummy",
            "SEARCH_PREFIX": str(prefix_path), "SEARCH_START": str(args.start),
            "SEARCH_TARGET": str(args.target), "SEARCH_MAXSTEP": str(args.max_steps),
            "SEARCH_SEG": str(args.seg), "SEARCH_BEAM": str(args.beam), "SEARCH_KEY_PX": str(args.key_px), "SEARCH_DEATH": str(args.death), "SEARCH_ACTIONS": args.actions,
            "SEARCH_STAY": str(args.stay), "SEARCH_STAY_FREE": str(args.stay_free),
            "SEARCH_OUT": str(result_path), "SEARCH_LOG": str(log_path), "SEARCH_STATES": str(tmp / "sta"),
        })
        cmd = [str(MAME.resolve()), "mappy", "-rompath", str(ROOT), "-video", "none", "-sound", "none",
               "-nothrottle", "-skip_gameinfo", "-noreadconfig", "-homepath", str(tmp),
               "-cfg_directory", str(tmp / "cfg"), "-nvram_directory", str(tmp / "nvram"),
               "-state_directory", str(tmp / "sta"), "-autoboot_script", str(LUA)]
        proc = subprocess.run(cmd, cwd=tmp, env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True,
                              timeout=args.timeout)
        if not result_path.exists():
            raise RuntimeError(f"search wrote no result (exit {proc.returncode}): {proc.stderr[-400:]}")


def replay_state(inputs_path, frame):
    """{address: byte} of $2030-$2038 (lives, round, stage flag, score) at `frame` of a plain run."""
    probe = _load("rom_probe", "rom-probe.py")
    with tempfile.TemporaryDirectory(prefix="play-search-v-") as tmp:
        out = Path(tmp) / "ram.tsv"
        env = {"PROBE_MODE": "ram", "PROBE_CPU": "maincpu", "PROBE_RANGES": "2030:2038",
               "PROBE_FROM": frame, "PROBE_TO": frame, "PROBE_STEP": 1, "PROBE_FRAMES": str(frame),
               "PROBE_OUT": str(out), "PROBE_INPUT": str(Path(inputs_path).resolve()), "PROBE_VERIFY_RASTER": "",
               "PROBE_VERIFY_FRAME": frame}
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


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--prefix", type=Path, required=True, help="input file played before the search")
    parser.add_argument("--start", type=int, required=True, help="frame where the search starts")
    parser.add_argument("--target", type=int, default=10330, help="score (points) to reach")
    parser.add_argument("--seg", type=int, default=12, help="frames per segment")
    parser.add_argument("--beam", type=int, default=16)
    parser.add_argument("--key-px", type=int, default=8, help="kept nodes differ by this many px")
    parser.add_argument("--death", type=int, default=30000, help="value lost per life")
    parser.add_argument("--stay", type=int, default=400, help="value lost per segment spent in a shaft "
                        "beyond --stay-free segments in a row")
    parser.add_argument("--stay-free", type=int, default=6)
    parser.add_argument("--actions", default="N,L,R,B,BL,BR")
    parser.add_argument("--max-steps", type=int, default=3000)
    parser.add_argument("--timeout", type=int, default=6 * 3600)
    parser.add_argument("--out", type=Path, default=OUT_DIR / "search.inputs")
    parser.add_argument("--from-result", type=Path,
                        help="no search: write --out from this .result of an earlier run with the same --prefix "
                             "and --start (a progress result of a stopped run can be resumed this way)")
    parser.add_argument("--cut", type=int, help="with --from-result: keep only this many segments")
    args = parser.parse_args()

    args.out = args.out.resolve()
    args.out.parent.mkdir(parents=True, exist_ok=True)
    prefix_events = [e for e in read_events(args.prefix) if e[0] <= args.start + 1]
    with tempfile.TemporaryDirectory(prefix="play-search-p-") as tmp:
        prefix_path = Path(tmp) / "prefix.inputs"
        prefix_path.write_text("".join(f"{f} {b} {a}\n" for f, b, a in prefix_events))
        result_path = args.out.with_suffix(".result")
        log_path = args.out.with_suffix(".log")
        if args.from_result:
            result_path = args.from_result.resolve()
        elif result_path.exists():
            result_path.unlink()
        try:
            if not args.from_result:
                run_search(args, prefix_path, result_path, log_path)
        except (RuntimeError, subprocess.TimeoutExpired) as exc:
            print(f"play-search: {exc}", file=sys.stderr)
            return 2
    start, seg, actions, end, score, reason = parse_result(result_path)
    if args.cut is not None:
        actions = actions[:args.cut]
        end, score, reason = start + len(actions) * seg, None, "cut"
    events = prefix_events + actions_to_events(start, seg, actions)
    header = (f"# Made by tools/play-search.py (deterministic beam search on MAME, no randomness): "
              f"prefix {args.prefix.name}, search from frame {start}, {seg}-frame segments, beam {args.beam}, "
              f"actions {args.actions}; score {score} at frame {end} ({reason}).\n")
    args.out.write_text(header + "".join(f"{f} {b} {a}\n" for f, b, a in sorted(events, key=lambda e: e[0])))
    print(f"play-search: {reason}: score {score} at frame {end} after {len(actions)} segments; wrote {args.out}")
    ram = replay_state(args.out, end)
    replayed = score_of(ram)
    print(f"play-search: plain replay from power-on: score {replayed} at frame {end}, lives {ram[0x2030]}, "
          f"round index {ram[0x2031]} ({'agrees' if score in (None, replayed) else 'DISAGREES'})")
    if score is not None and replayed != score:
        return 1
    return 0 if reason == "target" else 1


if __name__ == "__main__":
    sys.exit(main())
