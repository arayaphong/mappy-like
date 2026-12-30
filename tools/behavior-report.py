#!/usr/bin/env python3
"""behavior-report: check the behaviour matrix against the original's code, and add what ran.

knowledge/maps/behaviors.csv holds one row per object and per way out of every decision its
code makes (docs/behavior-matrix.md). This tool keeps it honest:

    python3 tools/behavior-report.py check             fail when a point has no row, a row has no
                                                       point, or a row hides a picture or sound write
    python3 tools/behavior-report.py report            the counters, and build/behaviors/report.csv
    python3 tools/behavior-report.py collect [NAME..]  trace the cases of tests/cases/ on MAME and
                                                       note which task ran each decision
    python3 tools/behavior-report.py points            list the points of the chapters

Nobody writes "tested" by hand: the report adds these columns itself:

- original_ran   the original went this way in frames our game is compared with (from
                 tests/cases/behaviors.cov). `unsure` when the trace cannot tell the object or
                 the trampoline phase apart;
- seen_in        one such case and frame;
- our_test       the test that claims the row in tests/behaviors.yaml, when there is one.

`check` and `report` need the ROM (mappy.zip) for the code map, not MAME.
"""

import argparse
import csv
import importlib.util
import os
import re
import subprocess
import sys
import tempfile
import time
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
import behaviors  # noqa: E402

MATRIX = ROOT / "knowledge" / "maps" / "behaviors.csv"
STATES = ROOT / "knowledge" / "maps" / "states.yaml"
RAN = ROOT / "tests" / "cases" / "behaviors.cov"
TESTS = ROOT / "tests" / "behaviors.yaml"
BUILD = ROOT / "build" / "behaviors"
READER = ROOT / "tools" / "lib" / "actor-trace.lua"

COLUMNS = ["id", "object", "state", "input", "condition", "point", "next", "picture", "sound", "kind", "note"]
KINDS = {"behaviour", "mechanism", "impossible", "left_out"}
SCENES = [ROOT / "tests/cat-behaviors.yaml", ROOT / "tests/mappy-behaviors.yaml"]
SCENE_TEST = "tests/defold_behavior_scenes_check.lua"
NONE = "ไม่มี"
SAME = "ไม่เปลี่ยน"
OBJECT_NAMES = {"goro": "โกโร่", "meowky": "เหมียวกี้", "mappy": "Mappy"}
CHAPTERS = ("cats", "mappy")
# Tasks that run an object's code: brain, movement and drawing, the 1000 sign; Mappy's lever and movement.
TASK_ENTRIES = {"goro": (0xC395, 0xC57B, 0xC5DB), "meowky": (0xC1E1, 0xC328), "mappy": (0xC029, 0xC04B)}
TASK_TABLE, TASKS = 0xD020, 26
IRQ, JUMP_TABLES = 0xFF01, (0xE94E,)


class BehaviorError(Exception):
    pass


def _load(name, file):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def code_map():
    cov = _load("coverage_report", "coverage-report.py")
    return cov, cov.CodeMap()


# ---------------------------------------------------------------------------
# What the original ran (collect)
# ---------------------------------------------------------------------------

def tasks_of(cmap):
    rom = cmap.romap.rom
    return [rom.u16(TASK_TABLE + 4 * i) for i in range(TASKS)]


def write_plan(cmap, path):
    lines = [f"task {pc:04X}" for pc in sorted(set(tasks_of(cmap)))]
    lines += [f"branch {pc:04X} {fall:04X} {target:04X}" for pc, (fall, target) in sorted(cmap.branches.items())]
    lines += [f"jump {pc:04X}" for pc in JUMP_TABLES]
    lines.append(f"irq {IRQ:04X}")
    lines += [f"rti {pc:04X}" for pc, ins in cmap.romap.ins.items() if ins["mnem"] == "RTI"]
    path.write_text("\n".join(lines) + "\n")


