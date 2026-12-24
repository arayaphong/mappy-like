#!/usr/bin/env python3
"""Schema checks for knowledge/maps/states.yaml, code-hints.yaml and subphases.yaml.

Runs without MAME or ROMs. Coverage of write sites (counter 2: every write site
referenced here) is reported by tools/write-scan.py.
"""

import re
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
STATES = ROOT / "knowledge" / "maps" / "states.yaml"
HINTS = ROOT / "knowledge" / "maps" / "code-hints.yaml"
SUBPHASES = ROOT / "knowledge" / "maps" / "subphases.yaml"

ADDR = re.compile(r"^\$[0-9A-F]{4}$")
CONFIDENCE = {"verified", "partial", "hypothesis"}
KINDS = {"game", "draw"}
OBJECTS = {
    "mappy", "meowky", "goro", "trampoline", "door", "microwave", "item",
    "hurry", "gosenzo", "bonus", "flow", "hud", "system", "bell", "trap_floor",
}
CATEGORIES = {"sound", "system", "init", "temp", "stack"}
ROM_UNITS = {"frame", "px", "count", "value"}
DEFOLD_UNITS = {"s", "px", "count", "value"}
SIM_STEP_SEC = 0.0165  # kSimStepSec in defold/mappy/core/constants.lua
POKE = re.compile(r"^\d+:[0-9a-fA-F]{1,4}=[0-9a-fA-F]{1,2}(,[0-9a-fA-F]{1,4}=[0-9a-fA-F]{1,2})*"
                  r"(;\d+:[0-9a-fA-F]{1,4}=[0-9a-fA-F]{1,2}(,[0-9a-fA-F]{1,4}=[0-9a-fA-F]{1,2})*)*$")
DEFOLD_SRC = ROOT / "defold" / "mappy"

failures = []


def check(ok, message):
    if not ok:
        failures.append(message)
        print(f"[FAIL] {message}")


def is_addr(value):
    return isinstance(value, str) and bool(ADDR.match(value))


def in_rom(value):
    return is_addr(value) and int(value[1:], 16) >= 0xA000


def defold_classes():
    # Components represented as Lua tables or records within a shared module.
    modules = {path.stem.replace("_", "") for path in DEFOLD_SRC.rglob("*.lua")}
    aliases = {"HudState": "hud", "ItemDef": "mansionlayout", "MicrowaveBeam": "microwave",
               "PlayerInput": "controlevents"}
    return modules | {name.lower() for name, module in aliases.items() if module in modules}


def check_unverified(entry, where):
    """A `hypothesis` row says why it could not be verified (`unverified_because`); no other row does."""
    reason = entry.get("unverified_because")
    if entry.get("confidence") == "hypothesis":
        check(isinstance(reason, str) and len(reason) >= 20, f"{where}: hypothesis has unverified_because")
    else:
        check(reason is None, f"{where}: unverified_because only on hypothesis rows")


def check_defold(entry, where, classes):
    """`defold` and `params` (docs/state-catalog-plan.md)."""
    ri = entry.get("defold")
    check(isinstance(ri, dict), f"{where}: has defold {{object, property, note}}")
    if isinstance(ri, dict):
        check(str(ri.get("object")).lower() in classes, f"{where}: defold.object {ri.get('object')} is a known Defold component")
        check("property" in ri, f"{where}: defold has property (or null)")
        if ri.get("property") is None:
            check(bool(ri.get("note")), f"{where}: defold.property null needs a note")
    params = entry.get("params")
    check(isinstance(params, list), f"{where}: params is a list")
    for prm in params or []:
        pwhere = f"{where} param {prm.get('name', '?')}"
        for key in ("name", "rom", "rom_unit", "defold", "defold_unit", "evidence"):
            check(key in prm, f"{pwhere}: has {key}")
        check(prm.get("rom_unit") in ROM_UNITS, f"{pwhere}: rom_unit is one of {sorted(ROM_UNITS)}")
        check(prm.get("defold_unit") in DEFOLD_UNITS, f"{pwhere}: defold_unit is one of {sorted(DEFOLD_UNITS)}")
        if prm.get("rom_unit") == "frame" and prm.get("defold_unit") == "s":
            ok = isinstance(prm.get("rom"), (int, float)) and isinstance(prm.get("defold"), (int, float)) \
                and abs(prm["rom"] * SIM_STEP_SEC - prm["defold"]) < 1e-6
            check(ok, f"{pwhere}: defold seconds = rom frames x {SIM_STEP_SEC}")


