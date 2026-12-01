#!/usr/bin/env python3
"""Generate a stored MAME master: run MAME unmodified, keep every frame's raster.

    python3 tools/master-record.py idle            generate, then check against Git
    python3 tools/master-record.py idle --update   record new digests in Git

MAME runs once from cold boot with tools/mame/trace.lua for the scenario's
frames (tests/masters/NAME.scenario). Each distinct raster is written once to
build/master/NAME/HASH.png and read back to check it. The per-frame digests are
then compared with tests/masters/NAME.sha256: any difference fails, naming the
first frame, so regenerating on another machine proves the images match what
was recorded. --update writes the digest file instead, for a new scenario or a
new MAME revision (check the change before committing it), and removes images
no frame uses any more.

Exit status: 0 when the images were written and match the recorded digests (or
were recorded with --update), 1 when they differ, 2 when MAME, the scenario or
the store fails.
"""

import argparse
import hashlib
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))

from av_trace import MameTrace, TraceError
from master import (MASTERS, ROOT, STORE, Digests, MasterError, load_digests, load_scenario,
                    mame_revision, read_png, write_png)

MAME = ROOT / "third_party" / "mame" / "mappy"


def generate(scenario, store, mame=MAME, rom_path=ROOT):
    """Run MAME and store every distinct raster; return the digests."""
    store.mkdir(parents=True, exist_ok=True)
    per_frame, stream, written, checked = [], hashlib.sha256(), 0, set()
    with MameTrace(mame, rom_path, scenario.frames) as run:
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
    return Digests(scenario.name, mame_revision(), scenario.frames, stream.hexdigest(),
                   per_frame), written


def first_change(old, new):
    if old.mame != new.mame:
        return f"MAME revision {new.mame}, recorded {old.mame}"
    if old.frames != new.frames:
        return f"{new.frames} frames, recorded {old.frames}"
    frame = next((f for f in range(new.frames) if old.per_frame[f] != new.per_frame[f]), None)
    if frame is not None:
        return (f"frame {frame}: raster SHA-256 {new.per_frame[frame]}, "
                f"recorded {old.per_frame[frame]}")
    if old.stream_sha256 != new.stream_sha256:
        return f"stream SHA-256 {new.stream_sha256}, recorded {old.stream_sha256}"
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("scenario", help="scenario name in tests/masters")
    parser.add_argument("--update", action="store_true",
                        help="record the new digests in tests/masters/NAME.sha256")
    parser.add_argument("--mame", type=Path, default=MAME)
    parser.add_argument("--rom-path", type=Path, default=ROOT)
    parser.add_argument("--masters", type=Path, default=MASTERS, help=argparse.SUPPRESS)
    parser.add_argument("--store", type=Path, default=STORE,
                        help="where images go (default: build/master)")
    args = parser.parse_args()

    try:
        scenario = load_scenario(args.scenario, args.masters)
        if scenario.inputs:
            number, line = scenario.inputs[0]
            raise MasterError(f"{args.scenario}.scenario:{number}: inputs are not supported yet: {line}")
        store = args.store / scenario.name
        started = time.monotonic()
        digests, written = generate(scenario, store, args.mame, args.rom_path)
        distinct = len(set(digests.per_frame))
        size = sum(store.joinpath(f"{d}.png").stat().st_size for d in set(digests.per_frame))
        print(f"MAME {digests.mame}: {digests.frames} frames, {distinct} distinct rasters "
              f"({written} new images, {size / 1e6:.1f} MB in {store}) "
              f"in {time.monotonic() - started:.1f} s")
        print(f"stream SHA-256: {digests.stream_sha256}")
        recorded = args.masters / f"{scenario.name}.sha256"
        if args.update or not recorded.exists():
            digests.write(args.masters)
            used = {f"{d}.png" for d in digests.per_frame}
            stale = [p for p in store.glob("*.png") if p.name not in used]
            for path in stale:
                path.unlink()
            print(f"Recorded {recorded}" + (f"; removed {len(stale)} unused images" if stale else ""))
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
