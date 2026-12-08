#!/usr/bin/env python3
"""write-scan: list every memory write site in the Mappy maincpu code and check it against MAME.

State catalog plan, phase 2 (docs/state-catalog-plan.md, anchor B).

    python3 tools/write-scan.py              static list + write logs (MAME runs only when a log is missing)
    python3 tools/write-scan.py --refresh    re-run every MAME write and read log
    python3 tools/write-scan.py --no-mame    static list only, with the logs already in build/probe/writes/

How it works:

1. Static list. tools/rom-map.py rebuilds the code map; every instruction
   that writes memory is a write site: stores (ST*), read-modify-write on
   memory (CLR, INC, DEC, COM, NEG, ASL, ASR, LSR, ROL, ROR), PSHU, and the
   stack writes of PSHS, JSR, BSR, LBSR and SWI. The destination comes from
   the instruction where it can (extended; direct with DP=$20, the only value
   the code ever sets, at $A098; S-relative), else it stays "n,X"-style.
2. Write logs. tools/mame/probe.lua (watch mode) records every (PC, address)
   written to $0000-$5FFF and $8000 on runs of the masters `idle` and
   `coin-start`. There is no random play: sites that never run are reached
   later by reading the code and by purpose-written input scripts.
3. Two-way check. A PC that wrote during a run but is not a write site means
   phase 1 missed code (exit 1). Pushes made on interrupt entry are
   recognised by the stack address and the PC not being a write site. A
   direct-page site that wrote outside $20xx is also an error. Write sites
   never seen writing are listed: they need an input script or a reason.
   Counter 4 (phase 4) puts every site in one of four groups, from more
   runs: seen (masters and the input scripts in tests/masters/states, no
   RAM poke), seen with a RAM poke (every scene and poke that states.yaml
   cites in a verified_by), blocked (a hypothesis row whose reason needs a
   DIP change, a failing chip or the cocktail flip; left out of the
   denominator) and not seen. These logs live in coverage/ and are
   checked two ways as well.
4. Pre-sorting (provisional, for phase 3). Sites whose category follows from
   the destination alone are sorted by script: stack, temp (S-relative
   locals), sound ($4000-$43FF), system I/O (custom I/O, latch, watchdog),
   known system variables from knowledge/maps/ram.yaml, and bulk writes
   (auto-increment or PSHU) into work RAM. The rest are grouped by target
   variable for the AI: a ram.yaml entry, a video/sprite area, or a 16-byte
   block of unnamed RAM.
5. Context windows. For each site the script keeps the short piece of code
   that decides it: back from the site to the conditional branch (and the two
   instructions that set its flags) that leads into it, at most 16
   instructions. Phase 3 reads these windows, a group at a time. A routine
   here is code reached from an entry (vector, task, call or long-jump
   target, routine pointer, jump table) without a call, cut where a task
   resumes after a yield ($D08A, $D093, $A96B).
6. Readers (docs/reimpl-from-states-plan.md, phase 1 item 2). For each group,
   the instructions that read its addresses: statically (an extended or
   direct operand on one of them, or the same n,R field as a write of the
   group in the same routine) and from read logs of the masters (op r on
   the same ranges). Each reader is listed with the two instructions after
   it, which usually show the compare and branch that use the value.
7. Drafts (phase 1 item 3). Each site of a group gets a draft transition from
   its instruction pattern: CLR -> 0, INC -> n+1, DEC -> n-1, ST after LD #k
   or CLR of the same register -> k, else "?"; decided_at is the window's
   deciding branches and the compare before each. The drafts are measured
   against the transitions in states.yaml (matching `to`, overlapping
   `decided_at`).
8. Sub-phases (phase 2.0). Each site belongs to the sub-phase whose range in
   knowledge/maps/subphases.yaml holds its routine; a site in no range is a
   two-way check error. The report counts, per sub-phase, the sites left for
   the AI that states.yaml references.

Outputs (derived from ROM, outside Git), in build/probe/writes/:
  sites.json       every write site with destination, observed addresses,
                   category or group, routine and window
  report.md        counters 2-4 and the workload figures of phase 2
  groups/NAME.asm  the windows of one group, then its readers
  subphases/ID.asm the windows of one sub-phase (knowledge/maps/subphases.yaml)
  drafts.yaml      draft transitions per group
  RUN.tsv          write logs; RUN-reads.tsv read logs
  coverage/*.tsv   write logs of the other runs counter 4 counts

Exit status: 0 consistent; 1 a two-way check failed; 2 setup or usage error.
"""

import argparse
import hashlib
import importlib.util
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "build" / "probe" / "writes"
RAM_YAML = ROOT / "knowledge" / "maps" / "ram.yaml"
STATES = ROOT / "knowledge" / "maps" / "states.yaml"
SYMBOLS = ROOT / "knowledge" / "maps" / "symbols.yaml"
SUBPHASES = ROOT / "knowledge" / "maps" / "subphases.yaml"
MASTERS = ROOT / "tests" / "masters"


def _load(name, file):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


rom_map = _load("rom_map", "rom-map.py")

WATCH_RANGES = "0000:5FFF,8000:8000"
DP_VALUE = 0x20  # LDA #$20 / TFR A,DP at $A098; no other instruction sets DP
STACK_RANGE = (0x1000, 0x17FF)  # system stack (LDS #$1780) and task stacks below it
MASTER_RUNS = (("idle", 0, 6311), ("coin-start", 0, 2999))
# Counter 4 (phase 4) also counts these runs, each with its own write log under coverage/:
# - played runs: the masters below and every tests/masters/states/*.inputs (no RAM poke),
#   from frame 0 to the last input plus STATE_SCRIPT_TAIL, or later if states.yaml cites a later frame;
# - poke runs: every (scene, poke) cited in a verified_by of states.yaml, to its last cited frame
#   plus POKE_TAIL. Sites seen only here are counted apart ("seen with a RAM poke").
EXTRA_PLAY_RUNS = (("game-over", 0, 3899), ("name-entry", 0, 15299))
STATE_SCRIPT_TAIL = 1500
POKE_TAIL = 60
# A hypothesis row whose unverified_because matches this cannot run under the owner's rules
# (no DIP change, no failing chip; the cocktail flip needs a DIP). Its sites are left out of
# counter 4's denominator.
BLOCKED_RE = re.compile(r"\bDIP (change|SW)|failing chip|cocktail", re.I)
WINDOW_MAX = 16
YIELDS = (0xD08A, 0xD093, 0xA96B)  # coroutine yield, sleep, sleep with coin check (knowledge/flow/scheduler-and-attract-mode.md)