def check_states():
    classes = defold_classes()
    data = yaml.safe_load(STATES.read_text())
    check(data.get("schema_version") == 1, "states.yaml: schema_version is 1")
    check(data.get("cpu") == "maincpu", "states.yaml: cpu is maincpu")

    ids = set()
    for var in data.get("variables") or []:
        vid = var.get("id", "?")
        where = f"states.yaml variable {vid}"
        check(isinstance(var.get("id"), str) and "." in vid, f"{where}: id is object.field")
        check(vid not in ids, f"{where}: id is unique")
        ids.add(vid)
        check(var.get("kind") in KINDS, f"{where}: kind is game or draw")
        check(var.get("object") in OBJECTS, f"{where}: object is known")
        check(is_addr(var.get("address")), f"{where}: address is $XXXX")
        check(isinstance(var.get("size"), int) and var["size"] > 0, f"{where}: size is a positive int")
        check(bool(var.get("meaning")), f"{where}: has meaning")
        check(var.get("confidence") in CONFIDENCE, f"{where}: confidence is valid")
        check_unverified(var, where)
        check(bool(var.get("evidence")), f"{where}: has evidence")
        check_defold(var, where, classes)
        slots = var.get("slots")
        if slots is not None:
            check(isinstance(slots.get("stride"), int) and ("count" in slots or "end" in slots),
                  f"{where}: slots has stride and count or end")
        for i, tr in enumerate(var.get("transitions") or []):
            twhere = f"{where} transition {i}"
            for key in ("from", "to", "when", "confidence", "evidence"):
                check(key in tr, f"{twhere}: has {key}")
            check(tr.get("confidence") in CONFIDENCE, f"{twhere}: confidence is valid")
            check_unverified(tr, twhere)
            for key in ("writer_pcs", "decided_at"):
                pcs = tr.get(key)
                check(isinstance(pcs, list) and all(in_rom(pc) for pc in pcs),
                      f"{twhere}: {key} is a list of ROM addresses")
            for ref in tr.get("verified_by") or []:
                check(isinstance(ref, dict) and bool(ref.get("scene")) and bool(ref.get("frames")),
                      f"{twhere}: verified_by entries have scene and frames")
                if isinstance(ref, dict) and "poke" in ref:
                    check(isinstance(ref["poke"], str) and bool(POKE.match(ref["poke"])),
                          f"{twhere}: verified_by poke is FRAME:ADDR=VAL[,ADDR=VAL][;...] (hex)")
                    check(tr.get("confidence") != "verified",
                          f"{twhere}: a row seen only with RAM poked stays partial")
            if "defold" in tr:
                check(isinstance(tr["defold"], str) and bool(tr["defold"]), f"{twhere}: defold is a short string")
            if tr.get("confidence") == "verified":
                check(bool(tr.get("writer_pcs")) and bool(tr.get("verified_by")),
                      f"{twhere}: verified needs writer_pcs and verified_by")

    rule_ids = set()
    for rule in data.get("draw_rules") or []:
        rid = rule.get("id", "?")
        where = f"states.yaml draw rule {rid}"
        check(rid not in ids and rid not in rule_ids, f"{where}: id is unique")
        rule_ids.add(rid)
        check(rule.get("object") in OBJECTS, f"{where}: object is known")
        derived = rule.get("derived_from") or []
        check(bool(derived), f"{where}: derived_from is not empty")
        for ref in derived:
            check(ref in ids, f"{where}: derived_from {ref} is a known variable")
        check(bool(rule.get("rule")), f"{where}: has rule")
        pcs = rule.get("writer_pcs")
        check(isinstance(pcs, list) and all(in_rom(pc) for pc in pcs),
              f"{where}: writer_pcs is a list of ROM addresses")
        check(rule.get("confidence") in CONFIDENCE, f"{where}: confidence is valid")
        check_unverified(rule, where)
        check_defold(rule, where, classes)

    pcs = set()
    for site in data.get("write_sites") or []:
        many = "pcs" in site
        where = f"states.yaml write site {site.get('pcs', [None])[0] if many else site.get('pc')}"
        check(many != ("pc" in site), f"{where}: has exactly one of pc or pcs")
        site_pcs = site.get("pcs") if many else [site.get("pc")]
        check(isinstance(site_pcs, list) and bool(site_pcs), f"{where}: pcs is a non-empty list")
        if many:
            check(site.get("category") == "stack", f"{where}: only stack rows list several pcs")
        for pc in site_pcs or []:
            check(in_rom(pc), f"{where}: pc {pc} is a ROM address")
            check(pc not in pcs, f"{where}: pc {pc} is unique")
            pcs.add(pc)
        check(site.get("category") in CATEGORIES, f"{where}: category is sound, system, init, temp or stack")
        check(bool(site.get("meaning")), f"{where}: has meaning")
        check(site.get("confidence") in CONFIDENCE, f"{where}: confidence is valid")
        check_unverified(site, where)
    return len(ids), len(rule_ids), len(pcs)


