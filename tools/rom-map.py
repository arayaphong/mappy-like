#!/usr/bin/env python3
"""rom-map: separate code from data in the Mappy maincpu ROM ($A000-$FFFF).

State catalog plan, phase 1 (docs/state-catalog-plan.md, anchor A).

    python3 tools/rom-map.py                 static map + executed PCs from the masters
    python3 tools/rom-map.py --no-trace      static map only (no MAME run)
    python3 tools/rom-map.py --list unknown  also print every unclassified range

How it works:

1. Recursive 6809 disassembly that follows every branch, jump and call,
   starting from the interrupt vectors at $FFF0-$FFFF and the hints in
   knowledge/maps/code-hints.yaml (pointer tables, jump tables, inline data
   after JSR, data ranges, extra entry points).
2. Executed PCs from MAME traces of the recorded masters (`idle` 0-6311 and
   `coin-start` 0-2999, via `tools/rom-probe.py trace`, raster verified against
   the master) seed more code: every executed PC is code by evidence. A PC that
   ran but the static pass did not reach is reported: it means an indirect jump
   that needs a hint.
3. Every byte gets a class: code, vector, pointer_table, jump_table,
   inline_data, data (hint), dead_code (hint: valid instructions no path
   reaches), or unknown. Counter 1 of the plan is the share
   of bytes that are not unknown.

Outputs (derived from ROM, outside Git): build/probe/rom-map/maincpu.json
(byte classes, instructions, unresolved jumps, references) and
build/probe/rom-map/maincpu.asm (listing of the code found).

Exit status: 0 map built and consistent; 1 inconsistency (an executed PC is
classified as data, or the decoder disagrees with MAME on an executed
instruction); 2 setup or usage error.
"""

import argparse
import json
import re
import subprocess
import sys
import zipfile
from collections import Counter
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
ROM_ZIP = ROOT / "mappy.zip"
HINTS = ROOT / "knowledge" / "maps" / "code-hints.yaml"
SYMBOLS = ROOT / "knowledge" / "maps" / "symbols.yaml"
OUT_DIR = ROOT / "build" / "probe" / "rom-map"
TRACE_DIR = ROOT / "build" / "probe" / "trace"
ROM_PROBE = ROOT / "tools" / "rom-probe.py"

ROM_BASE = 0xA000
ROM_FILES = (("mpx_3.1d", 0xA000), ("mp1_2.1c", 0xC000), ("mpx_1.1b", 0xE000))
VECTORS = (  # (address, name)
    (0xFFF2, "SWI3"), (0xFFF4, "SWI2"), (0xFFF6, "FIRQ"), (0xFFF8, "IRQ"),
    (0xFFFA, "SWI"), (0xFFFC, "NMI"), (0xFFFE, "RESET"),
)
DEFAULT_TRACES = (("idle", 0, 6311), ("coin-start", 0, 2999))


class MapError(Exception):
    """Setup or usage error (exit 2)."""


# ---------------------------------------------------------------------------
# 6809 opcode table
# ---------------------------------------------------------------------------
# Modes: inh, imm8, imm16, dir, idx, ext, rel8, rel16, pshpul, tfr
# Flow: None (falls through), "branch" (conditional), "jump" (unconditional),
#       "call", "return", "swi", "never" (BRN/LBRN, falls through only)

