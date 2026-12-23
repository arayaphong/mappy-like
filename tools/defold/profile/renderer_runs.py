"""Run the D019 Linux bundle under Xvfb and summarize three processes per cadence."""
from pathlib import Path
from statistics import median
import subprocess

BUNDLE = Path(__file__).resolve().parents[3] / "build/defold-profile/linux/Mappy D019"
SCENES = ("R1", "B3", "R8", "MIX")


def parse(text, hz):
    rows = {}
    for line in text.splitlines():
        if not line.startswith("D019 "):
            continue
        _, rate, scene, draws, extra, *raw = line.split()
        draws, extra = int(draws), int(extra)
        values = list(map(float, raw))
        geo, stream, send, total, mid = values
        if int(rate) != hz or scene in rows or not 0 <= extra < draws <= hz * 12:
            raise ValueError(line)
        if min(values) < 0 or not 0 <= mid <= total or abs(geo + stream + send - total) > 0.003:
            raise ValueError(line)
        if hz == 60 and (extra or mid) or hz == 120 and (not extra or not mid):
            raise ValueError(line)
        if scene == "MIX" and draws != hz * 12:
            raise ValueError(line)
        rows[scene] = [draws, extra, *values]
    if tuple(rows) != SCENES:
        raise ValueError(f"missing or unordered D019 scenes: {list(rows)}")
    return rows


def main():
    runs = {120: [], 60: []}
    for _ in range(3):
        for hz, samples in runs.items():
            result = subprocess.run(
                ["xvfb-run", "-a", "-s", "-screen 0 672x864x24", "./MappyD019.x86_64",
                 f"--config=mappy.profile_hz={hz}", "--config=mappy.profile_exit=1"],
                cwd=BUNDLE, capture_output=True, text=True, timeout=180, check=True)
            samples.append(parse(result.stdout, hz))
            print(result.stdout.strip(), flush=True)
    print("Hz scene draws extra geometry stream send total extra_us [min..max] (us/update)")
    for hz, samples in runs.items():
        for scene in SCENES:
            columns = list(zip(*(sample[scene] for sample in samples)))
            mid = columns[-1]
            print(hz, scene, *(round(median(c), 3) for c in columns), f"[{min(mid)}..{max(mid)}]")


if __name__ == "__main__":
    main()
