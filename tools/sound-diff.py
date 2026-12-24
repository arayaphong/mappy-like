#!/usr/bin/env python3
"""sound-diff: compare when Defold starts and stops each sound with the game's sound commands.

    python3 tools/sound-diff.py record NAME [--scenario S] [--from A] [--to B] [--poke F:ADDR=VAL,...]
    python3 tools/sound-diff.py compare NAME [--from A] [--to B] [--master-start M]
                                [--program-arg ARG ...] [--env-poke SPEC] [--no-master-inputs]

The criterion (docs/roadmap.md, decided 2026-12-08): a sound starts or stops on the frame the
game writes its command. The main CPU asks the sound CPU for a sound by writing its mailbox in
shared RAM ($4040-$4056, one byte a sound; knowledge/audio/sound-catalog.md) and the coin sound
through $405E. The waveform is not compared.

`record` runs MAME through tools/rom-probe.py watch (needs MAME) and keeps the events in
tests/masters/NAME.sounds, one line per event, "FRAME $ADDR start|stop". This is a list of
events seen in MAME, like NAME.inputs, not ROM data. The rules that turn writes into events:
  - a non-zero write starts the sound unless the frame before wrote the same mailbox (a sound
    the game holds by writing every frame, like the main tune or the microwave beam);
  - a zero write stops a held sound (HELD below) that is playing; other zero writes clear a
    mailbox that is not playing, or a one-shot the sound CPU ends by itself, and are dropped;
  - frames before 790 (power-on: the RAM test fills the mailboxes) are left out.

`compare` runs tools/defold/mappy-headless like tools/pixel-diff.py (step s = frame s + M, the master's own
inputs shifted by -M, its cat picks) with --trace-state, turns the sound names of each step
into the same events (NAMES below) and lists every frame where the two differ. Exit 0 when they
are the same in --from..--to, 1 when they differ, 2 on an error.
"""

import argparse
import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MASTERS = ROOT / "tests" / "masters"
DEFAULT_PROGRAM = ROOT / "tools" / "defold" / "mappy-headless"
WATCH_RANGES = "4040:4056,405E"
FIRST_FRAME = 790

# Mailbox -> short name (knowledge/audio/sound-catalog.md; $4049 is also the HURRY warning).
CHANNELS = {
    "4040": "game_start", "4041": "round_start", "4042": "main_tune", "4043": "game_over",
    "4044": "extra_life", "4045": "round_clear", "4046": "death", "4047": "trampoline",
    "4048": "item", "4049": "hurry_or_bonus", "404A": "microwave", "404B": "bonus_tune",
    "404C": "bonus_intro", "404D": "name_entry", "404E": "ranking", "404F": "alarm",
    "4050": "tally", "4051": "bonus_end", "4052": "stun", "405E": "coin",
}
# Sounds the game holds and stops itself (the tunes and the microwave beam).
HELD = {"4042", "404A", "404B", "404D", "404E"}
# Defold silences everything ("stop_all") when it leaves a game; the game writes nothing then and
# lets the name-entry tunes end by themselves, so stop_all is not a stop for those.
LEFT_TO_END = {"404D", "404E"}
# Defold sound names -> mailbox. "loop:X" starts and "stop:X" stops the same mailbox as X.
NAMES = {
    "bgm_story_intro": "4040", "bgm_round_start": "4041", "bgm_main": "4042",
    "bgm_main_hurry": "4042", "bgm_game_over": "4043", "sfx_extra_life": "4044",
    "bgm_round_clear": "4045", "sfx_death": "4046", "sfx_trampoline": "4047", "sfx_item": "4048",
    "sfx_hurry": "4049", "sfx_bonus_goro": "4049", "sfx_microwave": "404A",
    "bgm_bonus_play": "404B", "bgm_bonus_intro": "404C", "bgm_name_entry": "404D",
    "bgm_name_entry_end": "404E", "sfx_gosenzo": "404F", "bgm_bonus_end": "4051",
    "sfx_door": "4052", "sfx_coin": "405E",
}


class SoundDiffError(Exception):
    pass


def sounds_path(name):
    return MASTERS / f"{name}.sounds"


