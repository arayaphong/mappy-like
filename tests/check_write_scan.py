#!/usr/bin/env python3
"""Checks for tools/write-scan.py (state catalog plan, phase 2).

    python3 tests/check_write_scan.py             unit checks, plus the static list when mappy.zip exists
    python3 tests/check_write_scan.py --with-mame also the write logs and the two-way check (runs MAME
                                                  when a log in build/probe/writes/ is missing)
"""

import argparse
import importlib.util
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOOL = ROOT / "tools" / "write-scan.py"

spec = importlib.util.spec_from_file_location("write_scan", TOOL)
ws = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ws)
rom_map = ws.rom_map

failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


def synthetic(chunks, reset):
    data = bytearray(b"\xff" * 0x6000)
    for addr, blob in chunks.items():
        data[addr - 0xA000:addr - 0xA000 + len(blob)] = blob
    data[0xFFFE - 0xA000] = reset >> 8
    data[0xFFFF - 0xA000] = reset & 0xFF
    return rom_map.Rom(bytes(data))


def check_kinds():
    cases = [
        ("B71402", ("store", 1), "$1402"),       # STA $1402
        ("DD01", ("store", 2), "$2001"),         # STD <$01 (DP=$20)
        ("6F02", ("rmw", 1), "2,X"),             # CLR 2,X
        ("6C881B", ("rmw", 1), "27,X"),          # INC 27,X
        ("A7E4", ("store", 1), ",S"),            # STA ,S
        ("3606", ("pshu", None), "-,U"),         # PSHU A,B
        ("BDD08A", ("stack", None), "-,S"),      # JSR $D08A
        ("4F", None, None),                      # CLRA: no memory write
        ("6D02", None, None),                    # TST 2,X: reads only
    ]
    for hexbytes, kind, dest in cases:
        ins = rom_map.decode(synthetic({0xA000: bytes.fromhex(hexbytes)}, 0xA000), 0xA000)
        got = ws.write_kind(ins)
        check(got == kind, f"write kind of {hexbytes}: {kind} (got {got})")
        if kind is not None:
            check(ws.static_dest(ins)[0] == dest, f"destination of {hexbytes}: {dest} (got {ws.static_dest(ins)[0]})")


def check_window():
    # $A000: LDA 2,X ; CMPA #$04 ; BNE $A008 ; $A006: CLR 2,X ; $A008: CLR 1,X ; RTS
    rom = synthetic({0xA000: bytes.fromhex("A602" "8104" "2602" "6F02" "6F01" "39")}, 0xA000)
    hints = {"pointer_tables": [], "jump_tables": [], "inline_data": {}, "data_ranges": [],
             "extra_entries": [], "dead_code": []}
    romap = rom_map.RomMap(rom, hints)
    romap.build({})
    owner = ws.assign_routines(romap)
    preds = ws.build_preds(romap, owner)
    lines, deciders = ws.window(romap, preds, 0xA006)
    check(lines == [0xA000, 0xA002, 0xA004, 0xA006] and deciders == [0xA004],
          f"window of CLR 2,X reaches the deciding compare (got {[hex(x) for x in lines]})")
    lines, deciders = ws.window(romap, preds, 0xA008)
    check(0xA004 in lines and 0xA006 in lines, "window of a merge point lists both ways in")


def check_monkey():
    a, b = ws.monkey_inputs(1, 9000), ws.monkey_inputs(1, 9000)
    check(a == b, "monkey inputs are the same for the same seed")
    check(a != ws.monkey_inputs(2, 9000), "monkey inputs differ between seeds")
    frames = [int(line.split()[0]) for line in a.splitlines() if line and not line.startswith("#")]
    check(frames == sorted(frames) and max(frames) < 9000, "monkey inputs are in frame order and inside the run")


def check_real(with_mame):
    if not (ROOT / "mappy.zip").exists():
        print("[skip] mappy.zip not present: static list not checked")
        return
    if with_mame:
        cmd, out_dir = [sys.executable, str(TOOL)], None
    else:
        out_dir = tempfile.mkdtemp(prefix="write-scan-")
        cmd = [sys.executable, str(TOOL), "--no-mame", "--out-dir", out_dir]
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=3600)
    out = proc.stdout + proc.stderr
    check(proc.returncode == 0, f"write-scan {'with logs' if with_mame else '--no-mame'} exits 0 (got {proc.returncode})")
    check("Write sites: " in out and "Left for the AI: " in out, "report prints the workload figures")
    if with_mame:
        check("Two-way check: 0 PCs wrote but are not write sites" in out, "every PC that wrote is a write site")
        report = (ROOT / "build" / "probe" / "writes" / "report.md").read_text()
        for n in range(1, 6):
            check(f"\n{n}. " in report, f"report.md has workload figure {n}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--with-mame", action="store_true")
    args = parser.parse_args()
    check_kinds()
    check_window()
    check_monkey()
    check_real(args.with_mame)
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print(f"\nAll write-scan checks passed ({'with MAME' if args.with_mame else 'without MAME'}).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
