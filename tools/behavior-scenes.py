#!/usr/bin/env python3
"""Run small scenes of Mappy and the cats in the original and keep where they went, for the tests
of our game.

  tools/behavior-scenes.py measure [NAME ...]   run the scenes of tests/cat-behaviors.yaml and
                                                tests/mappy-behaviors.yaml in MAME, check that each
                                                one takes the outcomes of the behaviour matrix it is
                                                listed for, and write tests/masters/*-behaviors.lua
  tools/behavior-scenes.py compare [NAME ...]   print the original and our game side by side
  tools/behavior-scenes.py check                the stored tracks belong to the scenes (no MAME)

A scene starts from a poked position, so it can hold one that a normal game rarely shows. The stored
tracks are only positions, states, points and score signs, and for Mappy what he did to the doors,
trampolines and trap floors; tests/defold_behavior_scenes_check.lua replays them.
See docs/behavior-matrix.md.
"""

import argparse
import hashlib
import importlib.util
import json
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
CASES = {name: ROOT / f"tests/{name}-behaviors.yaml" for name in ("cat", "mappy")}
TRACKS = {name: ROOT / f"tests/masters/{name}-behaviors.lua" for name in CASES}
CACHE = ROOT / "build/behavior-scenes"
CHECK = ROOT / "tests/defold_behavior_scenes_check.lua"

START = 1900            # the frame that runs a scene's first step, plus its lead; play begins at 1893
ROUND_POKE = {2: "2031=00,2032=01", 5: "2031=03,2032=01", 8: "2031=06,2032=01", 12: "2031=0A,2032=01"}
GORO, MEOWKY = 0x2200, 0x2230
MAPPY, DOORS, TRAMPOLINES, TRAPS, CAUGHT = 0x2000, 0x20E0, 0x20A0, 0x21C0, 0x2033
SCROLL = 0x1389  # counts down from 255 as the view moves right
STICK = {"left": 8, "right": 2, "none": 0}
TRAP_PLACES = {12: [(304, 64), (48, 160)]}
# How a cat starts: state, direction bits, facing bits, the routine that runs next.
STARTS = {"left": (1, 8, 0, 0xE4E8), "right": (2, 2, 2, 0xE4E8), "stand": (0, 0, 0, 0xE4E8),
          "fall": (5, 0, 0, 0xE846), "rise": (7, 0, 0, 0xEA2C),
          "knock-left": (0, 0, 0, 0xEC66), "knock-right": (0, 0, 0, 0xEC76)}
GROUPS = {0: "stand", 1: "walk", 2: "walk", 3: "hop", 4: "hop", 5: "fall", 6: "dip", 7: "rise",
          8: "exit", 9: "exit", 0xA: "exit", 0xB: "knocked", 0xC: "knocked", 0xD: "hop", 0xE: "hop",
          0x10: "carried", 0x11: "carried", 0x12: "parked", 0x14: "bell", 0x17: "trap"}
LUA_WORDS = ("do", "end", "for", "if", "in", "not", "or", "and", "then", "true", "false", "nil")
REBOUND_MOVES, KNOCK_MOVES = 0xD139, 0xD146


class SceneError(Exception):
    pass


def _load(name, filename):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def load_scenes():
    """All scenes, each with the file it is from."""
    scenes = [dict(s, file=name) for name, path in CASES.items()
              for s in yaml.safe_load(path.read_text(encoding="utf-8"))]
    seen = set()
    for s in scenes:
        if s["name"] in seen:
            raise SceneError(f"two scenes named {s['name']}")
        seen.add(s["name"])
        if s["round"] not in ROUND_POKE:
            raise SceneError(f"{s['name']}: no way to start round {s['round']}")
    return scenes


def plays_mappy(scene):
    """Whether Mappy acts in the scene. In a cat's scene he only stands somewhere."""
    return isinstance(scene.get("mappy"), dict)


