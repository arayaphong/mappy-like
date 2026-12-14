#!/usr/bin/env python3
"""coverage-report: how much of the game's code the compared test cases run (counters 5 and 6).

Coverage plan, phase 0 (docs/coverage-plan.md).

    python3 tools/coverage-report.py collect [NAME ...]     trace the cases on MAME (all when no NAME)
    python3 tools/coverage-report.py report [--out FILE]    counters 5 and 6, and what is missing
    python3 tools/coverage-report.py check                  fail when stale or below the baseline
    python3 tools/coverage-report.py candidates             rank the counter-4 runs that are not cases yet
    python3 tools/coverage-report.py report --update-baseline

A case is tests/cases/NAME.yaml: a MAME run (scenario inputs and RAM pokes) and the frames
of it that reimpl/ is compared with and matches (`compared`). `collect` runs MAME once per
case with tools/mame/probe.lua in trace mode, one trace segment per compared range, each
written into a named pipe and read as it comes (a trace is gigabytes; nothing is stored).
From the trace it keeps:

- the executed instructions (their addresses), for counter 5: write sites (tools/write-scan.py)
  executed in compared frames;
- the outcome of every conditional branch executed (taken T or fall through F), for
  counter 6: both outcomes of every conditional branch.

An outcome is the pair (branch, next instruction) when the next instruction is the branch's
target or the one after it; any other next instruction (an interrupt entered between them)
is not counted. The trace is taken without MAME's loop folding (its "noloop" option): folding
hides the paths a loop takes in later passes (on 2026-12-14 the folded trace of coin-start
missed $F02B taken, a table walk where a later entry takes the other way). `collect --fold`
takes the folded trace instead (about 6 times faster, for a quick look only): the instruction
after a "(loops for N instructions)" line is where the loop was left, and the branch that
left it is the latest conditional branch logged before the line with that instruction as an
outcome.

The result goes to tests/cases/coverage/NAME.cov (addresses only, no ROM bytes), with the
SHA-256 of the case file so a changed case is seen as stale. `report` needs the ROM
(mappy.zip) for the code map, not MAME. Denominators: counter 5 counts every write site but
those counter 4 marks blocked (a DIP change, a failing chip or the cocktail flip); counter 6
counts both outcomes of every conditional branch with a known target, but those listed in
tests/cases/unreachable.yaml with a reason.

Exit status: 0 done (check: up to date and not below the baseline); 1 check failed or a trace
was incomplete; 2 setup or usage error.
"""

import argparse
import hashlib
import importlib.util
import os
import re
import sys
import tempfile
import threading
import time
from collections import defaultdict, deque
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
CASES = ROOT / "tests" / "cases"
COV_DIR = CASES / "coverage"
BASELINE = COV_DIR / "baseline.txt"
UNREACHABLE = CASES / "unreachable.yaml"
MASTERS = ROOT / "tests" / "masters"
REPORT = ROOT / "build" / "coverage" / "report.md"
CANDIDATE_DIR = ROOT / "build" / "coverage" / "candidates"
HISTORY = 512          # instructions kept to find the branch that left a folded loop
PER_LINE = 16


class CoverageError(Exception):
    pass


def _load(name, file):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# ---------------------------------------------------------------------------
# Cases
# ---------------------------------------------------------------------------

RANGE_RE = re.compile(r"^(\d+)(?:-(\d+))?$")


def parse_range(text):
    m = RANGE_RE.match(str(text).strip())
    if not m:
        raise CoverageError(f"bad frame range {text!r}")
    a = int(m.group(1))
    b = int(m.group(2) or a)
    if b < a:
        raise CoverageError(f"bad frame range {text!r}")
    return a, b


def segments_of(ranges):
    """Sorted, merged (a, b) ranges; ranges that touch are merged too."""
    out = []
    for a, b in sorted(parse_range(r) for r in ranges):
        if out and a <= out[-1][1] + 1:
            out[-1] = (out[-1][0], max(out[-1][1], b))
        else:
            out.append((a, b))
    return out


