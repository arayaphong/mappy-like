#!/usr/bin/env python3
"""write-scan: list every memory write site in the Mappy maincpu code and check it against MAME.

State catalog plan, phase 2 (docs/state-catalog-plan.md, anchor B).

    python3 tools/write-scan.py              static list + write logs (MAME runs only when a log is missing)
    python3 tools/write-scan.py --refresh    re-run every MAME write log
    python3 tools/write-scan.py --no-mame    static list only, with the logs already in build/probe/writes/

How it works:

1. Static list. tools/rom-map.py rebuilds the code map; every instruction
   that writes memory is a write site: stores (ST*), read-modify-write on
   memory (CLR, INC, DEC, COM, NEG, ASL, ASR, LSR, ROL, ROR), PSHU, and the
   stack writes of PSHS, JSR, BSR, LBSR and SWI. The destination comes from
   the instruction where it can (extended; direct with DP=$20, the only value
   the code ever sets, at $A098; S-relative), else it stays "n,X"-style.
2. Write logs. tools/mame/probe.lua (watch mode) records every (PC, address)
   written to $0000-$5FFF and $8000 on runs of: the masters `idle` and
   `coin-start`, and monkey play (coin, start, then random left/right/button
   from a fixed seed; the inputs are kept next to the log).
3. Two-way check. A PC that wrote during a run but is not a write site means
   phase 1 missed code (exit 1). Pushes made on interrupt entry are
   recognised by the stack address and the PC not being a write site. A
   direct-page site that wrote outside $20xx is also an error. Write sites
   never seen writing are listed: they need an input script or a reason.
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

Outputs (derived from ROM, outside Git), in build/probe/writes/:
  sites.json       every write site with destination, observed addresses,
                   category or group, routine and window
  report.md        counters 2-4 and the workload figures of phase 2
  groups/NAME.asm  the windows of one group, for phase 3
  RUN.tsv, RUN.inputs  write logs (and monkey inputs)

Exit status: 0 consistent; 1 a two-way check failed; 2 setup or usage error.
"""

import argparse
import importlib.util
import json
import random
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
MONKEY_FRAMES = 9000
MONKEY_SEEDS = (1, 2, 3, 4)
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
# Write logs
# ---------------------------------------------------------------------------

def monkey_inputs(seed, frames):
    rng = random.Random(seed)
    two_players = seed % 4 == 0
    ev = ["805 coin1 press", "809 coin1 release"]
    if two_players:
        ev += ["815 coin1 press", "819 coin1 release", "870 start2 press", "874 start2 release"]
    else:
        ev += ["870 start1 press", "874 start1 release"]
    f = 1000
    while f < frames - 200:
        roll = rng.random()
        if roll < 0.7:
            side = rng.choice(("p1_left", "p1_right"))
            hold = rng.randint(10, 150)
            ev += [f"{f} {side} press", f"{f + hold} {side} release"]
            if rng.random() < 0.4:
                at = f + rng.randint(0, hold)
                ev += [f"{at} p1_button press", f"{at + 4} p1_button release"]
            f += hold + rng.randint(1, 40)
        elif roll < 0.85:
            ev += [f"{f} p1_button press", f"{f + 4} p1_button release"]
            f += rng.randint(5, 60)
        else:
            f += rng.randint(30, 240)
        if two_players and rng.random() < 0.05:
            ev += [f"{f} start2 press", f"{f + 4} start2 release"]
    ev.sort(key=lambda line: int(line.split()[0]))
    return "# monkey play, seed %d (tools/write-scan.py)\n" % seed + "\n".join(ev) + "\n"


def runs():
    out = [(name, a, b, None) for name, a, b in MASTER_RUNS]
    out += [(f"monkey-{s}", 0, MONKEY_FRAMES - 1, s) for s in MONKEY_SEEDS]
    return out


def ensure_log(out_dir, name, a, b, seed, refresh, no_mame):
    path = out_dir / f"{name}.tsv"
    if path.exists() and not refresh:
        return path
    if no_mame:
        return None
    probe = _load("rom_probe", "rom-probe.py")
    env = {"PROBE_MODE": "watch", "PROBE_CPU": "maincpu", "PROBE_WATCH_OP": "w",
           "PROBE_RANGES": WATCH_RANGES, "PROBE_FROM": a, "PROBE_TO": b,
           "PROBE_MAX_EVENTS": 0, "PROBE_OUT": str(path.resolve()), "PROBE_VERIFY_RASTER": "",
           "PROBE_VERIFY_FRAME": b}
    if seed is None:
        inputs = MASTERS / f"{name}.inputs"
        env["PROBE_INPUT"] = str(inputs.resolve()) if inputs.exists() else ""
    else:
        inputs = out_dir / f"{name}.inputs"
        inputs.write_text(monkey_inputs(seed, b + 1))
        env["PROBE_INPUT"] = str(inputs.resolve())
    print(f"  running MAME: {name} frames {a}-{b} ...", flush=True)
    try:
        probe.run_mame_probe(env, timeout=3600)
    except probe.ProbeError as exc:
        raise ScanError(str(exc)) from exc
    return path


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
        pcs.add(int(site["pc"][1:], 16))
    return pcs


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
        for name, a, b, seed in runs():
            path = ensure_log(args.out_dir, name, a, b, seed, args.refresh, args.no_mame)
            if path is not None:
                logs[name] = read_log(path)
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

    referenced = referenced_pcs()
    write_outputs(args.out_dir, romap, sites, symbols, logs, irq_pushes, errors, compares,
                  cond_branches, referenced, entries)
    return 1 if errors else 0


def fmt_pc(pc):
    return f"${pc:04X}"


def write_outputs(out_dir, romap, sites, symbols, logs, irq_pushes, errors, compares, cond_branches,
                  referenced, entries):
    total = len(sites)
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
        })
    (out_dir / "sites.json").write_text(json.dumps(doc, indent=1) + "\n")

    # groups/*.asm
    gdir = out_dir / "groups"
    gdir.mkdir(exist_ok=True)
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
        (gdir / fname).write_text("\n".join(lines) + "\n")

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
    r.append(f"- Counter 4 (write sites seen running on MAME): {len(seen)}/{total} = {100.0 * len(seen) / total:.1f}%\n")
    r.append("## Groups for the AI (largest first)\n")
    r.append("| group | sites | seen running | routines | file |")
    r.append("| --- | ---: | ---: | ---: | --- |")
    for g, members in sorted(groups.items(), key=lambda kv: (-len(kv[1]), kv[0])):
        fname = re.sub(r"[^A-Za-z0-9_.+-]+", "_", g).strip("_") + ".asm"
        r.append(f"| {g} | {len(members)} | {sum(1 for s in members if s['runs'])} | "
                 f"{len({s['routine'] for s in members})} | groups/{fname} |")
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
          f"counter 4: {len(seen)}/{total} = {100.0 * len(seen) / total:.1f}%")
    print(f"Two-way check: {len(errors)} PCs wrote but are not write sites")
    for e in errors[:20]:
        print(f"  {e}", file=sys.stderr)
    print(f"Outputs: {out_dir / 'report.md'}, {out_dir / 'sites.json'}, {out_dir / 'groups'}/")


if __name__ == "__main__":
    sys.exit(main())