def cat_bases(scene):
    """The original's slot of each cat of the scene, in order. Unused slots are switched off."""
    bases, meowkies = [], 0
    for cat in scene.get("cats", []):
        if cat["kind"] == "goro":
            bases.append(GORO)
        else:
            bases.append(MEOWKY + 0x30 * meowkies)
            meowkies += 1
    return bases


def bytes_at(addr, *values):
    return ",".join(f"{addr + i:04X}={v:02X}" for i, v in enumerate(values))


def house(number):
    """The doors (hinge x, floor y) and trampolines (shaft x, floor y) of a round, in the order of
    the original's tables: doors as in our layout, trampolines from the right."""
    text = subprocess.run(["luajit", "-e", """
        package.path = "defold/?.lua;" .. package.path
        local h = require("mappy.world.mansion_layout").make_round_layout(tonumber(arg and arg[1] or ROUND))
        for _, d in ipairs(h.doors) do print("door", d.opens_right and d.wx or d.wx + 16, d.uy - 8) end
        for _, s in ipairs(h.shafts) do print("shaft", s.actor_center_wx + 1, s.bottom_floor_uy - 16) end
        """.replace("arg and arg[1] or ROUND", str(number))], cwd=ROOT, text=True, capture_output=True, check=True).stdout
    rows = [line.split() for line in text.splitlines()]
    doors = [(int(x), int(y)) for kind, x, y in rows if kind == "door"]
    shafts = [(int(x), int(y)) for kind, x, y in rows if kind == "shaft"]
    return doors, sorted(shafts, key=lambda d: (-d[0], d[1]))


def event_poke(scene, event):
    """The bytes that make the original do an event of the scene."""
    what, *args = event
    doors, shafts = house(scene["round"])
    if what in ("press", "open"):
        door = DOORS + 8 * doors.index(tuple(args))
        if what == "open":
            return bytes_at(door, 2)
        # As Mappy's button does it: a request, with the door he uses and the last one he pressed.
        return ",".join([bytes_at(door, 1), bytes_at(MAPPY + 0x12, door >> 8, door & 0xFF),
                         bytes_at(MAPPY + 0x1E, 1), bytes_at(0x13DA, door >> 8, door & 0xFF)])
    if what in ("tear", "wear"):
        x, y, count = *args[:2], 4 if what == "tear" else args[2]
        at = next(i for i, (sx, sy) in enumerate(shafts) if sx == x and sy >= y)
        return bytes_at(TRAMPOLINES + 8 * at + 2, count)
    if what == "hole":
        return bytes_at(TRAPS + 0x10 * TRAP_PLACES[scene["round"]].index(tuple(args)), 1)
    if what == "bell":
        x, y = args
        bell = 0x21A0 if x > 200 else 0x21B0
        return ",".join([bytes_at(bell, 1), bytes_at(bell + 3, y), bytes_at(bell + 7, 0xCD, 0xA1)])
    if what == "throw_mappy":
        return bytes_at(MAPPY + 0xE, 0xEC, 0x66 if args[0] < 0 else 0x76)
    if what == "clear":
        return bytes_at(MAPPY + 0x32, 1)  # the last item is taken
    if what == "aim":
        return bytes_at(cat_bases(scene)[0] + 0xD, 8 if args[0] < 0 else 2)
    if what == "aim_floor":
        return bytes_at(GORO + 0x1F, args[0])
    raise SceneError(f"{scene['name']}: no event {what}")