RMW = {"CLR", "INC", "DEC", "COM", "NEG", "ASL", "ASR", "LSR", "ROL", "ROR"}
STORE_RE = re.compile(r"^ST([ABDXYUS])$")
CALLS = {"JSR", "BSR", "LBSR"}
SWIS = {"SWI", "SWI2", "SWI3"}
COMPARES_RE = re.compile(r"^(CMP[ABDXYUS]|TST[AB]?|BIT[AB])$")

# Address areas that sort a site without reading code. (first, last, category, reason)
AREA_CATEGORIES = (
    (0x4000, 0x43FF, "sound", "shared sound RAM / sound registers"),
    (0x4800, 0x481F, "system", "custom I/O chips"),
    (0x5000, 0x500F, "system", "control latch"),
    (0x8000, 0x8000, "system", "watchdog"),
)
# Output areas: written for the picture; phase 3 links each to a draw rule (anchor E).
OUTPUT_AREAS = (
    (0x0000, 0x07FF, "video.tiles"),
    (0x0800, 0x0FFF, "video.attrs"),
    (0x1100, 0x127F, "sprite.shadow"),
    (0x1780, 0x17FF, "sprite.hw1"),
    (0x1F80, 0x1FFF, "sprite.hw2"),
    (0x2780, 0x27FF, "sprite.hw3"),
    (0x3800, 0x3FFF, "video.scroll"),
)
# ram.yaml names that are system bookkeeping (no game or draw meaning).
SYSTEM_NAMES = re.compile(
    r"^(dip_.*|io[01]_.*|vblank_.*|sleep_resume_pc|prng_lfsr|task0_director_pc|task_enable_flags|"
    r"uptime_.*|play_seconds_bcd|play_frame_div60|demo_input_timer|demo_input_ptr)$")


class ScanError(Exception):
    pass


# ---------------------------------------------------------------------------
# Static write sites
# ---------------------------------------------------------------------------

def write_kind(ins):
    """None, or (kind, bytes) for an instruction that writes memory."""
    mnem, mode = ins["mnem"], ins["mode"]
    m = STORE_RE.match(mnem)
    if m:
        return "store", (1 if m.group(1) in "AB" else 2)
    if mnem in RMW and mode in ("dir", "idx", "ext"):
        return "rmw", 1
    if mnem == "PSHU":
        return "pshu", None
    if mnem == "PSHS":
        return "stack", None
    if mnem in CALLS or mnem in SWIS:
        return "stack", None
    return None


def static_dest(ins):
    """(dest_text, absolute address or None, index register or None)."""
    mode = ins["mode"]
    if ins["mnem"] == "PSHS" or ins["mnem"] in CALLS or ins["mnem"] in SWIS:
        return "-,S", None, "S"
    if ins["mnem"] == "PSHU":
        return "-,U", None, "U"
    if mode == "ext":
        return f"${ins['ref']:04X}", ins["ref"], None
    if mode == "dir":
        addr = (DP_VALUE << 8) | ins["dir"]
        return f"${addr:04X}", addr, None
    if mode == "idx":
        info = ins["idx"]
        if info["kind"] == "ext" and info["indirect"]:
            return ins["operand"], None, None
        return ins["operand"], None, info["reg"]
    return ins["operand"], None, None


def is_bulk(ins):
    info = ins.get("idx")
    return ins["mnem"] == "PSHU" or bool(info and info["kind"] in ("postinc", "predec"))


# ---------------------------------------------------------------------------
# Routines and windows
# ---------------------------------------------------------------------------

def successors(romap, pc):
    """Intra-routine successors of pc (calls continue after the call)."""
    ins = romap.ins[pc]
    nxt = pc + ins["size"]
    flow = ins["flow"]
    out = []
    if flow in (None, "call", "never", "branch", "swi"):
        if nxt in romap.ins:
            out.append(nxt)
    if flow in ("branch", "jump") and ins["target"] is not None and ins["target"] in romap.ins:
        out.append(ins["target"])
    if pc in romap.jump_table_pcs():
        out.extend(t for t in romap.jump_table_targets(pc) if t in romap.ins)
    return out


def routine_entries(romap):
    entries = set(pc for pc, _ in romap.entries)
    entries.update(t for t, _ in romap.routine_pointer_stores())
    for pc, ins in romap.ins.items():
        if ins["flow"] == "call" and ins["target"] is not None:
            entries.add(ins["target"])
        # Long jumps (JMP extended, LBRA) go to another routine: tail calls and
        # the coroutine hand-offs of the task code.
        if ins["flow"] == "jump" and ins["target"] is not None and ins["mnem"] in ("JMP", "LBRA"):
            entries.add(ins["target"])
        if pc in romap.jump_table_pcs():
            entries.update(romap.jump_table_targets(pc))
        # A task resumes after a yield or sleep on a later frame: start a new section there.
        if ins["flow"] == "call" and ins["target"] in YIELDS:
            entries.add(pc + ins["size"])
    return sorted(e for e in entries if e in romap.ins)


def assign_routines(romap):
    """pc -> routine entry: first routine (in address order) that reaches pc without a call."""
    entries = routine_entries(romap)
    entry_set = set(entries)
    owner = {}
    for e in entries:
        stack = [e]
        while stack:
            pc = stack.pop()
            if pc in owner:
                continue
            owner[pc] = e
            for s in successors(romap, pc):
                if s not in owner and (s not in entry_set or s == e):
                    stack.append(s)
    for pc in romap.ins:  # anything left (only reached through another entry's tail)
        owner.setdefault(pc, pc)
    return owner


def build_preds(romap, owner):
    preds = defaultdict(list)
    for pc in romap.ins:
        for s in successors(romap, pc):
            if owner.get(s) == owner.get(pc):
                preds[s].append(pc)
    return preds


def linear_prev(romap, pc, back):
    out = []
    cur = pc
    for _ in range(back):
        prev = None
        for d in range(1, 6):
            p = cur - d
            if p in romap.ins and p + romap.ins[p]["size"] == cur:
                prev = p
                break
        if prev is None:
            break
        out.append(prev)
        cur = prev
    return out


