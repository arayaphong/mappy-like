#!/usr/bin/env python3
"""Checks for tools/write-scan.py (state catalog plan, phase 2; readers and drafts from
docs/reimpl-from-states-plan.md phase 1) and tools/rom-tables.py.

    python3 tests/check_write_scan.py             unit checks, plus the static list when mappy.zip exists
    python3 tests/check_write_scan.py --with-mame also the write logs and the two-way check (runs MAME
                                                  when a log in build/probe/writes/ is missing)
"""

import argparse
import json
import re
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


def check_drafts():
    # $A000: LDA #$0B ; STA 1,U ; LDB 24,X ; STB ,U ; CLR 2,X ; INC 1,X ; LDA #$01 ; INCA ; STA ,X ; RTS
    rom = synthetic({0xA000: bytes.fromhex("860B" "A741" "E6881B" "E7C4" "6F02" "6C01" "8601" "4C" "A784" "39")},
                    0xA000)
    hints = {"pointer_tables": [], "jump_tables": [], "inline_data": {}, "data_ranges": [],
             "extra_entries": [], "dead_code": []}
    romap = rom_map.RomMap(rom, hints)
    romap.build({})
    cases = [(0xA002, 11), (0xA007, "?"), (0xA009, 0), (0xA00B, "n+1"), (0xA010, "?")]
    for pc, want in cases:
        got = ws.draft_value(romap, {"pc": pc})
        check(got == want, f"draft value at ${pc:04X} ({rom_map.text_of(romap.ins[pc])}): {want} (got {got})")


def check_tables():
    if not (ROOT / "mappy.zip").exists():
        print("[skip] mappy.zip not present: rom-tables not checked")
        return
    out_dir = tempfile.mkdtemp(prefix="rom-tables-")
    proc = subprocess.run([sys.executable, str(ROOT / "tools" / "rom-tables.py"), "--out-dir", out_dir],
                          capture_output=True, text=True, timeout=600)
    check(proc.returncode == 0, f"rom-tables exits 0 (got {proc.returncode})")
    if proc.returncode != 0:
        return
    tables = {t["start"]: t for t in json.loads((Path(out_dir) / "tables.json").read_text())}
    dip = tables.get("$C6CA", {})
    check(dip.get("bytes") == "00 01 02 03 02 01 00 04 05 04 00 06" and "$C657" in dip.get("used_by", []),
          "trampoline dip table $C6CA: 12 bytes used by $C657")
    shapes = tables.get("$DE09", {})
    check(shapes.get("kind") == "pointers" and shapes.get("words") == ["$DE11", "$DE49", "$DE81", "$DEB9"],
          "pointer header $DE09 is cut from the tile shapes it points to")
    check(tables.get("$DE11", {}).get("pointed_by") == ["$DE09"], "tile shapes $DE11 are pointed to by $DE09")


def check_coverage():
    check(ws.scene_name("tests/masters/states/bonus-secret.inputs") == "states/bonus-secret"
          and ws.scene_name("states/two-player") == "states/two-player",
          "counter 4: a scene cited as a file path and as a name is the same scene")
    runs = ws.coverage_runs()
    plays = {scene for kind, scene, _p, _a, _b in runs if kind == "play"}
    pokes = [(scene, poke) for kind, scene, poke, _a, _b in runs if kind == "poke"]
    check("game-over" in plays and "states/two-player" in plays and "idle" not in plays,
          "counter 4: game-over and the state scripts are played runs (idle and coin-start already are)")
    check(len(pokes) >= 15 and all(poke for _s, poke in pokes), "counter 4: every cited poke is a poke run")
    blocked = ws.BLOCKED_RE.search
    check(bool(blocked("needs a DIP change (off limits)")) and bool(blocked("an unmodified MAME has no failing chip"))
          and not blocked("bit 3 of the DSW0 port, not on the SW1/SW2 DIP banks: allowed in scripts"),
          "counter 4: DIP changes and failing chips are blocked; the Service Mode switch is not")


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
        m4 = re.search(r"counter 4: (\d+)/(\d+) = [\d.]+% \(seen (\d+) \+ seen with a RAM poke (\d+)", out)
        check(bool(m4) and int(m4.group(3)) >= 1495 and int(m4.group(4)) > 0 and "INCOMPLETE" not in out,
              "counter 4 counts every played and poke run, in separate figures")
        report = (ROOT / "build" / "probe" / "writes" / "report.md").read_text()
        for n in range(1, 6):
            check(f"\n{n}. " in report, f"report.md has workload figure {n}")
        check("Drafts: " in out and "against states.yaml" in out, "drafts are measured against states.yaml")
        m22 = re.search(r"Sub-phases \(AI sites referenced\): 2\.1 \d+/\d+, 2\.2 (\d+)/(\d+)", out)
        check(bool(m22) and int(m22.group(1)) >= 17,
              "every write site has a sub-phase; the trampoline rows count for 2.2")
        check((ROOT / "build" / "probe" / "writes" / "subphases" / "2.2.asm").exists(),
              "subphases/2.2.asm is written")
        group = (ROOT / "build" / "probe" / "writes" / "groups" / "trampoline_table.asm").read_text()
        check("E93F: LDA    2,U" in group and "READ <-" in group,
              "trampoline group lists the red check $E93F as a reader (seen in a read log)")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--with-mame", action="store_true")
    args = parser.parse_args()
    check_kinds()
    check_window()
    check_drafts()
    check_tables()
    check_coverage()
    check_real(args.with_mame)
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print(f"\nAll write-scan checks passed ({'with MAME' if args.with_mame else 'without MAME'}).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
