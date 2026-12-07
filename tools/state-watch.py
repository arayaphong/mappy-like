#!/usr/bin/env python3
"""state-watch: watch the variables of knowledge/maps/states.yaml change on MAME and check each change.

State catalog plan, phase 4 (docs/state-catalog-plan.md, task 4.0).

    python3 tools/state-watch.py --scenario coin-start --from 800 --to 2999
    python3 tools/state-watch.py --scenario coin-start --from 1440 --to 2000 \\
        --poke 1450:2031=01,2032=01 --var bonus.balloon_state,round.index --show 40

One MAME run (tools/mame/probe.lua, watch mode, writes only) over the
addresses of the chosen variables (every variable when --var is left out;
slotted variables over all their slots). Every write that changes the first
byte of a variable slot is a change: (frame, variable, slot, from, to,
writer PC). A write of the value already there is not a change. The first
write seen to a byte has no known "from" (shown as ??) unless the run starts
at frame 0, where RAM is cleared by the boot code before any game write.

Each change is checked against the variable's transitions (for Mappy, Goro
and the Meowkies, which share one actor layout and code, also against the
transitions of the same byte of the other actors):
  ok             a transition of the variable names the writer PC, and its
                 `to` is symbolic ("n + 1") or the value written
  no transition  no transition of the variable names the PC; the PC is
                 described elsewhere in states.yaml (a draw rule such as a
                 cut-scene, or a write_sites row such as a round-setup clear),
                 which the report names. These are the transitions seen but
                 missing from the variable's row (task 4.1 decides).
  value differs  every transition of the variable that names this PC has a
                 literal `to` ($XX) and none of them is the value written
  init           the PC is only an init or system write site (the boot RAM
                 test, a round-setup clear): counted, not listed
  not in table   no row of states.yaml names the PC at all

Output: a summary per variable on stdout, the first --show changes, and every
change that is not ok; all changes in build/probe/state-watch/LABEL.tsv
(derived from ROM, outside Git). Exit status: 0 every change ok; 1 some change
is not ok (with --strict only; without it 0); 2 setup or usage error.
"""

import argparse
import hashlib
import importlib.util
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
STATES = ROOT / "knowledge" / "maps" / "states.yaml"
MASTERS = ROOT / "tests" / "masters"
OUT_DIR = ROOT / "build" / "probe" / "state-watch"
# Slot counts of the actor tables whose rows in states.yaml give a stride but no count
# (the table ends on a marker byte; these are the largest tables the code builds).
DEFAULT_SLOTS = {"trampoline": 8, "door": 24, "meowky": 10, "item": 10, "bonus": 16}
# Mappy, Goro and the Meowkies are 48-byte actor blocks with one layout, run by shared code
# (states.yaml writes "like mappy.y"): a writer of a byte in one block counts for that byte in all.
ACTOR_BASES = {"mappy": 0x2000, "goro": 0x2200, "meowky": 0x2230}
ACTOR_SIZE = 48
LITERAL = re.compile(r"^\$([0-9A-Fa-f]{1,2})$")


def _load(name, file):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class WatchError(Exception):
    pass


def load_variables(path=STATES):
    data = yaml.safe_load(path.read_text()) or {}
    return data.get("variables") or []


def slot_layout(var):
    """[(slot, first address)]: one entry for an unslotted variable."""
    base = int(str(var["address"])[1:], 16)
    slots = var.get("slots")
    if not slots:
        return [(None, base)]
    count = slots.get("count") or DEFAULT_SLOTS.get(var.get("object"), 1)
    stride = slots.get("stride", 0)
    out = [(k, base + k * stride) for k in range(count)]
    if var.get("object") == "meowky" and stride == ACTOR_SIZE:
        out.insert(0, ("goro", base - ACTOR_SIZE))  # the cat rows cover Goro's block too
    return out


def build_map(variables):
    """({address: (var id, slot, byte offset)}, {var id: var}); earlier variables win a shared byte."""
    amap, by_id = {}, {}
    for var in variables:
        by_id[var["id"]] = var
        size = int(var.get("size") or 1)
        for slot, first in slot_layout(var):
            for off in range(size):
                amap.setdefault(first + off, (var["id"], slot, off))
    return amap, by_id


