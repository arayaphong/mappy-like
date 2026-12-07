#!/usr/bin/env python3
"""Task B: scenarios, scripted-play and the input they record.

Without MAME (stored master and digests only):
1. The situation detectors fire exactly where expected on the idle master.
2. coin-start matches idle on every frame before the coin takes effect and
   differs from the first frame after it.
3. Broken scenario files are refused with a message naming the problem.
4. pixel-diff refuses a scenario file or input file changed since recording.

With MAME (--with-mame, about two minutes):
5. master-record reproduces idle and coin-start exactly.
6. Moving the coin one frame later moves the first changed frame by one, so
   the game sees each button on the frame the events name.
7. A step whose situation never appears fails the recording.
8. A no-input scenario with `from` and `to` records exactly those frames of idle.

Needs the stored images (python3 tools/master-record.py idle and
python3 tools/master-record.py --scripted-play coin-start).
"""

import argparse
import hashlib
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))

from av_trace import MameTrace  # noqa: E402
from master import MASTERS, Master, MasterError  # noqa: E402
from play import load_scenario, load_situations, read_events  # noqa: E402

MAME = ROOT / "third_party" / "mame" / "mappy"
RECORD = ROOT / "tools" / "master-record.py"
DIFF = ROOT / "tools" / "pixel-diff.py"
REPLAY = ROOT / "tools" / "master-replay.py"
COIN_EFFECT = 806  # first frame of coin-start that differs from idle
failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


def spans(flags, first=0):
    out, start = [], None
    for index, value in enumerate(flags + [False]):
        if value and start is None:
            start = index
        if not value and start is not None:
            out.append((first + start, first + index - 1))
            start = None
    return out


def check_detectors():
    idle, situations = Master("idle"), load_situations()
    seen, cache = {name: [] for name in situations}, {}
    for frame in range(idle.first, idle.end):
        digest = idle.digest(frame)
        if digest not in cache:
            raster = idle.raster(frame)
            cache[digest] = {name: s.seen(raster) for name, s in situations.items()}
        for name in situations:
            seen[name].append(cache[digest][name])
    result = {name: spans(flags) for name, flags in seen.items()}
    check(result == {"title": [(802, 1016)], "credit": [], "ready": []},
          f"detectors on idle: {result}")


def check_coin_start_against_idle():
    idle, coin = Master("idle"), Master("coin-start")
    first = next(f for f in range(coin.end) if coin.digest(f) != idle.digest(f))
    events = read_events(MASTERS / "coin-start.inputs")
    check(first == COIN_EFFECT and events[0] == (805, "coin1", "press"),
          f"coin-start equals idle up to frame {first - 1} and differs from {first} "
          f"(coin1 pressed for frame {events[0][0]})")


def check_broken_scenarios():
    cases = {
        "unknown button": "steps:\n  - on: title\n    do: press p3_button\n",
        "unknown situation": "steps:\n  - on: gameover\n    do: insert-coin\n",
        "bad hold count": "steps:\n  - do: hold p1_left zero\n",
        "empty step": "steps:\n  - {}\n",
        "stop and to together": "stop: {on: title, count: 2}\nto: 100\n",
        "unknown key": "speed: 2\n",
    }
    with tempfile.TemporaryDirectory() as directory:
        for name, body in cases.items():
            (Path(directory) / "broken.yaml").write_text(f"name: broken\nframes: 1000\n{body}")
            try:
                load_scenario("broken", directory)
                check(False, f"broken scenario ({name}) was accepted")
            except MasterError as error:
                check(True, f"broken scenario ({name}) refused: {str(error).splitlines()[0][:90]}")


def run_diff(masters, scenario="idle"):
    run = subprocess.run([sys.executable, str(DIFF), "--master", scenario, "--masters", str(masters),
                          "--frames", "20", "--program", str(REPLAY)],
                         capture_output=True, text=True, timeout=300)
    return run.returncode, (run.stderr or run.stdout).strip().splitlines()[0]