def _build_tables():
    p1, p2, p3 = {}, {}, {}

    def add(table, op, mnem, mode, flow=None):
        table[op] = (mnem, mode, flow)

    # Memory read-modify-write group: 0x (dir), 6x (idx), 7x (ext); 4x/5x inherent A/B.
    rmw = {0x0: "NEG", 0x3: "COM", 0x4: "LSR", 0x6: "ROR", 0x7: "ASR", 0x8: "ASL",
           0x9: "ROL", 0xA: "DEC", 0xC: "INC", 0xD: "TST", 0xE: "JMP", 0xF: "CLR"}
    for low, mnem in rmw.items():
        flow = "jump" if mnem == "JMP" else None
        add(p1, 0x00 | low, mnem, "dir", flow)
        add(p1, 0x60 | low, mnem, "idx", flow)
        add(p1, 0x70 | low, mnem, "ext", flow)
        if mnem != "JMP":
            add(p1, 0x40 | low, mnem + "A", "inh")
            add(p1, 0x50 | low, mnem + "B", "inh")

    add(p1, 0x12, "NOP", "inh")
    add(p1, 0x13, "SYNC", "inh")
    add(p1, 0x16, "LBRA", "rel16", "jump")
    add(p1, 0x17, "LBSR", "rel16", "call")
    add(p1, 0x19, "DAA", "inh")
    add(p1, 0x1A, "ORCC", "imm8")
    add(p1, 0x1C, "ANDCC", "imm8")
    add(p1, 0x1D, "SEX", "inh")
    add(p1, 0x1E, "EXG", "tfr")
    add(p1, 0x1F, "TFR", "tfr")

    branches = ("BRA", "BRN", "BHI", "BLS", "BCC", "BCS", "BNE", "BEQ",
                "BVC", "BVS", "BPL", "BMI", "BGE", "BLT", "BGT", "BLE")
    for i, mnem in enumerate(branches):
        flow = "jump" if mnem == "BRA" else ("never" if mnem == "BRN" else "branch")
        add(p1, 0x20 + i, mnem, "rel8", flow)
        if i:  # LBRA is $16, not $10 $20
            add(p2, 0x20 + i, "L" + mnem, "rel16", flow)

    add(p1, 0x30, "LEAX", "idx")
    add(p1, 0x31, "LEAY", "idx")
    add(p1, 0x32, "LEAS", "idx")
    add(p1, 0x33, "LEAU", "idx")
    add(p1, 0x34, "PSHS", "pshpul")
    add(p1, 0x35, "PULS", "pshpul")
    add(p1, 0x36, "PSHU", "pshpul")
    add(p1, 0x37, "PULU", "pshpul")
    add(p1, 0x39, "RTS", "inh", "return")
    add(p1, 0x3A, "ABX", "inh")
    add(p1, 0x3B, "RTI", "inh", "return")
    add(p1, 0x3C, "CWAI", "imm8")
    add(p1, 0x3D, "MUL", "inh")
    add(p1, 0x3F, "SWI", "inh", "swi")

    acc = {0x0: "SUB", 0x1: "CMP", 0x2: "SBC", 0x4: "AND", 0x5: "BIT", 0x6: "LD",
           0x7: "ST", 0x8: "EOR", 0x9: "ADC", 0xA: "OR", 0xB: "ADD"}
    for reg, base in (("A", 0x80), ("B", 0xC0)):
        for low, mnem in acc.items():
            for col, mode in ((0x00, "imm8"), (0x10, "dir"), (0x20, "idx"), (0x30, "ext")):
                if mnem == "ST" and mode == "imm8":
                    continue
                add(p1, base + col + low, mnem + reg, mode)
    # 16-bit column 3, C, D, E, F
    wide = {
        0x83: "SUBD", 0x8C: "CMPX", 0x8E: "LDX", 0x8F: "STX",
        0xC3: "ADDD", 0xCC: "LDD", 0xCD: "STD", 0xCE: "LDU", 0xCF: "STU",
    }
    for op, mnem in wide.items():
        for col, mode in ((0x00, "imm16"), (0x10, "dir"), (0x20, "idx"), (0x30, "ext")):
            if mnem.startswith("ST") and mode == "imm16":
                continue
            add(p1, op + col, mnem, mode)
    add(p1, 0x8D, "BSR", "rel8", "call")
    for col, mode in ((0x10, "dir"), (0x20, "idx"), (0x30, "ext")):
        add(p1, 0x8D + col, "JSR", mode, "call")

    add(p2, 0x3F, "SWI2", "inh", "swi")
    p2_wide = {0x83: "CMPD", 0x8C: "CMPY", 0x8E: "LDY", 0x8F: "STY", 0xCE: "LDS", 0xCF: "STS"}
    for op, mnem in p2_wide.items():
        for col, mode in ((0x00, "imm16"), (0x10, "dir"), (0x20, "idx"), (0x30, "ext")):
            if mnem.startswith("ST") and mode == "imm16":
                continue
            add(p2, op + col, mnem, mode)

    add(p3, 0x3F, "SWI3", "inh", "swi")
    for op, mnem in {0x83: "CMPU", 0x8C: "CMPS"}.items():
        for col, mode in ((0x00, "imm16"), (0x10, "dir"), (0x20, "idx"), (0x30, "ext")):
            add(p3, op + col, mnem, mode)
    return p1, p2, p3


OPS1, OPS2, OPS3 = _build_tables()
REGS16 = {0: "D", 1: "X", 2: "Y", 3: "U", 4: "S", 5: "PC"}
REGS8 = {8: "A", 9: "B", 10: "CC", 11: "DP"}
IDX_REG = ("X", "Y", "U", "S")
PSH_S = ("CC", "A", "B", "DP", "X", "Y", "U", "PC")
PSH_U = ("CC", "A", "B", "DP", "X", "Y", "S", "PC")


def s8(v):
    return v - 0x100 if v & 0x80 else v


def s16(v):
    return v - 0x10000 if v & 0x8000 else v


class Rom:
    def __init__(self, data):
        self.data = data

    def has(self, addr, n=1):
        return ROM_BASE <= addr and addr + n <= 0x10000

    def u8(self, addr):
        return self.data[addr - ROM_BASE]

    def u16(self, addr):
        return (self.u8(addr) << 8) | self.u8(addr + 1)


def load_rom(path):
    if not path.exists():
        raise MapError(f"ROM set not found: {path} (see docs/setup.md)")
    with zipfile.ZipFile(path) as z:
        parts = []
        for name, base in ROM_FILES:
            try:
                blob = z.read(name)
            except KeyError:
                raise MapError(f"{path} has no {name}")
            if len(blob) != 0x2000:
                raise MapError(f"{name} is {len(blob)} bytes, expected 8192")
            parts.append(blob)
    return Rom(b"".join(parts))


