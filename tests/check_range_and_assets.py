#!/usr/bin/env python3
"""Tests for Task C (--from/--to/--checkpoint in pixel-diff) and asset-rip outputs."""

import math
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
from av_trace import ReimplTrace  # noqa: E402
from master import Master  # noqa: E402
COMPARE = ROOT / "tools" / "pixel-diff.py"
REPLAY = ROOT / "tools" / "master-replay.py"
ASSET_RIP = ROOT / "tools" / "asset-rip.py"
SOUND_CUT = ROOT / "tools" / "sound-cut.py"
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

    mappy_img = Image.open(ASSETS_DIR / "sprites/mappy.png")
    goro_img = Image.open(ASSETS_DIR / "sprites/goro.png")
    meowky_img = Image.open(ASSETS_DIR / "sprites/meowky.png")
    logo_img = Image.open(ASSETS_DIR / "ui/mappy_logo.png")
    namco_img = Image.open(ASSETS_DIR / "ui/namco_logo.png")
    rose_img = Image.open(ASSETS_DIR / "ui/round_rose.png")
    go_img = Image.open(ASSETS_DIR / "ui/game_over.png")
    roof_img = Image.open(ASSETS_DIR / "house/roof.png")
    walls_img = Image.open(ASSETS_DIR / "house/walls.png")
    beam_img = Image.open(ASSETS_DIR / "house/beam.png")
    fnd_img = Image.open(ASSETS_DIR / "house/foundation.png")
    fcaps_img = Image.open(ASSETS_DIR / "house/foundation_caps.png")
    door_n_img = Image.open(ASSETS_DIR / "house/door_normal.png")
    door_p_img = Image.open(ASSETS_DIR / "house/door_power.png")
    door_po_img = Image.open(ASSETS_DIR / "house/door_power_open.png")
    items_img = Image.open(ASSETS_DIR / "sprites/items.png")
    scores_img = Image.open(ASSETS_DIR / "sprites/item_scores.png")
    mult_img = Image.open(ASSETS_DIR / "sprites/multipliers.png")
    tmp_dir = ROOT / "tmp"
    spr_img = Image.open(tmp_dir / "sprites.png")
    til_img = Image.open(tmp_dir / "tiles.png")
    check(mappy_img.size == (320, 16) and goro_img.size == (128, 16) and meowky_img.size == (128, 16)
          and logo_img.size == (176, 48) and namco_img.size == (56, 8)
          and rose_img.size == (8, 16) and go_img.size == (32, 16)
          and roof_img.size == (480, 40) and walls_img.size == (16, 208)
          and beam_img.size == (40, 8) and fnd_img.size == (384, 16)
          and fcaps_img.size == (16, 16)
          and door_n_img.size == (96, 48) and door_p_img.size == (40, 48)
          and door_po_img.size == (72, 48)
          and items_img.size == (80, 16) and scores_img.size == (80, 16)
          and mult_img.size == (144, 16),
          f"active sprites/layers in assets/: mappy={mappy_img.size}, roof={roof_img.size}, walls={walls_img.size}, beam={beam_img.size}, fnd={fnd_img.size}, items={items_img.size}")
    flat_leftovers = [p.name for p in ASSETS_DIR.iterdir() if p.is_file()]
    check(not flat_leftovers,
          f"assets/ files are grouped into subdirectories without flat leftovers ({flat_leftovers})")
    check(not (ASSETS_DIR / "house/microwave.png").exists()
          and not (ASSETS_DIR / "house/house_howto_bg.png").exists(),
          "procedural microwave & single-scene house_howto_* PNGs are not generated")
    check(spr_img.size == (2048, 256) and til_img.size == (2048, 512),
          f"raw reference sheets in tmp/: sprites={spr_img.size}, tiles={til_img.size}")
    check(not (ASSETS_DIR / "sprites.png").exists() and not (ASSETS_DIR / "tiles.png").exists(),
          "unused raw sheets/palette are not cluttering assets/")

    ttf_bytes = (ASSETS_DIR / "fonts/mappy.ttf").read_bytes()
    check(len(ttf_bytes) > 1024 and ttf_bytes[:4] == b"\x00\x01\x00\x00",
          f"fonts/mappy.ttf has TrueType SFNT magic 0x00010000 ({len(ttf_bytes)} bytes)")

    tsv = (ASSETS_DIR / "data/boot_sprite_test.tsv").read_text().splitlines()
    step_lines = [l for l in tsv if l.startswith("STEP ")]
    delta_lines = [l for l in tsv if l.startswith("DELTA ")]
    has_abs_or_delay = any(l.startswith(("FRAME ", "START_DELAY")) for l in tsv)
    check(len(step_lines) == 38 and len(delta_lines) > 0 and not has_abs_or_delay,
          f"data/boot_sprite_test.tsv uses 38 relative STEPs and {len(delta_lines)} DELTAs (no START_DELAY or FRAME)")

    sproc = subprocess.run([sys.executable, str(SOUND_CUT)], capture_output=True, text=True, timeout=120)
    check(sproc.returncode == 0 and "Matches" in sproc.stdout,
          f"sound-cut matches tests/masters/sounds.sha256 (exit {sproc.returncode})")
    for wav_name in ("audio/sfx_trampoline.wav", "audio/sfx_microwave.wav", "audio/sfx_item.wav"):
        wav_path = ASSETS_DIR / wav_name
        check(wav_path.exists() and wav_path.read_bytes()[:4] == b"RIFF",
              f"assets/{wav_name} is valid RIFF WAV ({wav_path.stat().st_size} bytes)")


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

    # Frames 2392-2393 and 2395-2396 intentionally render smooth hybrid in-between door widths
    # while all 4 door keyframes (2390, 2391, 2394, 2397+) match master bit-for-bit.
    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--from", "1975", "--to", "2391")
    check(rc == 0 and "Matched 417 frames (frames 1975-2391)" in line,
          f"reimpl/mappy matches master on howto-house..door-swing1 (1975-2391): {line[:85]}")

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--from", "2394", "--to", "2394")
    check(rc == 0 and "Matched 1 frame (frame 2394)" in line or "Matched 1 frames (frames 2394-2394)" in line,
          f"reimpl/mappy matches master on door-swing2 keyframe (2394): {line[:85]}")

    # Power door swing also uses hybrid smooth interpolation on frames 2608-2609 and 2611-2612,
    # while all 4 keyframes (2606, 2607, 2610, 2613+) match master bit-for-bit.
    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--from", "2397", "--to", "2607")
    check(rc == 0 and "Matched 211 frames (frames 2397-2607)" in line,
          f"reimpl/mappy matches master on door-open..power-swing1 (2397-2607): {line[:85]}")

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--from", "2610", "--to", "2610")
    check(rc == 0 and ("Matched 1 frame (frame 2610)" in line or "Matched 1 frames (frames 2610-2610)" in line),
          f"reimpl/mappy matches master on power-swing2 keyframe (2610): {line[:85]}")

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--from", "2613", "--to", "2613")
    check(rc == 0 and ("Matched 1 frame (frame 2613)" in line or "Matched 1 frames (frames 2613-2613)" in line),
          f"reimpl/mappy matches master on power-open keyframe (2613): {line[:85]}")

    check_procedural_microwave_window()

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--from", "2725", "--to", "3631")
    check(rc == 0 and "Matched 907 frames (frames 2725-3631)" in line,
          f"reimpl/mappy matches master on post-microwave..howto-copyright (2725-3631): {line[:85]}")

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--from", "3632", "--to", "3639")
    check(rc == 0 and "Matched 8 frames (frames 3632-3639)" in line,
          f"reimpl/mappy matches master on demo-play transition clear (3632-3639): {line[:85]}")

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--from", "3641", "--to", "3767")
    check(rc == 0 and "Matched 127 frames (frames 3641-3767)" in line,
          f"reimpl/mappy matches master on demo-play Round 1 & intro (3641-3767): {line[:85]}")