def trace_case(cov, case, plan):
    probe = _load("rom_probe", "rom-probe.py")
    segments = case["segments"]
    with tempfile.TemporaryDirectory(prefix="behaviors-") as tmp:
        tmp = Path(tmp)
        readers = []
        for i, (a, _b) in enumerate(segments):
            pipe = tmp / f"seg{i}.tr"
            os.mkfifo(pipe)
            out = open(tmp / f"out{i}", "w+")
            readers.append((subprocess.Popen(["luajit", str(READER), str(plan), str(pipe), str(a)],
                                             stdout=out, stderr=subprocess.PIPE, text=True), out))
        input_file = cov.inputs_path(case["scenario"])
        extra = case.get("extra_inputs") or ()
        if extra:
            merged = tmp / "inputs.txt"
            merged.write_text((Path(input_file).read_text() if input_file else "")
                              + "\n" + "\n".join(str(e) for e in extra) + "\n")
            input_file = str(merged)
        env = {
            "PROBE_MODE": "trace", "PROBE_CPU": "maincpu",
            "PROBE_FROM": segments[0][0], "PROBE_TO": segments[-1][1],
            "PROBE_TRACE_SEGMENTS": ",".join(f"{a}-{b}" for a, b in segments),
            "PROBE_TRACE_NOLOOP": "1", "PROBE_RAW": str(tmp / "seg{n}.tr"),
            "PROBE_OUT": str(tmp / "meta.txt"), "PROBE_INPUT": input_file,
            "PROBE_POKE": ";".join(case["mame_poke"]),
            "PROBE_VERIFY_RASTER": "", "PROBE_VERIFY_FRAME": segments[-1][1],
        }
        try:
            probe.run_mame_probe(env, timeout=7200)
            texts = []
            for (a, b), (proc, out) in zip(segments, readers):
                try:
                    _, err = proc.communicate(timeout=60)
                except subprocess.TimeoutExpired:
                    raise BehaviorError(f"no trace for frames {a}-{b}") from None
                if proc.returncode:
                    raise BehaviorError(err.strip())
                out.seek(0)
                texts.append(out.read())
            return texts
        finally:
            for proc, out in readers:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait()
                out.close()


def read_ran(lines, segments=()):
    """(addresses {(task, pc)}, outcomes {(task, point): frame}, stats) from actor-trace.lua lines.

    The reader counts frames by the interrupt, which is off while the machine tests itself after
    power-on: frames without one are all at the start of a segment, so the count is put right
    from the segment's end. The interrupt opens a frame, so the first one counted is the
    segment's first frame.
    """
    ran, outcomes, stats = set(), {}, [0, 0, 0]
    lines, shifts = list(lines), []
    counted = [int(line.split()[2]) for line in lines if line.startswith("stats")]
    if segments:
        shifts = [b - a - n for (a, b), n in zip(segments, counted, strict=True)]
    part = 0
    for line in lines:
        f = line.split()
        if not f:
            continue
        if f[0] == "x":
            ran.add((f[1], f[2]))
        elif f[0] == "e":
            outcomes.setdefault((f[1], f[2]), int(f[3]) + (shifts[part] if shifts else 0))
        elif f[0] == "j":
            outcomes.setdefault((f[1], f"{f[2]}>{f[3]}"), int(f[4]) + (shifts[part] if shifts else 0))
        elif f[0] == "stats":
            stats = [s + int(v) for s, v in zip(stats, f[1:])]
            part += 1
    return ran, outcomes, stats


def cmd_collect(args):
    cov, cmap = code_map()
    cases = cov.load_cases(args.names)
    BUILD.mkdir(parents=True, exist_ok=True)
    (BUILD / "cases").mkdir(exist_ok=True)
    plan = BUILD / "plan.txt"
    write_plan(cmap, plan)
    failed = []

    def one(case):
        out = BUILD / "cases" / f"{case['name']}.txt"
        if out.exists() and out.read_text().startswith(f"case {case['run_key']}\n") and not args.force:
            return
        start = time.monotonic()
        try:
            texts = trace_case(cov, case, plan)
        except Exception as exc:  # one bad case must not lose the others
            failed.append(f"{case['name']}: {exc}")
            return
        _ran, outcomes, stats = read_ran("".join(texts).splitlines())
        frames = sum(b - a + 1 for a, b in case["segments"])
        out.write_text(f"case {case['run_key']}\n" + "".join(texts))
        print(f"  {case['name']}: {stats[0]} lines, {stats[1]}/{frames} frames, {len(outcomes)} outcomes, "
              f"{stats[2]} unpaired, {time.monotonic() - start:.0f} s", flush=True)

    size = {c["name"]: sum(b - a for a, b in c["segments"]) for c in cases}
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        list(pool.map(one, sorted(cases, key=lambda c: -size[c["name"]])))
    for line in failed:
        print(f"behavior-report: {line}", file=sys.stderr)
    if failed:
        return 1
    merge_ran(cov.load_cases(None))
    return 0


