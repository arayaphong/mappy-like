#!/usr/bin/env python3
"""Checks for tools/coverage-report.py, tools/lib/cases.py and tests/cases/ (docs/coverage-plan.md).

    python3 tests/check_coverage.py              unit checks (trace reading, pipes, .cov files, cases)
    python3 tests/check_coverage.py --with-mame  also `coverage-report.py check`: every case collected
                                                 and counters 5 and 6 not below the baseline (needs
                                                 mappy.zip; collect itself needs MAME)
"""

import argparse
import importlib.util
import io
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOOL = ROOT / "tools" / "coverage-report.py"

spec = importlib.util.spec_from_file_location("coverage_report", TOOL)
cov = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cov)
spec = importlib.util.spec_from_file_location("replay_check", ROOT / "tools" / "replay-check.py")
replay = importlib.util.module_from_spec(spec)
spec.loader.exec_module(replay)

failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


# A made-up program: $A000 BNE $A010 (2 bytes), $A002 BEQ $A000, $A010 BCC $A002, $A020 LBNE $A100.
BRANCHES = {0xA000: (0xA002, 0xA010), 0xA002: (0xA004, 0xA000), 0xA010: (0xA012, 0xA002),
            0xA020: (0xA024, 0xA100)}


def trace(text):
    executed, outcomes, stats = set(), set(), cov.TraceStats()
    cov.read_trace(io.BytesIO(text.encode()), BRANCHES, executed, outcomes, stats)
    return executed, outcomes, stats


def check_read_trace():
    x, e, st = trace("A000: bne   $A010\nA010: bcc   $A002\nA012: nop\n")
    check(x == {0xA000, 0xA010, 0xA012}, "executed instructions are read from the trace")
    check(e == {(0xA000, "T"), (0xA010, "F")}, f"taken and fall-through outcomes are told apart (got {sorted(e)})")
    check(st.lines == 3 and st.unpaired == 0, "three lines, nothing unpaired")

    _x, e, _st = trace("  A000: BNE $A010\n  A010: BCC $A002\n")
    check(e == {(0xA000, "T")}, "leading spaces and upper case are read too; a branch at the end has no outcome")

    _x, e, st = trace("A000: bne $A010\nE000: pshs cc\n")
    check(e == set() and st.unpaired == 1, "a branch followed by an interrupt entry is not counted")

    # A folded loop left by its own branch falling through: A002 BEQ A000 ... loop ... A004.
    _x, e, st = trace("A000: bne $A010\nA010: bcc $A002\nA002: beq $A000\nA000: bne $A010\n"
                      "   (loops for 120 instructions)\nA004: nop\n")
    check((0xA002, "F") in e and st.loops == 1, "the exit of a folded loop is its last branch falling through")

    # Left by a branch inside the loop: A010 BCC is taken to A002 in the loop; the exit is A012.
    _x, e, st = trace("A010: bcc $A002\nA002: beq $A000\nA000: bne $A010\nA010: bcc $A002\n"
                      "A002: beq $A000\n   (loops for 9 instructions)\nA012: nop\n")
    check((0xA010, "F") in e and st.inferred == 1,
          f"the exit of a folded loop is found from the branches logged before it (got {sorted(e)})")

    _x, e, st = trace("A000: bne $A010\n   (loops for 9 instructions)\nB000: nop\n")
    check(e == set() and st.inferred == 0, "a loop exit no logged branch leads to is not guessed")

    _x, e, _st = trace("garbage\n\nA0: x\nZZZZ: nop\nA020: lbne $A100\nA100: rts\n")
    check(e == {(0xA020, "T")}, "lines that are not instructions are skipped")


def check_segments():
    check(cov.segments_of(["410-1973", "1975-6311"]) == [(410, 1973), (1975, 6311)], "ranges with a gap stay apart")
    check(cov.segments_of(["5-9", "1-4", "20"]) == [(1, 9), (20, 20)], "touching ranges merge; a single frame is a range")
    try:
        cov.segments_of(["9-5"])
        check(False, "a backwards range is refused")
    except (cov.CoverageError, cov.case_lib.CaseError):
        check(True, "a backwards range is refused")


def check_cov_file():
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "x.cov"
        st = cov.TraceStats()
        st.lines = 7
        x = {0xA000 + i for i in range(40)}
        e = {(0xA000, "T"), (0xA000, "F"), (0xA020, "T")}
        cov.write_cov(path, {"source": "tests/cases/x.yaml", "sha256": "ab" * 32, "segments": [(1, 2), (4, 9)],
                             "command": "python3 tools/coverage-report.py collect x"}, x, e, st)
        header, x2, e2 = cov.read_cov(path)
        check(x2 == x and e2 == e, ".cov files read back what was written")
        check(header["case"] == "ab" * 32 and header["segments"] == "1-2 4-9", ".cov header keeps the case hash")