def decode_indexed(rom, addr):
    """Decode an indexed postbyte at addr. Returns (extra_bytes, text, info) or None if invalid.

    info: {"reg", "indirect", "kind", "offset", "pcr_target", "ext_addr"}
    """
    pb = rom.u8(addr)
    reg = IDX_REG[(pb >> 5) & 3]
    if not pb & 0x80:
        off = pb & 0x1F
        off = off - 0x20 if off & 0x10 else off
        return 0, f"{off},{reg}", {"reg": reg, "indirect": False, "kind": "const", "offset": off}
    ind = bool(pb & 0x10)
    low = pb & 0x0F
    info = {"reg": reg, "indirect": ind, "kind": None, "offset": None}
    extra = 0
    if low == 0x0 and not ind:
        text, info["kind"] = f",{reg}+", "postinc"
    elif low == 0x1:
        text, info["kind"] = f",{reg}++", "postinc"
    elif low == 0x2 and not ind:
        text, info["kind"] = f",-{reg}", "predec"
    elif low == 0x3:
        text, info["kind"] = f",--{reg}", "predec"
    elif low == 0x4:
        text, info["kind"], info["offset"] = f",{reg}", "const", 0
    elif low == 0x5:
        text, info["kind"] = f"B,{reg}", "acc"
    elif low == 0x6:
        text, info["kind"] = f"A,{reg}", "acc"
    elif low == 0x8:
        if not rom.has(addr + 1):
            return None
        off = s8(rom.u8(addr + 1))
        extra, text, info["kind"], info["offset"] = 1, f"{off},{reg}", "const", off
    elif low == 0x9:
        if not rom.has(addr + 1, 2):
            return None
        off = s16(rom.u16(addr + 1))
        extra, text, info["kind"], info["offset"] = 2, f"{off},{reg}", "const", off
    elif low == 0xB:
        text, info["kind"] = f"D,{reg}", "acc"
    elif low == 0xC:
        if not rom.has(addr + 1):
            return None
        target = (addr + 2 + s8(rom.u8(addr + 1))) & 0xFFFF
        extra, text, info["kind"], info["pcr_target"] = 1, f"${target:04X},PCR", "pcr", target
    elif low == 0xD:
        if not rom.has(addr + 1, 2):
            return None
        target = (addr + 3 + s16(rom.u16(addr + 1))) & 0xFFFF
        extra, text, info["kind"], info["pcr_target"] = 2, f"${target:04X},PCR", "pcr", target
    elif low == 0xF and ind:
        if not rom.has(addr + 1, 2):
            return None
        ext = rom.u16(addr + 1)
        extra, text, info["kind"], info["ext_addr"] = 2, f"${ext:04X}", "ext", ext
    else:
        return None
    if ind:
        text = f"[{text}]"
    return extra, text, info


def decode(rom, pc):
    """Decode one instruction at pc. Returns a dict, or None if not a valid instruction."""
    if not rom.has(pc):
        return None
    op = rom.u8(pc)
    table, size = OPS1, 1
    if op in (0x10, 0x11):
        if not rom.has(pc + 1):
            return None
        table = OPS2 if op == 0x10 else OPS3
        op = rom.u8(pc + 1)
        size = 2
    entry = table.get(op)
    if entry is None:
        return None
    mnem, mode, flow = entry
    at = pc + size
    ins = {"pc": pc, "mnem": mnem, "mode": mode, "flow": flow, "target": None,
           "operand": "", "ref": None, "indirect": False, "idx": None}

    def need(n):
        return rom.has(at, n)

    if mode == "inh":
        pass
    elif mode == "imm8":
        if not need(1):
            return None
        ins["operand"] = f"#${rom.u8(at):02X}"
        size += 1
    elif mode == "imm16":
        if not need(2):
            return None
        val = rom.u16(at)
        ins["operand"] = f"#${val:04X}"
        ins["imm16"] = val
        size += 2
    elif mode == "dir":
        if not need(1):
            return None
        ins["operand"] = f"<${rom.u8(at):02X}"
        ins["dir"] = rom.u8(at)
        size += 1
    elif mode == "ext":
        if not need(2):
            return None
        addr = rom.u16(at)
        ins["operand"] = f"${addr:04X}"
        ins["ref"] = addr
        size += 2
    elif mode == "rel8":
        if not need(1):
            return None
        target = (pc + size + 1 + s8(rom.u8(at))) & 0xFFFF
        ins["operand"] = f"${target:04X}"
        ins["target"] = target
        size += 1
    elif mode == "rel16":
        if not need(2):
            return None
        target = (pc + size + 2 + s16(rom.u16(at))) & 0xFFFF
        ins["operand"] = f"${target:04X}"
        ins["target"] = target
        size += 2
    elif mode == "idx":
        if not need(1):
            return None
        res = decode_indexed(rom, at)
        if res is None:
            return None
        extra, text, info = res
        ins["operand"] = text
        ins["idx"] = info
        ins["indirect"] = info["indirect"]
        size += 1 + extra
    elif mode == "pshpul":
        if not need(1):
            return None
        mask = rom.u8(at)
        names = PSH_S if mnem in ("PSHS", "PULS") else PSH_U
        ins["operand"] = ",".join(n for i, n in enumerate(names) if mask >> i & 1) or "#$00"
        if mnem in ("PULS", "PULU") and mask & 0x80:
            ins["flow"] = "return"
        size += 1
    elif mode == "tfr":
        if not need(1):
            return None
        pb = rom.u8(at)
        src, dst = pb >> 4, pb & 0x0F
        names = {**REGS16, **REGS8}
        if src not in names or dst not in names:
            return None
        ins["operand"] = f"{names[src]},{names[dst]}"
        if dst == 5 or (mnem == "EXG" and src == 5):
            ins["flow"] = "jump"  # transfer into PC: target unknown
        size += 1
    ins["size"] = size

    # Resolve jump/call targets that are constant.
    if mnem in ("JMP", "JSR"):
        if mode == "ext":
            ins["target"] = ins["ref"]
        elif mode == "dir":
            ins["target"] = None  # into RAM page; unresolved
        elif mode == "idx":
            info = ins["idx"]
            if info["kind"] == "ext" and info["indirect"] and rom.has(info["ext_addr"], 2):
                ins["target"] = rom.u16(info["ext_addr"])
                ins["pointer_at"] = info["ext_addr"]
            elif info["kind"] == "pcr" and not info["indirect"]:
                ins["target"] = info["pcr_target"]
            elif info["kind"] == "pcr" and info["indirect"] and rom.has(info["pcr_target"], 2):
                ins["target"] = rom.u16(info["pcr_target"])
                ins["pointer_at"] = info["pcr_target"]
    return ins