def ranges_of(addresses):
    """Compact 'AAAA:BBBB,...' ranges for probe.lua."""
    out, run = [], None
    for a in sorted(addresses):
        if run and a == run[1] + 1:
            run[1] = a
        else:
            if run:
                out.append(run)
            run = [a, a]
    if run:
        out.append(run)
    return ",".join(f"{a:04X}:{b:04X}" for a, b in out)


def actor_offset(var):
    base = ACTOR_BASES.get(var.get("object"))
    if base is None:
        return None
    off = int(str(var["address"])[1:], 16) - base
    return off if 0 <= off < ACTOR_SIZE else None


def writer_index(var, variables=()):
    """{pc: [literal to values or None for symbolic]} over the variable's transitions, and for an
    actor byte over the transitions of the same byte of the other actors (symbolic there)."""
    out = defaultdict(list)
    for tr in var.get("transitions") or []:
        m = LITERAL.match(str(tr.get("to", "")).strip())
        for pc in tr.get("writer_pcs") or []:
            out[int(pc[1:], 16)].append(int(m.group(1), 16) if m else None)
    off = actor_offset(var)
    if off is not None:
        for other in variables:
            if other is var or actor_offset(other) != off:
                continue
            for tr in other.get("transitions") or []:
                for pc in tr.get("writer_pcs") or []:
                    out[int(pc[1:], 16)].append(None)
    return out


def parse_events(text):
    """[(frame, pc, address, value)] from probe.lua E lines (writes)."""
    events = []
    for line in text.splitlines():
        parts = line.split("\t")
        if parts[0] != "E" or parts[2] != "W":
            continue
        events.append((int(parts[1]), int(parts[3], 16), int(parts[4], 16), int(parts[5], 16)))
    return events


def changes_of(events, amap, start_frame):
    """[(frame, var id, slot, from or None, to, pc)] for writes that change a slot's first byte."""
    ram = {}
    out = []
    for frame, pc, addr, val in events:
        where = amap.get(addr)
        if where is None:
            continue
        var_id, slot, off = where
        old = ram.get(addr, 0 if start_frame == 0 else None)
        ram[addr] = val
        if off != 0 or old == val:
            continue
        out.append((frame, var_id, slot, old, val, pc))
    return out


def other_rows(path=STATES):
    """{pc: [row names]} for the draw rules and write_sites rows of states.yaml."""
    data = yaml.safe_load(path.read_text()) or {}
    out = defaultdict(list)
    for rule in data.get("draw_rules") or []:
        for pc in rule.get("writer_pcs") or []:
            out[int(pc[1:], 16)].append(f"draw rule {rule['id']}")
    for site in data.get("write_sites") or []:
        for pc in [site["pc"]] if "pc" in site else site.get("pcs") or []:
            out[int(pc[1:], 16)].append(f"write site ({site.get('category', '?')})")
    for var in data.get("variables") or []:
        for tr in var.get("transitions") or []:
            for pc in tr.get("writer_pcs") or []:
                out[int(pc[1:], 16)].append(f"variable {var['id']}")
    return out


def judge(change, by_id, index_cache, variables=(), elsewhere=None):
    _frame, var_id, _slot, _old, new, pc = change
    if var_id not in index_cache:
        index_cache[var_id] = writer_index(by_id[var_id], variables)
    idx = index_cache[var_id]
    if pc not in idx:
        rows = (elsewhere or {}).get(pc)
        if not rows:
            return "not in table"
        if all(r in ("write site (init)", "write site (system)") for r in rows):
            return "init"
        return "no transition"
    tos = idx[pc]
    if all(t is not None for t in tos) and new not in tos:
        return "value differs"
    return "ok"


def run_watch(scenario, first, last, ranges, poke, out_path):
    probe = _load("rom_probe", "rom-probe.py")
    inputs = MASTERS / f"{scenario}.inputs"
    env = {"PROBE_MODE": "watch", "PROBE_CPU": "maincpu", "PROBE_WATCH_OP": "w", "PROBE_RANGES": ranges,
           "PROBE_FROM": first, "PROBE_TO": last, "PROBE_MAX_EVENTS": 5_000_000,
           "PROBE_OUT": str(out_path.resolve()), "PROBE_VERIFY_RASTER": "", "PROBE_VERIFY_FRAME": last,
           "PROBE_INPUT": str(inputs.resolve()) if inputs.exists() else "", "PROBE_POKE": poke}
    try:
        probe.run_mame_probe(env, timeout=3600)
    except probe.ProbeError as exc:
        raise WatchError(str(exc)) from exc
    return out_path.read_text()


