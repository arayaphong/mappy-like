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
ASSETS_DIR = ROOT / "assets"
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

    mappy_img = Image.open(ASSETS_DIR / "mappy.png")
    goro_img = Image.open(ASSETS_DIR / "goro.png")
    meowky_img = Image.open(ASSETS_DIR / "meowky.png")
    logo_img = Image.open(ASSETS_DIR / "mappy_logo.png")
    namco_img = Image.open(ASSETS_DIR / "namco_logo.png")
    house_img = Image.open(ASSETS_DIR / "house_tiles.png")
    tmp_dir = ROOT / "tmp"
    spr_img = Image.open(tmp_dir / "sprites.png")
    til_img = Image.open(tmp_dir / "tiles.png")
    check(mappy_img.size == (320, 16) and goro_img.size == (128, 16) and meowky_img.size == (128, 16)
          and logo_img.size == (176, 48) and namco_img.size == (56, 8)
          and house_img.height == 8 and house_img.width > 0 and house_img.width % 8 == 0,
          f"active sprites/tiles in assets/: mappy={mappy_img.size}, goro={goro_img.size}, meowky={meowky_img.size}, logo={logo_img.size}, namco={namco_img.size}, house_tiles={house_img.size}")
    house_map = (ASSETS_DIR / "house_howto.map").read_text().splitlines()
    tramp_lines = [l for l in house_map if l.startswith("trampoline ")]
    row_lines = [l for l in house_map if l.startswith("row ")]
    check(len(row_lines) == 32 and len(tramp_lines) == 2,
          f"house_howto.map has 32 rows and 2 procedural trampolines (rows={len(row_lines)}, tramps={len(tramp_lines)})")
    check(spr_img.size == (2048, 256) and til_img.size == (2048, 512),
          f"raw reference sheets in tmp/: sprites={spr_img.size}, tiles={til_img.size}")
    check(not (ASSETS_DIR / "sprites.png").exists() and not (ASSETS_DIR / "tiles.png").exists(),
          "unused raw sheets/palette are not cluttering assets/")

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

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--to", "1973")
    check(rc == 0 and "Matched 1564 frames (frames 410-1973)" in line,
          f"reimpl/mappy matches master sequentially on 410-1973 (boot -> starring): {line[:85]}")

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--checkpoint", "title")
    check(rc == 0 and "Matched 215 frames (frames 802-1016)" in line,
          f"reimpl/mappy matches master on title checkpoint (802-1016): {line[:85]}")

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--frames", "1974", "--from", "1017", "--to", "1973")
    check(rc == 0 and "Matched 957 frames (frames 1017-1973)" in line,
          f"reimpl/mappy matches master on starring (1017-1973): {line[:85]}")

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--from", "1975", "--to", "2299")
    check(rc == 0 and "Matched 325 frames (frames 1975-2299)" in line,
          f"reimpl/mappy matches master on howto-house/trampoline/gap-1 (1975-2299): {line[:85]}")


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