def events_from_writes(writes):
    """writes: (frame, addr, value) in order -> sorted list of (frame, addr, start|stop)."""
    out, last_nonzero, playing = [], {}, set()
    for frame, addr, value in writes:
        if frame < FIRST_FRAME:
            continue
        if value:
            if last_nonzero.get(addr) != frame - 1 and last_nonzero.get(addr) != frame:
                out.append((frame, addr, "start"))
                if addr in HELD:
                    playing.add(addr)
            last_nonzero[addr] = frame
        elif addr in playing:
            out.append((frame, addr, "stop"))
            playing.discard(addr)
    return out


def events_from_names(steps):
    """steps: (frame, [names]) -> events with the same rules as the game's side."""
    out, playing = [], set()
    for frame, names in steps:
        seen = set()
        for name in names:
            if name == "stop_all":
                for addr in sorted(playing):
                    if addr not in LEFT_TO_END and (addr, "stop") not in seen:
                        out.append((frame, addr, "stop"))
                        seen.add((addr, "stop"))
                playing.clear()
                continue
            kind = "start"
            base = name
            if name.startswith("loop:"):
                base = name[5:]
            elif name.startswith("stop:"):
                base, kind = name[5:], "stop"
            addr = NAMES.get(base)
            if addr is None:
                raise SoundDiffError(f"frame {frame}: no mailbox for defold sound {name!r} (add it to NAMES)")
            if kind == "start":
                if addr in HELD and addr in playing:
                    continue
                if addr in HELD:
                    playing.add(addr)
            else:
                if addr not in playing:
                    continue
                playing.discard(addr)
            if (addr, kind) not in seen:
                out.append((frame, addr, kind))
                seen.add((addr, kind))
    return out


def read_sounds(name):
    path = sounds_path(name)
    if not path.exists():
        raise SoundDiffError(f"{path} not found (python3 tools/sound-diff.py record {name})")
    out = []
    for line in path.read_text().splitlines():
        line = line.split("#", 1)[0].split()
        if line:
            out.append((int(line[0]), line[1].lstrip("$").upper(), line[2]))
    return out


def cmd_record(args):
    scenario = args.scenario or args.name
    cmd = [sys.executable, str(ROOT / "tools" / "rom-probe.py"), "watch", WATCH_RANGES,
           "--scenario", scenario, "--op", "w", "--from", str(args.from_frame), "--to", str(args.to_frame),
           "--max-events", "1000000", "--no-verify"]
    for p in args.poke or []:
        cmd += ["--poke", p]
    started = time.time()
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise SoundDiffError(f"rom-probe watch failed: {(proc.stderr or proc.stdout).strip()[:400]}")
    watch_dir = ROOT / "build" / "probe" / "watch"
    tsv = sorted((p for p in watch_dir.glob(f"{scenario}_maincpu_w_*_{args.from_frame}_{args.to_frame}*.tsv")
                  if p.stat().st_mtime >= started - 1), key=lambda p: p.stat().st_mtime)
    if not tsv:
        raise SoundDiffError(f"rom-probe watch wrote no {scenario} output in {watch_dir}")
    writes = []
    for line in tsv[-1].read_text().splitlines():
        p = line.split("\t")
        if p[0] == "E":
            writes.append((int(p[1]), p[4].upper(), int(p[5], 16)))
    events = events_from_writes(writes)
    head = [f"# Sound commands of {args.name}: tools/sound-diff.py record {args.name}"
            + (f" --scenario {scenario}" if args.scenario else "")
            + f" --from {args.from_frame} --to {args.to_frame}"
            + "".join(f" --poke {p}" for p in args.poke or []),
            "# FRAME $MAILBOX start|stop (rules in tools/sound-diff.py)"]
    body = [f"{f} ${a} {k}  # {CHANNELS.get(a, '?')}" for f, a, k in events]
    sounds_path(args.name).write_text("\n".join(head + body) + "\n")
    print(f"Wrote {len(events)} events to {sounds_path(args.name)}")
    return 0


def master_inputs(scenario, start):
    path = MASTERS / f"{scenario}.inputs"
    if not path.exists():
        return ""
    lines = []
    for raw in path.read_text().splitlines():
        p = raw.split("#", 1)[0].split()
        if p and int(p[0]) - start >= 0:
            lines.append(f"{int(p[0]) - start} {p[1]} {p[2]}")
    return "\n".join(lines) + "\n"