def place(base, cat):
    state, direction, facing, routine = STARTS[cat["do"]]
    facing = {"left": 0, "right": 2}[cat["faces"]] if "faces" in cat else facing
    x = round(cat["x"] * 256)
    y = round(cat["y"] * 256)
    brain = 0xC3F3 if base == GORO else 0xC228
    out = [bytes_at(base, state, x >> 16 & 0xFF, x >> 8 & 0xFF, x & 0xFF, y >> 8, y & 0xFF),
           bytes_at(base + 0xC, facing, direction, routine >> 8, routine & 0xFF),
           bytes_at(base + 0x1B, 0), bytes_at(base + 0x1E, 0, cat["y"].__floor__(), 0, brain >> 8, brain & 0xFF),
           bytes_at(base + 0x2A, 0, 0)]
    if cat.get("waits"):
        # The brain of a cat that met an obstacle: it waits for the next rise.
        out.append(",".join([bytes_at(base + 0x1B, 5), bytes_at(base + 0x20, 5, 0xC2, 0xAA)]))
    if cat.get("mind") is False:
        out.append(bytes_at(base + 0x21, 0xC5, 0x80))  # an RTS
    if base == GORO:
        # Goro remembers his way along the floor (bits 1, 3) and between floors (bits 0, 2).
        # A door in his way knocks him back from where he was going.
        ahead = {"left": "left", "right": "right", "knock-left": "right", "knock-right": "left"}.get(cat["do"], "left")
        side = {"left": 8, "right": 2}[cat.get("heads", ahead)]
        out.append(bytes_at(base + 0x23, side | (1 if cat.get("climbs") else 4)))
        out.append(bytes_at(base + 0x19, 0x11, 0x1C))  # his own sprite, not the one for hiding
    return out


def place_mappy(mappy):
    state, _direction, facing, routine = STARTS[mappy["do"]]
    facing = {"left": 0, "right": 2}[mappy["faces"]] if "faces" in mappy else facing
    x, y = round(mappy["x"] * 256), round(mappy["y"] * 256)
    return [bytes_at(MAPPY, state, x >> 16 & 0xFF, x >> 8 & 0xFF, x & 0xFF, y >> 8, y & 0xFF),
            bytes_at(MAPPY + 0xC, facing), bytes_at(MAPPY + 0xE, routine >> 8, routine & 0xFF),
            bytes_at(MAPPY + 0x2A, 0),
            bytes_at(SCROLL, 255 - min(max(int(mappy["x"]) - 105, 0), 231), 0),
            "1440=01,1405=00,1441=01,1442=01"]  # the attract mode's own hand on the stick and button


def start_of(scene):
    return START + scene.get("lead", 0)


def pokes(scene):
    out = {1450: [ROUND_POKE[scene["round"]]]}
    start = start_of(scene)
    if start != START:
        # The house runs without cats until the scene begins.
        out[START] = [f"{MEOWKY:04X}=FE"]
        out[1894] = ["1445=00,2200=0D,2201=01,2202=80,2204=20"]
    first = out.setdefault(start, [])
    bases = cat_bases(scene)
    meowkies = [b for b in bases if b != GORO]
    first.append(bytes_at(MEOWKY + 0x30 * len(meowkies), 0xFE))
    if GORO not in bases:
        # Goro has no off state. Stop the task that moves him before his first step; parked, he decides nothing.
        out[1894] = ["1445=00,2200=0D,2201=01,2202=80,2204=20"]
    elif start != START:
        first.append("1445=01")
    for base, cat in zip(bases, scene.get("cats", [])):
        first.extend(place(base, cat))
    if plays_mappy(scene):
        first.extend(place_mappy(scene["mappy"]))
        for step, side in scene["mappy"].get("stick", {}).items():
            out.setdefault(start + step - 1, []).append(f"1405={STICK[side]:02X}")
        for step in scene["mappy"].get("press", []):
            out.setdefault(start + step - 1, []).append("1408=01")
    elif "mappy" in scene:
        x, y = scene["mappy"]
        first.append(bytes_at(MAPPY + 1, x >> 8, x & 0xFF, 0, y))
    for step, events in (scene.get("events") or {}).items():
        for event in events:
            if text := event_poke(scene, event):
                out.setdefault(start + step - 1, []).append(text)
    for step, text in (scene.get("poke") or {}).items():
        out.setdefault(start + step - 1, []).append(text)
    return [f"{frame}:{','.join(items)}" for frame, items in sorted(out.items())]