def check_pipes():
    """collect_run with a stand-in for MAME that writes each segment into its pipe."""
    seen_env = {}

    class FakeProbe:
        class ProbeError(Exception):
            pass

        @staticmethod
        def run_mame_probe(env, timeout=0):
            seen_env.update(env)
            segs = env["PROBE_TRACE_SEGMENTS"].split(",")
            for i in range(len(segs)):
                with open(env["PROBE_RAW"].replace("{n}", str(i)), "w") as f:
                    f.write("A000: bne $A010\nA010: bcc $A002\n" if i == 0 else "A020: lbne $A100\nA024: nop\n")

    real_load = cov._load
    cov._load = lambda name, file: FakeProbe if name == "rom_probe" else real_load(name, file)
    try:
        x, e, st = cov.collect_run("coin-start", ["1450:2031=01"], [(10, 20), (30, 40)], BRANCHES)
        check(e == {(0xA000, "T"), (0xA020, "F")} and st.lines == 4 and 0xA010 in x,
              f"collect_run reads every segment through its named pipe (got {sorted(e)})")
        check(seen_env["PROBE_TRACE_SEGMENTS"] == "10-20,30-40" and seen_env["PROBE_POKE"] == "1450:2031=01"
              and seen_env["PROBE_INPUT"].endswith("coin-start.inputs"),
              "collect_run passes segments, pokes and inputs to probe.lua")

        def short(env, timeout=0):  # MAME stops after the first segment
            with open(env["PROBE_RAW"].replace("{n}", "0"), "w") as f:
                f.write("A000: bne $A010\nA010: nop\n")
        FakeProbe.run_mame_probe = staticmethod(short)
        done = []
        t = threading.Thread(target=lambda: done.append(_expect_error(lambda: cov.collect_run(
            "idle", [], [(1, 2), (5, 6)], BRANCHES))))
        t.start()
        t.join(timeout=90)
        check(done == [True], "a segment MAME never traced fails the run instead of hanging")
    finally:
        cov._load = real_load


def _expect_error(fn):
    try:
        fn()
        return False
    except cov.CoverageError:
        return True


def check_counters():
    class Map:
        sites = {0xA000, 0xA002, 0xA004, 0xA006}
        blocked_sites = {0xA006}
        branches = {0xA000: (0xA002, 0xA010), 0xA010: (0xA012, 0xA002)}
    unreachable = {"sites": {0xA004: "why"}, "outcomes": {(0xA010, "T"): "why"}}
    c = cov.counters(Map, {0xA000, 0xA004, 0xA006, 0xB000}, {(0xA000, "T"), (0xA010, "T")}, unreachable)
    check(c["c5"] == (1, 2) and c["missing_sites"] == {0xA002},
          f"counter 5 leaves out blocked and unreachable sites (got {c['c5']})")
    check(c["c6"] == (1, 3) and c["missing_outcomes"] == {(0xA000, "F"), (0xA010, "F")},
          f"counter 6 counts both outcomes but the unreachable ones (got {c['c6']})")


def check_cases():
    case_lib = cov.case_lib
    try:
        cases = case_lib.load_cases()
    except case_lib.CaseError as exc:
        check(False, f"tests/cases/*.yaml load: {exc}")
        return
    check(len(cases) >= 17, f"tests/cases holds the compared runs ({len(cases)} cases)")
    suite = (ROOT / "tests" / "check_range_and_assets.py").read_text()
    main_body = suite[suite.index("def main():"):]
    for case in cases:
        name = case["name"]
        inp = ROOT / "tests" / "masters" / f"{case['scenario']}.inputs"
        check(inp.exists() or case["scenario"] == "idle", f"{name}: scenario {case['scenario']} has inputs")
        skipped = case_lib.skipped_frames(case)
        for item in case.get("skip") or []:
            check(bool(str(item.get("reason", "")).strip()), f"{name}: skipped {item['frame']} has a reason")
        inside = [f for f in skipped if any(a <= f <= b for a, b in case["segments"])]
        check(not inside, f"{name}: no skipped frame is inside a compared range")
        missing = sorted(case_lib.gaps(case["segments"]) - skipped)
        check(not missing, f"{name}: every frame left out between compared ranges is in skip ({missing[:5]})")
        if case.get("cat_choices"):
            check((ROOT / case["cat_choices"]).exists(), f"{name}: {case['cat_choices']} exists")
        if case["compare"] == "pixel-diff":
            check((ROOT / "tests" / "masters" / f"{case['scenario']}.sha256").exists() and not case["mame_poke"]
                  and not case["extra_inputs"],
                  f"{name}: pixel-diff case is a stored master with no poke or extra input")
        elif case["compare"] == "poke-master":
            path = ROOT / "tests" / "masters" / "pokes" / f"{name}.sha256"
            if not path.exists():
                check(False, f"{name}: {path.relative_to(ROOT)} exists")
                continue
            header = case_lib.poke_header(name)
            first, last = case["segments"][0][0], case["segments"][-1][1]
            check(header.get("scenario") == case["scenario"] and header.get("poke", "").split() == case["mame_poke"]
                  and int(header["from"]) <= first and last <= int(header["to"]) and not case["extra_inputs"],
                  f"{name}: case agrees with the header of {path.name} (scenario, pokes, frames)")
        else:
            fn = case["checked_by"]
            check(f"def {fn}(" in suite and f"    {fn}()" in main_body,
                  f"{name}: custom check {fn} is defined and run by tests/check_range_and_assets.py")