def check_changed_files_refused():
    with tempfile.TemporaryDirectory() as directory:
        masters = Path(directory)
        for path in MASTERS.iterdir():
            if path.is_file():  # tests/masters/states/ holds input scripts for states.yaml rows
                shutil.copy(path, masters)
        status, line = run_diff(masters)
        check(status == 0, f"pixel-diff on an unchanged copy: exit {status} - {line[:80]}")
        (masters / "idle.yaml").write_text((masters / "idle.yaml").read_text() + "# edited\n")
        status, line = run_diff(masters)
        check(status == 2 and "changed since its master was recorded" in line,
              f"edited scenario refused: exit {status} - {line[:90]}")
        (masters / "coin-start.inputs").write_text("805 coin1 press\n809 coin1 release\n")
        status, line = run_diff(masters, "coin-start")
        check(status == 2 and "does not match the inputs" in line,
              f"edited inputs refused: exit {status} - {line[:90]}")


def record(arguments, masters=None, store=None):
    command = [sys.executable, str(RECORD), *arguments]
    if masters:
        command += ["--masters", str(masters)]
    if store:
        command += ["--store", str(store)]
    run = subprocess.run(command, capture_output=True, text=True, timeout=900)
    return run.returncode, (run.stdout + run.stderr).strip().splitlines()


def check_rerecord():
    for arguments in (["idle"], ["--scripted-play", "coin-start"]):
        status, lines = record(arguments)
        check(status == 0 and lines[-1].startswith("Matches"),
              f"master-record {' '.join(arguments)}: exit {status} - {lines[-1]}")


def first_change_from_idle(events_text):
    idle = Master("idle")
    with tempfile.TemporaryDirectory() as directory:
        inputs = Path(directory) / "inputs.txt"
        inputs.write_text(events_text)
        with MameTrace(MAME, ROOT, 900, environment={"MAPPY_INPUT": str(inputs)}, audio=False) as run:
            for frame, raster, _ in run:
                if hashlib.sha256(raster).hexdigest() != idle.digest(frame):
                    return frame
    return None


def check_input_timing():
    on_time = first_change_from_idle("805 coin1 press\n809 coin1 release\n")
    late = first_change_from_idle("806 coin1 press\n810 coin1 release\n")
    check((on_time, late) == (COIN_EFFECT, COIN_EFFECT + 1),
          f"coin for frame 805 changes the picture from frame {on_time}; for 806, from {late}")


def check_missing_situation():
    with tempfile.TemporaryDirectory() as directory:
        masters = Path(directory)
        shutil.copy(MASTERS / "situations.yaml", masters)
        (masters / "nocoin.yaml").write_text(
            "name: nocoin\nframes: 1200\nsteps:\n  - on: credit\n    do: press start1\n")
        status, lines = record(["--scripted-play", "nocoin"], masters, masters / "store")
        reason = next((l for l in lines if "had not run" in l or "not seen within" in l), lines[-1])
        check(status == 2 and ("had not run" in reason or "not seen within" in reason),
              f"waiting for a situation that never comes fails: exit {status} - {reason[:110]}")


def check_range():
    idle = Master("idle")
    with tempfile.TemporaryDirectory() as directory:
        masters = Path(directory)
        shutil.copy(MASTERS / "situations.yaml", masters)
        (masters / "slice.yaml").write_text("name: slice\nframes: 4000\nfrom: 3700\nto: 3800\n")
        status, lines = record(["slice", "--update"], masters, masters / "store")
        piece = Master("slice", masters, masters / "store")
        same = all(piece.digest(f) == idle.digest(f) for f in range(3700, 3801))
        check(status == 0 and (piece.first, piece.end) == (3700, 3801) and same,
              f"no-input range from 3700 to 3800: frames {piece.first}-{piece.end - 1}, "
              f"equal to idle: {same}")


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--with-mame", action="store_true", help="also run the checks that need MAME")
    args = parser.parse_args()
    check_detectors()
    check_coin_start_against_idle()
    check_broken_scenarios()
    check_changed_files_refused()
    if args.with_mame:
        check_rerecord()
        check_input_timing()
        check_missing_situation()
        check_range()
    if failures:
        raise SystemExit(f"{len(failures)} check(s) failed")
    print("All scenario checks passed" + ("" if args.with_mame else " (without MAME)") + ".")


if __name__ == "__main__":
    main()