def track(scene):
    """([per actor [(x, y, group), ...]], scores [[step, points so far]], signs [[from, to, x, y]],
    log [[step, text]]) for the scene's steps, in the original's coordinates. If Mappy acts in the
    scene he comes first, then the view: how far it is scrolled. Both end when he is caught or lost.
    Only his scenes have a log."""
    probe = _load("rom_probe", "rom-probe.py")
    first, last = start_of(scene) - 1, start_of(scene) + scene["steps"] - 1
    with tempfile.TemporaryDirectory(prefix="behavior-scenes-") as tmp:
        out = Path(tmp) / "ram.tsv"
        cov = _load("coverage_report", "coverage-report.py")
        probe.run_mame_probe({
            "PROBE_POKE": ";".join(pokes(scene)), "PROBE_MODE": "ram", "PROBE_CPU": "maincpu",
            "PROBE_RANGES": probe.normalize_ranges("2000:2440,1150:1168,1389:138A,1490:14B8"), "PROBE_FROM": first, "PROBE_TO": last,
            "PROBE_STEP": 1, "PROBE_FRAMES": "", "PROBE_OUT": str(out),
            "PROBE_INPUT": cov.inputs_path("coin-start"), "PROBE_VERIFY_RASTER": "", "PROBE_VERIFY_FRAME": last})
        frames = {}
        for line in out.read_text().splitlines():
            f = line.split("\t")
            if f[0] == "RAM":
                start = int(f[2], 16)
                frames.setdefault(int(f[1]), {}).update(
                    {start + i: b for i, b in enumerate(bytes.fromhex(f[4]))})
    cats = []
    for base in ([MAPPY] if plays_mappy(scene) else []) + cat_bases(scene):
        path = []
        for k in range(first + 1, last + 1):
            m = frames[k]
            if base == MAPPY and m[CAUGHT]:
                break
            x = (m[base + 1] << 8 | m[base + 2]) - (0x10000 if m[base + 1] > 127 else 0) + m[base + 3] / 256
            group = GROUPS.get(m[base], f"{m[base]:02X}")
            if m[base] == 0xB and REBOUND_MOVES <= (m[base + 0x10] << 8 | m[base + 0x11]) < KNOCK_MOVES:
                group = "exit"  # a rebound to the left shares its number with a knock
            path.append((x, m[base + 4] + m[base + 5] / 256, group))
        cats.append(path)
    if plays_mappy(scene):
        cats.insert(1, [(255 - frames[first + k][SCROLL], 0, "view") for k in range(1, len(cats[0]) + 1)])
    return cats, *score_and_signs(frames, first, last), house_log(scene, frames, first, last) if plays_mappy(scene) else []


def house_log(scene, frames, first, last):
    """What happened in the house: doors that start, stay open or shut, the wear of the trampolines,
    trap floors that open, and Mappy's end."""
    doors, shafts = house(scene["round"])
    log = []

    def note(k, before, now, text):
        if before != now:
            log.append([k - first, text])
    for k in range(first + 2, last + 1):  # the first step holds the scene's own changes
        old, m = frames[k - 1], frames[k]
        for i, (x, y) in enumerate(doors):
            at = DOORS + 8 * i
            note(k, bool(old[at]), bool(m[at]), f"door {x},{y} " + (
                "moves" if m[at] else "open" if m[at + 1] == 3 else "shut"))
        for i, (x, y) in enumerate(shafts):
            at = TRAMPOLINES + 8 * i + 2
            note(k, old[at], m[at], f"wear {x},{y} {m[at]}")
        for i, (x, y) in enumerate(TRAP_PLACES.get(scene["round"], [])):
            at = TRAPS + 0x10 * i
            note(k, bool(old[at]), True if m[at] else bool(old[at]), f"hole {x},{y}")
        note(k, bool(old[CAUGHT]), bool(m[CAUGHT]), "caught")
    return log


