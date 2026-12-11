#!/usr/bin/env python3
"""cat-choices: record the Meowkies' random side picks from the MAME master.

    python3 tools/cat-choices.py coin-start [--from A] [--to B] [--out FILE] [--poke F:ADDR=VAL]

Only one decision of the cats is random: a Meowky in any slot but the first (the
chaser), standing with no direction (byte 13 = 0), picks left or right from the
random register ($C289 ANDB $13E4; the bit tested also depends on the carry
flag, so the pick is read here from its result, not recomputed). The chaser,
slot 0, takes Mappy's side ($C290) and is not recorded.

A cat rising on a trampoline (state byte 0 = 7) that reaches Mappy's height also
writes its direction ($C235), but toward Mappy's side, for every slot; those writes
are skipped by tracking each slot's state byte.

The result is the direction byte the pick writes: $08 at $C298 (left) or $02 at
$C29D (right), in the Meowky table ($2230 + $30 * slot, byte 13). This watches
those writes over the scenario's run with its inputs and writes one line per
pick, `<slot> L|R  # frame N`, the format `reimpl/mappy --cat-choices FILE` reads.
Tests then hold the cats to the master's picks and compare them frame by frame
(tools/pixel-diff.py --program-arg=--cat-choices --program-arg=FILE).

With --chaser it also records the chaser's sides, as `0 L|R @STEP  # frame N`: the
chaser decides from where Mappy is after this frame's lever, which reimpl/ only
sees a step later (docs/name-entry-play-fixes.md, bug BR). Such a line holds the
side the chaser takes when it decides on that step (STEP = frame - --master-start - 1,
the reimpl/ step, counted from 0 at its power-on, that ends on frame N); a step with
no line leaves the chaser to its own logic.
"""
import argparse
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MEOWKY_TABLE = 0x2230
SLOT_SIZE = 0x30
DIR_BYTE = 13
STATE_RISING = 7
SLOTS = 8
PICK_PCS = {0xC298: "L", 0xC29D: "R"}


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("scenario", help="master scenario, e.g. coin-start")
    parser.add_argument("--from", dest="from_frame", type=int, default=0)
    parser.add_argument("--to", dest="to_frame", type=int,
                        help="last frame (default: the master's last frame)")
    parser.add_argument("--out", type=Path, help="output file (default: stdout)")
    parser.add_argument("--chaser", action="store_true",
                        help="also record the chaser's sides, by step (see above)")
    parser.add_argument("--master-start", type=int, default=410,
                        help="master frame of reimpl/'s first step (default 410)")
    parser.add_argument("--poke", action="append", default=[], metavar="FRAME:ADDR=VAL[,ADDR=VAL]",
                        help="RAM poke for the run, passed to rom-probe watch (repeatable)")
    args = parser.parse_args()

    to_frame = args.to_frame
    if to_frame is None:
        sys.path.insert(0, str(ROOT / "tools" / "lib"))
        from master import Master  # noqa: E402
        to_frame = Master(args.scenario).end - 1

    addrs = [MEOWKY_TABLE + SLOT_SIZE * k + DIR_BYTE for k in range(SLOTS)]
    addrs += [MEOWKY_TABLE + SLOT_SIZE * k for k in range(SLOTS)]
    ranges = ",".join(f"{a:04X}" for a in addrs)
    out_dir = ROOT / "build" / "probe"
    cmd = [sys.executable, str(ROOT / "tools" / "rom-probe.py"), "watch",
           "--scenario", args.scenario, "--op", "w",
           "--from", str(args.from_frame), "--to", str(to_frame),
           "--max-events", "1000000", "--top", "0", "--out-dir", str(out_dir)]
    for spec in args.poke:
        cmd += ["--poke", spec]
    cmd.append(ranges)
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        sys.stderr.write(proc.stdout + proc.stderr)
        return proc.returncode
    log = next((line.split("Log: ", 1)[1].split(" (", 1)[0]
                for line in proc.stdout.splitlines() if line.startswith("Log: ")), None)
    if log is None:
        sys.stderr.write("rom-probe watch printed no log path\n" + proc.stdout)
        return 2

    picks = []
    chaser = []
    state = [0] * SLOTS
    for line in Path(log).read_text().splitlines():
        parts = line.split("\t")
        if parts[0] != "E":
            continue
        frame, op, pc, addr = int(parts[1]), parts[2], int(parts[3], 16), int(parts[4], 16)
        if op != "W":
            continue
        slot, offset = divmod(addr - MEOWKY_TABLE, SLOT_SIZE)
        if offset == 0:
            state[slot] = int(parts[5], 16)
            continue
        if pc not in PICK_PCS or state[slot] == STATE_RISING:
            continue  # a rising cat turns toward Mappy: not random
        if slot == 0:
            # The chaser follows Mappy: not random, recorded by step only on request.
            if args.chaser:
                chaser.append((frame, PICK_PCS[pc]))
            continue
        picks.append((frame, slot, PICK_PCS[pc]))

    poked = "".join(f" --poke {spec}" for spec in args.poke)
    text = [f"# {args.scenario}{poked} frames {args.from_frame}-{to_frame}: random side picks of the "
            f"Meowkies other than the chaser, by slot, in order (tools/cat-choices.py)"]
    text += [f"{slot} {side}  # frame {frame}" for frame, slot, side in picks]
    if chaser:
        text.append(f"# the chaser's sides by step (frame - {args.master_start} - 1), from --chaser")
        text += [f"0 {side} @{frame - args.master_start - 1}  # frame {frame}" for frame, side in chaser]
    body = "\n".join(text) + "\n"
    if args.out:
        args.out.write_text(body)
        print(f"{len(picks)} picks, {len(chaser)} chaser sides -> {args.out}")
    else:
        sys.stdout.write(body)
    return 0


if __name__ == "__main__":
    sys.exit(main())
