"""Run the D060 Linux renderer probe and summarize independent processes per cadence."""
import argparse
import csv
import math
from pathlib import Path
from statistics import median
import subprocess

BUNDLES = Path(__file__).resolve().parents[3] / "build/defold-profile/linux"
SCENES = ("R1", "B3", "R8", "MIX")
FIELDS = ("run", "scale", "hz", "scene", "draws", "extra", "actors_us", "doors_us",
          "geometry_us", "stream_us", "send_us", "total_us", "extra_us")


def parse(text, hz, scale):
    rows = {}
    for line in text.splitlines():
        if not line.startswith("D060 "):
            continue
        _, density, rate, scene, draws, extra, *raw = line.split()
        draws, extra = int(draws), int(extra)
        values = list(map(float, raw))
        actors, doors, geo, stream, send, total, mid = values
        if int(density) != scale or int(rate) != hz or scene in rows or not 0 <= extra < draws <= hz * 12:
            raise ValueError(line)
        if not all(math.isfinite(v) and v >= 0 for v in values) or not actors or not total:
            raise ValueError(line)
        if mid > total or abs(actors + doors + geo + stream + send - total) > 0.00301:
            raise ValueError(line)
        if hz == 60 and (extra or mid) or hz == 120 and (not extra or not mid):
            raise ValueError(line)
        if scene == "MIX" and (draws != hz * 12 or not doors):
            raise ValueError(line)
        rows[scene] = [draws, extra, *values]
    if tuple(rows) != SCENES:
        raise ValueError(f"missing or unordered D060 scenes: {list(rows)}")
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scale", type=int, choices=(1, 2, 4), default=1)
    parser.add_argument("--runs", type=int, default=3, help="processes per cadence")
    parser.add_argument("--csv", type=Path, help="save all validated samples")
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be positive")
    title = f"Mappy D060 renderer {args.scale}x"
    program = BUNDLES / title / (title.replace(" ", "") + ".x86_64")
    if not program.is_file():
        parser.error(f"build first: tools/defold/profile/build.sh --{args.scale}x linux renderer")
    runs = {120: [], 60: []}
    for _ in range(args.runs):
        for hz, samples in runs.items():
            result = subprocess.run(
                ["xvfb-run", "-a", "-s", "-screen 0 672x864x24", str(program),
                 "--config=display.vsync=0", "--config=display.update_frequency=0",
                 f"--config=mappy.profile_hz={hz}", "--config=mappy.profile_exit=1"],
                cwd=program.parent, capture_output=True, text=True, timeout=600, check=True)
            samples.append(parse(result.stdout, hz, args.scale))
            print(result.stdout.strip(), flush=True)
    if args.csv:
        with args.csv.open("w", newline="") as f:
            writer = csv.writer(f, lineterminator="\n")
            writer.writerow(FIELDS)
            for hz, samples in runs.items():
                for i, sample in enumerate(samples, 1):
                    for scene, values in sample.items():
                        writer.writerow([i, args.scale, hz, scene, *values])
    print("Hz scene draws extra actors doors geometry stream send total extra_us [min..max] (us/update)")
    for hz, samples in runs.items():
        for scene in SCENES:
            columns = list(zip(*(sample[scene] for sample in samples)))
            mid = columns[-1]
            print(hz, scene, *(round(median(c), 3) for c in columns), f"[{min(mid)}..{max(mid)}]")


if __name__ == "__main__":
    main()
