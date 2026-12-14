#!/usr/bin/env python3
"""poke-master: raster digests of a MAME run with RAM pokes, and reimpl/ against them.

    python3 tools/poke-master.py record NAME --scenario coin-start --poke F:ADDR=VAL[,..] \\
        --from A --to B
    python3 tools/poke-master.py compare NAME --env-poke "STEP:cmd=..." [--cat-choices FILE] \\
        [--skip F[,F..]] [--from A] [--to B]

A poked run leaves the stored masters on purpose (tests/masters/NAME.sha256 hold unpoked
runs only), so `record` runs the scenario with its inputs and the pokes in MAME
(tools/rom-probe.py ram --rasters), and keeps only the SHA-256 of each frame's raster
(288 x 224 0xAARRGGBB, little-endian, unrotated, as tools/lib/master.py) in
tests/masters/pokes/NAME.sha256. The rasters come from the game's ROM and are not kept.

`compare` runs reimpl/ from power-on with the scenario's inputs (step s is master frame
s + --master-start), MAPPY_TEST_POKE set to --env-poke (the same change made reimpl/'s way),
and the cat picks given, and checks the hash of each frame from --from to --to. Frames in
--skip are known differences, documented where the check that uses them is.
"""
import argparse
import hashlib
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools" / "lib"))
from av_trace import ReimplTrace  # noqa: E402

POKES = ROOT / "tests" / "masters" / "pokes"
MASTERS = ROOT / "tests" / "masters"
DEFAULT_PROGRAM = ROOT / "reimpl" / "mappy"


def read_digests(name):
    path = POKES / f"{name}.sha256"
    header, frames = {}, {}
    for raw in path.read_text().splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        key, value = line.split(None, 1)
        if key[0].isdigit():
            a, _, b = key.partition("-")
            for f in range(int(a), int(b or a) + 1):
                frames[f] = value
        else:
            header[key] = value
    return header, frames


def cmd_record(args):
    with tempfile.TemporaryDirectory(prefix="poke-master-") as tmp:
        if args.rasters:
            tmp = str(args.rasters)
        cmd = [sys.executable, str(ROOT / "tools" / "rom-probe.py"), "ram", "--scenario", args.scenario,
               "--ranges", "2030:2031", "--from", str(args.from_frame), "--to", str(args.to_frame),
               "--rasters", tmp, "--no-verify"]
        for spec in args.poke:
            cmd += ["--poke", spec]
        proc = subprocess.run(cmd, capture_output=True, text=True) if not args.rasters else None
        if proc is not None and proc.returncode != 0:
            sys.stderr.write(proc.stdout + proc.stderr)
            return proc.returncode
        digests = []
        for f in range(args.from_frame, args.to_frame + 1):
            raster = Path(tmp) / f"{f}.raw"
            if not raster.exists():
                sys.stderr.write(f"rom-probe wrote no raster for frame {f}\n")
                return 2
            digests.append(hashlib.sha256(raster.read_bytes()).hexdigest())
    lines = ["# Raster SHA-256 of each frame of a MAME run with RAM pokes (288 x 224 0xAARRGGBB,",
             f"# little-endian, unrotated). Regenerate with: python3 tools/poke-master.py record {args.name} "
             f"--scenario {args.scenario} " + " ".join(f"--poke {p}" for p in args.poke)
             + f" --from {args.from_frame} --to {args.to_frame}",
             f"scenario {args.scenario}"] + (["poke " + " ".join(args.poke)] if args.poke else []) + [
             f"from {args.from_frame}", f"to {args.to_frame}"]
    start = 0
    for i in range(1, len(digests) + 1):
        if i == len(digests) or digests[i] != digests[start]:
            a, b = args.from_frame + start, args.from_frame + i - 1
            lines.append(f"{a if a == b else f'{a}-{b}'} {digests[start]}")
            start = i
    POKES.mkdir(parents=True, exist_ok=True)
    (POKES / f"{args.name}.sha256").write_text("\n".join(lines) + "\n")
    print(f"{len(digests)} frames -> {POKES / (args.name + '.sha256')}")
    return 0


def cmd_compare(args):
    header, digests = read_digests(args.name)
    first = args.from_frame if args.from_frame is not None else int(header["from"])
    last = args.to_frame if args.to_frame is not None else int(header["to"])
    skip = {int(x) for x in args.skip.split(",")} if args.skip else set()
    off = args.master_start
    events = []
    inputs = MASTERS / f"{header['scenario']}.inputs"
    # idle has no inputs file: nothing is pressed.
    for raw in (inputs.read_text().splitlines() if inputs.exists() else []):
        parts = raw.split("#", 1)[0].split()
        if parts and int(parts[0]) - off >= 0:
            events.append(f"{int(parts[0]) - off} {parts[1]} {parts[2]}")
    with tempfile.TemporaryDirectory(prefix="poke-master-") as tmp:
        inp = Path(tmp) / "in.txt"
        inp.write_text("\n".join(events) + "\n")
        program_args = ["--input", str(inp)]
        if args.cat_choices:
            program_args += ["--cat-choices", str(args.cat_choices)]
        if args.env_poke:
            os.environ["MAPPY_TEST_POKE"] = args.env_poke
        bad, matched = [], 0
        with ReimplTrace(args.program, last - off + 1, arguments=program_args) as trace:
            for step, raster, _ in trace:
                frame = step + off
                if frame < first or frame in skip:
                    continue
                if hashlib.sha256(bytes(raster)).hexdigest() == digests[frame]:
                    matched += 1
                else:
                    bad.append(frame)
    if bad:
        runs = []
        for f in bad:
            if runs and f == runs[-1][1] + 1:
                runs[-1][1] = f
            else:
                runs.append([f, f])
        shown = [f"{a}" if a == b else f"{a}-{b}" for a, b in runs]
        print(f"{len(bad)} frames differ in {first}-{last} of poke run {args.name}: "
              + ",".join(shown[:16]) + (" ..." if len(shown) > 16 else ""))
        return 1
    print(f"Matched {matched} frames (frames {first}-{last}"
          + (f", skipped {','.join(str(f) for f in sorted(skip))}" if skip else "") + f") with poke run {args.name}")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)
    rec = sub.add_parser("record")
    rec.add_argument("name")
    rec.add_argument("--scenario", required=True)
    rec.add_argument("--poke", action="append", default=[],
                     help="FRAME:ADDR=VAL[,..]; none records a plain run of a scenario with no stored master")
    rec.add_argument("--from", dest="from_frame", type=int, required=True)
    rec.add_argument("--to", dest="to_frame", type=int, required=True)
    rec.add_argument("--rasters", type=Path, help="rasters already written by this rom-probe run (F.raw)")
    cmp_ = sub.add_parser("compare")
    cmp_.add_argument("name")
    cmp_.add_argument("--program", type=Path, default=DEFAULT_PROGRAM)
    cmp_.add_argument("--master-start", type=int, default=410)
    cmp_.add_argument("--env-poke")
    cmp_.add_argument("--cat-choices", type=Path)
    cmp_.add_argument("--skip")
    cmp_.add_argument("--from", dest="from_frame", type=int)
    cmp_.add_argument("--to", dest="to_frame", type=int)
    args = parser.parse_args()
    return cmd_record(args) if args.cmd == "record" else cmd_compare(args)


if __name__ == "__main__":
    sys.exit(main())