def text_of(ins):
    return f"{ins['mnem']:<6} {ins['operand']}".rstrip()


# ---------------------------------------------------------------------------
# Hints
# ---------------------------------------------------------------------------

def parse_addr(text, where):
    if not isinstance(text, str) or not re.fullmatch(r"\$[0-9A-Fa-f]{4}", text):
        raise MapError(f"{where}: bad address {text!r}")
    return int(text[1:], 16)


def load_hints(path):
    data = yaml.safe_load(path.read_text()) or {}
    if data.get("schema_version") != 1:
        raise MapError(f"{path}: schema_version must be 1")
    hints = {"pointer_tables": [], "jump_tables": [], "inline_data": {}, "data_ranges": [], "extra_entries": [],
             "dead_code": []}
    for i, t in enumerate(data.get("pointer_tables") or []):
        hints["pointer_tables"].append({
            "address": parse_addr(t.get("address"), f"pointer_tables[{i}]"),
            "entry_size": int(t["entry_size"]), "pointer_offset": int(t["pointer_offset"]),
            "count": t.get("count"),
            "terminator": None if t.get("terminator") is None else parse_addr(t["terminator"], f"pointer_tables[{i}]"),
            "what": t.get("what", ""),
        })
    for i, t in enumerate(data.get("jump_tables") or []):
        hints["jump_tables"].append({
            "at_pc": parse_addr(t.get("at_pc"), f"jump_tables[{i}]"),
            "table": parse_addr(t.get("table"), f"jump_tables[{i}]"),
            "entry_size": int(t.get("entry_size", 2)), "count": int(t["count"]),
            "pointer_offset": int(t.get("pointer_offset", 0)),
        })
    for i, t in enumerate(data.get("inline_data") or []):
        hints["inline_data"][parse_addr(t.get("routine"), f"inline_data[{i}]")] = int(t["bytes"])
    for i, t in enumerate(data.get("data_ranges") or []):
        a = parse_addr(t.get("from"), f"data_ranges[{i}]")
        b = parse_addr(t.get("to"), f"data_ranges[{i}]")
        if b < a:
            raise MapError(f"data_ranges[{i}]: to < from")
        hints["data_ranges"].append((a, b, t.get("what", "")))
    for i, t in enumerate(data.get("dead_code") or []):
        a = parse_addr(t.get("from"), f"dead_code[{i}]")
        b = parse_addr(t.get("to"), f"dead_code[{i}]")
        if b < a:
            raise MapError(f"dead_code[{i}]: to < from")
        hints["dead_code"].append((a, b, t.get("what", "")))
    for i, t in enumerate(data.get("extra_entries") or []):
        hints["extra_entries"].append(parse_addr(t.get("pc"), f"extra_entries[{i}]"))
    return hints


# ---------------------------------------------------------------------------
# Traces
# ---------------------------------------------------------------------------

TRACE_PC_RE = re.compile(r"^\s*([0-9A-Fa-f]{4}):\s+(\S+)(?:\s+(.*))?$")


def trace_file(scenario, a, b):
    return TRACE_DIR / f"{scenario}_maincpu_{a}_{b}.tr"