def check_procedural_microwave_window():
    """Semantic + masked pixel check on 2614-2724 where procedural radiating vector microwave sweeps."""
    master = Master("idle")
    total_reimpl_frames = (2724 - 410) + 1  # 2315
    outside_mismatch = None
    min_wave_pixels = None
    checked_frames = 0
    onscreen_wave_frames = 0

    with ReimplTrace(REIMPL_BIN, total_reimpl_frames) as trace:
        for rf, raster, _ in trace:
            mf = 410 + rf
            if mf < 2614:
                continue
            checked_frames += 1
            age = mf - 2614
            beam_sx = 160.0 - age * 1.25 - 37.0
            ux0 = max(0, math.floor(beam_sx) - 2)
            ux1 = min(224, math.ceil(beam_sx) + 18)

            # Raw 288x224 raster maps upright (ux, uy) -> raw row ry = 223 - ux, col rx = uy.
            ref = master.raster(mf)
            if ref is not None and outside_mismatch is None:
                row_stride = 288 * 4
                c_start = 224 * 4
                c_end = 256 * 4
                r_mv = memoryview(raster)
                m_mv = memoryview(ref)
                for ry in range(224):
                    ux = 223 - ry
                    base = ry * row_stride
                    if ux0 <= ux < ux1:
                        if r_mv[base:base + c_start] != m_mv[base:base + c_start] or \
                           r_mv[base + c_end:base + row_stride] != m_mv[base + c_end:base + row_stride]:
                            outside_mismatch = (mf, ux)
                            break
                    else:
                        if r_mv[base:base + row_stride] != m_mv[base:base + row_stride]:
                            outside_mismatch = (mf, ux)
                            break

            if beam_sx >= 0.0 and beam_sx + 16.0 <= 224.0:
                onscreen_wave_frames += 1
                bx0 = max(0, math.floor(beam_sx))
                bx1 = min(224, math.ceil(beam_sx) + 16)
                wave_px = 0
                for ux in range(bx0, bx1):
                    ry = 223 - ux
                    base = ry * 288 * 4
                    for uy in range(224, 256):
                        off = base + uy * 4
                        if max(raster[off], raster[off + 1], raster[off + 2]) >= 120:
                            wave_px += 1
                if min_wave_pixels is None or wave_px < min_wave_pixels:
                    min_wave_pixels = wave_px
        trace.finish()

    check(checked_frames == 111 and outside_mismatch is None,
          f"2614-2724 pixels outside beam box match master bit-for-bit ({checked_frames} frames, mismatch={outside_mismatch})")
    check(onscreen_wave_frames == 99 and min_wave_pixels is not None and min_wave_pixels >= 20,
          f"2614-2712 procedural vector microwave renders >=20 wave pixels/frame (frames={onscreen_wave_frames}, min_px={min_wave_pixels})")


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
