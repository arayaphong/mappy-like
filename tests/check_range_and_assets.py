#!/usr/bin/env python3
"""Tests for Task C (--from/--to/--checkpoint in pixel-diff) and asset-rip outputs."""

import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
COMPARE = ROOT / "tools" / "pixel-diff.py"
REPLAY = ROOT / "tools" / "master-replay.py"
ASSET_RIP = ROOT / "tools" / "asset-rip.py"
ASSETS_DIR = ROOT / "build" / "assets"
REIMPL_BIN = ROOT / "reimpl" / "mappy"

failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


def replay_wrapper(directory, name, replay_args):
    script = Path(directory) / name
    quoted = " ".join(f"'{a}'" for a in replay_args)
    script.write_text(f"#!/bin/sh\nexec '{sys.executable}' '{REPLAY}' \"$@\" {quoted}\n")
    script.chmod(0o755)
    return script


def run_diff(program, *extra):
    proc = subprocess.run(
        [sys.executable, str(COMPARE), "--program", str(program), *extra],
        capture_output=True, text=True, timeout=120,
    )
    line = (proc.stderr.strip() or proc.stdout.strip()).splitlines()[0] if (proc.stderr or proc.stdout) else ""
    return proc.returncode, line


def check_frame_ranges():
    with tempfile.TemporaryDirectory() as tmp:
        clean = replay_wrapper(tmp, "clean", [])
        flip4 = replay_wrapper(tmp, "flip4", ["--flip-pixel", "4:0:0"])
        flip5 = replay_wrapper(tmp, "flip5", ["--flip-pixel", "5:0:0"])
        flip10 = replay_wrapper(tmp, "flip10", ["--flip-pixel", "10:0:0"])
        flip11 = replay_wrapper(tmp, "flip11", ["--flip-pixel", "11:0:0"])
        bad_hdr2 = replay_wrapper(tmp, "bad2", ["--raster-tick-offset", "2:1"])

        rc, line = run_diff(flip4, "--frames", "15", "--from", "5", "--to", "10")
        check(rc == 0 and "Matched 6 frames (frames 5-10)" in line,
              f"difference before --from (frame 4) ignored: exit {rc} - {line[:80]}")

        rc, line = run_diff(flip11, "--frames", "15", "--from", "5", "--to", "10")
        check(rc == 0 and "Matched 6 frames (frames 5-10)" in line,
              f"difference after --to (frame 11) ignored: exit {rc} - {line[:80]}")

        rc, line = run_diff(flip5, "--frames", "15", "--from", "5", "--to", "10")
        check(rc == 1 and line.startswith("Frame 5:"),
              f"difference at --from (frame 5) reported: exit {rc} - {line[:80]}")

        rc, line = run_diff(flip10, "--frames", "15", "--from", "5", "--to", "10")
        check(rc == 1 and line.startswith("Frame 10:"),
              f"difference at --to (frame 10) reported: exit {rc} - {line[:80]}")

        rc, line = run_diff(bad_hdr2, "--frames", "15", "--from", "5", "--to", "10")
        check(rc == 2 and "frame 2: raster tick" in line,
              f"malformed header before --from still caught as exit 2: exit {rc} - {line[:80]}")

        rc, line = run_diff(clean, "--checkpoint", "boot-sprite-test")
        check(rc == 0 and "Matched 337 frames (frames 410-746)" in line,
              f"--checkpoint boot-sprite-test compares frames 410-746: exit {rc} - {line[:80]}")

        bad_cases = [
            ("from > to", ["--from", "10", "--to", "5"]),
            ("negative from", ["--from", "-1", "--to", "5"]),
            ("negative master-start", ["--master-start", "-1", "--to", "5"]),
            ("from < master-start", ["--master-start", "410", "--from", "287", "--to", "746"]),
            ("input before master-start", ["--master", "coin-start", "--master-start", "900", "--to", "950"]),
            ("past master end", ["--from", "6300", "--to", "6312"]),
            ("to >= frames", ["--frames", "10", "--from", "5", "--to", "10"]),
            ("unknown checkpoint", ["--checkpoint", "no-such-segment"]),
            ("checkpoint + from", ["--checkpoint", "boot-black", "--from", "287"]),
        ]
        for label, extra in bad_cases:
            rc, line = run_diff(clean, *extra)
            check(rc == 2, f"invalid range ({label}) returns exit 2 (got {rc}): {line[:70]}")


def check_assets():
    proc = subprocess.run([sys.executable, str(ASSET_RIP)], capture_output=True, text=True, timeout=120)
    check(proc.returncode == 0 and "Matches" in proc.stdout,
          f"asset-rip matches tests/masters/assets.sha256 (exit {proc.returncode})")

    spr_img = Image.open(ASSETS_DIR / "sprites.png")
    til_img = Image.open(ASSETS_DIR / "tiles.png")
    check(spr_img.size == (1024, 256) and spr_img.mode == "RGBA",
          f"sprites.png is 1024x256 RGBA (got {spr_img.size} {spr_img.mode})")
    check(til_img.size == (2048, 512) and til_img.mode == "RGBA",
          f"tiles.png is 2048x512 RGBA (got {til_img.size} {til_img.mode})")

    ttf_bytes = (ASSETS_DIR / "mappy.ttf").read_bytes()
    check(len(ttf_bytes) > 1024 and ttf_bytes[:4] == b"\x00\x01\x00\x00",
          f"mappy.ttf has TrueType SFNT magic 0x00010000 ({len(ttf_bytes)} bytes)")

    tsv = (ASSETS_DIR / "boot_sprite_test.tsv").read_text().splitlines()
    step_lines = [l for l in tsv if l.startswith("STEP ")]
    delta_lines = [l for l in tsv if l.startswith("DELTA ")]
    has_abs_or_delay = any(l.startswith(("FRAME ", "START_DELAY")) for l in tsv)
    check(len(step_lines) == 38 and len(delta_lines) > 0 and not has_abs_or_delay,
          f"boot_sprite_test.tsv uses 38 relative STEPs and {len(delta_lines)} DELTAs (no START_DELAY or FRAME)")


def check_reimpl_sprite_test():
    build = subprocess.run(["make", "reimpl"], cwd=ROOT, capture_output=True, text=True, timeout=120)
    check(build.returncode == 0 and REIMPL_BIN.exists(),
          f"make reimpl builds {REIMPL_BIN.relative_to(ROOT)} cleanly (exit {build.returncode})")
    if build.returncode != 0:
        return

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--to", "801")
    check(rc == 0 and "Matched 392 frames (frames 410-801)" in line,
          f"reimpl/mappy matches master sequentially on 410-801 (sprites + mappy.ttf): {line[:85]}")

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--checkpoint", "boot-header")
    check(rc == 0 and "Matched 13 frames (frames 789-801)" in line,
          f"reimpl/mappy matches master on boot-header (789-801) via SDL_ttf: {line[:85]}")

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--frames", "802", "--from", "500", "--to", "780")
    check(rc == 0 and "Matched 281 frames (frames 500-780)" in line,
          f"reimpl/mappy with --master-start 410 + sub-range 500-780: {line[:85]}")


def main():
    check_frame_ranges()
    check_assets()
    check_reimpl_sprite_test()
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print("\nAll range-comparison and asset-rip checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
