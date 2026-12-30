"""Static side of tools/behavior-report.py: which decisions each object's code can make.

The original walks every cat, Mappy and Gosenzo through the same code and tells them apart
by a kind byte, so one conditional branch is a different behaviour per object. `Scope` follows
the code from an object's own entry points with that byte known. It yields *points*:

    E576T   the conditional branch at $E576 is taken       (F: falls through)
    E94E#3  the jump table read at $E94E, entry 3
    E846E   an entry: code that starts here with no decision before it (a routine called,
            or where an object goes on in the next frame)

and for each point the straight code after it up to the next decision, with the picture and
sound writes in it. A point is `impossible` when the kind byte alone rules it out.
"""

import re

# Struct bytes of an actor (offset from its base) that the display task or the sprite shows.
DRAW_FIELDS = {0x0A: "tile", 0x0B: "colour", 0x0C: "mirror", 0x19: "sprite slot"}

# JSR to these stores the return address as the object's next routine and leaves until the next frame.
YIELDS = {0xF042, 0xC322, 0xC575}
KIND_OFFSET = 0x18

SCOPES = {
    "cats": {
        "objects": {
            "goro": {"kind": 0x08, "entries": [0xC395, 0xC57B, 0xC5DB]},
            "meowky": {"kind": 0x10, "entries": [0xC1E1, 0xC328]},
        },
        # Routines an object is sent to through its routine pointer (+$0E) or brain pointer (+$21).
        "shared_entries": [0xE4D8, 0xE4DE, 0xE82D, 0xEC66, 0xEC76, 0xED50, 0xED58, 0xEDAA, 0xEDC1],
        "own_entries": {"goro": [0xC3F3, 0xC60A], "meowky": [0xC228]},
        # The score adder belongs to the HUD chapter.
        "stop": {0xF263},
        # Stores that do not go through X name no object by themselves, so each is classed here by
        # hand; `Scope.unclassed` lists any store in the chapter that is missing.
        "picture_stores": {
            **dict.fromkeys((0xC375, 0xC379, 0xC37D, 0xC5C1, 0xC5C5, 0xC5C9), "sprite"),
            **dict.fromkeys((0xC386, 0xC41A, 0xC495, 0xC5D1, 0xE7ED), "sprite hidden or moved to another slot"),
            **dict.fromkeys((0xC47E, 0xC5FD, 0xC620, 0xC627, 0xC629, 0xC632), "the 1000 sign"),
            **dict.fromkeys((0xEE04, 0xEE06, 0xEE08, 0xEE3C, 0xEE3E), "the bell score sign"),
            **dict.fromkeys((0xEEAC, 0xEEAE, 0xEEB0, 0xEEE9, 0xEEEB), "the trap floor score sign"),
            **dict.fromkeys((0xF243, 0xF25A, 0xF25E), "sprite position"),
        },
        "other_stores": {
            0xE5CF: "door request", 0xE735: "door request", 0xE753: "door request", 0xF007: "door request",
            0xE900: "trampoline wear", 0xE9C9: "bounce owner", 0xE9CD: "bounce phase", 0xEA02: "bounce owner",
            0xEA19: "bounce phase", 0xEA1D: "bounce owner", 0xED8A: "cats in the wave",
            0xEE11: "sign struct", 0xEE23: "sign struct", 0xEEB9: "sign struct", 0xEECB: "sign struct",
        },
    },
    # Mappy's task, his lever and button, and the walking and shaft code he shares with the cats.
    "mappy": {
        "objects": {"mappy": {"kind": 0x00, "entries": [0xC029, 0xC04B]}},
        "shared_entries": [0xE4D8, 0xE4DE, 0xE82D],
        "own_entries": {"mappy": []},
        "stop": {0xF263},
        "picture_stores": {
            **dict.fromkeys((0xC0C4, 0xC0D9, 0xC0DC, 0xC0E1, 0xC0E6), "sprite"),
            **dict.fromkeys((0xEC14, 0xEC23, 0xEC37, 0xEC45), "trampoline drawn again"),
        },
        "other_stores": {
            0xEF6F: "door request", 0xEFB8: "door request", 0xF02F: "item taken",
            0xE900: "trampoline wear", 0xEC2B: "trampoline wear",
            0xE9C9: "bounce owner", 0xE9CD: "bounce phase", 0xEA02: "bounce owner",
            0xEA19: "bounce phase", 0xEA1D: "bounce owner",
            0xF21C: "trap floor marks", 0xF21F: "trap floor opens", 0xF221: "trap floor marks",
            0xF228: "trap floor marks", 0xF231: "trap floor marks",
        },
    },
}