def check_hints():
    data = yaml.safe_load(HINTS.read_text())
    check(data.get("schema_version") == 1, "code-hints.yaml: schema_version is 1")
    check(data.get("cpu") == "maincpu", "code-hints.yaml: cpu is maincpu")
    lists = ("pointer_tables", "jump_tables", "inline_data", "data_ranges", "dead_code", "extra_entries")
    for key in lists:
        check(isinstance(data.get(key), list), f"code-hints.yaml: {key} is a list")
    for t in data.get("pointer_tables") or []:
        where = f"code-hints.yaml pointer table {t.get('address')}"
        check(in_rom(t.get("address")), f"{where}: address is a ROM address")
        check(isinstance(t.get("entry_size"), int) and isinstance(t.get("pointer_offset"), int),
              f"{where}: entry_size and pointer_offset are ints")
        check((t.get("count") is None) != (t.get("terminator") is None), f"{where}: exactly one of count or terminator")
        check(bool(t.get("evidence")), f"{where}: has evidence")
    for t in data.get("jump_tables") or []:
        where = f"code-hints.yaml jump table {t.get('at_pc')}"
        check(in_rom(t.get("at_pc")) and in_rom(t.get("table")), f"{where}: at_pc and table are ROM addresses")
        check(isinstance(t.get("count"), int) and t["count"] > 0, f"{where}: count is a positive int")
        check(bool(t.get("evidence")), f"{where}: has evidence")
    for t in data.get("inline_data") or []:
        where = f"code-hints.yaml inline data {t.get('routine')}"
        check(in_rom(t.get("routine")) and isinstance(t.get("bytes"), int), f"{where}: routine and bytes")
        check(bool(t.get("evidence")), f"{where}: has evidence")
    for t in data.get("data_ranges") or []:
        where = f"code-hints.yaml data range {t.get('from')}"
        check(in_rom(t.get("from")) and in_rom(t.get("to")), f"{where}: from and to are ROM addresses")
        check(bool(t.get("evidence")), f"{where}: has evidence")
    for t in data.get("dead_code") or []:
        where = f"code-hints.yaml dead code {t.get('from')}"
        check(in_rom(t.get("from")) and in_rom(t.get("to")), f"{where}: from and to are ROM addresses")
        check(bool(t.get("evidence")), f"{where}: has evidence")
    for t in data.get("extra_entries") or []:
        where = f"code-hints.yaml extra entry {t.get('pc')}"
        check(in_rom(t.get("pc")), f"{where}: pc is a ROM address")
        check(bool(t.get("evidence")), f"{where}: has evidence")