def window(romap, preds, site):
    """The instructions that decide whether `site` runs: back to the deciding branch."""
    lines = {site}
    deciders = []
    cur = site
    seen = {site}
    for _ in range(WINDOW_MAX):
        ps = preds.get(cur, [])
        if not ps:
            break
        if len(ps) == 1 and romap.ins[ps[0]]["flow"] in (None, "call", "never", "jump"):
            p = ps[0]
            if p in seen:
                break
            seen.add(p)
            lines.add(p)
            cur = p
            continue
        for p in ps:
            lines.add(p)
            if romap.ins[p]["flow"] == "branch":
                deciders.append(p)
                lines.update(linear_prev(romap, p, 2))
        break
    return sorted(lines), deciders


# ---------------------------------------------------------------------------
# Readers and drafts (docs/reimpl-from-states-plan.md, phase 1 items 2-3)
# ---------------------------------------------------------------------------

def reads_memory(ins):
    """True for an instruction that reads a data operand from memory and writes none."""
    if write_kind(ins) is not None or ins["mode"] not in ("dir", "ext", "idx"):
        return False
    return not ins["mnem"].startswith("LEA") and ins["mnem"] not in ("JMP", "JSR")


def field_of(ins):
    """(reg, const offset) of an indexed operand, else None."""
    info = ins.get("idx")
    if info and info["kind"] == "const" and not info["indirect"]:
        return info["reg"], info["offset"]
    return None


def group_readers(romap, owner, members, read_logs):
    """{pc: {"addrs": set, "how": set}} for reads of the group's addresses or fields."""
    addrs = {a for s in members for a in s["targets"]}
    fields = defaultdict(set)  # routine -> {(reg, offset)} written there
    for s in members:
        f = field_of(romap.ins[s["pc"]])
        if f is not None:
            fields[s["routine"]].add(f)
    out = defaultdict(lambda: {"addrs": set(), "how": set()})
    for pc, ins in romap.ins.items():
        if not reads_memory(ins):
            continue
        _dest, addr, _reg = static_dest(ins)
        if addr is not None and addr in addrs:
            out[pc]["addrs"].add(addr)
            out[pc]["how"].add("static address")
        f = field_of(ins)
        if f is not None and f in fields.get(owner.get(pc, pc), ()):
            out[pc]["how"].add("same field as a write in the routine")
    for run, log in read_logs.items():
        for (pc, addr), _v in log.items():
            if addr in addrs and pc in romap.ins and write_kind(romap.ins[pc]) is None:
                out[pc]["addrs"].add(addr)
                out[pc]["how"].add(f"seen in {run}")
    return out


REG_OF_STORE = {"STA": "A", "STB": "B", "STD": "D", "STX": "X", "STY": "Y", "STU": "U", "STS": "S"}


def draft_value(romap, site):
    """The value a write site stores, from the instruction pattern: 0, n+1, n-1, a constant, or '?'."""
    ins = romap.ins[site["pc"]]
    m = ins["mnem"]
    if m == "CLR":
        return 0
    if m == "INC":
        return "n+1"
    if m == "DEC":
        return "n-1"
    reg = REG_OF_STORE.get(m)
    if reg is None:
        return "?"
    for p in linear_prev(romap, site["pc"], 4):
        pi = romap.ins[p]
        if pi["flow"] is not None:
            break
        if pi["mnem"] == f"LD{reg}" and pi["mode"] in ("imm8", "imm16"):
            return pi["imm16"] if pi.get("imm16") is not None else int(pi["operand"].lstrip("#$"), 16)
        if pi["mnem"] == f"CLR{reg}":
            return 0
        if modifies(pi, reg):
            return "?"
    return "?"


def modifies(ins, reg):
    """Whether ins (not a branch) may change register reg (A, B, D, X, Y, U or S)."""
    m, operand = ins["mnem"], ins["operand"]
    names = {"D": "ABD", "A": "AD", "B": "BD"}.get(reg, reg)  # register names whose change touches reg
    if m.startswith("PUL"):
        return True
    if m == "TFR":
        return operand.split(",")[-1] in names
    if m == "EXG":
        return any(r in names for r in operand.split(","))
    if m in ("MUL", "SEX"):
        return reg in "ABD"
    if m == "ABX":
        return reg == "X"
    if m.startswith(("ST", "CMP", "TST", "BIT", "PSH")):
        return False
    if m.startswith("LEA"):
        return m[3:] == reg
    return m[-1] in names  # LDA, ADDB, INCA, LDX, ...


def draft_row(romap, site):
    decided = []
    cond = []
    for d in site["deciders"]:
        prev = linear_prev(romap, d, 1)
        if prev and COMPARES_RE.match(romap.ins[prev[0]]["mnem"]):
            decided.append(prev[0])
            cond.append(f"{rom_map.text_of(romap.ins[prev[0]])} / {rom_map.text_of(romap.ins[d])}")
        else:
            cond.append(rom_map.text_of(romap.ins[d]))
        decided.append(d)
    return {"pc": fmt_pc(site["pc"]), "text": site["text"], "dest": site["dest"],
            "observed": [fmt_pc(a) for a in sorted(site["observed"])][:8],
            "to": draft_value(romap, site), "decided_at": [fmt_pc(p) for p in decided], "condition": cond}


def compare_drafts(drafts):
    """Measure drafts against the transitions in states.yaml: (to matches, decided_at overlaps, rows)."""
    by_pc = {d["pc"]: d for rows in drafts.values() for d in rows}
    data = yaml.safe_load(STATES.read_text()) or {}
    rows = to_ok = dec_ok = 0
    for var in data.get("variables") or []:
        for tr in var.get("transitions") or []:
            for w in tr.get("writer_pcs") or []:
                d = by_pc.get(w)
                if d is None:
                    continue
                rows += 1
                to, frm = tr.get("to"), tr.get("from")
                if d["to"] == to or (d["to"] == "n+1" and isinstance(frm, int) and to == frm + 1) \
                        or (d["to"] == "?" and not isinstance(to, int) and to not in ("n+1", "n-1")):
                    to_ok += 1
                table_dec = set(tr.get("decided_at") or [])
                if (not table_dec and not d["decided_at"]) or table_dec & set(d["decided_at"]):
                    dec_ok += 1
    return to_ok, dec_ok, rows