def run_defold(program, steps, start, program_args, input_text, env_poke):
    with tempfile.TemporaryDirectory(prefix="sound-diff-") as td:
        trace = Path(td) / "trace.jsonl"
        cmd = [str(program), "--headless", str(steps), "--trace-state", str(trace)]
        if input_text:
            (Path(td) / "in.txt").write_text(input_text)
            cmd += ["--input", str(Path(td) / "in.txt")]
        cmd += program_args
        env = dict(os.environ)
        if env_poke:
            env["MAPPY_TEST_POKE"] = env_poke
        proc = subprocess.run(cmd, capture_output=True, text=True, env=env, timeout=600)
        if proc.returncode != 0:
            raise SoundDiffError(f"{' '.join(cmd)} exited {proc.returncode}: {proc.stderr.strip()[:300]}")
        steps_out = []
        for line in trace.read_text().splitlines():
            if line.strip():
                rec = json.loads(line)
                steps_out.append((rec["step"] + start, rec.get("sfx", [])))
        return steps_out


def compare(master_events, defold_events, first, last):
    m = {(f, a, k) for f, a, k in master_events if first <= f <= last}
    r = {(f, a, k) for f, a, k in defold_events if first <= f <= last}
    return sorted(m - r), sorted(r - m), len(m & r)


def cmd_compare(args):
    master = read_sounds(args.name)
    scenario = args.scenario or args.name
    program_args = list(args.program_arg or [])
    choices = MASTERS / f"{scenario}.cat-choices"
    if choices.exists() and not args.no_master_inputs and "--cat-choices" not in program_args:
        program_args += ["--cat-choices", str(choices)]
    inputs = "" if args.no_master_inputs else master_inputs(scenario, args.master_start)
    if args.input:
        inputs += Path(args.input).read_text()
    steps = args.to_frame - args.master_start + 1
    defold = events_from_names(run_defold(args.program, steps, args.master_start, program_args,
                                          inputs, args.env_poke))
    missing, extra, same = compare(master, defold, args.from_frame, args.to_frame)
    if not missing and not extra:
        print(f"Matched {same} sound events (frames {args.from_frame}-{args.to_frame}) with {args.name}")
        return 0
    print(f"Sound events differ in frames {args.from_frame}-{args.to_frame} of {args.name}: "
          f"{len(missing)} only in the game, {len(extra)} only in defold, {same} the same")
    for f, a, k in missing:
        print(f"  game   {f} ${a} {k} ({CHANNELS.get(a, '?')})")
    for f, a, k in extra:
        print(f"  defold {f} ${a} {k} ({CHANNELS.get(a, '?')})")
    return 1


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)
    rec = sub.add_parser("record", help="record the game's sound commands from MAME")
    rec.add_argument("name")
    rec.add_argument("--scenario", help="the MAME scenario (default: NAME)")
    rec.add_argument("--from", dest="from_frame", type=int, default=0)
    rec.add_argument("--to", dest="to_frame", type=int, required=True)
    rec.add_argument("--poke", action="append", help="as rom-probe --poke (repeatable)")
    cmp_ = sub.add_parser("compare", help="compare defold with tests/masters/NAME.sounds")
    cmp_.add_argument("name")
    cmp_.add_argument("--scenario", help="the scenario for the inputs and cat picks (default: NAME)")
    cmp_.add_argument("--program", type=Path, default=DEFAULT_PROGRAM)
    cmp_.add_argument("--master-start", type=int, default=410)
    cmp_.add_argument("--from", dest="from_frame", type=int, default=FIRST_FRAME)
    cmp_.add_argument("--to", dest="to_frame", type=int, required=True)
    cmp_.add_argument("--program-arg", action="append", help="pass an argument to the program (repeatable)")
    cmp_.add_argument("--input", help="extra input events for the program (its own step numbers)")
    cmp_.add_argument("--env-poke", help="MAPPY_TEST_POKE for the program")
    cmp_.add_argument("--no-master-inputs", action="store_true",
                      help="do not give the program the master's inputs and cat picks")
    args = parser.parse_args()
    try:
        return cmd_record(args) if args.cmd == "record" else cmd_compare(args)
    except (SoundDiffError, OSError, subprocess.SubprocessError, ValueError) as exc:
        print(f"sound-diff error: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