def load_case(path):
    data = yaml.safe_load(path.read_text()) or {}
    for key in ("name", "scenario", "compared"):
        if key not in data:
            raise CoverageError(f"{path}: no {key}")
    if data["name"] != path.stem:
        raise CoverageError(f"{path}: name {data['name']!r} is not the file name")
    data["segments"] = segments_of(data["compared"])
    if not data["segments"]:
        raise CoverageError(f"{path}: compared is empty")
    data["mame_poke"] = [str(p) for p in (data.get("mame_poke") or [])]
    data["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
    return data


def load_cases(names=None):
    paths = sorted(CASES.glob("*.yaml"))
    paths = [p for p in paths if p.name != UNREACHABLE.name]
    if names:
        wanted = set(names)
        unknown = wanted - {p.stem for p in paths}
        if unknown:
            raise CoverageError(f"no case {', '.join(sorted(unknown))} in {CASES.relative_to(ROOT)}")
        paths = [p for p in paths if p.stem in wanted]
    return [load_case(p) for p in paths]


def inputs_path(scenario):
    path = MASTERS / f"{scenario}.inputs"
    return str(path.resolve()) if path.exists() else ""


# ---------------------------------------------------------------------------
# Code map
# ---------------------------------------------------------------------------

class CodeMap:
    """Conditional branches and write sites from tools/rom-map.py and tools/write-scan.py."""

    def __init__(self):
        self.ws = _load("write_scan", "write-scan.py")
        rom_map = self.ws.rom_map
        rom = rom_map.load_rom(rom_map.ROM_ZIP)
        self.romap = rom_map.RomMap(rom, rom_map.load_hints(rom_map.HINTS))
        self.romap.build({})
        self.text_of = rom_map.text_of
        self.branches = {}   # pc -> (fall through, target)
        for pc, ins in self.romap.ins.items():
            if ins["flow"] == "branch" and ins["target"] is not None:
                nxt = pc + ins["size"]
                if ins["target"] != nxt:
                    self.branches[pc] = (nxt, ins["target"])
        self.sites = {pc for pc, ins in self.romap.ins.items() if self.ws.write_kind(ins) is not None}
        reasons = self.ws.hypothesis_reasons()
        self.blocked_sites = {pc for pc in self.sites if self.ws.BLOCKED_RE.search(reasons.get(pc, ""))}
        self._owner = None
        self._symbols = None
        self._subphases = None

    def routine(self, pc):
        if self._owner is None:
            self._owner = self.ws.assign_routines(self.romap)
        return self._owner.get(pc, pc)

    def symbol(self, pc):
        if self._symbols is None:
            self._symbols = self.ws.load_symbols()
        return self._symbols.get(pc, "")

    def subphase(self, pc):
        if self._subphases is None:
            self._subphases = self.ws.load_subphases()[1]
        return self.ws.subphase_of(self._subphases, self.routine(pc)) if self._subphases else None


# ---------------------------------------------------------------------------
# Trace reading
# ---------------------------------------------------------------------------

class TraceStats:
    def __init__(self):
        self.lines = 0
        self.loops = 0
        self.inferred = 0
        self.unpaired = 0   # a branch followed by neither outcome (an interrupt came in between)

    def add(self, other):
        self.lines += other.lines
        self.loops += other.loops
        self.inferred += other.inferred
        self.unpaired += other.unpaired


def read_trace(stream, branches, executed, outcomes, stats):
    """Read MAME trace lines (bytes) from stream into executed {pc} and outcomes {(pc, 'T'|'F')}."""
    prev = None
    folded = False
    history = deque(maxlen=HISTORY)
    hex_cache = {}
    for raw in stream:
        line = raw.lstrip()
        if line[:1] == b"(":
            if line.startswith(b"(loops for"):
                stats.loops += 1
                folded = True
            continue
        if len(line) < 5 or line[4:5] != b":":
            continue
        key = line[:4]
        pc = hex_cache.get(key)
        if pc is None:
            try:
                pc = int(key, 16)
            except ValueError:
                continue
            hex_cache[key] = pc
        stats.lines += 1
        executed.add(pc)
        if prev is not None and prev in branches:
            fall, target = branches[prev]
            if pc == fall:
                outcomes.add((prev, "F"))
            elif pc == target:
                outcomes.add((prev, "T"))
            elif not folded:
                stats.unpaired += 1
        if folded:
            # The loop was left at pc: the latest conditional branch logged with pc as an outcome.
            if prev is None or prev not in branches or pc not in branches[prev]:
                for cand in reversed(history):
                    if cand in branches and pc in branches[cand]:
                        outcomes.add((cand, "F" if pc == branches[cand][0] else "T"))
                        stats.inferred += 1
                        break
            folded = False
        history.append(pc)
        prev = pc


def collect_run(scenario, pokes, segments, branches, noloop=True, timeout=7200, extra_inputs=()):
    """Trace one MAME run; returns (executed, outcomes, stats). extra_inputs: more events
    ("FRAME BUTTON press|release") pressed on top of the scenario's inputs."""
    probe = _load("rom_probe", "rom-probe.py")
    executed, outcomes, stats = set(), set(), TraceStats()
    errors = []
    with tempfile.TemporaryDirectory(prefix="coverage-") as tmp:
        pipes = [Path(tmp) / f"seg{i}.tr" for i in range(len(segments))]
        for p in pipes:
            os.mkfifo(p)
        done = [False] * len(pipes)

        def reader():
            for i, p in enumerate(pipes):
                try:
                    seg = TraceStats()
                    with open(p, "rb", buffering=1 << 20) as handle:
                        read_trace(handle, branches, executed, outcomes, seg)
                    stats.add(seg)
                    done[i] = seg.lines > 0   # a pipe released after the run reads nothing
                except Exception as exc:  # reported after the run
                    errors.append(f"segment {i}: {exc}")
                    return

        input_file = inputs_path(scenario)
        if extra_inputs:
            merged = Path(tmp) / "inputs.txt"
            merged.write_text((Path(input_file).read_text() if input_file else "")
                              + "\n" + "\n".join(str(e) for e in extra_inputs) + "\n")
            input_file = str(merged)
        thread = threading.Thread(target=reader, daemon=True)
        thread.start()
        env = {
            "PROBE_MODE": "trace", "PROBE_CPU": "maincpu",
            "PROBE_FROM": segments[0][0], "PROBE_TO": segments[-1][1],
            "PROBE_TRACE_SEGMENTS": ",".join(f"{a}-{b}" for a, b in segments),
            "PROBE_TRACE_NOLOOP": "1" if noloop else "",
            "PROBE_RAW": str(Path(tmp) / "seg{n}.tr"),
            "PROBE_OUT": str(Path(tmp) / "meta.txt"),
            "PROBE_INPUT": input_file,
            "PROBE_POKE": ";".join(pokes),
            "PROBE_VERIFY_RASTER": "", "PROBE_VERIFY_FRAME": segments[-1][1],
        }
        try:
            probe.run_mame_probe(env, timeout=timeout)
        except probe.ProbeError as exc:
            errors.append(str(exc))
        finally:
            # Release a reader still waiting for a segment MAME never opened (or after a failure).
            thread.join(timeout=5)
            deadline = time.monotonic() + 60
            while thread.is_alive() and time.monotonic() < deadline:
                for p in pipes:
                    try:
                        os.close(os.open(p, os.O_WRONLY | os.O_NONBLOCK))
                    except OSError:
                        pass   # no reader waiting on this one
                thread.join(timeout=0.2)
        missing = [i for i, ok in enumerate(done) if not ok]
        if missing and not errors:
            errors.append(f"no trace for segment(s) {', '.join(map(str, missing))}")
    if errors:
        raise CoverageError("; ".join(errors))
    return executed, outcomes, stats


# ---------------------------------------------------------------------------
# .cov files
# ---------------------------------------------------------------------------

def write_cov(path, header, executed, outcomes, stats):
    lines = [
        f"# Coverage of {header['source']}: the instructions executed and the conditional branch",
        "# outcomes (T taken, F fall through) in its compared frames, on MAME. Addresses only.",
        f"# Regenerate with: {header['command']}",
        f"case {header['sha256']}",
        "segments " + " ".join(f"{a}-{b}" for a, b in header["segments"]),
        f"stats lines={stats.lines} loops={stats.loops} inferred={stats.inferred} unpaired={stats.unpaired}",
    ]
    pcs = sorted(executed)
    for i in range(0, len(pcs), PER_LINE):
        lines.append("x " + " ".join(f"{pc:04X}" for pc in pcs[i:i + PER_LINE]))
    outs = sorted(outcomes)
    for i in range(0, len(outs), PER_LINE):
        lines.append("e " + " ".join(f"{pc:04X}{o}" for pc, o in outs[i:i + PER_LINE]))
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines) + "\n")