def merge_ran(cases):
    """tests/cases/behaviors.cov from the per-case files: addresses, frames and case names only."""
    ran, count, first, keys = defaultdict(set), Counter(), {}, []
    for case in cases:
        path = BUILD / "cases" / f"{case['name']}.txt"
        if not path.exists():
            raise BehaviorError(f"{case['name']}: not collected yet (behavior-report.py collect {case['name']})")
        lines = path.read_text().splitlines()
        if lines[0] != f"case {case['run_key']}":
            raise BehaviorError(f"{case['name']}: the case changed; collect it again")
        keys.append(f"case {case['name']} {case['run_key']}")
        x, outcomes, _stats = read_ran(lines[1:], case["segments"])
        for task, pc in x:
            ran[task].add(pc)
        for key, frame in outcomes.items():
            count[key] += 1
            first.setdefault(key, (case["name"], frame))
    out = ["# What each task of the original ran in the compared frames of tests/cases/, on MAME.",
           "# Addresses, case names and frames only. Regenerate: python3 tools/behavior-report.py collect",
           "# e TASK POINT CASES FIRST_CASE FRAME; x TASK addresses run"] + keys
    for (task, point), n in sorted(count.items()):
        out.append(f"e {task} {point} {n} {first[(task, point)][0]} {first[(task, point)][1]}")
    for task in sorted(ran):
        pcs = sorted(ran[task])
        for i in range(0, len(pcs), 20):
            out.append(f"x {task} " + " ".join(pcs[i:i + 20]))
    RAN.write_text("\n".join(out) + "\n")
    print(f"{RAN.relative_to(ROOT)}: {len(keys)} cases, {len(count)} task outcomes")