def score_and_signs(frames, first, last):
    def points(m):
        return 10 * int(bytes(m[a] for a in (0x2036, 0x2037, 0x2038)).hex())  # packed decimal
    scores, signs, shown = [], [], {}
    for k in range(first + 1, last + 1):
        m, step = frames[k], k - first
        got = points(m) - points(frames[first])
        if got != (scores[-1][1] if scores else 0):
            scores.append([step, got])
        for slot in range(10):
            if m[0x1152 + 2 * slot] and slot not in shown:
                at = 0x1490 + 4 * slot
                shown[slot] = [step, step, m[at] << 8 | m[at + 1], m[at + 2]]
                signs.append(shown[slot])
            elif m[0x1152 + 2 * slot]:
                shown[slot][1] = step
            else:
                shown.pop(slot, None)
    return scores, signs


def outcomes(scene, report, cov, plan):
    segments = [(start_of(scene), start_of(scene) + scene["steps"] - 1)]
    case = {"scenario": "coin-start", "segments": segments, "mame_poke": pokes(scene)}
    text = "".join(report.trace_case(cov, case, plan))
    return report.read_ran(text.splitlines(), segments)[1]


def missing_rows(scene, taken, report, cmap):
    """The scene's rows whose outcome the original did not take."""
    tasks = {"GORO": {"C57B", "C395", "C5DB"}, "MEOWKY": {"C328", "C1E1"}, "MAPPY": {"C04B", "C029"}}
    out = []
    for row in scene["rows"]:
        who, point = row.split("-", 1)
        if "-" in point:
            # One entry of a jump table: LDU #TABLE before JMP [A,U]. The trace names where it went.
            pc, index = point.split("-")
            table = int(cmap.romap.ins[int(pc, 16) - 3]["operand"][2:], 16)
            point = f"{pc}>{cmap.romap.rom.u16(table + 2 * int(index)):04X}"
        # The game's main task decides some outcomes for a cat; its code is below the cats' own.
        seen = any(p == point for _, p in taken) if point < "B" else any((task, point) in taken for task in tasks[who])
        if not seen:
            near = sorted(t for t, p in taken if p == point)
            out.append(row + (f" (seen in {', '.join(near)})" if near else ""))
    return out