def read_cov(path):
    header, executed, outcomes = {}, set(), set()
    for raw in path.read_text().splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        key, _, rest = line.partition(" ")
        if key == "x":
            executed.update(int(t, 16) for t in rest.split())
        elif key == "e":
            outcomes.update((int(t[:4], 16), t[4]) for t in rest.split())
        else:
            header[key] = rest
    return header, executed, outcomes


# ---------------------------------------------------------------------------
# Counters
# ---------------------------------------------------------------------------

def load_unreachable():
    """{'sites': {pc: reason}, 'outcomes': {(pc, o): reason}} from tests/cases/unreachable.yaml."""
    out = {"sites": {}, "outcomes": {}}
    if not UNREACHABLE.exists():
        return out
    data = yaml.safe_load(UNREACHABLE.read_text()) or {}
    for item in data.get("sites") or []:
        out["sites"][int(str(item["pc"]).lstrip("$"), 16)] = item["reason"]
    for item in data.get("outcomes") or []:
        pc = int(str(item["pc"]).lstrip("$"), 16)
        for o in str(item["outcome"]).upper():
            if o not in "TF":
                raise CoverageError(f"{UNREACHABLE.name}: outcome of ${pc:04X} must be T, F or TF")
            out["outcomes"][(pc, o)] = item["reason"]
    return out


