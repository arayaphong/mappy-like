#!/usr/bin/env python3
"""Compare two Legacy runs with the shared RAM, raster and PCM baseline."""

import argparse
import hashlib
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FRAMES = 1200
FIELDS = (
    ("shared RAM", 1024, "1fb7fa1e990c4f4e5df8c70a276bf4a8eba5d0df4c0a9ddb85615f4f9335f47f"),
    ("framebuffer", 288 * 224 * 4, "f153018b8651971c4e32e126762baf2d58a63dd0d1d7341258cf7061f0862ea9"),
    ("PCM", 792 * 2, "2709dcee7cad4a9e314469a953e28312a1bb7f0f12f3d44b7646e403284c2f5b"),
)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", type=Path, default=ROOT / "build" / "mappy",
                        help="optional executable from before the board split")
    args = parser.parse_args()
    suffix = ["--headless", str(FRAMES), "--trace-frame-state",
              "--assets", str(ROOT / "build" / "mappy.assets"),
              "--replay", str(ROOT / "tests" / "replays" / "coin1.frames")]
    player = ROOT / "build" / "mappy"
    hashes = [hashlib.sha256() for _ in FIELDS]
    nonzero_audio = 0
    with subprocess.Popen([str(args.reference.resolve()), *suffix], stdout=subprocess.PIPE) as left:
        with subprocess.Popen([str(player), *suffix], stdout=subprocess.PIPE) as right:
            for frame in range(FRAMES):
                for (name, size, _), digest in zip(FIELDS, hashes):
                    a, b = left.stdout.read(size), right.stdout.read(size)
                    if len(a) != size or len(b) != size:
                        raise SystemExit(f"Frame {frame}: incomplete {name}")
                    if a != b:
                        raise SystemExit(f"Frame {frame}: {name} differs")
                    digest.update(a)
                    if name == "PCM" and any(a):
                        nonzero_audio += 1
            if left.stdout.read(1) or right.stdout.read(1):
                raise SystemExit("Unexpected trace data")
            if left.wait() or right.wait():
                raise SystemExit("Legacy process failed")

    for (name, _, expected), digest in zip(FIELDS, hashes):
        if digest.hexdigest() != expected:
            raise SystemExit(f"{name}: expected {expected}, got {digest.hexdigest()}")
        print(f"{name}: {expected}")
    if nonzero_audio != 25:
        raise SystemExit(f"Expected 25 frames with nonzero PCM, got {nonzero_audio}")
    print(f"Matched {FRAMES} frames including {nonzero_audio} frames with nonzero PCM.")


if __name__ == "__main__":
    main()