def lua_value(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return f"{v:g}" if isinstance(v, int) else repr(v)
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(v, dict):
        return "{ " + ", ".join(
            (f"{k} = " if isinstance(k, str) and re.fullmatch(r"[a-z_]+", k) and k not in LUA_WORDS else f"[{lua_value(k)}] = ") + lua_value(x)
            for k, x in v.items()) + " }"
    return "{ " + ", ".join(lua_value(x) for x in v) + " }"


def pack(path):
    """A track as text: 'x,y,state' for each step; 'xN' repeats the change of x and y N times."""
    out, i = [], 0
    while i < len(path):
        x, y, group = path[i]
        if i:
            dx, dy = x - path[i - 1][0], y - path[i - 1][1]
            n = 1
            while (i + n < len(path) and path[i + n][2] == path[i - 1][2] == group
                   and path[i + n][0] - path[i + n - 1][0] == dx and path[i + n][1] - path[i + n - 1][1] == dy):
                n += 1
            if group == path[i - 1][2]:
                out.append(f"{dx:g},{dy:g}" + (f"x{n}" if n > 1 else ""))
                i += n
                continue
        out.append(f"{group}@{x:g},{y:g}")
        i += 1
    return " ".join(out)


def scene_key(scene):
    """Changes with anything in the scene or in how it is poked."""
    own = {k: v for k, v in scene.items() if k != "file"}
    return hashlib.sha256(json.dumps([own, pokes(scene)], sort_keys=True).encode()).hexdigest()[:16]


def write_tracks(scenes, tracks, path):
    lines = [f"-- Generated by tools/behavior-scenes.py measure from tests/{path.stem}.yaml.",
             "-- Tracks are the original's: STATE@X,Y sets the place, DX,DYxN moves by it N times.", "return {"]
    for s in scenes:
        if s["name"] not in tracks:
            continue
        fields = {k: v for k, v in s.items() if k not in ("poke", "note", "file")}
        fields["source"] = scene_key(s)
        cats, scores, signs, log = tracks[s["name"]]
        fields.update(scores=scores, signs=signs, tracks=[pack(p) for p in cats])
        if plays_mappy(s):
            fields["log"] = log
        lines.append("\t" + lua_value(fields) + ",")
    lines.append("}")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def select(scenes, names):
    unknown = set(names) - {s["name"] for s in scenes}
    if unknown:
        raise SceneError(f"no scene named {', '.join(sorted(unknown))}")
    return [s for s in scenes if not names or s["name"] in names]


def run_all(scenes):
    report = _load("behavior_report", "behavior-report.py")
    cov, cmap = report.code_map()
    plan = report.BUILD / "plan.txt"

    def one(scene):
        # MAME takes seconds a scene, so what it did is kept until the scene's pokes change.
        key = hashlib.sha256(json.dumps([6, pokes(scene), scene["steps"], cat_bases(scene)]).encode()).hexdigest()
        kept = CACHE / f"{scene['name']}.json"
        if kept.exists() and (old := json.loads(kept.read_text()))["key"] == key:
            seen, taken = old["seen"], {tuple(t) for t in old["taken"]}
        else:
            seen, taken = list(track(scene)), outcomes(scene, report, cov, plan)
            CACHE.mkdir(parents=True, exist_ok=True)
            kept.write_text(json.dumps({"key": key, "seen": seen, "taken": sorted(taken)}))
        return seen, missing_rows(scene, taken, report, cmap)
    with ThreadPoolExecutor(4) as pool:
        return dict(zip([s["name"] for s in scenes], pool.map(one, scenes)))


def cmd_measure(args):
    scenes = load_scenes()
    got = run_all(select(scenes, args.names))
    bad = 0
    for name, (_, missing) in got.items():
        if missing:
            bad += 1
            print(f"{name}: the original did not take {', '.join(missing)}")
    if bad:
        return 1
    if args.names:
        print("ok (nothing written: measure without names writes the file)")
        return 0
    for name, path in TRACKS.items():
        mine = [s for s in scenes if s["file"] == name]
        write_tracks(mine, {n: t for n, (t, _) in got.items()}, path)
        print(f"wrote {path.relative_to(ROOT)} ({len(mine)} scenes)")
    return 0


def cmd_check(_args):
    scenes = load_scenes()
    for name, path in TRACKS.items():
        stored = re.findall(r'name = "([^"]+)".*?source = "([0-9a-f]+)"', path.read_text(encoding="utf-8"))
        if stored != [(s["name"], scene_key(s)) for s in scenes if s["file"] == name]:
            print(f"{path.relative_to(ROOT)} is older than its scenes: run tools/behavior-scenes.py measure")
            return 1
    print(f"ok {len(scenes)} scenes match their tracks")
    return 0


def cmd_compare(args):
    scenes = select(load_scenes(), args.names)
    got = run_all(scenes)
    with tempfile.TemporaryDirectory(prefix="behavior-scenes-") as tmp:
        file = Path(tmp) / "tracks.lua"
        write_tracks(scenes, {n: t for n, (t, _) in got.items()}, file)
        for s in scenes:
            if got[s["name"]][1]:
                print(f"{s['name']}: the original did not take {', '.join(got[s['name']][1])}")
        run = subprocess.run(["luajit", str(CHECK), str(ROOT), str(file), "print" if args.all else "first"],
                             text=True, capture_output=True)
        print(run.stdout + run.stderr, end="")
    return run.returncode


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("measure")
    p.add_argument("names", nargs="*")
    p.set_defaults(func=cmd_measure)
    p = sub.add_parser("check")
    p.set_defaults(func=cmd_check)
    p = sub.add_parser("compare")
    p.add_argument("names", nargs="*")
    p.add_argument("--all", action="store_true", help="print every step, not only the first difference")
    p.set_defaults(func=cmd_compare)
    args = parser.parse_args()
    try:
        return args.func(args)
    except SceneError as e:
        print(f"behavior-scenes.py: {e}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