def counters(cmap, executed, outcomes, unreachable):
    site_base = cmap.sites - cmap.blocked_sites - set(unreachable["sites"])
    site_hit = site_base & executed
    out_base = {(pc, o) for pc in cmap.branches for o in "TF"} - set(unreachable["outcomes"])
    out_hit = out_base & outcomes
    return {"c5": (len(site_hit), len(site_base)), "c6": (len(out_hit), len(out_base)),
            "missing_sites": site_base - site_hit, "missing_outcomes": out_base - out_hit}


def pct(hit, base):
    return f"{hit}/{base} = {100.0 * hit / base:.1f}%" if base else f"{hit}/0"


def read_baseline():
    if not BASELINE.exists():
        return None
    vals = {}
    for raw in BASELINE.read_text().splitlines():
        line = raw.split("#", 1)[0].strip()
        if line:
            k, v = line.split()
            vals[k] = int(v)
    return vals


# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------

def cmd_collect(args):
    if args.fold and not args.out_dir:
        raise CoverageError("--fold results may miss outcomes: give --out-dir, not tests/cases/coverage")
    cases = load_cases(args.names)
    cmap = CodeMap()
    failed = 0
    for case in cases:
        print(f"  tracing {case['name']}: {case['scenario']}"
              f"{' poke ' + ';'.join(case['mame_poke']) if case['mame_poke'] else ''}, frames "
              + " ".join(f"{a}-{b}" for a, b in case["segments"]) + " ...", flush=True)
        try:
            executed, outcomes, stats = collect_run(case["scenario"], case["mame_poke"], case["segments"],
                                                    cmap.branches, noloop=not args.fold,
                                                    extra_inputs=case.get("extra_inputs") or ())
        except CoverageError as exc:
            print(f"coverage-report: {case['name']}: {exc}", file=sys.stderr)
            failed += 1
            continue
        out = (Path(args.out_dir) if args.out_dir else COV_DIR) / f"{case['name']}.cov"
        write_cov(out, {"source": f"tests/cases/{case['name']}.yaml", "sha256": case["sha256"],
                        "segments": case["segments"],
                        "command": f"python3 tools/coverage-report.py collect {case['name']}"},
                  executed, outcomes, stats)
        print(f"    {len(executed)} instructions, {len(outcomes)} branch outcomes "
              f"({stats.lines} lines, {stats.loops} folded loops, {stats.inferred} loop exits inferred, "
              f"{stats.unpaired} unpaired) -> {out.relative_to(ROOT) if out.is_relative_to(ROOT) else out}")
    return 1 if failed else 0


