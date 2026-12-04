#!/usr/bin/env python3
"""Dump the data tables of the maincpu ROM (docs/reimpl-from-states-plan.md, phase 1 item 4).

    python3 tools/rom-tables.py [--out-dir build/probe/tables]

Data ranges come from tools/rom-map.py (bytes no path executes). They are cut at
every address the code refers to (operands such as LDU #$C6CA, $C6D6,X) and at
every target of a pointer table, so each piece is one table with the
instructions that use it. A piece is a pointer table when it is two or more
big-endian words that all point into data; its targets are cut and followed in
turn (the +16 movement tables of the actors in $D0E6-$DF80 and the tile shapes
behind $DE09 are found this way).

Outputs (derived from the ROM, not in Git):
    build/probe/tables/tables.json   [{start, end, bytes, kind, used_by, pointed_by, words}]
    build/probe/tables/tables.md     one block per table: users, then hex rows of 16 bytes
"""

import argparse
import importlib.util
import json
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "build" / "probe" / "tables"
MAX_PIECE = 512  # bytes shown for one table; longer pieces are cut in the listing only


def _load(name, file):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


rom_map = _load("rom_map", "rom-map.py")


def data_ranges(romap):
    out = []
    for a, b, cls in rom_map.class_ranges(romap):
        if cls in ("data", "pointer_table"):
            out.append((a, b))
    return out


def code_refs(romap):
    """{rom address: set of PCs} for operands that name a ROM address (not jump targets)."""
    refs = defaultdict(set)
    for pc, ins in romap.ins.items():
        cands = []
        if ins.get("ref") is not None and ins["mnem"] not in ("JMP", "JSR"):
            cands.append(ins["ref"])
        if ins.get("imm16") is not None:
            cands.append(ins["imm16"])
        info = ins.get("idx")
        if info and ins["mnem"] not in ("JMP", "JSR"):
            if info.get("kind") == "pcr":
                cands.append(info["pcr_target"])
            if info.get("kind") == "ext":
                cands.append(info["ext_addr"])
        for a in cands:
            if a >= rom_map.ROM_BASE:
                refs[a].add(pc)
    return refs


def pointer_run(rom, s, e, in_data):
    """Leading big-endian words of s..e that all point into data at or after the run's end
    or outside the piece (a pointer header followed by the data it points to)."""
    run = []
    a = s
    while a + 1 <= e:
        w = rom.u16(a)
        if not in_data(w):
            break
        run.append(w)
        a += 2
    end = s + 2 * len(run)
    while run and any(s <= w < end for w in run):  # a pointer into the header itself: not a header
        run.pop()
        end -= 2
    return run


def build(romap):
    rom = romap.rom
    ranges = data_ranges(romap)

    def in_data(addr):
        return any(a <= addr <= b for a, b in ranges)

    refs = code_refs(romap)
    starts = {a for a in refs if in_data(a)}
    pointed_by = defaultdict(set)
    for a, _b in ranges:
        starts.add(a)

    pieces = {}
    while True:
        cut = sorted(starts)
        new = set()
        pieces = {}
        for a, b in ranges:
            inner = [s for s in cut if a <= s <= b]
            for i, s in enumerate(inner):
                e = inner[i + 1] - 1 if i + 1 < len(inner) else b
                pieces[s] = e
        for s, e in pieces.items():
            run = pointer_run(rom, s, e, in_data)
            if len(run) >= 2:
                if s + 2 * len(run) <= e and s + 2 * len(run) not in starts:
                    new.add(s + 2 * len(run))  # the pointers end here; what follows is data
                for w in run:
                    pointed_by[w].add(s)
                    if w not in starts:
                        new.add(w)
        if not new:
            break
        starts |= new

    tables = []
    for s, e in sorted(pieces.items()):
        n = e - s + 1
        data = bytes(rom.u8(s + i) for i in range(n))
        words = None
        kind = "bytes"
        run = pointer_run(rom, s, e, in_data)
        if len(run) >= 2 and 2 * len(run) == n:
            kind, words = "pointers", run
        tables.append({
            "start": s, "end": e, "bytes": data, "kind": kind, "words": words,
            "used_by": sorted(refs.get(s, ())), "pointed_by": sorted(pointed_by.get(s, ())),
        })
    return tables, refs


def write_outputs(out_dir, romap, tables, symbols):
    out_dir.mkdir(parents=True, exist_ok=True)
    doc = []
    for t in tables:
        doc.append({
            "start": f"${t['start']:04X}", "end": f"${t['end']:04X}", "size": t["end"] - t["start"] + 1,
            "kind": t["kind"], "bytes": t["bytes"].hex(" ").upper(),
            "words": None if t["words"] is None else [f"${w:04X}" for w in t["words"]],
            "used_by": [f"${p:04X}" for p in t["used_by"]],
            "pointed_by": [f"${p:04X}" for p in t["pointed_by"]],
        })
    (out_dir / "tables.json").write_text(json.dumps(doc, indent=1) + "\n")

    lines = ["# ROM data tables (maincpu)", "",
             "Generated by tools/rom-tables.py from the ROM; not in Git.", ""]
    for t in tables:
        s, e = t["start"], t["end"]
        lines.append(f"## ${s:04X}-${e:04X} ({e - s + 1} bytes, {t['kind']})")
        for p in t["used_by"]:
            ins = romap.ins[p]
            name = f" in {symbols[p]}" if p in symbols else ""
            lines.append(f"- used by ${p:04X}: {rom_map.text_of(ins)}{name}")
        if t["pointed_by"]:
            lines.append("- pointed to by " + ", ".join(f"${p:04X}" for p in t["pointed_by"]))
        lines.append("")
        lines.append("```")
        if t["words"] is not None:
            for i in range(0, len(t["words"]), 8):
                lines.append(f"{s + 2 * i:04X}: " + " ".join(f"${w:04X}" for w in t["words"][i:i + 8]))
        else:
            data = t["bytes"][:MAX_PIECE]
            for i in range(0, len(data), 16):
                lines.append(f"{s + i:04X}: " + " ".join(f"{b:02X}" for b in data[i:i + 16]))
            if len(t["bytes"]) > MAX_PIECE:
                lines.append(f"... {len(t['bytes']) - MAX_PIECE} more bytes")
        lines.append("```")
        lines.append("")
    (out_dir / "tables.md").write_text("\n".join(lines))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out-dir", type=Path, default=OUT_DIR)
    args = parser.parse_args()
    try:
        rom = rom_map.load_rom(rom_map.ROM_ZIP)
        romap = rom_map.RomMap(rom, rom_map.load_hints(rom_map.HINTS))
        romap.build({})
    except (rom_map.MapError, OSError, ValueError) as exc:
        print(f"rom-tables: {exc}", file=sys.stderr)
        return 2
    symbols = rom_map.load_symbols()
    tables, _refs = build(romap)
    write_outputs(args.out_dir, romap, tables, symbols)
    total = sum(t["end"] - t["start"] + 1 for t in tables)
    used = sum(1 for t in tables if t["used_by"])
    ptr = sum(1 for t in tables if t["kind"] == "pointers")
    reached = sum(1 for t in tables if t["used_by"] or t["pointed_by"])
    print(f"Tables: {len(tables)} ({total} bytes); used by code: {used}; pointer tables: {ptr}; "
          f"reached from code or a pointer table: {reached}")
    print(f"Outputs: {args.out_dir / 'tables.md'}, {args.out_dir / 'tables.json'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