# Routines of other objects that change an actor: every decision in these ranges is in the chapter
# too, told apart by the actor found there. `calls` False: helpers they call belong to their own chapter.
OUTSIDE = {
    "cats": [
        (0xC8B2, 0xC8F2, "microwave hits a cat"),
        (0xCDAB, 0xCDE3, "bell hits a cat"),
        (0xADAE, 0xADD5, "round clear parks the cats"),
        (0xAE47, 0xAE66, "Mappy caught parks the cats"),
        (0xACC9, 0xAD21, "hurry-up adds cats and speed"),
    ],
    "mappy": [
        (0xAE6F, 0xAEC3, "Mappy caught waits and spins"),
    ],
}

BRANCH_TESTS = {
    "BEQ": lambda a, b: a == b, "BNE": lambda a, b: a != b,
    "BHI": lambda a, b: a > b, "BLS": lambda a, b: a <= b,
    "BCC": lambda a, b: a >= b, "BCS": lambda a, b: a < b,
}


def point_name(pc, how):
    return f"{pc:04X}{how}"


def _imm(ins):
    m = re.fullmatch(r"#\$([0-9A-F]+)", ins["operand"] or "")
    return int(m[1], 16) if m else None


def _x_offset(ins):
    idx = ins.get("idx")
    if ins["mode"] == "idx" and idx and idx["reg"] == "X" and idx["kind"] == "const" and not idx["indirect"]:
        return idx["offset"]
    return None


def absolute(ins):
    """RAM address of a direct or extended operand, None for others (direct page $20)."""
    m = re.fullmatch(r"([<>]?)\$([0-9A-F]+)", ins["operand"] or "")
    if not m or ins["flow"] or ins["mode"] not in ("dir", "ext", "direct", "extended"):
        return None
    addr = int(m[2], 16)
    return 0x2000 + addr if ins["mode"].startswith("dir") else addr


