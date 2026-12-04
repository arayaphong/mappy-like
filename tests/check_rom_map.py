#!/usr/bin/env python3
"""Checks for tools/rom-map.py (state catalog plan, phase 1).

    python3 tests/check_rom_map.py             decoder checks, plus the static map when mappy.zip exists
    python3 tests/check_rom_map.py --with-mame also executed PCs from the masters (runs MAME traces)
"""

import argparse
import importlib.util
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOOL = ROOT / "tools" / "rom-map.py"

spec = importlib.util.spec_from_file_location("rom_map", TOOL)
rom_map = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rom_map)

failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


def synthetic_rom(chunks, vectors=None):
    data = bytearray(b"\xff" * 0x6000)
    for addr, blob in chunks.items():
        data[addr - 0xA000:addr - 0xA000 + len(blob)] = blob
    for addr, value in (vectors or {}).items():
        data[addr - 0xA000] = value >> 8
        data[addr - 0xA000 + 1] = value & 0xFF
    return rom_map.Rom(bytes(data))


def check_decoder():
    cases = [
        # (bytes, mnemonic, size, flow, target, operand text)
        ("108EC872", "LDY", 4, None, None, "#$C872"),
        ("6ED6", "JMP", 2, "jump", None, "[A,U]"),
        ("AD9FFFFE", "JSR", 4, "call", 0x1234, "[$FFFE]"),
        ("1027FDB8", "LBEQ", 4, "branch", 0xA000 + 4 - 0x248, "$9DBC"),
        ("3580", "PULS", 2, "return", None, "PC"),
        ("1F15", "TFR", 2, "jump", None, "X,PC"),
        ("E7C90800", "STB", 4, None, None, "2048,U"),
        ("A68810", "LDA", 3, None, None, "16,X"),
        ("8D10", "BSR", 2, "call", 0xA012, "$A012"),
        ("2001", "BRA", 2, "jump", 0xA003, "$A003"),
        ("2101", "BRN", 2, "never", 0xA003, "$A003"),
        ("7EEA05", "JMP", 3, "jump", 0xEA05, "$EA05"),
        ("6F881B", "CLR", 3, None, None, "27,X"),
        ("113F", "SWI3", 2, "swi", None, ""),
        ("EE9F2000", "LDU", 4, None, None, "[$2000]"),
        ("308C10", "LEAX", 3, None, None, "$A013,PCR"),
        ("01", None, None, None, None, None),  # invalid opcode
    ]
    for hexbytes, mnem, size, flow, target, operand in cases:
        rom = synthetic_rom({0xA000: bytes.fromhex(hexbytes)}, {0xFFFE: 0x1234})
        ins = rom_map.decode(rom, 0xA000)
        if mnem is None:
            check(ins is None, f"decode {hexbytes}: invalid")
            continue
        got = None if ins is None else (ins["mnem"], ins["size"], ins["flow"], ins["target"], ins["operand"])
        want = (mnem, size, flow, target, operand)
        check(got == want, f"decode {hexbytes}: {want} (got {got})")


def check_walk():
    # RESET -> $A000: LDU #$A010; STU 14,X; JSR [14,X]; BRA *  ;  $A010: RTS
    rom = synthetic_rom({
        0xA000: bytes.fromhex("CEA010" "EF0E" "AD980E" "20FE"),
        0xA010: bytes.fromhex("39"),
    }, {0xFFFE: 0xA000})
    hints = {"pointer_tables": [], "jump_tables": [], "inline_data": {}, "data_ranges": [],
             "extra_entries": [], "dead_code": []}
    romap = rom_map.RomMap(rom, hints)
    romap.build({})
    check(0xA010 in romap.ins, "routine pointer stored into a called field is followed as code")
    check(romap.cls_at(0xA011) == "unknown", "bytes after RTS stay unknown")


def check_real_rom(with_mame):
    if not (ROOT / "mappy.zip").exists():
        print("[skip] mappy.zip not present: static map not checked")
        return
    cmd = [sys.executable, str(TOOL)] + ([] if with_mame else ["--no-trace"])
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=900)
    out = proc.stdout + proc.stderr
    check(proc.returncode == 0, f"rom-map {'with traces' if with_mame else '--no-trace'} exits 0 (got {proc.returncode})")
    check("Counter 1 (bytes classified): 24576/24576 = 100.0%" in out, "counter 1 is 100%")
    check("Unknown ranges: 0" in out, "no unknown ranges")
    check("Paths that hit invalid bytes: 0; overlapping instructions: 0" in out, "no invalid paths or overlaps")
    if with_mame:
        check("not reached statically: 0" in out, "every executed PC is reached statically")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--with-mame", action="store_true")
    args = parser.parse_args()
    check_decoder()
    check_walk()
    check_real_rom(args.with_mame)
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print(f"\nAll rom-map checks passed ({'with MAME' if args.with_mame else 'without MAME'}).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