def ensure_trace(scenario, a, b, refresh):
    path = trace_file(scenario, a, b)
    if refresh or not path.exists():
        cmd = [sys.executable, str(ROM_PROBE), "trace", "--scenario", scenario,
               "--from", str(a), "--to", str(b), "--cpu", "maincpu"]
        proc = subprocess.run(cmd, capture_output=True, text=True)
        if proc.returncode != 0 or not path.exists():
            raise MapError(f"{' '.join(cmd)} failed ({proc.returncode}): {(proc.stderr or proc.stdout).strip()[-400:]}")
    return path


def read_trace(path):
    """Executed PCs in ROM with MAME's mnemonic for each."""
    seen = {}
    with open(path, errors="replace") as handle:
        for line in handle:
            m = TRACE_PC_RE.match(line)
            if not m:
                continue
            pc = int(m.group(1), 16)
            if pc >= ROM_BASE and pc not in seen:
                seen[pc] = (m.group(2).upper(), (m.group(3) or "").strip())
    return seen


# ---------------------------------------------------------------------------
# Map
# ---------------------------------------------------------------------------

class RomMap:
    def __init__(self, rom, hints):
        self.rom = rom
        self.hints = hints
        self.cls = ["unknown"] * (0x10000 - ROM_BASE)
        self.why = [""] * (0x10000 - ROM_BASE)
        self.ins = {}            # pc -> decoded instruction
        self.origin = {}         # pc -> how it was reached first
        self.unresolved = {}     # pc -> text of jumps/calls with unknown target
        self.invalid = {}        # pc -> reason (decode failed on a path)
        self.overlaps = []       # (pc, other_pc)
        self.rom_refs = Counter()  # ROM addresses referenced as data by code
        self.entries = []        # (pc, reason)

    def mark(self, a, b, cls, why, force=False):
        for addr in range(a, b + 1):
            i = addr - ROM_BASE
            if 0 <= i < len(self.cls) and (force or self.cls[i] == "unknown"):
                self.cls[i] = cls
                self.why[i] = why

    def cls_at(self, addr):
        return self.cls[addr - ROM_BASE]

    def add_entry(self, pc, reason):
        self.entries.append((pc, reason))

    def walk(self, start, reason):
        stack = [(start, reason)]
        while stack:
            pc, why = stack.pop()
            while True:
                if not self.rom.has(pc):
                    break
                if pc in self.ins:
                    break
                cur = self.cls_at(pc)
                if cur not in ("unknown", "code"):
                    self.invalid.setdefault(pc, f"reached from {why} but classified {cur}")
                    break
                if cur == "code":  # middle of another instruction
                    owner = self.owner_of(pc)
                    self.overlaps.append((pc, owner))
                ins = decode(self.rom, pc)
                if ins is None:
                    self.invalid.setdefault(pc, f"no valid instruction (reached from {why})")
                    break
                self.ins[pc] = ins
                self.origin.setdefault(pc, why)
                for addr in range(pc, pc + ins["size"]):
                    i = addr - ROM_BASE
                    if self.cls[i] == "code" and addr != pc:
                        self.overlaps.append((addr, self.owner_of(addr)))
                    self.cls[i] = "code"
                    self.why[i] = why
                self.note_refs(ins)
                flow = ins["flow"]
                nxt = pc + ins["size"]
                if ins.get("pointer_at") is not None:
                    self.mark(ins["pointer_at"], ins["pointer_at"] + 1, "pointer_table",
                              f"pointer used by {text_of(ins)} at ${pc:04X}")
                if flow in ("branch", "jump", "call"):
                    tgt = ins["target"]
                    if tgt is None:
                        if pc not in self.jump_table_pcs():
                            self.unresolved[pc] = text_of(ins)
                    elif self.rom.has(tgt):
                        stack.append((tgt, f"{ins['mnem']} at ${pc:04X}"))
                    if flow == "call" and tgt in self.hints["inline_data"]:
                        n = self.hints["inline_data"][tgt]
                        self.mark(nxt, nxt + n - 1, "inline_data", f"after call at ${pc:04X}", force=True)
                        nxt += n
                if flow == "swi":
                    self.unresolved.setdefault(pc, text_of(ins))
                if pc in self.jump_table_pcs():
                    for tgt in self.jump_table_targets(pc):
                        stack.append((tgt, f"jump table used at ${pc:04X}"))
                if flow in ("jump", "return"):
                    break
                pc = nxt
                why = f"fall through from ${ins['pc']:04X}"

    def call_fields(self):
        """Offsets n of indirect calls/jumps [n,R] (constant offset, indirect).

        Offset 0 is left out: the scheduler's JSR [,U] calls through task slots
        whose first values come from the task table hint, and a store to ,R is
        far more often a data pointer than a routine pointer.
        """
        fields = set()
        for ins in self.ins.values():
            info = ins.get("idx")
            if (ins["mnem"] in ("JSR", "JMP") and info and info["indirect"] and info["kind"] == "const"
                    and info["offset"] != 0):
                fields.add(info["offset"])
        return fields

    def indirect_summary(self):
        """Split unresolved jumps/calls: through a field with routine-pointer stores, or open."""
        stores = {}
        for tgt, why in self.routine_pointer_stores():
            off = int(re.search(r"(-?\d+),[XYUS]", why).group(1))
            stores.setdefault(off, set()).add(tgt)
        covered, open_ = {}, {}
        for pc, text in self.unresolved.items():
            ins = self.ins[pc]
            info = ins.get("idx")
            off = info["offset"] if info and info["kind"] == "const" and info["indirect"] else None
            if off in stores:
                covered[pc] = (text, sorted(stores[off]))
            else:
                open_[pc] = text
        return covered, open_

    def routine_pointer_stores(self):
        fields = self.call_fields()
        pcs = sorted(self.ins)
        out = []
        for i, pc in enumerate(pcs):
            ins = self.ins[pc]
            m = re.fullmatch(r"LD([DXYU])", ins["mnem"])
            if not m or ins["mode"] != "imm16" or not self.rom.has(ins["imm16"]):
                continue
            reg = m.group(1)
            expect = pc + ins["size"]
            for nxt_pc in pcs[i + 1:i + 9]:
                nxt = self.ins[nxt_pc]
                if nxt_pc != expect or nxt["flow"] is not None:
                    break
                expect = nxt_pc + nxt["size"]
                overwrites = (nxt["mnem"] in ("LD" + reg, "LEA" + reg, "TFR", "EXG", "PULS", "PULU")
                              or (reg == "D" and nxt["mnem"][:-1] in ("LD", "CLR") and nxt["mnem"][-1] in "AB"))
                if nxt["mnem"] == "ST" + reg:
                    info = nxt.get("idx")
                    if info and not info["indirect"] and info["kind"] == "const" and info["offset"] in fields:
                        out.append((ins["imm16"], f"routine pointer stored by {text_of(nxt)} at ${nxt_pc:04X}"))
                    break
                if overwrites:
                    break
        return out

    def mark_dead_code(self):
        """Dead code: valid instructions that no path reaches. Each range must decode
        into whole instructions and must not overlap reached code."""
        for a, b, what in self.hints["dead_code"]:
            pc = a
            while pc <= b:
                if self.cls_at(pc) != "unknown":
                    raise MapError(f"dead_code ${a:04X}-${b:04X}: ${pc:04X} is already {self.cls_at(pc)}")
                ins = decode(self.rom, pc)
                if ins is None:
                    raise MapError(f"dead_code ${a:04X}-${b:04X}: no valid instruction at ${pc:04X}")
                pc += ins["size"]
            if pc != b + 1:
                raise MapError(f"dead_code ${a:04X}-${b:04X}: last instruction ends at ${pc - 1:04X}")
            self.mark(a, b, "dead_code", f"hint: {what}")

    def owner_of(self, addr):
        for back in range(1, 6):
            p = addr - back
            if p in self.ins and p + self.ins[p]["size"] > addr:
                return p
        return None

    def note_refs(self, ins):
        if ins.get("ref") is not None and ins["ref"] >= ROM_BASE and ins["mnem"] not in ("JMP", "JSR"):
            self.rom_refs[ins["ref"]] += 1
        if ins.get("imm16") is not None and ins["imm16"] >= ROM_BASE:
            self.rom_refs[ins["imm16"]] += 1
        info = ins.get("idx")
        if info and info.get("kind") == "pcr" and ins["mnem"] not in ("JMP", "JSR"):
            self.rom_refs[info["pcr_target"]] += 1
        if info and info.get("kind") == "ext" and ins["mnem"] not in ("JMP", "JSR"):
            if info["ext_addr"] >= ROM_BASE:
                self.rom_refs[info["ext_addr"]] += 1

    def jump_table_pcs(self):
        return {t["at_pc"] for t in self.hints["jump_tables"]}

    def jump_table_targets(self, pc):
        out = []
        for t in self.hints["jump_tables"]:
            if t["at_pc"] != pc:
                continue
            for k in range(t["count"]):
                at = t["table"] + k * t["entry_size"]
                self.mark(at, at + t["entry_size"] - 1, "jump_table", f"jump table of ${pc:04X}", force=True)
                out.append(self.rom.u16(at + t["pointer_offset"]))
        return out

    def build(self, executed):
        # Hinted data first, so code paths into it are flagged.
        for a, b, what in self.hints["data_ranges"]:
            self.mark(a, b, "data", f"hint: {what}", force=True)
        self.mark(0xFFF0, 0xFFFF, "vector", "interrupt vectors", force=True)
        for addr, name in VECTORS:
            tgt = self.rom.u16(addr)
            if tgt != 0xFFFF and self.rom.has(tgt):
                self.add_entry(tgt, f"{name} vector")
        for t in self.hints["pointer_tables"]:
            k = 0
            while True:
                if t["count"] is not None and k >= t["count"]:
                    break
                at = t["address"] + k * t["entry_size"]
                if not self.rom.has(at, t["entry_size"]):
                    raise MapError(f"pointer table ${t['address']:04X} runs past the ROM")
                ptr = self.rom.u16(at + t["pointer_offset"])
                if t["terminator"] is not None and ptr == t["terminator"]:
                    self.mark(at, at + t["pointer_offset"] + 1, "pointer_table",
                              f"terminator of table ${t['address']:04X}", force=True)
                    break
                self.mark(at, at + t["entry_size"] - 1, "pointer_table",
                          f"table ${t['address']:04X}: {t['what']}", force=True)
                self.add_entry(ptr, f"entry {k} of table ${t['address']:04X}")
                k += 1
        for pc in self.hints["extra_entries"]:
            self.add_entry(pc, "hint: extra entry")
        for pc, reason in self.entries:
            self.walk(pc, reason)
        # Routine pointers: a ROM address loaded as an immediate and stored into an
        # object field that some JSR/JMP [n,R] calls. Repeat until nothing new.
        while True:
            found = self.routine_pointer_stores()
            new = [(pc, why) for pc, why in found if pc not in self.ins]
            if not new:
                break
            for pc, why in new:
                self.walk(pc, why)
        self.mark_dead_code()
        static_code = set(self.ins)
        # Executed PCs: evidence of code.
        dynamic_only = []
        for pc in sorted(executed):
            if pc not in static_code:
                dynamic_only.append(pc)
        for pc in dynamic_only:
            if pc not in self.ins:
                self.walk(pc, "executed on the master")
        return static_code, dynamic_only