def check_search_goals():
    """tools/play-search.py --goals coverage: the breakpoint condition of each branch is the 6809 rule."""
    spec = importlib.util.spec_from_file_location("play_search", ROOT / "tools" / "play-search.py")
    play = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(play)
    rule = {"BNE": lambda c, v, z, n: not z, "BEQ": lambda c, v, z, n: z, "BCC": lambda c, v, z, n: not c,
            "BCS": lambda c, v, z, n: c, "BHI": lambda c, v, z, n: not (c or z), "BLS": lambda c, v, z, n: c or z,
            "BPL": lambda c, v, z, n: not n, "BMI": lambda c, v, z, n: n, "BVC": lambda c, v, z, n: not v,
            "BVS": lambda c, v, z, n: v, "BGE": lambda c, v, z, n: n == v, "BLT": lambda c, v, z, n: n != v,
            "BGT": lambda c, v, z, n: not z and n == v, "BLE": lambda c, v, z, n: z or n != v}
    bad = []
    for mnem, fn in rule.items():
        cond = play.TAKEN.get(mnem)
        for cc in range(256):
            want = bool(fn(cc & 1, bool(cc & 2), cc & 4, bool(cc & 8)))
            if cond is None or bool(eval(cond, {}, {"cc": cc})) != want \
                    or bool(eval("not " + cond, {}, {"cc": cc})) == want:
                bad.append(mnem)
                break
    check(not bad, f"play-search.py: breakpoint conditions follow the 6809 branch rules (wrong: {bad})")
    with tempfile.TemporaryDirectory() as tmp:
        goals = Path(tmp) / "g"
        goals.write_text("goal 3 frame 1400 path N,L\ngoal 9 frame 1500 path N,L,B\ngoal 4 frame 1450 path R\n")
        check(play.read_goals(goals) == [(3, 1400, ["N", "L"]), (9, 1500, ["N", "L", "B"]), (4, 1450, ["R"])],
              "play-search.py: the goals file is read back")
    # A button the prefix leaves held must be released where the actions do not hold it:
    # the search sets every button each frame, and the plain run has to follow the same path.
    prefix = [(1400, "p1_left", "press"), (1400, "p1_button", "press"), (1404, "p1_button", "release")]
    events = play.actions_to_events(1500, 12, ["N", "R"], prefix)
    check(events[:1] == [(1503, "p1_left", "release")] and (1515, "p1_right", "press") in events
          and (1527, "p1_right", "release") in events,
          f"play-search.py: a button the prefix holds is released by the actions ({events})")


def check_bug_e_classifier():
    from PIL import Image, ImageDraw

    def raster(image):
        return image.transpose(Image.Transpose.ROTATE_90).convert("RGBA").tobytes("raw", "BGRA")

    reimpl = Image.new("RGB", (224, 288), (0, 0, 0))
    ImageDraw.Draw(reimpl).rectangle((175, 24, 182, 31), fill=(255, 0, 0))
    master = reimpl.copy()
    ImageDraw.Draw(master).rectangle((175, 24, 182, 31), fill=(0, 255, 0))
    check(replay.is_bug_e_roof_corner(raster(master), raster(reimpl)),
          "bug E classifier accepts the exact solid roof-corner colour difference")

    elsewhere = reimpl.copy()
    ImageDraw.Draw(elsewhere).rectangle((175, 24, 182, 31), fill=(0, 0, 0))
    ImageDraw.Draw(elsewhere).rectangle((176, 24, 183, 31), fill=(255, 0, 0))
    check(not replay.is_bug_e_roof_corner(raster(master), raster(elsewhere)),
          "bug E classifier refuses a difference outside the exact roof-corner block")

    partial = master.copy()
    partial.putpixel((175, 24), (255, 0, 0))
    check(not replay.is_bug_e_roof_corner(raster(partial), raster(reimpl)),
          "bug E classifier refuses a partial-block difference")
    nonuniform = master.copy()
    nonuniform.putpixel((180, 28), (0, 254, 0))
    check(not replay.is_bug_e_roof_corner(raster(nonuniform), raster(reimpl)),
          "bug E classifier refuses a nonuniform master block")

    bad = [100, 200, 300, 301, 400]
    check(replay.bug_e_frames(bad, {100, 200, 300, 400}, 400) == [100, 200],
          "bug E skipping requires an isolated candidate frame with a following frame")


def check_with_mame():
    proc = subprocess.run([sys.executable, str(TOOL), "check"], capture_output=True, text=True, timeout=600)
    out = (proc.stdout + proc.stderr).strip()
    check(proc.returncode == 0, f"coverage-report.py check: {out.splitlines()[-1] if out else proc.returncode}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--with-mame", action="store_true")
    args = parser.parse_args()
    check_read_trace()
    check_segments()
    check_cov_file()
    check_pipes()
    check_counters()
    check_cases()
    check_search_goals()
    check_bug_e_classifier()
    if args.with_mame:
        check_with_mame()
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print(f"\nAll coverage checks passed ({'with MAME' if args.with_mame else 'without MAME'}).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