def fmt(v):
    return "??" if v is None else f"${v:02X}"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--scenario", default="coin-start", help="master or states/NAME input script")
    parser.add_argument("--from", dest="first", type=int, default=0)
    parser.add_argument("--to", dest="last", type=int, required=True)
    parser.add_argument("--poke", action="append", default=[], metavar="FRAME:ADDR=VAL[,ADDR=VAL]",
                        help="write bytes (hex) just before FRAME runs; may repeat")
    parser.add_argument("--var", default="", help="comma list of variable ids (default: every variable)")
    parser.add_argument("--show", type=int, default=20, help="print the first N changes")
    parser.add_argument("--strict", action="store_true", help="exit 1 when a change is not ok")
    args = parser.parse_args()

    variables = all_variables = load_variables()
    if args.var:
        wanted = {v.strip() for v in args.var.split(",") if v.strip()}
        unknown = wanted - {v["id"] for v in variables}
        if unknown:
            print(f"state-watch: unknown variable(s): {', '.join(sorted(unknown))}", file=sys.stderr)
            return 2
        variables = [v for v in variables if v["id"] in wanted]
    amap, by_id = build_map(variables)
    poke = ";".join(args.poke)
    label = f"{args.scenario.replace('/', '_')}_{args.first}-{args.last}"
    if poke or args.var:
        label += "_" + hashlib.sha1(f"{poke}|{args.var}".encode()).hexdigest()[:10]
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    try:
        text = run_watch(args.scenario, args.first, args.last, ranges_of(amap), poke,
                         OUT_DIR / f"{label}.probe.tsv")
    except (WatchError, OSError) as exc:
        print(f"state-watch: {exc}", file=sys.stderr)
        return 2

    changes = changes_of(parse_events(text), amap, args.first)
    cache = {}
    elsewhere = other_rows()
    verdicts = [judge(c, by_id, cache, all_variables, elsewhere) for c in changes]
    rows = ["frame\tvariable\tslot\tfrom\tto\twriter_pc\tverdict"]
    for c, v in zip(changes, verdicts):
        rows.append(f"{c[0]}\t{c[1]}\t{'' if c[2] is None else c[2]}\t{fmt(c[3])}\t{fmt(c[4])}\t${c[5]:04X}\t{v}")
    out = OUT_DIR / f"{label}.tsv"
    out.write_text("\n".join(rows) + "\n")

    per_var = defaultdict(Counter)
    for c, v in zip(changes, verdicts):
        per_var[c[1]][v] += 1
    print(f"state-watch: {args.scenario} frames {args.first}-{args.last}"
          + (f" poke {poke}" if poke else "") + f": {len(changes)} changes in {len(per_var)} variables")
    for var_id in sorted(per_var):
        cnt = per_var[var_id]
        print(f"  {var_id}: {sum(cnt.values())} changes"
              + "".join(f", {k} {n}" for k, n in sorted(cnt.items()) if k != "ok"))
    print(f"  (init: {sum(1 for v in verdicts if v == 'init')} changes by boot or round-setup code, not listed)")
    for c, v in list(zip(changes, verdicts))[:args.show]:
        print(f"  {c[0]:6d} {c[1]}{'' if c[2] is None else f'[{c[2]}]'} {fmt(c[3])} -> {fmt(c[4])} "
              f"by ${c[5]:04X} ({v})")
    bad = [(c, v) for c, v in zip(changes, verdicts) if v not in ("ok", "init")]
    seen = set()
    for c, v in bad:
        key = (c[1], c[5], v)
        if key in seen:
            continue
        seen.add(key)
        n = sum(1 for c2, v2 in bad if (c2[1], c2[5], v2) == key)
        rows_named = sorted(set(elsewhere.get(c[5], [])))
        print(f"  {v.upper()}: {c[1]} written by ${c[5]:04X} (first at frame {c[0]}: {fmt(c[3])} -> {fmt(c[4])};"
              f" {n} times)" + (f" described in: {', '.join(rows_named[:3])}" if rows_named else ""))
    print(f"Not ok: {len(bad)} changes ({len(seen)} distinct variable/PC pairs). All changes: {out}")
    return 1 if bad and args.strict else 0


if __name__ == "__main__":
    sys.exit(main())