# ---------------------------------------------------------------------------
# Write logs
# ---------------------------------------------------------------------------

def runs():
    return list(MASTER_RUNS)


def ensure_log(out_dir, name, a, b, refresh, no_mame, op="w", poke="", path=None):
    if path is None:
        path = out_dir / (f"{name}.tsv" if op == "w" else f"{name}-reads.tsv")
    if path.exists() and not refresh:
        return path
    if no_mame:
        return None
    probe = _load("rom_probe", "rom-probe.py")
    env = {"PROBE_MODE": "watch", "PROBE_CPU": "maincpu", "PROBE_WATCH_OP": op,
           "PROBE_RANGES": WATCH_RANGES, "PROBE_FROM": a, "PROBE_TO": b,
           "PROBE_MAX_EVENTS": 0, "PROBE_OUT": str(path.resolve()), "PROBE_VERIFY_RASTER": "",
           "PROBE_VERIFY_FRAME": b, "PROBE_POKE": poke}
    inputs = MASTERS / f"{name}.inputs"
    env["PROBE_INPUT"] = str(inputs.resolve()) if inputs.exists() else ""
    path.parent.mkdir(parents=True, exist_ok=True)
    print(f"  running MAME ({'writes' if op == 'w' else 'reads'}): {name} frames {a}-{b}"
          f"{' poke ' + poke if poke else ''} ...", flush=True)
    try:
        probe.run_mame_probe(env, timeout=3600)
    except probe.ProbeError as exc:
        raise ScanError(str(exc)) from exc
    return path


def scene_name(scene):
    """'tests/masters/states/x.inputs' and 'states/x' both name the scene 'states/x'."""
    scene = str(scene).strip()
    if scene.startswith("tests/masters/"):
        scene = scene[len("tests/masters/"):]
    return scene[:-len(".inputs")] if scene.endswith(".inputs") else scene


def cited_runs():
    """{(scene, poke): last cited frame} from every verified_by entry of states.yaml."""
    data = yaml.safe_load(STATES.read_text()) or {}
    out = {}

    def walk(o):
        if isinstance(o, dict):
            if "scene" in o and "frames" in o:
                frames = [int(x) for x in re.findall(r"\d+", str(o["frames"]))]
                key = (scene_name(o["scene"]), str(o.get("poke") or ""))
                if frames:
                    out[key] = max(out.get(key, 0), max(frames))
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)
    walk(data)
    return out


def last_input_frame(path):
    last = 0
    for line in path.read_text().splitlines():
        parts = line.split("#", 1)[0].split()
        if parts and parts[0].isdigit():
            last = max(last, int(parts[0]))
    return last


def coverage_runs():
    """[(kind, scene, poke, first, last)] for counter 4 besides MASTER_RUNS; kind 'play' or 'poke'."""
    cited = cited_runs()
    plays = {name: (a, b) for name, a, b in EXTRA_PLAY_RUNS}
    for path in sorted((MASTERS / "states").glob("*.inputs")):
        name = f"states/{path.stem}"
        plays[name] = (0, last_input_frame(path) + STATE_SCRIPT_TAIL)
    master_names = {name for name, _a, _b in MASTER_RUNS}
    out = []
    for (scene, poke), frame in sorted(cited.items()):
        if poke:
            out.append(("poke", scene, poke, 0, frame + POKE_TAIL))
        elif scene not in master_names:
            a, b = plays.get(scene, (0, 0))
            plays[scene] = (a, max(b, frame + POKE_TAIL))
    out += [("play", name, "", a, b) for name, (a, b) in sorted(plays.items())]
    return out


def coverage_log_path(out_dir, kind, scene, poke, a, b):
    # The frame range is part of the name: a citation further on runs the log again
    # instead of reusing a shorter one.
    safe = scene.replace("/", "_") + f"_{a}-{b}"
    if poke:
        safe += "_" + hashlib.sha1(f"{scene}|{poke}".encode()).hexdigest()[:10]
    return out_dir / "coverage" / f"{safe}.tsv"


def hypothesis_reasons():
    """{pc: unverified_because} of every hypothesis row in states.yaml."""
    data = yaml.safe_load(STATES.read_text()) or {}
    out = {}
    for var in data.get("variables") or []:
        for tr in var.get("transitions") or []:
            for p in tr.get("writer_pcs") or []:
                if tr.get("unverified_because"):
                    out[int(p[1:], 16)] = tr["unverified_because"]
    for rule in data.get("draw_rules") or []:
        for p in rule.get("writer_pcs") or []:
            if rule.get("unverified_because"):
                out[int(p[1:], 16)] = rule["unverified_because"]
    for site in data.get("write_sites") or []:
        for p in [site["pc"]] if "pc" in site else site.get("pcs") or []:
            if site.get("unverified_because"):
                out[int(p[1:], 16)] = site["unverified_because"]
    return out


def read_log(path):
    """{(pc, addr): (count, first_frame, last_frame)}"""
    out = {}
    for line in path.read_text().splitlines():
        parts = line.split("\t")
        if parts[0] != "S":
            continue
        _, _op, pc_s, addr_s, cnt, f0, f1 = parts[:7]
        out[(int(pc_s, 16), int(addr_s, 16))] = (int(cnt), int(f0), int(f1))
    return out


# ---------------------------------------------------------------------------
# Sorting
# ---------------------------------------------------------------------------

def load_ram_entries():
    entries = []
    for e in (yaml.safe_load(RAM_YAML.read_text()) or {}).get("entries", []):
        if e.get("cpu") == "maincpu":
            a = int(e["address"][1:], 16)
            entries.append((a, a + int(e["size"]) - 1, e["name"]))
    return entries


def ram_name(entries, addr):
    best = None
    for a, b, name in entries:
        if a <= addr <= b and (best is None or b - a < best[1] - best[0]):
            best = (a, b, name)
    return best[2] if best else None


def area_of(addr):
    for a, b, cat, why in AREA_CATEGORIES:
        if a <= addr <= b:
            return cat, why
    return None


def output_of(addr):
    for a, b, name in OUTPUT_AREAS:
        if a <= addr <= b:
            return name
    return None