def gather(cases):
    """Union of the cases' .cov files; (executed, outcomes, per_case, stale)."""
    executed, outcomes, per_case, stale = set(), set(), {}, []
    for case in cases:
        path = COV_DIR / f"{case['name']}.cov"
        if not path.exists():
            stale.append(f"{case['name']}: no {path.relative_to(ROOT)}")
            continue
        header, x, e = read_cov(path)
        if header.get("case") != case["sha256"]:
            stale.append(f"{case['name']}: the case changed since it was collected")
        per_case[case["name"]] = (x, e)
        executed |= x
        outcomes |= e
    return executed, outcomes, per_case, stale


def cmd_report(args):
    cases = load_cases()
    executed, outcomes, per_case, stale = gather(cases)
    cmap = CodeMap()
    unreachable = load_unreachable()
    c = counters(cmap, executed, outcomes, unreachable)
    print(f"Cases: {len(cases)} ({len(per_case)} collected)")
    print(f"Counter 5 (write sites run in compared frames): {pct(*c['c5'])}")
    print(f"Counter 6 (branch outcomes run in compared frames): {pct(*c['c6'])}")
    for s in stale:
        print(f"  stale: {s}")

    # Missing outcomes by routine.
    by_routine = defaultdict(list)
    for pc, o in c["missing_outcomes"]:
        by_routine[cmap.routine(pc)].append((pc, o))
    sites_by_routine = defaultdict(list)
    for pc in c["missing_sites"]:
        sites_by_routine[cmap.routine(pc)].append(pc)
    only = {}
    for name, (_x, e) in per_case.items():
        others = set().union(*[pe for n, (_px, pe) in per_case.items() if n != name]) if len(per_case) > 1 else set()
        only[name] = len(e - others)

    lines = ["# Coverage report (counters 5 and 6)", "",
             "Generated by `python3 tools/coverage-report.py report` (docs/coverage-plan.md).", "",
             f"- Counter 5, write sites run in compared frames: {pct(*c['c5'])}",
             f"- Counter 6, conditional branch outcomes run in compared frames: {pct(*c['c6'])}", ""]
    if stale:
        lines += ["## Stale", ""] + [f"- {s}" for s in stale] + [""]
    lines += ["## Cases", "", "| case | instructions | outcomes | outcomes no other case has |", "| --- | --- | --- | --- |"]
    for name, (x, e) in sorted(per_case.items()):
        lines.append(f"| {name} | {len(x)} | {len(e)} | {only[name]} |")
    lines += ["", "## Missing, by routine", "",
              "| routine | symbol | sub-phase | missing outcomes | missing write sites | outcomes |",
              "| --- | --- | --- | --- | --- | --- |"]
    routines = sorted(set(by_routine) | set(sites_by_routine),
                      key=lambda r: (-len(by_routine.get(r, [])), -len(sites_by_routine.get(r, [])), r))
    for r in routines:
        outs = sorted(by_routine.get(r, []))
        shown = " ".join(f"${pc:04X}{o}" for pc, o in outs[:12]) + (" ..." if len(outs) > 12 else "")
        lines.append(f"| ${r:04X} | {cmap.symbol(r)} | {cmap.subphase(r) or ''} | {len(outs)} | "
                     f"{len(sites_by_routine.get(r, []))} | {shown} |")
    out = Path(args.out) if args.out else REPORT
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(lines) + "\n")
    print(f"Report: {out.relative_to(ROOT) if out.is_relative_to(ROOT) else out}")

    if args.update_baseline:
        if stale:
            print("coverage-report: not updating the baseline while cases are stale", file=sys.stderr)
            return 1
        BASELINE.parent.mkdir(parents=True, exist_ok=True)
        BASELINE.write_text("# Counters 5 and 6 that tests/check_coverage.py holds the cases to (hit count).\n"
                            "# Update with: python3 tools/coverage-report.py report --update-baseline\n"
                            f"c5 {c['c5'][0]}\nc6 {c['c6'][0]}\n")
        print(f"Baseline: c5 {c['c5'][0]}, c6 {c['c6'][0]} -> {BASELINE.relative_to(ROOT)}")
    return 0


