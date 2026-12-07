#!/usr/bin/env python3
"""master-record: run MAME unmodified and store a scenario as a master.

    python3 tools/master-record.py idle                        no input
    python3 tools/master-record.py --scripted-play coin-start    scripted play
    ... --update                                               record in Git

A scenario is tests/masters/NAME.yaml (see tools/lib/play.py).

No input: MAME runs from cold boot with every button released. The scenario
keeps frames `from` to `to`, or, without `to`, runs until its `stop`
situation starts for the given time (for idle: the second NAMCO PRESENTS.,
where the attract loop begins again), with `frames` as a ceiling.

--scripted-play: the scenario's `steps` run inside MAME once per VBlank, waiting
for screen situations (tests/masters/situations.yaml) and pressing buttons.
The events actually applied are what the master records: they go to
tests/masters/NAME.inputs, and a program under test receives exactly those
events on exactly those frames (pixel-diff --input), never the script.

Each distinct raster is written once to build/master/NAME/HASH.png and read
back. The digests, the scenario file's SHA-256 and the applied events are
then compared with what Git holds: any difference fails and names it, so
regenerating on another machine proves the master is the same. --update
records them instead (a new scenario, a changed script or a new MAME
revision: check the change before committing it) and removes images no frame
uses any more. Sound is not recorded yet; the MAME sound hook stays off.

Exit status: 0 when the master was written and matches Git (or was recorded
with --update), 1 when it differs, 2 when MAME, the scenario or the store fails.
"""

import argparse
import hashlib
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))

from av_trace import MameTrace, TraceError  # noqa: E402
from master import (MASTERS, ROOT, STORE, Digests, MasterError, load_digests,  # noqa: E402
                    mame_revision, read_png, write_png)
from play import (compile_plan, events_sha256, events_text, load_scenario,  # noqa: E402
                  load_situations, read_events, situations_file)

MAME = ROOT / "third_party" / "mame" / "mappy"


def record(scenario, store, mame=MAME, rom_path=ROOT):
    """Run MAME for the scenario and store every distinct raster; return digests and events."""
    store.mkdir(parents=True, exist_ok=True)
    situations = load_situations()
    with tempfile.TemporaryDirectory(prefix="master-record-") as directory:
        directory = Path(directory)
        situations_file(situations, directory / "situations.txt")
        environment = {"MAPPY_SITUATIONS": str(directory / "situations.txt"),
                       "MAPPY_EVENTS_OUT": str(directory / "events.txt")}
        if scenario.scripted:
            (directory / "plan.txt").write_text("\n".join(compile_plan(scenario, situations)) + "\n")
            environment["MAPPY_PLAN"] = str(directory / "plan.txt")
        if scenario.stop:
            environment["MAPPY_STOP"] = f"{scenario.stop[0]} {scenario.stop[1]}"
        ceiling = scenario.frames if scenario.last is None else scenario.last + 1
        per_frame, stream, written, checked = [], hashlib.sha256(), 0, set()
        with MameTrace(mame, rom_path, ceiling, first=scenario.first, environment=environment,
                       open_ended=scenario.stop is not None, audio=False) as run:
            for _, raster, _ in run:
                digest = hashlib.sha256(raster).hexdigest()
                stream.update(raster)
                per_frame.append(digest)
                if digest in checked:
                    continue
                path = store / f"{digest}.png"
                if not path.exists():
                    write_png(path, raster)
                    written += 1
                # Every image is read back once, including ones from an earlier run.
                if hashlib.sha256(read_png(path)).hexdigest() != digest:
                    raise MasterError(f"{path} does not read back as the raster it stores")
                checked.add(digest)
            run.finish()
        if scenario.stop and run.frames == ceiling:
            raise MasterError(f"{scenario.name}: stop situation {scenario.stop[0]} "
                              f"(time {scenario.stop[1]}) not reached within {ceiling} frames")
        events = read_events(directory / "events.txt")
    digests = Digests(scenario.name, mame_revision(), scenario.first, stream.hexdigest(), per_frame,
                      scenario.script_sha256, events_sha256(events))
    return digests, events, written


def first_change(old, new):
    for what, a, b in (("MAME revision", old.mame, new.mame),
                       ("scenario file SHA-256", old.scenario_sha256, new.scenario_sha256),
                       ("applied inputs SHA-256", old.inputs_sha256, new.inputs_sha256),
                       ("first frame", old.first, new.first),
                       ("frame count", len(old.per_frame), len(new.per_frame))):
        if a != b:
            return f"{what} {b}, recorded {a}"
    for index, (a, b) in enumerate(zip(old.per_frame, new.per_frame)):
        if a != b:
            return f"frame {old.first + index}: raster SHA-256 {b}, recorded {a}"
    if old.stream_sha256 != new.stream_sha256:
        return f"stream SHA-256 {new.stream_sha256}, recorded {old.stream_sha256}"
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("scenario", help="scenario name in tests/masters")
    parser.add_argument("--scripted-play", action="store_true",
                        help="run the scenario's scripted steps (scenarios with `steps`)")
    parser.add_argument("--update", action="store_true",
                        help="record the master in tests/masters instead of checking it")
    parser.add_argument("--mame", type=Path, default=MAME)
    parser.add_argument("--rom-path", type=Path, default=ROOT)
    parser.add_argument("--masters", type=Path, default=MASTERS, help=argparse.SUPPRESS)
    parser.add_argument("--store", type=Path, default=STORE,
                        help="where images go (default: build/master)")
    args = parser.parse_args()

    try:
        scenario = load_scenario(args.scenario, args.masters)
        if scenario.scripted != args.scripted_play:
            raise MasterError(f"{args.scenario}.yaml has {'' if scenario.scripted else 'no '}steps: "
                              f"run {'with' if scenario.scripted else 'without'} --scripted-play")
        store = args.store / scenario.name
        started = time.monotonic()
        digests, events, written = record(scenario, store, args.mame, args.rom_path)
        distinct = set(digests.per_frame)
        size = sum(store.joinpath(f"{d}.png").stat().st_size for d in distinct)
        print(f"MAME {digests.mame}: frames {digests.first}-{digests.end - 1} "
              f"({len(digests.per_frame)}), {distinct.__len__()} distinct rasters "
              f"({written} new images, {size / 1e6:.1f} MB in {store}), {len(events)} input "
              f"events, in {time.monotonic() - started:.1f} s")
        print(f"stream SHA-256: {digests.stream_sha256}")
        recorded = args.masters / f"{scenario.name}.sha256"
        inputs = args.masters / f"{scenario.name}.inputs"
        if args.update or not recorded.exists():
            digests.write(args.masters)
            if events:
                inputs.write_text(events_text(events))
            elif inputs.exists():
                inputs.unlink()
            used = {f"{d}.png" for d in distinct}
            stale = [p for p in store.glob("*.png") if p.name not in used]
            for path in stale:
                path.unlink()
            print(f"Recorded {recorded}" + (f" and {inputs.name}" if events else "")
                  + (f"; removed {len(stale)} unused images" if stale else ""))
            return 0
        change = first_change(load_digests(scenario.name, args.masters), digests)
        if change:
            print(f"Differs from {recorded}: {change}", file=sys.stderr)
            return 1
        print(f"Matches {recorded}")
        return 0
    except (MasterError, TraceError, OSError) as error:
        print(error, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