def load_rows(path=None):
    with open(path or MATRIX, encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        if reader.fieldnames != COLUMNS:
            raise BehaviorError(f"columns are {reader.fieldnames}, not {COLUMNS}")
        return list(reader)


def chapter_points(cmap, name):
    """({(object, point): point facts}, {object: Scope}) for a chapter, the outside code included."""
    points, scopes = {}, {}
    for obj in behaviors.SCOPES[name]["objects"]:
        scope = scopes[obj] = behaviors.Scope(cmap, name, obj)
        for point, facts in scope.points.items():
            points[(obj, point)] = dict(facts, outside=False)
        for point, (pc, how, _title) in behaviors.outside_points(cmap, name).items():
            points[(obj, point)] = {"pc": pc, "how": how, "possible": True, "writes": {}, "tests": set(), "outside": True}
    return points, scopes


def check_rows(rows, points, scopes):
    """Every mistake in the matrix, as text."""
    errors, seen, ids = [], {}, Counter(r["id"] for r in rows)
    objects = {v: k for k, v in OBJECT_NAMES.items()}
    for i, r in enumerate(rows, 2):
        where = f"line {i} {r['id']}"
        key = (objects.get(r["object"]), r["point"])
        if ids[r["id"]] > 1:
            errors.append(f"{where}: id used twice")
        if key in seen:
            errors.append(f"{where}: second row for {key}")
        seen[key] = r
        if r["kind"] not in KINDS:
            errors.append(f"{where}: kind {r['kind']!r}")
        for col in ("state", "input", "condition", "next"):
            if not (r[col] or "").strip():
                errors.append(f"{where}: {col} is empty")
        facts = points.get(key)
        if facts is None:
            errors.append(f"{where}: the code has no such point for this object")
            continue
        if r["kind"] == "impossible":
            if not r["note"]:
                errors.append(f"{where}: impossible without a reason")
            continue
        if r["kind"] == "left_out" and not r["note"]:
            errors.append(f"{where}: left out of our game without a reason")
        if not facts["possible"]:
            errors.append(f"{where}: the kind byte rules this out, but the row is not `impossible`")
        for what, empty in (("picture", SAME), ("sound", NONE)):
            if not r[what]:
                errors.append(f"{where}: {what} is empty")
            writes = sorted({w for k, w in facts["writes"].values() if k == what})
            if writes and r[what] == empty:
                errors.append(f"{where}: says {what} {empty}, but the code writes {', '.join(writes)}")
            if what == "sound" and not writes and r[what] != empty:
                errors.append(f"{where}: names a sound, but the code starts none")
    errors += [f"{obj} {point}: no row" for obj, point in sorted(set(points) - set(seen))]
    for obj, scope in scopes.items():
        errors += [f"{obj}: store at ${pc:04X} is not classed in tools/lib/behaviors.py" for pc in sorted(scope.unclassed)]
    return errors


def load_ran():
    """{(task, point): (cases, first case, frame)} from tests/cases/behaviors.cov."""
    out = {}
    if RAN.exists():
        for line in RAN.read_text().splitlines():
            f = line.split()
            if f and f[0] == "e":
                out[(f[1], f[2])] = (int(f[3]), f[4], int(f[5]))
            elif f and f[0] == "x":
                for pc in f[2:]:
                    out.setdefault((f[1], pc + "E"), (0, "", 0))
    return out


def seen_running(cmap, ran, obj, point, facts):
    """(yes / no / unsure, "case:frame") for one row."""
    table = cmap.romap.rom
    tasks = [f"{e:04X}" for e in TASK_ENTRIES[obj]]
    if facts["outside"]:
        hits = [v for (task, p), v in ran.items() if p == point]
        yes = "yes" if obj == "mappy" else "unsure"   # there is one Mappy; a cat could be either kind
    elif facts["how"].startswith("#"):
        base = cmap.romap.ins[facts["pc"] - 3]
        entry = table.u16(int(base["operand"][2:], 16) + 2 * int(facts["how"][1:]))
        shared = sum(table.u16(int(base["operand"][2:], 16) + 2 * i) == entry for i in range(12)) > 1
        hits = [ran[k] for t in tasks if (k := (t, f"{facts['pc']:04X}>{entry:04X}")) in ran]
        yes = "unsure" if shared else "yes"
    else:
        hits = [ran[k] for t in tasks if (k := (t, point)) in ran]
        yes = "yes"
    if not hits:
        return "no", ""
    _n, case, frame = max(hits)
    return yes, f"{case}:{frame}" if case else ""


def load_tests(rows):
    """{row id: test} from tests/behaviors.yaml; a name that is not a row or a file is an error.
    The cat scenes name their own rows (load_scenes)."""
    if not TESTS.exists():
        return {}
    out, ids = {}, {r["id"] for r in rows}
    for test, names in (yaml.safe_load(TESTS.read_text()) or {}).items():
        if not (ROOT / test.split("::")[0]).exists():
            raise BehaviorError(f"{TESTS.name}: {test} is not a file")
        for name in names:
            if name not in ids:
                raise BehaviorError(f"{TESTS.name}: {name} is not a row")
            out[name] = test
    return out


def load_scenes(rows):
    """({row id: test}, {row id: difference}, row ids the original took) from the measured scenes.
    A scene where our game is known to differ proves the row for the original, not for our game."""
    tests, differs, taken, ids = {}, {}, set(), {r["id"] for r in rows if r["kind"] not in ("impossible", "left_out")}
    for path, scene in ((path, scene) for path in SCENES for scene in yaml.safe_load(path.read_text())):
        for name in scene["rows"]:
            if name not in ids:
                raise BehaviorError(f"{path.name}: {scene['name']}: {name} is not a row that can happen")
            taken.add(name)
            if scene.get("known_difference"):
                differs.setdefault(name, scene["known_difference"])
            else:
                tests.setdefault(name, f"{SCENE_TEST}::{scene['name']}")
    return tests, differs, taken


def open_chapter():
    _cov, cmap = code_map()
    points, scopes = {}, {}
    for name in CHAPTERS:
        more, scope = chapter_points(cmap, name)
        points.update(more)
        scopes.update(scope)
    rows = load_rows()
    return cmap, points, scopes, rows


def cmd_check(_args):
    cmap, points, scopes, rows = open_chapter()
    errors = check_rows(rows, points, scopes)
    objects = {v: k for k, v in OBJECT_NAMES.items()}
    ran = load_ran()
    for r in rows:
        key = (objects.get(r["object"]), r["point"])
        if r["kind"] == "impossible" and key in points and not points[key]["outside"]:
            got, where = seen_running(cmap, ran, *key, points[key])
            if got == "yes":
                errors.append(f"{r['id']}: called impossible, but the original ran it ({where})")
    for line in errors:
        print(f"  {line}")
    print(f"behavior-report: {len(rows)} rows, {len(points)} points, {len(errors)} errors")
    return 1 if errors else 0


def cmd_points(_args):
    _cmap, points, _scopes, _rows = open_chapter()
    for (obj, point), p in sorted(points.items()):
        writes = sorted({f"{k}:{w}" for k, w in p["writes"].values()})
        print(obj, point, "possible" if p["possible"] else "impossible", "; ".join(sorted(p["tests"])), "|", ", ".join(writes))
    return 0


def cmd_report(_args):
    cmap, points, scopes, rows = open_chapter()
    errors = check_rows(rows, points, scopes)
    ran, tests = load_ran(), load_tests(rows)
    scene_tests, differs, taken = load_scenes(rows)
    tests = {**scene_tests, **tests}
    if not ran:
        raise BehaviorError("no tests/cases/behaviors.cov: run behavior-report.py collect")
    objects = {v: k for k, v in OBJECT_NAMES.items()}
    BUILD.mkdir(parents=True, exist_ok=True)
    table = []
    for r in rows:
        key = (objects.get(r["object"]), r["point"])
        got, where = seen_running(cmap, ran, *key, points[key]) if key in points else ("no", "")
        if r["kind"] == "impossible":
            got, where = "", ""
        elif got == "no" and r["id"] in taken:
            got = "scene"
        table.append(dict(r, original_ran=got, seen_in=where, our_test=tests.get(r["id"], ""),
                          difference=differs.get(r["id"], "")))
    out = BUILD / "report.csv"
    with open(out, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, COLUMNS + ["original_ran", "seen_in", "our_test", "difference"], lineterminator="\n")
        w.writeheader()
        w.writerows(table)

    have = {(objects.get(r["object"]), r["point"]) for r in rows}
    print("anchors")
    game = {b for b in cmap.branches}
    here = {p["pc"] for p in points.values() if p["how"] in "TF"}
    print(f"  decisions: {sum(k in have for k in points)}/{len(points)} points of the chapters have a row; "
          f"{len(here)}/{len(game)} branches of the whole game belong to them")
    states = yaml.safe_load(STATES.read_text())
    names = {v.get("object") for v in states["variables"]}
    print(f"  objects: {', '.join(sorted({r['object'] for r in rows}))}" + (f" (states.yaml lists {len(names)})" if names else ""))
    fields = defaultdict(set)
    for key, p in points.items():
        for t in p["tests"]:
            fields[t].add(key)
    print(f"  inputs: {sum(v <= have for v in fields.values())}/{len(fields)} tested operands have a row for every way out")
    for what in ("picture", "sound"):
        sites = defaultdict(set)
        for key, p in points.items():
            if p["possible"]:
                for pc, (k, _w) in p["writes"].items():
                    if k == what:
                        sites[pc].add(key)
        print(f"  {what}: {sum(v <= have for v in sites.values())}/{len(sites)} write sites have a row for every way in")
    print("rows")
    for obj in OBJECT_NAMES.values():
        for kind in ("behaviour", "mechanism"):
            mine = [r for r in table if r["object"] == obj and r["kind"] == kind]
            c = Counter(r["original_ran"] for r in mine)
            print(f"  {obj} {kind}: {len(mine)}; original ran {c['yes']}, only in a scene {c['scene']}, unsure {c['unsure']}, not seen {c['no']}; "
                  f"our tests {sum(bool(r['our_test']) for r in mine)}, "
                  f"known to differ {sum(bool(r['difference']) for r in mine)}")
        for kind in ("impossible", "left_out"):
            print(f"  {obj} {kind}: {sum(r['object'] == obj and r['kind'] == kind for r in table)}")
    print(f"errors: {len(errors)}" + (" (behavior-report.py check)" if errors else ""))
    print(out.relative_to(ROOT))
    return 1 if errors else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("collect")
    p.add_argument("names", nargs="*")
    p.add_argument("--jobs", type=int, default=3)
    p.add_argument("--force", action="store_true", help="trace cases again that have not changed")
    p.set_defaults(func=cmd_collect)
    for name, func in (("check", cmd_check), ("report", cmd_report), ("points", cmd_points)):
        sub.add_parser(name).set_defaults(func=func)
    args = parser.parse_args()
    try:
        return args.func(args)
    except BehaviorError as exc:
        print(f"behavior-report: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