def sort_site(site, entries):
    """Set site['category'] (script-sorted) or site['group'] (for the AI)."""
    targets = site["targets"]
    if site["kind"] == "stack":
        return "stack", "pushes return addresses or registers on the system stack"
    if site["reg"] == "S" and site["kind"] != "pshu":
        return "temp", "S-relative local on the stack"
    if targets:
        areas = {area_of(t) for t in targets}
        if len(areas) == 1 and None not in areas:
            cat, why = areas.pop()
            return cat, why
        names = {ram_name(entries, t) for t in targets}
        if len(names) == 1 and None not in names:
            name = next(iter(names))
            if SYSTEM_NAMES.match(name):
                return "system", f"known system variable {name} (ram.yaml)"
        if site["bulk"] and all(0x1000 <= t <= 0x27FF and not output_of(t) for t in targets):
            return "init", "bulk write (auto-increment or PSHU) into work RAM"
        if site["bulk"] and len({output_of(t) or ram_name(entries, t) for t in targets}) > 3:
            return "init", "bulk write across many areas (memory test or clear)"
    return None, None


def group_of(site, entries):
    targets = site["targets"]
    if not targets:
        return f"unknown-target ({site['dest']}, not seen running)"
    outs = {output_of(t) for t in targets}
    if len(outs) == 1 and None not in outs:
        return outs.pop()
    names = {ram_name(entries, t) for t in targets}
    if len(names) == 1 and None not in names:
        return names.pop()
    blocks = {t & 0xFFF0 for t in targets}
    if len(blocks) == 1:
        return f"ram ${min(blocks):04X}-${min(blocks) + 15:04X}"
    lo, hi = min(targets), max(targets)
    named = sorted(n for n in names if n)
    if named and len(named) <= 3:
        return "mixed " + "+".join(named) + (" +unnamed" if None in names else "")
    if named:
        return f"mixed {len(named)} areas ${lo:04X}-${hi:04X}"
    return f"ram ${lo & 0xFFF0:04X}-${hi | 0xF:04X} (wide)"


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def referenced_pcs():
    data = yaml.safe_load(STATES.read_text()) or {}
    pcs = set()
    for var in data.get("variables") or []:
        for tr in var.get("transitions") or []:
            pcs.update(int(p[1:], 16) for p in tr.get("writer_pcs") or [])
    for rule in data.get("draw_rules") or []:
        pcs.update(int(p[1:], 16) for p in rule.get("writer_pcs") or [])
    for site in data.get("write_sites") or []:
        for pc in [site["pc"]] if "pc" in site else site.get("pcs") or []:
            pcs.add(int(pc[1:], 16))
    return pcs


def load_subphases():
    """([(id, title)], [(lo, hi, id)]) from knowledge/maps/subphases.yaml, or ([], []) when absent."""
    if not SUBPHASES.exists():
        return [], []
    data = yaml.safe_load(SUBPHASES.read_text()) or {}
    subs = [(s["id"], s["title"]) for s in data.get("subphases") or []]
    ranges = [(int(r["from"][1:], 16), int(r["to"][1:], 16), r["subphase"]) for r in data.get("ranges") or []]
    return subs, ranges


def subphase_of(ranges, routine):
    for lo, hi, sp in ranges:
        if lo <= routine <= hi:
            return sp
    return None


def load_symbols():
    data = yaml.safe_load(SYMBOLS.read_text()) or {}
    out = {}
    for e in data.get("entries") or data.get("symbols") or []:
        try:
            out[int(str(e["address"])[1:], 16)] = e["name"]
        except (KeyError, ValueError, TypeError):
            continue
    return out