def check_subphases():
    """Ranges of ROM code per sub-phase (docs/state-catalog-plan.md, phase 2.0)."""
    data = yaml.safe_load(SUBPHASES.read_text())
    check(data.get("schema_version") == 1, "subphases.yaml: schema_version is 1")
    ids = [s.get("id") for s in data.get("subphases") or []]
    check(len(ids) == len(set(ids)) and all(isinstance(i, str) and i.startswith("2.") for i in ids),
          "subphases.yaml: sub-phase ids are unique and start with 2.")
    check(all(bool(s.get("title")) for s in data.get("subphases") or []), "subphases.yaml: every sub-phase has a title")
    prev_to = 0xA000 - 1
    used = set()
    for r in data.get("ranges") or []:
        where = f"subphases.yaml range {r.get('from')}-{r.get('to')}"
        ok = in_rom(r.get("from")) and in_rom(r.get("to"))
        check(ok, f"{where}: from and to are ROM addresses")
        if not ok:
            continue
        lo, hi = int(r["from"][1:], 16), int(r["to"][1:], 16)
        check(lo <= hi, f"{where}: from <= to")
        check(lo == prev_to + 1, f"{where}: follows the previous range with no gap or overlap")
        prev_to = hi
        check(r.get("subphase") in ids, f"{where}: sub-phase {r.get('subphase')} is listed")
        used.add(r.get("subphase"))
        check(r.get("confidence") in CONFIDENCE, f"{where}: confidence is valid")
        check(bool(r.get("why")), f"{where}: has why")
    check(prev_to == 0xFFFF, "subphases.yaml: ranges cover the ROM up to $FFFF")
    check(used == set(ids), f"subphases.yaml: every sub-phase has a range (unused: {sorted(set(ids) - used)})")
    return len(ids)


def check_logic_tables():
    """Every variable and draw rule is in a Thai state table (knowledge/logic/state-table-*.md)."""
    data = yaml.safe_load(STATES.read_text())
    tables = sorted((ROOT / "knowledge" / "logic").glob("state-table-*.md"))
    check(bool(tables), "knowledge/logic has state-table-*.md files")
    text = "\n".join(path.read_text() for path in tables)
    for row in (data.get("variables") or []) + (data.get("draw_rules") or []):
        check(f"`{row.get('id')}`" in text, f"{row.get('id')}: listed in a knowledge/logic state table")


def check_state_watch():
    """tools/state-watch.py: address map, change detection and verdicts, on rows like states.yaml's."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("state_watch", ROOT / "tools" / "state-watch.py")
    sw = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(sw)
    mappy = {"id": "mappy.state", "object": "mappy", "address": "$2000", "size": 1, "slots": None,
             "transitions": [{"to": "$05", "writer_pcs": ["$E000"]}, {"to": "n + 1", "writer_pcs": ["$E010"]}]}
    cat = {"id": "meowky.state", "object": "meowky", "address": "$2230", "size": 1,
           "slots": {"stride": 48, "count": 2}, "transitions": [{"to": "$10", "writer_pcs": ["$C000"]}]}
    amap, by_id = sw.build_map([mappy, cat])
    check(amap.get(0x2200) == ("meowky.state", "goro", 0) and amap.get(0x2260) == ("meowky.state", 1, 0),
          "state-watch: the cat rows cover Goro's block and every cat slot")
    events = [(1, 0xE000, 0x2000, 0x05), (2, 0xE000, 0x2000, 0x05), (3, 0xE000, 0x2000, 0x06),
              (4, 0xE010, 0x2230, 0x01), (5, 0xF000, 0x2260, 0x02), (6, 0xB000, 0x2260, 0x03)]
    changes = sw.changes_of(events, amap, 0)
    check([c[0] for c in changes] == [1, 3, 4, 5, 6], "state-watch: a write of the value already there is no change")
    cache = {}
    elsewhere = {0xF000: ["write site (init)"], 0xB000: ["draw rule flow.x"]}
    got = [sw.judge(c, by_id, cache, [mappy, cat], elsewhere) for c in changes]
    check(got == ["ok", "value differs", "ok", "init", "no transition"],
          f"state-watch: verdicts ok / value differs / shared actor code / init / no transition (got {got})")


def main():
    variables, rules, sites = check_states()
    check_logic_tables()
    check_state_watch()
    check_hints()
    subphases = check_subphases()
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print(f"State catalog schema checks passed ({variables} variables, {rules} draw rules, {sites} write sites, "
          f"{subphases} sub-phases).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