def compare_with_mame(romap, executed):
    """Executed instructions: our mnemonic must match MAME's."""
    alias = {"LSL": "ASL", "LSLA": "ASLA", "LSLB": "ASLB"}
    bad = []
    for pc, (mnem, rest) in executed.items():
        ins = romap.ins.get(pc)
        if ins is None:
            bad.append((pc, f"MAME ran {mnem} {rest}, not decoded"))
            continue
        if alias.get(mnem, mnem) != alias.get(ins["mnem"], ins["mnem"]):
            bad.append((pc, f"MAME {mnem} {rest} vs ours {text_of(ins)}"))
    return bad


def ranges(addrs):
    out = []
    for a in sorted(addrs):
        if out and a == out[-1][1] + 1:
            out[-1][1] = a
        else:
            out.append([a, a])
    return out


def load_symbols():
    if not SYMBOLS.exists():
        return {}
    data = yaml.safe_load(SYMBOLS.read_text()) or {}
    out = {}
    for s in data.get("symbols") or []:
        if s.get("cpu") == "maincpu":
            out[int(s["address"][1:], 16)] = s["name"]
    return out


def write_outputs(romap, out_dir, static_code, dynamic_only, executed):
    out_dir.mkdir(parents=True, exist_ok=True)
    symbols = load_symbols()
    lines = []
    pcs = sorted(romap.ins)
    prev_end = None
    for pc in pcs:
        ins = romap.ins[pc]
        if prev_end is not None and pc != prev_end:
            lines.append("")
        if pc in symbols:
            lines.append(f"; === {symbols[pc]} ===")
        raw = " ".join(f"{romap.rom.u8(a):02X}" for a in range(pc, pc + ins["size"]))
        tags = []
        if pc in executed:
            tags.append("ran")
        if pc not in static_code:
            tags.append("dyn")
        if pc in romap.unresolved:
            tags.append("UNRESOLVED")
        lines.append(f"{pc:04X}: {raw:<15} {text_of(ins):<28} ; {' '.join(tags)}".rstrip(" ;"))
        prev_end = pc + ins["size"]
    (out_dir / "maincpu.asm").write_text("\n".join(lines) + "\n")

    doc = {
        "rom": "$A000-$FFFF",
        "classes": [[f"${a:04X}", f"${b:04X}", cls] for a, b, cls in class_ranges(romap)],
        "instructions": {f"${pc:04X}": {"text": text_of(i), "size": i["size"], "flow": i["flow"],
                                        "target": None if i["target"] is None else f"${i['target']:04X}",
                                        "origin": romap.origin.get(pc, "")}
                         for pc, i in sorted(romap.ins.items())},
        "unresolved": {f"${pc:04X}": t for pc, t in sorted(romap.unresolved.items())},
        "routine_pointer_stores": sorted({f"${t:04X}" for t, _ in romap.routine_pointer_stores()}),
        "dynamic_only": [f"${pc:04X}" for pc in dynamic_only],
        "invalid": {f"${pc:04X}": r for pc, r in sorted(romap.invalid.items())},
        "overlaps": [[f"${a:04X}", None if b is None else f"${b:04X}"] for a, b in romap.overlaps],
        "rom_refs": {f"${a:04X}": n for a, n in sorted(romap.rom_refs.items())},
    }
    (out_dir / "maincpu.json").write_text(json.dumps(doc, indent=1) + "\n")


