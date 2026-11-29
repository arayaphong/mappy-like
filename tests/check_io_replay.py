#!/usr/bin/env python3
"""Check coin1 before, at, and after an active 58XX control sample."""

import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

PLAYER = Path(__file__).resolve().parents[1] / "build" / "mappy"
FRAME_TICKS = 25_344
READ_TICK = 23_338_061  # Frame 920 VBlank + 77 ticks.


def main():
    check_ticks = [READ_TICK + relative_frame * FRAME_TICKS for relative_frame in (-1, 0, 1, 2)]
    with TemporaryDirectory(prefix="mappy-io-replay-") as directory:
        replay = Path(directory) / "coin1.ticks"
        for offset, at_read in [(-1, 1), (0, 1), (1, 0)]:
            press = READ_TICK + offset
            release = READ_TICK + FRAME_TICKS + 1
            replay.write_text(f"{press} coin1 press\n{release} coin1 release\n", encoding="ascii")
            run = subprocess.run(
                [str(PLAYER), "--headless", "923", "--replay-ticks", str(replay), "--trace-io"],
                text=True, capture_output=True,
            )
            if run.returncode:
                raise SystemExit(run.stderr.strip() or f"Legacy exited with status {run.returncode}")

            samples = {}
            for line in run.stderr.splitlines():
                if not line.startswith("58XX "):
                    continue
                tick, mode, port0, *_ = map(int, line.split()[1:])
                if tick in check_ticks:
                    samples[tick] = (mode, port0 & 1)
            expected = dict(zip(check_ticks, [(3, 0), (3, at_read), (3, 1), (3, 0)]))
            if samples != expected:
                raise SystemExit(f"Press at {press}: expected {expected}, got {samples}")
            print(f"Press {offset:+d} tick: coin1={at_read} at 58XX read {READ_TICK}")


if __name__ == "__main__":
    main()