class Scope:
    """Points of one object. `points`: name -> {pc, how, impossible, writes, tests}."""

    def __init__(self, cmap, name, obj):
        self.ins, self.rom = cmap.romap.ins, cmap.romap.rom
        self.branches, self.sites = cmap.branches, cmap.sites
        self.spec = SCOPES[name]
        me = self.spec["objects"][obj]
        self.kind = me["kind"]
        self.points = {}
        self._seen = set()
        self.unclassed = set()
        self._todo = []
        for pc in me["entries"] + self.spec["shared_entries"] + self.spec["own_entries"][obj]:
            self._enter(pc)
        while self._todo:
            self._walk(*self._todo.pop())

    def _point(self, pc, how, tests=()):
        name = point_name(pc, how)
        return self.points.setdefault(name, {"pc": pc, "how": how, "possible": False,
                                             "writes": {}, "tests": set(tests)})

    def _enter(self, pc):
        if pc in self.spec["stop"]:
            return
        p = self._point(pc, "E")
        p["possible"] = True
        self._todo.append((pc, p, {}, {}))

    def _note_write(self, point, pc, ins):
        off, addr = _x_offset(ins), absolute(ins)
        mnem = ins["mnem"]
        if pc in self.spec["picture_stores"]:
            point["writes"][pc] = ("picture", self.spec["picture_stores"][pc])
            return
        if re.search(r",[UY]", ins["operand"] or "") and pc not in self.spec["other_stores"]:
            self.unclassed.add(pc)
        if off is not None:
            wide = mnem in ("STD", "STU", "STY", "STX")
            for o in (off, off + 1) if wide else (off,):
                if o in DRAW_FIELDS:
                    point["writes"][pc] = ("picture", DRAW_FIELDS[o])
                    return
            if off in (1, 2, 4):
                point["writes"].setdefault(pc, ("picture", "position"))
        elif addr is not None and 0x4040 <= addr <= 0x4056:
            point["writes"][pc] = ("sound", f"${addr:04X}")

    def _walk(self, pc, point, regs, loaded):
        """Follow straight code from pc for `point`; regs: known register values {'A': v, 'B': v};
        loaded: the memory operand each register was read from."""
        regs = dict(regs)
        compared = None   # (left, right) known of the last flag-setting instruction
        source = None     # what the last flag-setting instruction tested
        loaded = dict(loaded)
        while pc in self.ins:
            key = (pc, point["pc"], point["how"], tuple(sorted(regs.items())), compared)
            if key in self._seen:
                return
            self._seen.add(key)
            ins = self.ins[pc]
            mnem, nxt, target = ins["mnem"], pc + ins["size"], ins["target"]
            short = mnem[1:] if mnem.startswith("LB") else mnem
            if pc in self.sites or ins["mnem"][:2] == "ST" or ins["mnem"] in ("CLR", "INC", "DEC"):
                self._note_write(point, pc, ins)
            if pc in self.branches:
                fall, taken = self.branches[pc]
                known = None
                if compared is not None and short in BRANCH_TESTS:
                    known = BRANCH_TESTS[short](*compared)
                for how, to in (("T", taken), ("F", fall)):
                    p = self._point(pc, how, [source] if source else [])
                    if known is None or known == (how == "T"):
                        p["possible"] = True
                        self._todo.append((to, p, regs, loaded))
                return
            flow = ins["flow"]
            if flow == "jump" or mnem in ("BRA", "LBRA", "JMP"):
                if target is not None:
                    pc = target
                    continue
                self._jump_table(pc)
                return
            if mnem in ("JSR", "BSR", "LBSR"):
                if target in YIELDS:
                    self._enter(nxt)
                    return
                if target is not None:
                    self._enter(target)
                regs, compared, source, loaded = {}, None, None, {}
                pc = nxt
                continue
            if mnem in ("RTS", "RTI") or (mnem == "PULS" and "PC" in (ins["operand"] or "")):
                return
            compared, source = self._step(ins, mnem, regs, loaded, compared, source)
            pc = nxt

    def _step(self, ins, mnem, regs, loaded, compared, source):
        reg = mnem[-1]
        if mnem in ("LDA", "LDB"):
            off, imm = _x_offset(ins), _imm(ins)
            regs.pop(reg, None)
            if off == KIND_OFFSET:
                regs[reg] = self.kind
            elif imm is not None:
                regs[reg] = imm
            loaded[reg] = ins["operand"]
            return ((regs[reg], 0) if reg in regs else None), ins["operand"]
        if mnem in ("CMPA", "CMPB", "TSTA", "TSTB"):
            imm = 0 if mnem.startswith("TST") else _imm(ins)
            what = loaded.get(reg, reg)
            if ins["operand"] and imm is None:
                what = f"{what} : {ins['operand']}"
            return ((regs[reg], imm) if reg in regs and imm is not None else None), what
        if mnem.startswith("ST") and len(mnem) == 3:
            return ((regs[reg], 0) if reg in regs else None), source
        if mnem in ("LEAX", "LEAY", "LEAU", "LEAS", "PSHS", "PULS", "PSHU", "PULU", "NOP", "TFR", "EXG"):
            if mnem in ("PULS", "PULU", "TFR", "EXG"):
                regs.clear()
            return compared, source
        if mnem.startswith("LD"):
            if reg == "D":
                regs.clear()
            return None, ins["operand"]
        if mnem.startswith("CMP"):
            return None, f"{loaded.get(reg, reg)} : {ins['operand']}"
        if mnem.startswith("BIT"):
            return None, f"{loaded.get(reg, reg)} & {ins['operand']}"
        touched = reg if reg in "AB" else None
        if touched:
            regs.pop(touched, None)
            return None, loaded.get(touched, touched)
        if reg == "D" or mnem in ("MUL", "SEX", "ABX"):
            regs.clear()
            return None, "D"
        return None, ins["operand"] or source

    def _jump_table(self, pc):
        """The one jump table of the actors: JMP [A,U] after LDU #table."""
        ins = self.ins[pc]
        prev = self.ins.get(pc - 3)
        if ins["operand"] != "[A,U]" or not prev or prev["mnem"] != "LDU" or _imm(prev) is None:
            return   # through the object's own pointer: listed as an entry
        base = _imm(prev)
        i = 0
        while base + 2 * i < min(self.rom.u16(base + 2 * k) for k in range(i + 1)):
            p = self._point(pc, f"#{i}", ["trampoline phase"])
            p["possible"] = True
            self._todo.append((self.rom.u16(base + 2 * i), p, {}, {}))
            i += 1


def outside_points(cmap, name):
    """Points inside the OUTSIDE ranges: {point: (pc, how, title)}."""
    out = {}
    for a, b, title in OUTSIDE.get(name, ()):
        for pc in cmap.branches:
            if a <= pc <= b:
                for how in "TF":
                    out[point_name(pc, how)] = (pc, how, title)
    return out