def class_ranges(romap):
    out = []
    for i, c in enumerate(romap.cls):
        addr = ROM_BASE + i
        if out and out[-1][2] == c and out[-1][1] == addr - 1:
            out[-1][1] = addr
        else:
            out.append([addr, addr, c])
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--rom", type=Path, default=ROM_ZIP)
    parser.add_argument("--hints", type=Path, default=HINTS)
    parser.add_argument("--out-dir", type=Path, default=OUT_DIR)
    parser.add_argument("--no-trace", action="store_true", help="skip executed PCs from the masters")
    parser.add_argument("--refresh-trace", action="store_true", help="re-run the MAME traces")
    parser.add_argument("--list", choices=("unknown", "unresolved", "dynamic", "refs"), action="append",
                        default=[], help="print a detailed list (repeatable)")
    args = parser.parse_args()

    try:
        rom = load_rom(args.rom)
        hints = load_hints(args.hints)
        executed = {}
        if not args.no_trace:
            for scenario, a, b in DEFAULT_TRACES:
                executed.update(read_trace(ensure_trace(scenario, a, b, args.refresh_trace)))
        romap = RomMap(rom, hints)
        static_code, dynamic_only = romap.build(executed)
    except (MapError, OSError, yaml.YAMLError, KeyError, ValueError) as exc:
        print(f"rom-map: {exc}", file=sys.stderr)
        return 2

    mismatches = compare_with_mame(romap, executed) if executed else []
    data_hits = [pc for pc in executed if romap.cls_at(pc) != "code"]
    write_outputs(romap, args.out_dir, static_code, dynamic_only, executed)

    counts = Counter(romap.cls)
    total = len(romap.cls)
    classified = total - counts["unknown"]
    print(f"ROM $A000-$FFFF: {total} bytes")
    for c in ("code", "dead_code", "vector", "pointer_table", "jump_table", "inline_data", "data", "unknown"):
        if counts[c]:
            print(f"  {c:<14} {counts[c]:6d}  ({100.0 * counts[c] / total:5.1f}%)")
    print(f"Counter 1 (bytes classified): {classified}/{total} = {100.0 * classified / total:.1f}%")
    print(f"Instructions: {len(romap.ins)} ({len(static_code)} reached statically)")
    if executed:
        print(f"Executed PCs on the masters: {len(executed)}; not reached statically: {len(dynamic_only)}")
    covered, open_jumps = romap.indirect_summary()
    print(f"Indirect jumps/calls: {len(romap.unresolved)}; through object fields with known routine-pointer "
          f"stores: {len(covered)}; other: {len(open_jumps)}")
    print(f"Paths that hit invalid bytes: {len(romap.invalid)}; overlapping instructions: {len(romap.overlaps)}")
    unknown_ranges = ranges(ROM_BASE + i for i, c in enumerate(romap.cls) if c == "unknown")
    print(f"Unknown ranges: {len(unknown_ranges)}")
    print(f"Outputs: {args.out_dir / 'maincpu.asm'}, {args.out_dir / 'maincpu.json'}")

    if "unknown" in args.list:
        print("\nUnknown ranges:")
        for a, b in unknown_ranges:
            refs = [r for r in romap.rom_refs if a <= r <= b]
            note = f"  referenced at {', '.join(f'${r:04X}' for r in sorted(refs)[:6])}" if refs else ""
            print(f"  ${a:04X}-${b:04X} ({b - a + 1} B){note}")
    if "unresolved" in args.list:
        print("\nIndirect jumps/calls through object fields (targets from routine-pointer stores):")
        for pc, (t, tgts) in sorted(covered.items()):
            print(f"  ${pc:04X}: {t:<16} -> {', '.join(f'${x:04X}' for x in tgts)}")
        print("Other indirect jumps/calls:")
        for pc, t in sorted(open_jumps.items()):
            print(f"  ${pc:04X}: {t}")
    if "dynamic" in args.list:
        print("\nExecuted but not reached statically (first PC of each run):")
        for a, b in ranges(dynamic_only):
            print(f"  ${a:04X}-${b:04X}")
    if "refs" in args.list:
        print("\nROM addresses referenced as data:")
        for a, n in sorted(romap.rom_refs.items()):
            print(f"  ${a:04X} x{n} ({romap.cls_at(a) if romap.rom.has(a) else 'outside'})")
    for pc, why in sorted(romap.invalid.items())[:20]:
        print(f"  invalid ${pc:04X}: {why}")
    for a, b in romap.overlaps[:20]:
        print(f"  overlap at ${a:04X} inside ${b:04X}" if b is not None else f"  overlap at ${a:04X}")

    status = 0
    if mismatches:
        print(f"\nDecoder disagrees with MAME on {len(mismatches)} executed instructions:", file=sys.stderr)
        for pc, why in mismatches[:20]:
            print(f"  ${pc:04X}: {why}", file=sys.stderr)
        status = 1
    if data_hits:
        print(f"\n{len(data_hits)} executed PCs are not classified as code:", file=sys.stderr)
        for pc in sorted(data_hits)[:20]:
            print(f"  ${pc:04X}: {romap.cls_at(pc)}", file=sys.stderr)
        status = 1
    return status


if __name__ == "__main__":
    sys.exit(main())