def cmd_check(_args):
    cases = load_cases()
    executed, outcomes, _per_case, stale = gather(cases)
    problems = list(stale)
    baseline = read_baseline()
    if baseline is None:
        problems.append(f"no {BASELINE.relative_to(ROOT)} (run report --update-baseline)")
    else:
        cmap = CodeMap()
        c = counters(cmap, executed, outcomes, load_unreachable())
        for key in ("c5", "c6"):
            if c[key][0] < baseline.get(key, 0):
                problems.append(f"counter {key[1]} fell to {c[key][0]} (baseline {baseline[key]})")
        print(f"Counter 5: {pct(*c['c5'])}; counter 6: {pct(*c['c6'])}")
    for p in problems:
        print(f"coverage-report: {p}", file=sys.stderr)
    return 1 if problems else 0


def cmd_candidates(args):
    """Counter-4 runs (tools/write-scan.py) that are no case yet, ranked by new outcomes."""
    cmap = CodeMap()
    cases = load_cases()
    executed, outcomes, _per_case, _stale = gather(cases)
    have = {(c["scenario"], ";".join(c["mame_poke"])) for c in cases}
    rows = []
    for kind, scene, poke, a, b in cmap.ws.coverage_runs():
        if (scene, poke) in have:
            continue
        if kind == "poke":
            first = min(int(p.split(":", 1)[0]) for p in poke.split(";"))
            segs = [(first, b)]
        else:
            segs = [(a, b)]
        tag = hashlib.sha1(f"{scene}|{poke}|{segs}".encode()).hexdigest()[:10]
        path = CANDIDATE_DIR / f"{scene.replace('/', '_')}_{tag}.cov"
        if not path.exists() or args.refresh:
            print(f"  tracing candidate {scene}{' poke ' + poke if poke else ''} {segs[0][0]}-{segs[0][1]} ...",
                  flush=True)
            try:
                x, e, stats = collect_run(scene, poke.split(";") if poke else [], segs, cmap.branches)
            except CoverageError as exc:
                print(f"coverage-report: candidate {scene} {poke}: {exc}", file=sys.stderr)
                continue
            write_cov(path, {"source": f"candidate {scene} poke {poke}", "sha256": "-", "segments": segs,
                             "command": "python3 tools/coverage-report.py candidates"}, x, e, stats)
        _h, x, e = read_cov(path)
        rows.append((len(e - outcomes), len((x & cmap.sites) - executed), scene, poke, segs[0]))
    rows.sort(key=lambda r: (-r[0], -r[1], r[2], r[3]))
    print("new outcomes | new write sites | run")
    for new_e, new_s, scene, poke, (a, b) in rows:
        print(f"{new_e:12d} | {new_s:15d} | {scene}{' poke ' + poke if poke else ''} frames {a}-{b}")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("collect", help="trace cases on MAME into tests/cases/coverage/")
    p.add_argument("names", nargs="*")
    p.add_argument("--fold", action="store_true",
                   help="let MAME fold repeated loops (faster, may miss outcomes; not for tests/cases)")
    p.add_argument("--out-dir", help="write the .cov files here instead")
    p = sub.add_parser("report", help="counters 5 and 6 and the missing list (build/coverage/report.md)")
    p.add_argument("--out")
    p.add_argument("--update-baseline", action="store_true")
    sub.add_parser("check", help="fail when a case is stale or a counter is below the baseline")
    p = sub.add_parser("candidates", help="rank counter-4 runs that are no case yet by new outcomes")
    p.add_argument("--refresh", action="store_true")
    args = parser.parse_args()
    try:
        return {"collect": cmd_collect, "report": cmd_report, "check": cmd_check,
                "candidates": cmd_candidates}[args.cmd](args)
    except (CoverageError, OSError, yaml.YAMLError) as exc:
        print(f"coverage-report: {exc}", file=sys.stderr)
        return 2
    except Exception as exc:  # rom-map / write-scan errors (no ROM, bad hints)
        name = type(exc).__name__
        if name in ("MapError", "ScanError", "ProbeError"):
            print(f"coverage-report: {exc}", file=sys.stderr)
            return 2
        raise


if __name__ == "__main__":
    sys.exit(main())