def ram_meaning_counter(entries):
    covered = set()
    for a, b, _ in entries:
        covered.update(x for x in range(a, b + 1) if 0x1000 <= x <= 0x27FF)
    return len(covered), 0x2800 - 0x1000


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--refresh", action="store_true", help="re-run every MAME write log")
    parser.add_argument("--no-mame", action="store_true", help="never run MAME; use the logs that exist")
    parser.add_argument("--out-dir", type=Path, default=OUT_DIR)
    args = parser.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)

    try:
        rom = rom_map.load_rom(rom_map.ROM_ZIP)
        romap = rom_map.RomMap(rom, rom_map.load_hints(rom_map.HINTS))
        romap.build({})
        logs = {}
        read_logs = {}
        for name, a, b in runs():
            path = ensure_log(args.out_dir, name, a, b, args.refresh, args.no_mame)
            if path is not None:
                logs[name] = read_log(path)
            path = ensure_log(args.out_dir, name, a, b, args.refresh, args.no_mame, op="r")
            if path is not None:
                read_logs[name] = read_log(path)
        cov_logs = []  # (kind, label, log) for counter 4
        cov_missing = []
        for kind, scene, poke, a, b in coverage_runs():
            label = scene + (f" poke {poke}" if poke else "")
            path = ensure_log(args.out_dir, scene, a, b, args.refresh, args.no_mame, poke=poke,
                              path=coverage_log_path(args.out_dir, kind, scene, poke, a, b))
            if path is None:
                cov_missing.append(label)
                continue
            cov_logs.append((kind, label, read_log(path)))
    except (ScanError, rom_map.MapError, OSError, yaml.YAMLError, KeyError, ValueError) as exc:
        print(f"write-scan: {exc}", file=sys.stderr)
        return 2

    entries = load_ram_entries()
    symbols = load_symbols()
    owner = assign_routines(romap)
    preds = build_preds(romap, owner)

    # Static sites.
    sites = {}
    for pc, ins in sorted(romap.ins.items()):
        wk = write_kind(ins)
        if wk is None:
            continue
        dest, addr, reg = static_dest(ins)
        sites[pc] = {"pc": pc, "text": rom_map.text_of(ins), "kind": wk[0], "bytes": wk[1], "dest": dest,
                     "static_addr": addr, "reg": reg, "bulk": is_bulk(ins), "observed": set(),
                     "runs": set(), "first": None}
    compares = [pc for pc, ins in romap.ins.items() if COMPARES_RE.match(ins["mnem"])]
    cond_branches = [pc for pc, ins in romap.ins.items() if ins["flow"] == "branch"]

    # Logs: two-way check.
    errors = []
    irq_pushes = Counter()
    for run, log in logs.items():
        for (pc, addr), (cnt, f0, _f1) in log.items():
            site = sites.get(pc)
            if site is not None and site["kind"] != "stack":
                site["observed"].add(addr)
                site["runs"].add(run)
                if site["first"] is None or (run, f0) < site["first"]:
                    site["first"] = (run, f0)
                continue
            if site is not None:  # stack site
                site["runs"].add(run)
                if site["first"] is None:
                    site["first"] = (run, f0)
                continue
            if STACK_RANGE[0] <= addr <= STACK_RANGE[1] and pc in romap.ins:
                irq_pushes[pc] += cnt  # interrupt entry pushes registers while pc is the interrupted one
                continue
            where = "not code" if pc not in romap.ins else f"not a write site ({rom_map.text_of(romap.ins[pc])})"
            errors.append(f"${pc:04X} wrote ${addr:04X} in {run} at frame {f0}: {where}")
    for _kind, label, log in cov_logs:
        for (pc, addr), (_cnt, f0, _f1) in log.items():
            if pc in sites or (STACK_RANGE[0] <= addr <= STACK_RANGE[1] and pc in romap.ins):
                continue
            where = "not code" if pc not in romap.ins else f"not a write site ({rom_map.text_of(romap.ins[pc])})"
            errors.append(f"${pc:04X} wrote ${addr:04X} in {label} at frame {f0}: {where}")

    # Counter 4: seen (played) > seen with a RAM poke > blocked by the owner's rules > not seen.
    reasons = hypothesis_reasons()
    cov_pcs = [(kind, label, {pc for pc, _ in log}) for kind, label, log in cov_logs]
    for pc, site in sites.items():
        plays = sorted(label for kind, label, pcs in cov_pcs if kind == "play" and pc in pcs)
        pokes = sorted(label for kind, label, pcs in cov_pcs if kind == "poke" and pc in pcs)
        if site["runs"] or plays:
            site["coverage"] = "seen"
        elif pokes:
            site["coverage"] = "poke"
        elif BLOCKED_RE.search(reasons.get(pc, "")):
            site["coverage"] = "blocked"
        else:
            site["coverage"] = "unseen"
        site["coverage_runs"] = sorted(site["runs"]) + plays + pokes
        site["blocked_because"] = reasons.get(pc) if site["coverage"] == "blocked" else None
    for site in sites.values():
        if site["static_addr"] is not None and site["observed"]:
            span = site["bytes"] or 1
            bad = [a for a in site["observed"] if not site["static_addr"] <= a < site["static_addr"] + span]
            if bad:
                errors.append(f"${site['pc']:04X} {site['text']}: static ${site['static_addr']:04X} "
                              f"but wrote {', '.join(f'${a:04X}' for a in sorted(bad)[:4])}")

    # Sorting and windows.
    for site in sites.values():
        site["targets"] = ([site["static_addr"] + i for i in range(site["bytes"] or 1)]
                           if site["static_addr"] is not None else sorted(site["observed"]))
        cat, why = sort_site(site, entries)
        site["category"], site["reason"] = cat, why
        site["group"] = None if cat else group_of(site, entries)
        site["routine"] = owner.get(site["pc"], site["pc"])
        site["window"], site["deciders"] = window(romap, preds, site["pc"])
    subphases, sp_ranges = load_subphases()
    for site in sites.values():
        site["subphase"] = subphase_of(sp_ranges, site["routine"])
        if sp_ranges and site["subphase"] is None:
            errors.append(f"${site['pc']:04X}: routine ${site['routine']:04X} is in no range of subphases.yaml")

    referenced = referenced_pcs()
    write_outputs(args.out_dir, romap, sites, symbols, logs, irq_pushes, errors, compares,
                  cond_branches, referenced, entries, owner, read_logs, subphases, cov_logs, cov_missing)
    return 1 if errors else 0


def fmt_pc(pc):
    return f"${pc:04X}"


