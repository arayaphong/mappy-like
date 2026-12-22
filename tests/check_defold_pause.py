#!/usr/bin/env python3
"""check_defold_pause: the Defold port's pause menu against reimpl's, input for input.

The pause menu exists only in the windowed game, so no trace covers it. Both sides get the same
sequence of menu inputs: reimpl's PauseMenu through tools/defold/pause-check.cpp (linked with
reimpl's objects), the Lua port inside dmengine_headless (defold/test/pause_check.lua). Every
call's action, open state, selection and overlay draw commands (numbers as %.17g) must match.

    python3 tests/check_defold_pause.py [--no-build]
"""

import random
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "defold"))
import pause_tool  # noqa: E402

WRAPPER = ROOT / "tools" / "defold" / "mappy-headless"


def sequence():
    lines = ["0 0 0 0", "1 0 0 0", "0 0 1 0"]  # before opening: nothing happens
    # Every input pattern from every selection, opening again after each close.
    for sel in range(3):
        for pattern in range(16):
            lines.append("open")
            lines += ["0 1 0 0"] * sel
            lines.append(" ".join(str((pattern >> b) & 1) for b in (3, 2, 1, 0)))
    rng = random.Random(0x4D415050)
    for _ in range(400):
        lines.append("open" if rng.random() < 0.08 else " ".join(rng.choice("0000001") for _ in range(4)))
    return "\n".join(lines) + "\n"


def main():
    if "--no-build" not in sys.argv[1:]:
        subprocess.run(["bash", str(ROOT / "tools" / "defold" / "build.sh")], check=True)
    exe = pause_tool.build()
    seq = sequence()
    expect = subprocess.run([str(exe), "logic"], input=seq, check=True, capture_output=True, text=True).stdout
    with tempfile.TemporaryDirectory(prefix="defold-pause-") as tmp:
        seq_path = Path(tmp) / "seq.txt"
        out = Path(tmp) / "out.txt"
        seq_path.write_text(seq)
        proc = subprocess.run([str(WRAPPER), "--pause-seq", str(seq_path), "--pause-out", str(out)],
                              capture_output=True, text=True)
        if proc.returncode != 0 or not out.exists():
            print("FAIL: the Lua pause check did not run")
            print(proc.stderr.strip())
            return 1
        got = out.read_text()
    exp_lines, got_lines = expect.splitlines(), got.splitlines()
    for i, (a, b) in enumerate(zip(exp_lines, got_lines)):
        if a != b:
            print(f"FAIL: line {i + 1} differs\n  C++: {a}\n  Lua: {b}")
            return 1
    if len(exp_lines) != len(got_lines):
        print(f"FAIL: C++ printed {len(exp_lines)} lines, Lua {len(got_lines)}")
        return 1
    calls = seq.count("\n")
    print(f"ok: the pause menu matches reimpl on {calls} calls ({len(exp_lines)} lines: actions, "
          f"selection and overlay draw commands)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