def write_outputs(out_dir, romap, sites, symbols, logs, irq_pushes, errors, compares, cond_branches,
                  referenced, entries, owner, read_logs, subphases, cov_logs=(), cov_missing=()):
    total = len(sites)
    cov = Counter(s.get("coverage", "unseen") for s in sites.values())
    reachable = total - cov["blocked"]
    c4_done = cov["seen"] + cov["poke"]
    c4_line = (f"{c4_done}/{reachable} = {100.0 * c4_done / max(reachable, 1):.1f}% "
               f"(seen {cov['seen']} + seen with a RAM poke {cov['poke']}; not seen {cov['unseen']}; "
               f"left out, blocked by the rules: {cov['blocked']})")
    data_sites = [s for s in sites.values() if s["kind"] != "stack"]
    stack_sites = total - len(data_sites)
    seen = [s for s in sites.values() if s["runs"]]
    auto = Counter(s["category"] for s in sites.values() if s["category"])
    ai_sites = [s for s in sites.values() if not s["category"]]
    groups = defaultdict(list)
    for s in ai_sites:
        groups[s["group"]].append(s)
    ai_routines = defaultdict(set)
    for s in ai_sites:
        ai_routines[s["routine"]].update(s["window"])
    window_lines = sum(len(v) for v in ai_routines.values())
    ai_compares = {pc for s in ai_sites for pc in s["window"] if COMPARES_RE.match(romap.ins[pc]["mnem"])}
    ram_cov, ram_total = ram_meaning_counter(entries)
    ref_count = sum(1 for pc in sites if pc in referenced)

    def name_of(pc):
        return f" {symbols[pc]}" if pc in symbols else ""

    # sites.json
    doc = []
    for s in sorted(sites.values(), key=lambda s: s["pc"]):
        doc.append({
            "pc": fmt_pc(s["pc"]), "text": s["text"], "kind": s["kind"], "dest": s["dest"],
            "observed": [fmt_pc(a) for a in sorted(s["observed"])][:64],
            "observed_count": len(s["observed"]), "runs": sorted(s["runs"]),
            "first_seen": None if s["first"] is None else {"run": s["first"][0], "frame": s["first"][1]},
            "category": s["category"], "reason": s["reason"], "group": s["group"],
            "routine": fmt_pc(s["routine"]) + name_of(s["routine"]),
            "window": [fmt_pc(p) for p in s["window"]], "deciders": [fmt_pc(p) for p in s["deciders"]],
            "referenced_in_states": s["pc"] in referenced,
            "subphase": s["subphase"],
            "coverage": s.get("coverage"), "coverage_runs": s.get("coverage_runs", [])[:8],
            "blocked_because": s.get("blocked_because"),
        })
    (out_dir / "sites.json").write_text(json.dumps(doc, indent=1) + "\n")

    # groups/*.asm
    gdir = out_dir / "groups"
    gdir.mkdir(exist_ok=True)
    reader_count = {}
    drafts = {}
    for old in gdir.glob("*.asm"):
        old.unlink()
    for g, members in groups.items():
        fname = re.sub(r"[^A-Za-z0-9_.+-]+", "_", g).strip("_") + ".asm"
        lines = [f"; group {g}: {len(members)} write sites", ""]
        by_routine = defaultdict(list)
        for s in members:
            by_routine[s["routine"]].append(s)
        for r, ss in sorted(by_routine.items()):
            lines.append(f"; --- routine {fmt_pc(r)}{name_of(r)} ---")
            pcs = sorted({p for s in ss for p in s["window"]})
            marks = {s["pc"] for s in ss}
            prev_end = None
            for p in pcs:
                ins = romap.ins[p]
                if prev_end is not None and p != prev_end:
                    lines.append("        ...")
                tag = ""
                if p in marks:
                    s = sites[p]
                    obs = ", ".join(fmt_pc(a) for a in sorted(s["observed"])[:6])
                    more = f" +{len(s['observed']) - 6}" if len(s["observed"]) > 6 else ""
                    tag = f"  ; WRITE -> {obs or 'not seen'}{more}"
                lines.append(f"{p:04X}: {rom_map.text_of(ins):<26}{tag}")
                prev_end = p + ins["size"]
            lines.append("")
        readers = group_readers(romap, owner, members, read_logs)
        reader_count[g] = len(readers)
        lines.append(f"; --- readers: {len(readers)} instructions read this group's addresses or fields ---")
        for p in sorted(readers):
            info = readers[p]
            r_owner = owner.get(p, p)
            obs = ", ".join(fmt_pc(a) for a in sorted(info["addrs"])[:4])
            lines.append(f"{p:04X}: {rom_map.text_of(romap.ins[p]):<26}; READ <- {obs or '?'} "
                         f"({'; '.join(sorted(info['how']))}) in {fmt_pc(r_owner)}{name_of(r_owner)}")
            cur = p + romap.ins[p]["size"]
            for _ in range(2):  # how the value is used
                if cur not in romap.ins:
                    break
                lines.append(f"{cur:04X}:   {rom_map.text_of(romap.ins[cur])}")
                cur += romap.ins[cur]["size"]
        lines.append("")
        (gdir / fname).write_text("\n".join(lines) + "\n")
        drafts[g] = [draft_row(romap, s) for s in sorted(members, key=lambda s: s["pc"])]
    (out_dir / "drafts.yaml").write_text(
        "# Drafts of transitions from instruction patterns (tools/write-scan.py); the AI checks and names them.\n"
        + yaml.safe_dump({"groups": drafts}, sort_keys=False, width=200))
    to_ok, dec_ok, draft_rows = compare_drafts(drafts)

    # report.md
    r = []
    r.append("# write-scan report (state catalog plan, phase 2)\n")
    r.append("Generated by tools/write-scan.py. Derived from ROM; not in Git.\n")
    r.append("## Runs\n")
    for run, log in logs.items():
        pcs = {pc for pc, _ in log}
        r.append(f"- {run}: {len(log)} (PC, address) pairs from {len(pcs)} PCs")
    r.append(f"- interrupt-entry pushes (PC is the interrupted instruction): {sum(irq_pushes.values())} writes "
             f"at {len(irq_pushes)} PCs\n")
    r.append("## Two-way check\n")
    r.append(f"- PCs that wrote but are not write sites: {len(errors)}")
    for e in errors[:40]:
        r.append(f"  - {e}")
    r.append("")
    r.append("## Workload figures\n")
    r.append(f"1. Write sites: {total} ({len(data_sites)} data writes, {stack_sites} stack pushes/calls); "
             f"compare instructions (CMP/TST/BIT): {len(compares)}; conditional branches: {len(cond_branches)}")
    r.append(f"2. Sorted by script (provisional): {sum(auto.values())} — "
             + ", ".join(f"{k} {v}" for k, v in auto.most_common()))
    r.append(f"3. Left for the AI: {len(ai_sites)} sites in {len(groups)} groups")
    r.append(f"4. Routines to read: {len(ai_routines)}; lines in the windows: {window_lines} "
             f"(compares inside them: {len(ai_compares)})")
    r.append(f"5. Write sites seen running: {len(seen)}/{total}; never seen: {total - len(seen)} "
             f"(data writes never seen: {sum(1 for s in data_sites if not s['runs'])})\n")
    r.append("## Counters\n")
    r.append(f"- Counter 2 (write sites referenced in states.yaml): {ref_count}/{total} = {100.0 * ref_count / total:.1f}%")
    r.append(f"- Counter 3 (work RAM $1000-$27FF bytes with a ram.yaml entry): {ram_cov}/{ram_total} = "
             f"{100.0 * ram_cov / ram_total:.1f}%")
    r.append(f"- Counter 4 (write sites seen running on MAME, of those the rules allow): {c4_line}")
    r.append(f"  - masters idle and coin-start alone: {len(seen)}/{total} = {100.0 * len(seen) / total:.1f}%")
    if cov_missing:
        r.append(f"  - INCOMPLETE: {len(cov_missing)} coverage logs missing (--no-mame): "
                 + ", ".join(cov_missing[:6]) + (" ..." if len(cov_missing) > 6 else ""))
    r.append("")
    r.append("## Counter 4 runs\n")
    for kind, label, log in cov_logs:
        r.append(f"- {kind}: {label}: {len({pc for pc, _ in log})} PCs")
    r.append("")
    r.append("## Drafts\n")
    r.append(f"- drafts.yaml: {sum(len(v) for v in drafts.values())} rows from instruction patterns")
    r.append(f"- Against states.yaml transitions (writer PCs with a draft): `to` matches {to_ok}/{draft_rows}, "
             f"`decided_at` overlaps {dec_ok}/{draft_rows}")
    r.append(f"- Read logs: " + (", ".join(f"{k} {len(v)} (PC, address) pairs" for k, v in read_logs.items())
                                 or "none (readers from static analysis only)") + "\n")
    if subphases:
        sdir = out_dir / "subphases"
        sdir.mkdir(exist_ok=True)
        for old in sdir.glob("*.asm"):
            old.unlink()
        for sp, title in subphases:
            ai = [s for s in sites.values() if s["subphase"] == sp and not s["category"]]
            gs = Counter(s["group"] for s in ai)
            lines = [f"; sub-phase {sp}: {title}",
                     f"; {len(ai)} write sites for the AI ({sum(1 for s in ai if s['pc'] in referenced)} referenced in states.yaml)",
                     "; groups (readers of each are at the end of groups/NAME.asm): "
                     + ", ".join(f"{g} x{n}" for g, n in gs.most_common()), ""]
            by_routine = defaultdict(list)
            for s in ai:
                by_routine[s["routine"]].append(s)
            for rt, ss in sorted(by_routine.items()):
                lines.append(f"; --- routine {fmt_pc(rt)}{name_of(rt)} ---")
                marks = {s["pc"]: s for s in ss}
                prev_end = None
                for pc in sorted({q for s in ss for q in s["window"]}):
                    if prev_end is not None and pc != prev_end:
                        lines.append("        ...")
                    tag = ""
                    if pc in marks:
                        s = marks[pc]
                        obs = ", ".join(fmt_pc(a) for a in sorted(s["observed"])[:6])
                        done = " [in states.yaml]" if pc in referenced else ""
                        tag = f"  ; WRITE -> {obs or 'not seen'} ({s['group']}){done}"
                    lines.append(f"{pc:04X}: {rom_map.text_of(romap.ins[pc]):<26}{tag}")
                    prev_end = pc + romap.ins[pc]["size"]
                lines.append("")
            (sdir / f"{sp}.asm").write_text("\n".join(lines) + "\n")
        r.append("## Sub-phases (knowledge/maps/subphases.yaml)\n")
        r.append("Counter per sub-phase: sites left for the AI that states.yaml references. "
                 "Sites sorted by script (stack, system, sound, init, temp) are listed apart.\n")
        r.append("| sub-phase | title | AI sites referenced | sorted by script | seen running | "
                 "counter 4: seen | with poke | not seen | blocked |")
        r.append("| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
        for sp, title in subphases:
            ss = [s for s in sites.values() if s["subphase"] == sp]
            ai = [s for s in ss if not s["category"]]
            done = sum(1 for s in ai if s["pc"] in referenced)
            c = Counter(s.get("coverage") for s in ss)
            r.append(f"| {sp} | {title} | {done}/{len(ai)} | {len(ss) - len(ai)} | "
                     f"{sum(1 for s in ss if s['runs'])}/{len(ss)} | {c['seen']} | {c['poke']} | "
                     f"{c['unseen']} | {c['blocked']} |")
        r.append("")
        r.append("## Counter 4: sites not seen, by sub-phase\n")
        for sp, title in subphases:
            ss = sorted((s for s in sites.values() if s["subphase"] == sp and s.get("coverage") == "unseen"),
                        key=lambda s: s["pc"])
            if ss:
                r.append(f"- {sp} {title} ({len(ss)}): " + ", ".join(
                    f"{fmt_pc(s['pc'])} -> {s['dest']}" for s in ss))
        r.append("")
        r.append("## Counter 4: sites left out (blocked by the rules)\n")
        for s in sorted((s for s in sites.values() if s.get("coverage") == "blocked"), key=lambda s: s["pc"]):
            r.append(f"- {fmt_pc(s['pc'])} ({s['subphase']}): {s['blocked_because']}")
        r.append("")
    r.append("## Groups for the AI (largest first)\n")
    r.append("| group | sites | seen running | routines | readers | file |")
    r.append("| --- | ---: | ---: | ---: | ---: | --- |")
    for g, members in sorted(groups.items(), key=lambda kv: (-len(kv[1]), kv[0])):
        fname = re.sub(r"[^A-Za-z0-9_.+-]+", "_", g).strip("_") + ".asm"
        r.append(f"| {g} | {len(members)} | {sum(1 for s in members if s['runs'])} | "
                 f"{len({s['routine'] for s in members})} | {reader_count.get(g, 0)} | groups/{fname} |")
    (out_dir / "report.md").write_text("\n".join(r) + "\n")

    # stdout
    print(f"Write sites: {total} ({len(data_sites)} data writes, {stack_sites} stack); "
          f"compares: {len(compares)}; conditional branches: {len(cond_branches)}")
    print(f"Sorted by script: {sum(auto.values())} ("
          + ", ".join(f"{k} {v}" for k, v in auto.most_common()) + ")")
    print(f"Left for the AI: {len(ai_sites)} sites in {len(groups)} groups, {len(ai_routines)} routines, "
          f"{window_lines} lines in the windows")
    print(f"Seen running: {len(seen)}/{total}; never seen: {total - len(seen)}")
    print(f"Counter 2: {ref_count}/{total} = {100.0 * ref_count / total:.1f}%; "
          f"counter 3: {ram_cov}/{ram_total} = {100.0 * ram_cov / ram_total:.1f}%; "
          f"counter 4: {c4_line}" + (f" INCOMPLETE ({len(cov_missing)} logs missing)" if cov_missing else ""))
    print(f"Drafts: {sum(len(v) for v in drafts.values())} rows; against states.yaml: to matches "
          f"{to_ok}/{draft_rows}, decided_at overlaps {dec_ok}/{draft_rows}")
    if subphases:
        parts = []
        for sp, _title in subphases:
            ai = [s for s in sites.values() if s["subphase"] == sp and not s["category"]]
            parts.append(f"{sp} {sum(1 for s in ai if s['pc'] in referenced)}/{len(ai)}")
        print("Sub-phases (AI sites referenced): " + ", ".join(parts))
    print(f"Two-way check: {len(errors)} PCs wrote but are not write sites")
    for e in errors[:20]:
        print(f"  {e}", file=sys.stderr)
    print(f"Outputs: {out_dir / 'report.md'}, {out_dir / 'sites.json'}, {out_dir / 'groups'}/")


if __name__ == "__main__":
    sys.exit(main())
