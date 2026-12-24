#!/usr/bin/env python3
"""Tests for Task C (--from/--to/--checkpoint in pixel-diff) and asset-rip outputs."""

import hashlib
import json
import math
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
from av_trace import RASTER_BYTES, TRACE_BYTES, TRACE_HEADER, ReimplTrace  # noqa: E402
from master import Master  # noqa: E402
COMPARE = ROOT / "tools" / "pixel-diff.py"
REPLAY = ROOT / "tools" / "master-replay.py"
ASSET_RIP = ROOT / "tools" / "asset-rip.py"
SOUND_CUT = ROOT / "tools" / "sound-cut.py"
ASSETS_DIR = ROOT / "assets"
REIMPL_BIN = ROOT / "reimpl" / "mappy"

failures = []

# Round 18: stays alive in a shaft until Gosenzo catches Mappy mid-air (step ~4244).
ROUND18_STAY_INPUTS = (ROOT / "tests" / "inputs" / "round18-stay.inputs").read_text()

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
    top5_roof_img = Image.open(ASSETS_DIR / "house/top5_roof.png")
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
    wave_scores_img = Image.open(ASSETS_DIR / "sprites/wave_scores.png")
    tmp_dir = ROOT / "tmp"
    spr_img = Image.open(tmp_dir / "sprites.png")
    til_img = Image.open(tmp_dir / "tiles.png")
    check(mappy_img.size == (320, 16) and goro_img.size == (208, 16) and meowky_img.size == (176, 16)
          and logo_img.size == (176, 48) and namco_img.size == (56, 8)
          and rose_img.size == (8, 16) and go_img.size == (32, 16)
          and roof_img.size == (480, 40) and top5_roof_img.size == (216, 40) and walls_img.size == (16, 208)
          and beam_img.size == (40, 8) and fnd_img.size == (384, 16)
          and fcaps_img.size == (16, 16)
          and door_n_img.size == (96, 48) and door_p_img.size == (40, 48)
          and door_po_img.size == (72, 384)
          and items_img.size == (80, 16) and scores_img.size == (80, 16)
          and mult_img.size == (240, 16) and wave_scores_img.size == (576, 16),
          f"active sprites/layers in assets/: mappy={mappy_img.size}, goro={goro_img.size}, meowky={meowky_img.size}, wave_scores={wave_scores_img.size}, roof={roof_img.size}, items={items_img.size}")
    flat_leftovers = [p.name for p in ASSETS_DIR.iterdir() if p.is_file()]
    check(not flat_leftovers,
          f"assets/ files are grouped into subdirectories without flat leftovers ({flat_leftovers})")
    microwave_img = Image.open(ASSETS_DIR / "sprites/microwave.png")
    check(microwave_img.size == (48, 32),
          f"sprites/microwave.png holds the 3 colour frames of the 16x32 microwave ({microwave_img.size})")
    check(not (ASSETS_DIR / "house/microwave.png").exists()
          and not (ASSETS_DIR / "house/house_howto_bg.png").exists(),
          "no house/microwave.png and no single-scene house_howto_* PNGs")
    check(spr_img.size == (2048, 256) and til_img.size == (2048, 512),
          f"raw reference sheets in tmp/: sprites={spr_img.size}, tiles={til_img.size}")
    check(not (ASSETS_DIR / "sprites.png").exists() and not (ASSETS_DIR / "tiles.png").exists(),
          "unused raw sheets/palette are not cluttering assets/")

    ttf_bytes = (ASSETS_DIR / "fonts/PatrickHand-Regular.ttf").read_bytes()
    check(len(ttf_bytes) > 1024 and ttf_bytes[:4] == b"\x00\x01\x00\x00",
          f"fonts/PatrickHand-Regular.ttf has TrueType SFNT magic 0x00010000 ({len(ttf_bytes)} bytes)")

    tsv = (ASSETS_DIR / "data/boot_sprite_test.tsv").read_text().splitlines()
    step_lines = [l for l in tsv if l.startswith("STEP ")]
    sprite_lines = [l for l in tsv if l.startswith("SPRITE ")]
    has_legacy_tags = any(
        l.startswith(("FRAME ", "START_DELAY", "SLOTS ", "DELTA ", "UNIT_SIZE "))
        for l in tsv
    )
    check(len(step_lines) == 38 and len(sprite_lines) > 0 and not has_legacy_tags,
          f"data/boot_sprite_test.tsv uses 38 keyframe STEPs and {len(sprite_lines)} SPRITEs (no legacy slot/delta tags)")

    demo_tsv = (ASSETS_DIR / "data/demo_play_inputs.tsv").read_text().splitlines()
    demo_steps = [l for l in demo_tsv if l.startswith("STEP\t")]
    check(len(demo_steps) == 51,
          f"data/demo_play_inputs.tsv has 51 relative STEPs from ROM $A890-$A8F5 (got {len(demo_steps)})")
    demo_cat_tsv = (ASSETS_DIR / "data/demo_cat_decisions.tsv").read_text().splitlines()
    demo_cat_decisions = [l for l in demo_cat_tsv if l.startswith(("M ", "G "))]
    check(len(demo_cat_decisions) == 29,
          f"data/demo_cat_decisions.tsv has 29 recorded cat decisions (got {len(demo_cat_decisions)})")

    credit_roof = Image.open(ASSETS_DIR / "house/credit_roof.png")
    life_badge = Image.open(ASSETS_DIR / "ui/life_badge.png")
    hurry_img = Image.open(ASSETS_DIR / "ui/hurry.png")
    gosenzo_img = Image.open(ASSETS_DIR / "sprites/gosenzo.png")
    r5_img = Image.open(ASSETS_DIR / "ui/round_five.png")
    r10_img = Image.open(ASSETS_DIR / "ui/round_ten.png")
    roof_green = Image.open(ASSETS_DIR / "house/roof_green.png")
    roof_blue = Image.open(ASSETS_DIR / "house/roof_blue.png")
    attic_b = Image.open(ASSETS_DIR / "house/roof_attic_blue.png")
    attic_r = Image.open(ASSETS_DIR / "house/roof_attic_red.png")
    attic_g = Image.open(ASSETS_DIR / "house/roof_attic_green.png")
    balloon_red = Image.open(ASSETS_DIR / "sprites/balloon_red.png")
    balloon_goro = Image.open(ASSETS_DIR / "sprites/balloon_goro.png")
    music_note = Image.open(ASSETS_DIR / "ui/music_note.png")
    bonus_stage = Image.open(ASSETS_DIR / "house/bonus_stage.png")
    check(credit_roof.size == (216, 40) and life_badge.size == (16, 16),
          f"coin-start UI/house assets: credit_roof={credit_roof.size}, life_badge={life_badge.size}")
    check(hurry_img.size == (96, 16) and gosenzo_img.size == (128, 16)
          and r5_img.size == (16, 16) and r10_img.size == (16, 16)
          and roof_green.size == (480, 40) and roof_blue.size == (480, 40)
          and attic_b.size == (480, 40) and attic_r.size == (480, 40)
          and attic_g.size == (480, 40),
          f"Hurry-Up / Gosenzo / Round 2+ assets: hurry={hurry_img.size}, gosenzo={gosenzo_img.size}, "
          f"flags=({r5_img.size}, {r10_img.size}), roofs=({roof_green.size}, {attic_b.size})")
    check(balloon_red.size == (32, 16) and balloon_goro.size == (64, 32)
          and music_note.size == (16, 16) and bonus_stage.size == (480, 256),
          f"Bonus Round assets: red={balloon_red.size}, goro={balloon_goro.size}, "
          f"note={music_note.size}, stage={bonus_stage.size}")

    sproc = subprocess.run([sys.executable, str(SOUND_CUT)], capture_output=True, text=True, timeout=120)
    check(sproc.returncode == 0 and "Matches" in sproc.stdout,
          f"sound-cut matches tests/masters/sounds.sha256 (exit {sproc.returncode})")
    for wav_name in (
        "audio/sfx_trampoline.wav",
        "audio/sfx_microwave.wav",
        "audio/sfx_item.wav",
        "audio/sfx_coin.wav",
        "audio/bgm_story_intro.wav",
        "audio/bgm_round_start.wav",
        "audio/bgm_main.wav",
        "audio/bgm_main_hurry.wav",
        "audio/bgm_round_clear.wav",
        "audio/bgm_game_over.wav",
        "audio/bgm_bonus_intro.wav",
        "audio/bgm_bonus_play.wav",
        "audio/bgm_bonus_end.wav",
        "audio/sfx_death.wav",
        "audio/sfx_extra_life.wav",
        "audio/sfx_hurry.wav",
        "audio/sfx_gosenzo.wav",
        "audio/sfx_bonus_goro.wav",
        "audio/sfx_door.wav",
    ):
        wav_path = ASSETS_DIR / wav_name
        check(wav_path.exists() and wav_path.read_bytes()[:4] == b"RIFF",
              f"assets/{wav_name} is valid RIFF WAV ({wav_path.stat().st_size} bytes)")


def check_reimpl_sprite_test():
    build = subprocess.run(["make", "reimpl"], cwd=ROOT, capture_output=True, text=True, timeout=120)
    check(build.returncode == 0 and REIMPL_BIN.exists(),
          f"make reimpl builds {REIMPL_BIN.relative_to(ROOT)} cleanly (exit {build.returncode})")
    if build.returncode != 0:
        return

    # The frame ranges of idle are compared by the case tests/cases/idle.yaml (check_cases).
    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--checkpoint", "title")
    check(rc == 0 and "Matched 215 frames (frames 802-1016)" in line,
          f"reimpl/mappy matches master on title checkpoint (802-1016): {line[:85]}")

    rc, line = run_diff(REIMPL_BIN, "--master-start", "410", "--from", "3632", "--to", "5532")
    check(rc == 0 and "Matched 1901 frames (frames 3632-5532)" in line,
          f"reimpl/mappy matches the demo without scripted cat choices (3632-5532): {line[:85]}")

    check_demo_play_semantic()
    check_demo_decision_trace()
    check_trampoline_fallthrough_catch()
    check_top5_scene()


def check_trampoline_fallthrough_catch():
    def run(extra_poke, round_number=8):
        with tempfile.TemporaryDirectory(prefix="trampoline-fall-") as tmp_dir:
            trace_path = Path(tmp_dir) / "state.jsonl"
            env = dict(os.environ, MAPPY_TEST_POKE=extra_poke)
            proc = subprocess.run(
                [str(REIMPL_BIN), "--headless", "400", "--scene", "play", "--round", str(round_number),
                 "--trace-state", str(trace_path)],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env, timeout=30,
            )
            states = [json.loads(line) for line in trace_path.read_text().splitlines()]
            return proc.returncode, states

    for shaft, wx, start_uy, upper, lower in (
            ("left", 11, 110, 0, 1), ("right", 427, 60, 4, 5)):
        poke = f"300:fall={wx},{start_uy},{upper};300:tramp={upper},3,0"
        rc, states = run(poke, 2)
        fall = next((i for i, s in enumerate(states) if s["mappy"]["state"] == "fall_through"), None)
        caught = next((i for i, s in enumerate(states) if fall is not None and i > fall
                       and s["mappy"]["state"] == "trampoline_dip"
                       and s["mappy"]["shaft"] == lower), None)
        check(rc == 0 and fall is not None and caught is not None and not states[-1]["caught"],
              f"round 2 {shaft}: the intact lower trampoline catches the fall "
              f"(fall={fall}, dip={caught})")

        rc, states = run(poke + f";300:tramp={lower},4,0", 2)
        check(rc == 0 and states[-1]["caught"],
              f"round 2 {shaft}: a torn lower trampoline does not save the fall")

    rc, states = run("300:fall=219,110,2;300:tramp=2,3,0")
    fall = next((i for i, s in enumerate(states) if s["mappy"]["state"] == "fall_through"), None)
    caught = next((i for i, s in enumerate(states) if s["mappy"]["state"] == "trampoline_dip"
                   and s["mappy"]["shaft"] == 3), None)
    survived = rc == 0 and fall is not None and caught is not None and not states[-1]["caught"]
    check(survived,
          f"fall through a torn upper trampoline continues onto the intact lower one (fall={fall}, dip={caught})")

    rc, states = run("300:fall=219,110,2;300:tramp=2,3,0;300:tramp=3,4,0;300:tramp=4,4,0")
    check(rc == 0 and states[-1]["caught"],
          "fall through a torn upper trampoline is fatal when every lower trampoline is torn")

    rc, states = run("300:fall=219,110,2;300:tramp=2,3,0;300:tramp=3,4,0;300:tramp=4,4,0")
    fall = next((i for i, s in enumerate(states) if s["mappy"]["state"] == "fall_through"), None)
    off_axis_dip = next((i for i, s in enumerate(states) if fall is not None and i > fall
                         and s["mappy"]["state"] == "trampoline_dip" and s["mappy"]["shaft"] != 2), None)
    check(rc == 0 and off_axis_dip is None and states[-1]["caught"],
          "an intact trampoline on another shaft does not catch the fall")

    rc, states = run("300:fall=219,110,2;300:tramp=2,3,0")
    fall = next((i for i, s in enumerate(states) if s["mappy"]["state"] == "fall_through"), None)
    first_intact = next((i for i, s in enumerate(states) if fall is not None and i > fall
                         and s["mappy"]["state"] == "trampoline_dip" and s["mappy"]["shaft"] == 3), None)
    check(rc == 0 and first_intact is not None and not states[-1]["caught"],
          f"the first intact lower trampoline catches the fall (dip={first_intact})")

    rc, states = run("300:fall=219,110,2;300:tramp=2,3,0;300:tramp=3,4,0;300:cat0=0,80,1;300:cat1=0,176,1;300:cat2=0,144,1")
    fall = next((i for i, s in enumerate(states) if s["mappy"]["state"] == "fall_through"), None)
    first_intact = next((i for i, s in enumerate(states) if fall is not None and i > fall
                         and s["mappy"]["state"] == "trampoline_dip" and s["mappy"]["shaft"] == 4), None)
    check(rc == 0 and first_intact is None and states[-1]["caught"],
          f"a torn next lower trampoline cannot save the fall, even with another intact one below (dip={first_intact})")
    check_occupied_trampoline_and_input_guards()


def check_occupied_trampoline_and_input_guards():
    def run(poke, inputs=""):
        with tempfile.TemporaryDirectory(prefix="interaction-guards-") as tmp_dir:
            trace_path = Path(tmp_dir) / "state.jsonl"
            input_path = Path(tmp_dir) / "inputs.txt"
            input_path.write_text(inputs)
            proc = subprocess.run(
                [str(REIMPL_BIN), "--headless", "400", "--scene", "play", "--round", "8",
                 "--trace-state", str(trace_path), "--input", str(input_path)],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                env=dict(os.environ, MAPPY_TEST_POKE=poke), timeout=30,
            )
            return proc.returncode, [json.loads(line) for line in trace_path.read_text().splitlines()]

    rc, states = run("300:fall=219,110,2;300:tramp=2,3,0;300:tramp=3,0,2")
    joined = any(s["mappy"]["state"] == "trampoline_dip" and s["mappy"]["shaft"] == 3
                 and s["trampolines"][3]["bouncer"] == 1 for s in states)
    check(rc == 0 and joined and not states[-1]["caught"],
          "Mappy joins an occupied lower trampoline instead of falling through")

    rc, states = run("300:fall=219,110,2", "301 p1_button press\n302 p1_button release\n")
    microwave_started = any(s["microwave"]["active"] for s in states)
    door_requested = any(d["opening"] for s in states if s["step"] >= 300 for d in s["doors"])
    check(rc == 0 and not microwave_started and not door_requested,
          "pressing the door button in mid-air does not open a door or fire a wave")

    rc, states = run("300:cat0=200,240,1;300:cat1=200,240,1")
    check(rc == 0 and not states[-1]["caught"] and states[-1]["score"] == 0,
          "Meowkies crossing one another do not catch Mappy or create a score")

    rc, states = run("300:catfall1=427,110,3")
    selected_cat = any(s["step"] >= 300 and s["cats"][1]["x"] == 427
                       and s["cats"][1]["state"] in {"shaft_fall", "trampoline_dip", "trampoline_rise"}
                       for s in states)
    check(rc == 0 and selected_cat, "catfall poke selects the requested cat")

    check_goro_interactions()
    check_gosenzo_interactions()


def check_goro_interactions():
    def run(poke, scene="play", frames=400):
        with tempfile.TemporaryDirectory(prefix="goro-interactions-") as tmp_dir:
            trace_path = Path(tmp_dir) / "state.jsonl"
            proc = subprocess.run(
                [str(REIMPL_BIN), "--headless", str(frames), "--scene", scene, "--round", "1",
                 "--trace-state", str(trace_path)],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                env=dict(os.environ, MAPPY_TEST_POKE=poke), timeout=30,
            )
            return proc.returncode, [json.loads(line) for line in trace_path.read_text().splitlines()]

    rc, states = run("300:fall=427,110,3;300:cat0=427,80,1")
    check(rc == 0 and not states[-1]["caught"],
          "Goro does not catch Mappy while they are on different levels")

    rc, states = run("300:cat0=0,240,0;301:stand=356,112,1;301:cat0=302,112,0")
    check(rc == 0 and states[-1]["caught"],
          "Goro catches Mappy when their level and x are in range")

    rc, states = run("300:stand=0,240,1;300:catfall=427,110,3")
    after_poke = [s for s in states if s["step"] >= 300]
    bounces = {s["trampolines"][3]["bounces"] for s in after_poke}
    goro_bounced = any(s["cats"][0]["state"] == "trampoline_dip" for s in after_poke)
    check(rc == 0 and goro_bounced and bounces == {0},
          f"Goro bouncing does not increase trampoline fatigue (bounced={goro_bounced}, bounces={bounces}, exit={rc})")

    hide_setup = ("300:stand=100,240,1;300:cat0=371,80,1;300:cat1=0,240,1;"
                  "300:cat2=0,208,1;300:cat3=0,176,1")
    rc, states = run(hide_setup, frames=460)
    after_poke = [s for s in states if s["step"] >= 300]
    hid = any(s["cats"][0]["hiding"] and not s["cats"][0]["surprised"] for s in after_poke)
    surprised = any(s["cats"][0]["surprised"] for s in after_poke)
    check(rc == 0 and hid and not surprised and states[-1]["cats"][0]["state"] == "walk"
          and states[-1]["score"] == 0 and states[-1]["items_remaining"] == 10
          and not states[-1]["caught"],
          f"Mappy outside Goro's range leaves the hide undisturbed (hid={hid}, surprised={surprised}, exit={rc})")

    rc, states = run(hide_setup + ";320:stand=378.75,80,-1;321:stand=377.75,80,-1")
    after_poke = [s for s in states if s["step"] >= 300]
    hid = any(s["cats"][0]["hiding"] and not s["cats"][0]["surprised"] for s in after_poke)
    surprised = any(s["cats"][0]["surprised"] for s in after_poke)
    check(rc == 0 and hid and surprised and states[-1]["score"] == 1000
          and states[-1]["items_remaining"] == 10 and not states[-1]["caught"],
          f"Goro surprise can trigger before Mappy picks up the item (hid={hid}, surprised={surprised}, "
          f"score={states[-1]['score']}, items={states[-1]['items_remaining']}, exit={rc})")


def check_gosenzo_interactions():
    def run(poke, round_number, frames=400):
        with tempfile.TemporaryDirectory(prefix="gosenzo-interactions-") as tmp_dir:
            trace_path = Path(tmp_dir) / "state.jsonl"
            proc = subprocess.run(
                [str(REIMPL_BIN), "--headless", str(frames), "--scene", "play",
                 "--round", str(round_number), "--trace-state", str(trace_path)],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                env=dict(os.environ, MAPPY_TEST_POKE=poke), timeout=30,
            )
            return proc.returncode, [json.loads(line) for line in trace_path.read_text().splitlines()]

    setup = ("300:stand=100,240,1;300:cat0=412,80,1;300:cat1=412,240,1;"
             "300:cat2=412,208,1;300:cat3=412,176,1")
    rc, states = run(setup + ";300:gos=390,80,-1", 1, frames=360)
    after_poke = [s for s in states if s["step"] >= 301]
    door_opened = any(s["doors"][0]["opening"] or s["doors"][0]["open"] for s in after_poke)
    crossed_door = any(s["gosenzo"]["x"] < 350 for s in after_poke[:50])
    wave_started = any(s["microwave"]["active"] for s in after_poke)
    caught_early = any(s["caught"] for s in after_poke[:50])
    check(rc == 0 and door_opened and crossed_door and wave_started and not caught_early,
          f"Gosenzo opens a power door, fires its wave, and crosses unharmed (opened={door_opened}, "
          f"crossed={crossed_door}, wave={wave_started}, exit={rc})")

    rc, states = run(setup + ";300:trapopen=0,0,0;300:gos=320,80,-1", 12, frames=430)
    after_poke = [s for s in states if s["step"] >= 301]
    fell = any(s["gosenzo"]["state"] == "trap_fall" for s in after_poke)
    first_stand = next((s["step"] for s in after_poke
                        if s["gosenzo"]["state"] == "stand" and s["gosenzo"]["y"] == 112), None)
    next_walk = next((s["step"] for s in after_poke
                      if first_stand is not None and s["step"] > first_stand
                      and s["gosenzo"]["state"] == "walk"), None)
    wait = next_walk - first_stand if first_stand is not None and next_walk is not None else None
    check(rc == 0 and fell and wait == 61 and states[-1]["score"] == 0 and not states[-1]["caught"],
          f"Gosenzo falls through a trap and waits 60 steps after landing (fell={fell}, "
          f"stand={first_stand}, walk={next_walk}, wait={wait}, score={states[-1]['score']}, exit={rc})")


def check_demo_decision_trace():
    with tempfile.TemporaryDirectory(prefix="demo-decisions-") as tmp_dir:
        trace_path = Path(tmp_dir) / "demo.jsonl"
        proc = subprocess.run(
            [str(REIMPL_BIN), "--headless", "1700", "--scene", "demo-play",
             "--trace-state", str(trace_path)],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30,
        )
        states = [json.loads(line) for line in trace_path.read_text().splitlines()]
        demo = [state for state in states if state["scene_phase"] == "demo"]
        unused = demo[-1]["demo_decisions_unused"] if demo else -1
        check(proc.returncode == 0 and unused == 0,
              f"demo-play consumes every recorded MAME cat decision (unused={unused}, exit={proc.returncode})")

def check_demo_play_semantic():
    """Verify demo-play Phases 2-4 (3768-6000) via semantic milestones: camera scroll, Floor 0 walk,
    item popups, trampoline fatigue colors, door[9] open, rightward microwave, Goro Safe #1 hide,
    wave score popup, chimney respawn, caught freeze, sprite clear, death spin, and collapse."""
    total_reimpl_frames = (6000 - 410) + 1  # 5591
    distinct_roof_strips = set()
    roof_at_3768 = None
    roof_at_4620 = None
    roof_by_mf = {}
    tv2_popup_ok = False
    tv1_popup_ok = False
    door9_open_ok = False
    tramp_blue_seen = False
    tramp_yellow_seen = False
    wave_frames = 0
    goro_safe_hide_ok = False
    wave_score_popup_ok = False
    chimney_drop_ok = False

    game_over_seen_4000 = False
    prev_go_px = None
    prev_roof_strip = None
    prev_playfield_px = None
    pre_clear_playfield_px = None
    spin_start_mf = None
    sprites_cleared_ok = False
    distinct_spin_playfields = set()
    collapse_playfields = []

    def extract_band(raster, uy0, uy1):
        row_stride = 288 * 4
        c0, c1 = uy0 * 4, uy1 * 4
        mv = memoryview(raster)
        return b"".join(mv[ry * row_stride + c0:ry * row_stride + c1] for ry in range(224))

    def px(buf, ux, uy):
        off = ((223 - ux) * 288 + uy) * 4
        return (buf[off + 2] << 16) | (buf[off + 1] << 8) | buf[off]

    def count_nonzero(buf, ux0, ux1, uy0, uy1, step=1):
        cnt = 0
        for ux in range(ux0, ux1, step):
            base = (223 - ux) * 288 * 4
            for uy in range(uy0, uy1, step):
                off = base + uy * 4
                if buf[off] != 0 or buf[off + 1] != 0 or buf[off + 2] != 0:
                    cnt += 1
        return cnt

    # The cats keep to the master's random side picks (tools/cat-choices.py), as in the demo it shows.
    idle_choices = ROOT / "tests" / "masters" / "idle.cat-choices"
    with ReimplTrace(REIMPL_BIN, total_reimpl_frames,
                     arguments=["--cat-choices", str(idle_choices)]) as trace:
        for rf, raster, _ in trace:
            mf = 410 + rf
            if mf < 3768:
                continue

            roof_strip = extract_band(raster, 26, 40)
            roof_by_mf[mf] = roof_strip
            if mf <= 5265:
                distinct_roof_strips.add(roof_strip)
            if mf == 3768:
                roof_at_3768 = roof_strip
            elif mf == 4620:
                roof_at_4620 = roof_strip

            if 3830 <= mf <= 3860 and not tv2_popup_ok:
                tv2_popup_ok = count_nonzero(raster, 112, 144, 224, 240) >= 25
            if 3990 <= mf <= 4030 and not tv1_popup_ok:
                tv1_popup_ok = count_nonzero(raster, 104, 152, 128, 146) >= 40
            if 4610 <= mf <= 4640 and not door9_open_ok:
                door9_open_ok = count_nonzero(raster, 82, 110, 230, 242) >= 40

            if 3900 <= mf <= 4650 and not (tramp_blue_seen and tramp_yellow_seen):
                for ux in range(0, 224, 2):
                    for uy in range(258, 268):
                        c = px(raster, ux, uy)
                        r, g, b = (c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF
                        if b > 180 and r < 80:
                            tramp_blue_seen = True
                        if r > 180 and g > 180 and b < 80:
                            tramp_yellow_seen = True

            if 4615 <= mf <= 4800:
                beam_sx = 80.0 + (mf - 4620) * 1.25
                if 0.0 <= beam_sx <= 208.0:
                    bx0 = max(0, math.floor(beam_sx) - 8)
                    bx1 = min(224, math.ceil(beam_sx) + 24)
                    wpx = 0
                    for ux in range(bx0, bx1):
                        base = (223 - ux) * 288 * 4
                        for uy in range(224, 240):
                            off = base + uy * 4
                            if max(raster[off], raster[off + 1], raster[off + 2]) >= 120:
                                wpx += 1
                    if wpx >= 20:
                        wave_frames += 1

            if 4160 <= mf <= 4260 and not goro_safe_hide_ok:
                goro_safe_hide_ok = count_nonzero(raster, 88, 136, 206, 226) >= 25
            if 4770 <= mf <= 4920 and not wave_score_popup_ok:
                wave_score_popup_ok = count_nonzero(raster, 120, 220, 228, 248) >= 40
            if 4970 <= mf <= 5050 and not chimney_drop_ok:
                chimney_drop_ok = count_nonzero(raster, 12, 68, 36, 62) >= 25

            go_px = count_nonzero(raster, 97, 129, 171, 187)
            playfield_px = count_nonzero(raster, 0, 224, 64, 256, 2) if mf >= 4500 else None
            if mf == 4000:
                game_over_seen_4000 = go_px >= 50
            if mf >= 4500 and spin_start_mf is None and prev_go_px is not None:
                if roof_strip == prev_roof_strip and (prev_go_px - go_px) >= 100:
                    spin_start_mf = mf
                    pre_clear_playfield_px = prev_playfield_px
            prev_go_px = go_px
            prev_roof_strip = roof_strip
            prev_playfield_px = playfield_px

            if spin_start_mf is not None:
                if mf == spin_start_mf + 1 and pre_clear_playfield_px is not None and playfield_px is not None:
                    sprites_cleared_ok = (pre_clear_playfield_px - playfield_px) >= 50
                if spin_start_mf + 5 <= mf <= spin_start_mf + 70:
                    distinct_spin_playfields.add(extract_band(raster, 64, 256))
                c_lo = min(6000, spin_start_mf + 115)
                c_hi = min(6000, spin_start_mf + 150)
                if c_lo <= mf <= c_hi:
                    collapse_playfields.append(extract_band(raster, 64, 256))
        trace.finish()

    scroll_ok = (len(distinct_roof_strips) >= 20
                 and roof_at_3768 is not None
                 and roof_at_4620 is not None
                 and roof_at_4620 != roof_at_3768)
    check(scroll_ok,
          f"demo-play camera scrolls across mansion (distinct_roofs={len(distinct_roof_strips)}, moved_at_4620={roof_at_4620 != roof_at_3768})")
    check(tv2_popup_ok and tv1_popup_ok and door9_open_ok,
          f"demo-play Phase 2 semantic milestones: TV2={tv2_popup_ok}, TV1={tv1_popup_ok}, door9_open={door9_open_ok}")
    chimney_ok = chimney_drop_ok if (spin_start_mf is None or spin_start_mf > 5150) else True
    check(goro_safe_hide_ok and wave_score_popup_ok and chimney_ok,
          f"demo-play Phase 3 Cat AI semantic milestones: goro_safe={goro_safe_hide_ok}, wave_score={wave_score_popup_ok}, chimney_drop={chimney_drop_ok}")

    spin_window_ok = (game_over_seen_4000 and spin_start_mf is not None and 4750 <= spin_start_mf <= 5950)
    caught_freeze_ok = False
    if spin_window_ok:
        freeze_strips = {roof_by_mf[m] for m in range(spin_start_mf - 60, spin_start_mf - 4) if m in roof_by_mf}
        caught_freeze_ok = (len(freeze_strips) == 1)
    collapse_static_ok = (len(collapse_playfields) >= 2 and len(set(collapse_playfields)) == 1)
    check(spin_window_ok and caught_freeze_ok and sprites_cleared_ok
          and len(distinct_spin_playfields) >= 4 and collapse_static_ok,
          f"demo-play Phase 4 caught & death spin semantic sequence: spin_start={spin_start_mf}, freeze={caught_freeze_ok}, cleared={sprites_cleared_ok}, spin_frames={len(distinct_spin_playfields)}, collapse={collapse_static_ok}")
    check(tramp_blue_seen and tramp_yellow_seen,
          f"demo-play shaft trampoline fatigue colors seen: blue={tramp_blue_seen}, yellow={tramp_yellow_seen}")
    check(wave_frames >= 80,
          f"demo-play 4620+ rightward microwave sprite renders across beam window (frames={wave_frames})")

    # Regression check: uneven variable dt_sec substeps (0.37+0.41+0.22) must preserve
    # real-time pacing across all semantic milestones without tick accumulators.
    sub_total_frames = (6000 - 3632) + 1  # 2369
    sub_env = dict(os.environ, MAPPY_TEST_SUBSTEPS="1")
    proc = subprocess.Popen(
        [str(REIMPL_BIN), "--headless", str(sub_total_frames), "--scene", "demo-play", "--trace-av"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=sub_env,
    )
    sub_tv2_ok = False
    sub_door9_ok = False
    sub_roof_by_mf = {}
    sub_game_over_4000 = False
    sub_prev_go_px = None
    sub_prev_roof = None
    sub_prev_playfield_px = None
    sub_pre_clear_pf = None
    sub_spin_start_mf = None
    sub_cleared_ok = False
    sub_collapse_playfields = []
    rec = bytearray(TRACE_BYTES)
    hdr_sz = TRACE_HEADER.size
    for rf in range(sub_total_frames):
        view = memoryview(rec)
        got = 0
        while got < TRACE_BYTES:
            n = proc.stdout.readinto(view[got:])
            if not n:
                break
            got += n
        assert got == TRACE_BYTES, f"short substep trace at rf={rf}"
        mf = 3632 + rf
        raster = rec[hdr_sz:hdr_sz + RASTER_BYTES]
        if mf >= 3768:
            sub_go_px = count_nonzero(raster, 97, 129, 171, 187)
            sub_roof = extract_band(raster, 26, 40)
            sub_roof_by_mf[mf] = sub_roof
            sub_pf_px = count_nonzero(raster, 0, 224, 64, 256, 2) if mf >= 4500 else None
            if 3830 <= mf <= 3860 and not sub_tv2_ok:
                sub_tv2_ok = count_nonzero(raster, 112, 144, 224, 240) >= 25
            if 4610 <= mf <= 4640 and not sub_door9_ok:
                sub_door9_ok = count_nonzero(raster, 82, 110, 230, 242) >= 40
            if mf == 4000:
                sub_game_over_4000 = sub_go_px >= 50
            if mf >= 4500 and sub_spin_start_mf is None and sub_prev_go_px is not None:
                if sub_roof == sub_prev_roof and (sub_prev_go_px - sub_go_px) >= 100:
                    sub_spin_start_mf = mf
                    sub_pre_clear_pf = sub_prev_playfield_px
            sub_prev_go_px = sub_go_px
            sub_prev_roof = sub_roof
            sub_prev_playfield_px = sub_pf_px
        if sub_spin_start_mf is not None:
            if mf == sub_spin_start_mf + 1 and sub_pre_clear_pf is not None and sub_pf_px is not None:
                sub_cleared_ok = (sub_pre_clear_pf - sub_pf_px) >= 50
            c_lo = min(6000, sub_spin_start_mf + 115)
            c_hi = min(6000, sub_spin_start_mf + 145)
            if c_lo <= mf <= c_hi:
                sub_collapse_playfields.append(extract_band(raster, 64, 256))
    proc.stdout.close()
    rc_sub = proc.wait(timeout=30)
    sub_spin_window_ok = (
        sub_game_over_4000
        and sub_spin_start_mf is not None
        and 4750 <= sub_spin_start_mf <= 5950
    )
    sub_freeze_ok = False
    if sub_spin_window_ok:
        sub_freeze_strips = {
            sub_roof_by_mf[m]
            for m in range(sub_spin_start_mf - 60, sub_spin_start_mf - 4)
            if m in sub_roof_by_mf
        }
        sub_freeze_ok = (len(sub_freeze_strips) == 1)
    sub_collapse_ok = (len(sub_collapse_playfields) >= 2 and len(set(sub_collapse_playfields)) == 1)
    sub_ok = (
        rc_sub == 0
        and sub_tv2_ok
        and sub_door9_ok
        and sub_spin_window_ok
        and sub_freeze_ok
        and sub_cleared_ok
        and sub_collapse_ok
    )
    check(sub_ok,
          f"demo-play continuous variable dt substeps (0.37+0.41+0.22) preserve semantic milestones (tv2={sub_tv2_ok}, door9={sub_door9_ok}, sub_spin={sub_spin_start_mf}, freeze={sub_freeze_ok}, cleared={sub_cleared_ok}, collapse={sub_collapse_ok})")


def _iter_reimpl_rasters(extra_args, total_frames, env=None):
    """Stream raw MPNF rasters from reimpl/mappy with custom CLI flags."""
    proc = subprocess.Popen(
        [str(REIMPL_BIN), *extra_args, "--headless", str(total_frames), "--trace-av"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env,
    )
    rec = bytearray(TRACE_BYTES)
    hdr_sz = TRACE_HEADER.size
    completed = False
    try:
        for rf in range(total_frames):
            view = memoryview(rec)
            got = 0
            while got < TRACE_BYTES:
                n = proc.stdout.readinto(view[got:])
                if not n:
                    break
                got += n
            assert got == TRACE_BYTES, f"short trace at rf={rf} (args={extra_args})"
            yield rf, bytes(rec[hdr_sz:hdr_sz + RASTER_BYTES])
        completed = True
    finally:
        proc.stdout.close()
        if completed:
            rc = proc.wait(timeout=30)
            assert rc == 0, f"reimpl/mappy exited {rc} for args={extra_args}"
        else:
            proc.terminate()
            proc.wait(timeout=30)


def check_top5_scene():
    """Verify Top5Scene bit-for-bit vs Master(idle) 5534-6311, substeps, and demo -> Top5 transition.
    The scene opens with the half-written table seen through the demo's view (5534)."""
    master = Master("idle")
    total_frames = (6311 - 5534) + 1  # 778
    first_mismatch = None
    matched = 0

    for rf, raster in _iter_reimpl_rasters(["--scene", "top5"], total_frames):
        mf = 5534 + rf
        digest = hashlib.sha256(raster).hexdigest()
        if digest == master.digest(mf):
            matched += 1
        elif first_mismatch is None:
            ref = master.raster(mf)
            diff_pos = None
            if ref is not None:
                for ry in range(224):
                    ux = 223 - ry
                    base = ry * 288 * 4
                    for uy in range(288):
                        off = base + uy * 4
                        if raster[off:off + 4] != ref[off:off + 4]:
                            diff_pos = (ux, uy, tuple(raster[off:off + 3]), tuple(ref[off:off + 3]))
                            break
                    if diff_pos is not None:
                        break
            first_mismatch = (rf, mf, digest[:12], master.digest(mf)[:12], diff_pos)

    check(matched == total_frames and first_mismatch is None,
          f"Top5Scene matches Master(idle) 5534-6311 bit-for-bit ({matched}/{total_frames}, mismatch={first_mismatch})")

    def has_rgb(buf, ux0, ux1, uy0, uy1, target_rgb, min_px=10):
        tr, tg, tb = target_rgb
        cnt = 0
        for ux in range(ux0, ux1):
            base = (223 - ux) * 288 * 4
            for uy in range(uy0, uy1):
                off = base + uy * 4
                if buf[off + 2] == tr and buf[off + 1] == tg and buf[off] == tb:
                    cnt += 1
                    if cnt >= min_px:
                        return True
        return False

    def playfield_empty(buf):
        for ux in range(0, 224, 2):
            base = (223 - ux) * 288 * 4
            for uy in range(24, 272, 2):
                off = base + uy * 4
                if buf[off] or buf[off + 1] or buf[off + 2]:
                    return False
        return True

    # Variable dt_sec substep regression (0.37 + 0.41 + 0.22):
    sub_env = dict(os.environ, MAPPY_TEST_SUBSTEPS="1")
    blank_start = False
    scroll_in_seen = False
    rest_roof_and_title = False
    row1_green = False
    row1_blue = False
    all_rows_yellow = False
    scroll_out_seen = False
    blank_end_with_rose = False

    for rf1, raster in _iter_reimpl_rasters(["--scene", "top5"], total_frames, env=sub_env):
        rf = rf1 - 1  # from the blank after the glimpse (5535)
        if rf == 0:
            blank_start = playfield_empty(raster)
        elif rf == 80:
            scroll_in_seen = has_rgb(raster, 80, 224, 256, 272, (222, 151, 81), 10)
        elif rf == 150:
            rest_roof_and_title = (
                has_rgb(raster, 20, 200, 32, 60, (33, 104, 255), 50)
                and has_rgb(raster, 64, 160, 96, 104, (222, 0, 0), 20)
            )
        elif 158 <= rf <= 223:
            if has_rgb(raster, 24, 192, 136, 144, (0, 255, 0), 20):
                row1_green = True
            if has_rgb(raster, 24, 192, 136, 144, (33, 104, 255), 20):
                row1_blue = True
        elif rf == 524:
            all_rows_yellow = all(
                has_rgb(raster, 24, 192, uy, uy + 8, (222, 222, 0), 20)
                for uy in (136, 160, 184, 208, 232)
            )
        elif rf == 640:
            scroll_out_seen = not playfield_empty(raster) and not has_rgb(raster, 5, 20, 100, 180, (255, 222, 174), 5)
        elif rf == 776:
            blank_end_with_rose = (
                playfield_empty(raster)
                and has_rgb(raster, 216, 224, 272, 288, (222, 0, 0), 10)
            )

    sub_top5_ok = (
        blank_start and scroll_in_seen and rest_roof_and_title
        and row1_green and row1_blue and all_rows_yellow
        and scroll_out_seen and blank_end_with_rose
    )
    check(sub_top5_ok,
          f"Top5Scene continuous variable dt substeps preserve milestones (start={blank_start}, in={scroll_in_seen}, rest={rest_roof_and_title}, blink={row1_green and row1_blue}, yellow={all_rows_yellow}, out={scroll_out_seen}, end={blank_end_with_rose})")

    # Sequential attract transition demo PlayScene -> Top5Scene:
    transition_blank_seen = False
    transition_top5_settled = False
    for rf, raster in _iter_reimpl_rasters(["--scene", "demo-play"], 2800):
        if rf > 1200 and not transition_blank_seen:
            if playfield_empty(raster):
                transition_blank_seen = True
        elif transition_blank_seen and not transition_top5_settled:
            if (has_rgb(raster, 20, 200, 32, 60, (33, 104, 255), 50)
                    and has_rgb(raster, 64, 160, 96, 104, (222, 0, 0), 20)):
                transition_top5_settled = True
                break

    check(transition_blank_seen and transition_top5_settled,
          f"attract sequence transitions demo PlayScene -> Top5Scene automatically (blank={transition_blank_seen}, settled={transition_top5_settled})")


def check_coin_start_phase1():
    """Coin insert, CreditScene (PUSH START) and StoryIntroScene at sub-step timing."""
    # The frames of Master(coin-start) are compared by the case tests/cases/coin-start.yaml (check_cases).
    with tempfile.TemporaryDirectory(prefix="coin-substeps-") as tmp_dir:
        inp = Path(tmp_dir) / "coin.inputs"
        inp.write_text("5 coin1 press\n9 coin1 release\n75 start1 press\n79 start1 release\n")
        sub_env = dict(os.environ, MAPPY_TEST_SUBSTEPS="1")

        def has_rgb(raster, x0, x1, y0, y1, rgb, min_cnt=1):
            cnt = 0
            r_t, g_t, b_t = rgb
            for ux in range(x0, x1):
                ry = 223 - ux
                base = ry * 288 * 4
                for uy in range(y0, y1):
                    off = base + uy * 4
                    if (raster[off + 2], raster[off + 1], raster[off]) == (r_t, g_t, b_t):
                        cnt += 1
                        if cnt >= min_cnt:
                            return True
            return False

        def playfield_empty(raster):
            for ry in range(224):
                base = ry * 288 * 4
                for uy in range(24, 272):
                    off = base + uy * 4
                    if raster[off] or raster[off + 1] or raster[off + 2]:
                        return False
            return True

        coin_blank = False
        credit_roof_settled = False
        push_start_green = False
        life_badges_shown = False
        rose_shown = False
        story_yellow = False
        walkers_seen = False
        story_end_blank = False

        for rf, raster in _iter_reimpl_rasters(
            ["--scene", "title", "--input", str(inp)], 345, env=sub_env
        ):
            if 6 <= rf <= 8 and playfield_empty(raster):
                coin_blank = True
            elif rf == 70:
                credit_roof_settled = has_rgb(raster, 30, 190, 24, 60, (222, 0, 0), 50)
                push_start_green = has_rgb(raster, 40, 185, 88, 96, (0, 255, 0), 20)
            elif 77 <= rf <= 82:
                if has_rgb(raster, 0, 32, 272, 288, (33, 104, 255), 10):
                    life_badges_shown = True
                if has_rgb(raster, 216, 224, 272, 288, (222, 0, 0), 10):
                    rose_shown = True
            elif 83 <= rf <= 335:
                if has_rgb(raster, 30, 190, 104, 112, (222, 222, 0), 20):
                    story_yellow = True
                if rf == 90 and has_rgb(raster, 150, 210, 240, 256, (151, 151, 174), 10):
                    walkers_seen = True
            elif rf >= 337 and playfield_empty(raster):
                story_end_blank = True

        sub_ok = (
            coin_blank and credit_roof_settled and push_start_green
            and life_badges_shown and rose_shown and story_yellow
            and walkers_seen and story_end_blank
        )
        check(sub_ok,
              f"coin-start Phase 1 variable dt substeps preserve milestones "
              f"(blank={coin_blank}, roof={credit_roof_settled}, push={push_start_green}, "
              f"lives={life_badges_shown}, rose={rose_shown}, story={story_yellow}, "
              f"walkers={walkers_seen}, end={story_end_blank})")


def check_play_scene_and_coin_start_gameplay():
    """Verify full coin-start gameplay loop (1133-2999), --scene play live control/scoring, and substeps."""
    def has_rgb(raster, x0, x1, y0, y1, rgb, min_cnt=1):
        cnt = 0
        r_t, g_t, b_t = rgb
        for ux in range(x0, x1):
            ry = 223 - ux
            base = ry * 288 * 4
            for uy in range(y0, y1):
                off = base + uy * 4
                if (raster[off + 2], raster[off + 1], raster[off]) == (r_t, g_t, b_t):
                    cnt += 1
                    if cnt >= min_cnt:
                        return True
        return False

    def any_nonzero(raster, x0, x1, y0, y1):
        for ux in range(x0, x1):
            ry = 223 - ux
            base = ry * 288 * 4
            for uy in range(y0, y1):
                off = base + uy * 4
                if raster[off] or raster[off + 1] or raster[off + 2]:
                    return True
        return False

    def count_badges(raster):
        return sum(1 for i in range(4) if has_rgb(raster, i * 16, (i + 1) * 16, 272, 288, (33, 104, 255), 10))

    def playfield_empty(raster, top=24):
        for ry in range(0, 224, 2):
            base = ry * 288 * 4
            for uy in range(top, 272, 2):
                off = base + uy * 4
                if raster[off] or raster[off + 1] or raster[off + 2]:
                    return False
        return True

    def score_band(raster):
        cols = []
        for ux in range(16, 64):
            ry = 223 - ux
            cols.append(raster[ry * 288 * 4 + 8 * 4:ry * 288 * 4 + 16 * 4])
        return b"".join(cols)

    # Test A: Full coin-start.inputs flow across StoryIntro -> FirstRoundEntry -> Life 1 -> Death -> Life 2 -> Life 3.
    shifted_lines = []
    for raw in (ROOT / "tests" / "masters" / "coin-start.inputs").read_text().splitlines():
        parts = raw.split("#", 1)[0].split()
        if parts:
            shifted_lines.append(f"{int(parts[0]) - 410} {parts[1]} {parts[2]}\n")

    with tempfile.TemporaryDirectory(prefix="play-check-") as tmp_dir:
        tmp_path = Path(tmp_dir)
        coin_inp = tmp_path / "coin_shifted.inputs"
        coin_inp.write_text("".join(shifted_lines))

        saw_1up_off = False
        saw_1up_on = False
        checks_a = {}
        for rf, raster in _iter_reimpl_rasters(["--input", str(coin_inp)], 2590):
            mf = 410 + rf
            if 1395 <= mf <= 1435:
                lbl = has_rgb(raster, 24, 48, 0, 8, (222, 0, 0), 10)
                if lbl:
                    saw_1up_on = True
                else:
                    saw_1up_off = True
            if mf == 1133:
                # The game is building the house: the roof is up, the floors below are not.
                checks_a["entry_build"] = (has_rgb(raster, 10, 210, 24, 60, (222, 0, 0), 50)
                                           and playfield_empty(raster, 80)
                                           and count_badges(raster) == 2)
            elif mf == 1150:
                checks_a["doorway_open"] = (
                    has_rgb(raster, 10, 210, 24, 60, (222, 0, 0), 50)
                    and not any_nonzero(raster, 192, 200, 234, 254)
                )
            elif mf == 1280:
                checks_a["wall_closed_qm"] = (
                    has_rgb(raster, 216, 224, 234, 254, (222, 151, 81), 10)
                    and has_rgb(raster, 200, 208, 240, 248, (255, 222, 174), 4)
                )
            elif mf == 1885:
                checks_a["ready1"] = (
                    has_rgb(raster, 40, 185, 102, 114, (0, 255, 0), 20)
                    and not has_rgb(raster, 70, 150, 134, 146, (255, 222, 174), 5)
                    and count_badges(raster) == 1
                )
            elif mf == 1950:
                checks_a["round1"] = (
                    has_rgb(raster, 40, 185, 102, 114, (0, 255, 0), 20)
                    and has_rgb(raster, 70, 150, 134, 146, (255, 222, 174), 15)
                    and count_badges(raster) == 1
                )
            elif mf == 2135:
                checks_a["life2_play"] = (
                    has_rgb(raster, 10, 210, 24, 60, (222, 0, 0), 50)
                    and count_badges(raster) == 1
                )
            elif mf == 2630:
                checks_a["ready_life3"] = (
                    has_rgb(raster, 40, 185, 102, 114, (0, 255, 0), 20)
                    and count_badges(raster) == 0
                )
            elif mf == 2695:
                checks_a["round_life3"] = (
                    has_rgb(raster, 70, 150, 134, 146, (255, 222, 174), 15)
                    and count_badges(raster) == 0
                )
            elif mf == 2880:
                checks_a["life3_play"] = (
                    has_rgb(raster, 10, 210, 24, 60, (222, 0, 0), 50)
                    and count_badges(raster) == 0
                )

        checks_a["blink_1up"] = saw_1up_off and saw_1up_on
        check(all(checks_a.values()) and len(checks_a) == 10,
              f"coin-start full gameplay (1133-2999) preserves entry, 1UP blink, death & respawn: {checks_a}")

        # Test B: --scene play interactive player walk left across Floor 0 -> collect TV #2 (+200) -> open door #8 under normal and substep mode.
        def count_rgb(raster, x0, x1, y0, y1, rgb):
            cnt = 0
            r_t, g_t, b_t = rgb
            for ux in range(x0, x1):
                ry = 223 - ux
                base = ry * 288 * 4
                for uy in range(y0, y1):
                    off = base + uy * 4
                    if (raster[off + 2], raster[off + 1], raster[off]) == (r_t, g_t, b_t):
                        cnt += 1
            return cnt

        play_inp = tmp_path / "play_live.inputs"
        play_inp.write_text("275 p1_left press\n362 p1_left release\n365 p1_button press\n369 p1_button release\n")
        for label, extra_env in (("normal", None), ("substeps", dict(os.environ, MAPPY_TEST_SUBSTEPS="1"))):
            pre_score = None
            post_score = None
            tv2_popup_seen = False
            door8_closed = False
            door8_opened = False
            for rf, raster in _iter_reimpl_rasters(
                ["--scene", "play", "--input", str(play_inp)], 390, env=extra_env
            ):
                if rf == 270:
                    pre_score = score_band(raster)
                elif rf == 362:
                    door8_closed = count_rgb(raster, 0, 40, 233, 255, (222, 151, 81)) <= 30
                elif rf == 380:
                    post_score = score_band(raster)
                    tv2_popup_seen = (pre_score is not None and post_score != pre_score)
                    door8_opened = count_rgb(raster, 0, 40, 233, 255, (222, 151, 81)) >= 80
            live_ok = (
                pre_score is not None
                and post_score is not None
                and post_score != pre_score
                and tv2_popup_seen
                and door8_closed
                and door8_opened
            )
            check(live_ok,
                  f"--scene play ({label}) accepts live move & door controls and updates score "
                  f"(tv2={tv2_popup_seen}, door_closed={door8_closed}, door_open={door8_opened})")


def check_hurry_gosenzo_and_rounds():
    """Verify Round 2 green roof, Round 5 Attic Red + Floor 6 walk, Round 16 5/10 HUD flags,
    and Round 18 Hurry-Up banner + Gosenzo Coin mid-air catch in normal & substep modes."""
    def count_rgb(raster, x0, x1, y0, y1, rgb):
        cnt = 0
        rt, gt, bt = rgb
        for ux in range(x0, x1):
            base = (223 - ux) * 288 * 4
            for uy in range(y0, y1):
                off = base + uy * 4
                if (raster[off + 2], raster[off + 1], raster[off]) == (rt, gt, bt):
                    cnt += 1
        return cnt

    # 1. Round 2: Green roof + two Round 1 roses on HUD.
    r2_roof_green = False
    r2_roses_ok = False
    for rf, raster in _iter_reimpl_rasters(["--scene", "play", "--round", "2"], 300):
        if rf == 260:
            r2_roof_green = count_rgb(raster, 20, 200, 26, 58, (0, 255, 0)) >= 100
            r2_roses_ok = (
                count_rgb(raster, 216, 224, 272, 288, (222, 0, 0)) >= 8
                and count_rgb(raster, 208, 216, 272, 288, (222, 0, 0)) >= 8
            )
    check(r2_roof_green and r2_roses_ok,
          f"--scene play --round 2 renders green roof and 2 HUD roses (roof={r2_roof_green}, roses={r2_roses_ok})")

    # 2. Round 16: HUD Round 10 + Round 5 + Round 1 flags.
    r16_hud_flags = False
    for rf, raster in _iter_reimpl_rasters(["--scene", "play", "--round", "16"], 270):
        if rf == 260:
            r16_hud_flags = (
                count_rgb(raster, 208, 224, 272, 288, (33, 104, 255)) >= 10
                and count_rgb(raster, 192, 208, 272, 288, (33, 104, 255)) >= 10
                and count_rgb(raster, 184, 192, 272, 288, (222, 0, 0)) >= 8
            )
    check(r16_hud_flags, f"--scene play --round 16 renders 10+5+1 HUD flags (flags={r16_hud_flags})")

    with tempfile.TemporaryDirectory(prefix="hurry-round-check-") as tmp_dir:
        tmp_path = Path(tmp_dir)

        # 3. Round 5 (normal ordinal 4): Attic Red roof, Round 5 blue balloon flag, and Attic Floor 6 walk.
        attic_inp = tmp_path / "attic.inputs"
        # Play begins at step 270 (the walk-in, hop and pan of the original), 31 after 239.
        attic_inp.write_text("287 p1_right press\n299 p1_right release\n409 p1_left press\n521 p1_left release\n")
        r5_attic_roof = False
        r5_flag = False
        r5_attic_walk = 0
        for rf, raster in _iter_reimpl_rasters(
            ["--scene", "play", "--round", "5", "--input", str(attic_inp)], 551
        ):
            if rf == 291:
                r5_attic_roof = count_rgb(raster, 20, 200, 26, 58, (222, 0, 0)) >= 50
                r5_flag = count_rgb(raster, 208, 224, 272, 288, (33, 104, 255)) >= 10
            if 406 <= rf <= 541 and count_rgb(raster, 0, 224, 48, 64, (222, 222, 255)) >= 8:
                r5_attic_walk += 1
        check(r5_attic_roof and r5_flag and r5_attic_walk >= 12,
              f"--scene play --round 5 renders Attic Red roof, Round 5 flag, and Attic Floor 6 walk "
              f"(roof={r5_attic_roof}, flag={r5_flag}, attic_frames={r5_attic_walk})")

        # 4. Round 18 (normal ordinal 14, h1=4, h2=10): Hurry-Up #1 + Gosenzo Coin mid-air catch,
        # verified in both standard 1x stepping and MAPPY_TEST_SUBSTEPS=1 variable substeps.
        # Mappy stays in the rightmost ground-floor shaft (round 2's house: closed above by the
        # trampoline at row 14): he steps out onto a floor on the rise after his third bounce and
        # walks back in; the inputs were generated against the reimpl trace for that layout.
        stay_inp = tmp_path / "round18_stay.inputs"
        stay_inp.write_text(ROUND18_STAY_INPUTS)
        for label, extra_env in (("normal", None), ("substeps", dict(os.environ, MAPPY_TEST_SUBSTEPS="1"))):
            h_yellow = False
            h_orange = False
            h_green = False
            base_emerald = None
            gosenzo_seen = False
            caught_ready = False
            for rf, raster in _iter_reimpl_rasters(
                ["--scene", "play", "--round", "18", "--input", str(stay_inp)], 4800, env=extra_env
            ):
                if 1240 <= rf <= 1460:
                    if count_rgb(raster, 0, 224, 30, 250, (222, 222, 0)) >= 20:
                        h_yellow = True
                    if count_rgb(raster, 0, 224, 30, 250, (222, 151, 0)) >= 20:
                        h_orange = True
                    if count_rgb(raster, 0, 224, 30, 250, (0, 184, 81)) >= 20:
                        h_green = True
                if rf == 3800:
                    base_emerald = count_rgb(raster, 0, 224, 64, 256, (0, 184, 81))
                elif 3940 <= rf <= 4250 and base_emerald is not None and not gosenzo_seen:
                    if count_rgb(raster, 0, 224, 64, 256, (0, 184, 81)) >= base_emerald + 25:
                        gosenzo_seen = True
                elif rf >= 4300 and not caught_ready:
                    if count_rgb(raster, 40, 185, 102, 114, (0, 255, 0)) >= 20:
                        caught_ready = True

            ok = h_yellow and h_orange and h_green and gosenzo_seen and caught_ready
            check(ok,
                  f"--scene play --round 18 ({label}) triggers 3-color HURRY banner, Gosenzo Coin, and catch "
                  f"(y={h_yellow}, o={h_orange}, g={h_green}, gosenzo={gosenzo_seen}, ready={caught_ready})")


def check_bonus_round():
    """Verify --scene bonus (Round 3): intro card, 9-shaft obstacle course & balloons,
    balloon score tally (EARNINGS), transition to Round 4 Attic Blue roof, and variable substeps."""
    def count_rgb(raster, x0, x1, y0, y1, rgb):
        cnt = 0
        rt, gt, bt = rgb
        for ux in range(x0, x1):
            base = (223 - ux) * 288 * 4
            for uy in range(y0, y1):
                off = base + uy * 4
                if (raster[off + 2], raster[off + 1], raster[off]) == (rt, gt, bt):
                    cnt += 1
        return cnt

    def score_1up_band(raster):
        cols = []
        for ux in range(16, 64):
            ry = 223 - ux
            cols.append(raster[ry * 288 * 4 + 8 * 4:ry * 288 * 4 + 16 * 4])
        return b"".join(cols)

    with tempfile.TemporaryDirectory(prefix="bonus-check-") as tmp_dir:
        inp = Path(tmp_dir) / "bonus_leap.inputs"
        inp.write_text("439 p1_left press\n454 p1_left release\n")
        for label, extra_env in (("normal", None), ("substeps", dict(os.environ, MAPPY_TEST_SUBSTEPS="1"))):
            intro_ok = False
            course_ok = False
            pre_score = None
            post_score = None
            tally_ok = False
            round4_ready = False
            round4_attic_blue = False
            round4_roses = False

            for rf, raster in _iter_reimpl_rasters(
                ["--scene", "bonus", "--input", str(inp)], 1884, env=extra_env
            ):
                if rf == 98:
                    # Title (row 8, first colour green), STING with the balloon (row 16, white and red),
                    # BEFORE ... ENDS (row 19, pink).
                    intro_ok = (
                        count_rgb(raster, 50, 175, 64, 72, (0, 255, 0)) >= 15
                        and count_rgb(raster, 50, 175, 128, 136, (222, 222, 255)) >= 15
                        and count_rgb(raster, 50, 175, 120, 140, (222, 0, 0)) >= 15
                        and count_rgb(raster, 40, 185, 152, 160, (255, 151, 255)) >= 20
                    )
                elif rf == 200:
                    pre_score = score_1up_band(raster)
                elif rf == 330:
                    course_ok = (
                        count_rgb(raster, 0, 224, 16, 256, (222, 151, 81)) >= 200
                        and count_rgb(raster, 0, 224, 16, 240, (222, 0, 0)) >= 20
                    )
                elif rf == 1334:
                    # EARNINGS from step 1164: the title (row 6, pink) and the red balloons' points
                    # (row 11, red) shown, the course gone.
                    tally_ok = (
                        count_rgb(raster, 0, 224, 24, 72, (222, 151, 81)) == 0
                        and count_rgb(raster, 60, 170, 48, 56, (255, 151, 255)) >= 20
                        and count_rgb(raster, 150, 184, 88, 96, (222, 0, 0)) >= 10
                    )
                elif rf == 1660:
                    post_score = score_1up_band(raster)
                elif rf == 1764:
                    round4_ready = (
                        count_rgb(raster, 0, 224, 24, 72, (222, 151, 81)) == 0
                        and count_rgb(raster, 70, 160, 134, 146, (255, 222, 174)) >= 15
                    )
                elif rf == 1864:
                    round4_attic_blue = count_rgb(raster, 20, 200, 26, 58, (33, 104, 255)) >= 50
                    round4_roses = all(
                        count_rgb(raster, 216 - i * 8, 224 - i * 8, 272, 288, (222, 0, 0)) >= 8
                        for i in range(4)
                    )

            score_increased = (pre_score is not None and post_score is not None and post_score != pre_score)
            all_ok = (
                intro_ok and course_ok and tally_ok and score_increased
                and round4_ready and round4_attic_blue and round4_roses
            )
            check(all_ok,
                  f"--scene bonus ({label}) completes intro, course, EARNINGS tally (+score), and Round 4 "
                  f"(intro={intro_ok}, course={course_ok}, tally={tally_ok}, score={score_increased}, "
                  f"r4_ready={round4_ready}, r4_blue={round4_attic_blue}, r4_roses={round4_roses})")


def check_bonus_tally_perfect():
    """EARNINGS of a perfect game (test poke: 15 red balloons and Goro's counted at step 1420, as MAME's
    $139E=$10, $139F=1 at frame 3100; the tally starts at step 1440, MAME frame 3135): the count 15,
    Goro's 2000, the 5000 and a total of 10000, colours and pixel counts read from MAME."""
    def count_rgb(raster, x0, x1, y0, y1, rgb):
        cnt = 0
        for ux in range(x0, x1):
            base = (223 - ux) * 288 * 4
            for uy in range(y0, y1):
                off = base + uy * 4
                if (raster[off + 2], raster[off + 1], raster[off]) == rgb:
                    cnt += 1
        return cnt

    env = dict(os.environ, MAPPY_TEST_POKE="1420:reds=15,0,1")
    got = None
    for rf, raster in _iter_reimpl_rasters(["--scene", "bonus"], 1885, env=env):
        if rf == 1884:  # tally step 444
            got = (count_rgb(raster, 112, 128, 88, 96, (222, 222, 0)),
                   count_rgb(raster, 152, 160, 128, 136, (33, 104, 255)),
                   count_rgb(raster, 152, 160, 168, 176, (222, 222, 0)),
                   count_rgb(raster, 152, 192, 216, 224, (0, 255, 0)))
    check(got == (46, 30, 27, 115),
          f"bonus EARNINGS perfect game: count 15, Goro 2, PERFECT 5, TOTAL 10000 pixels {got} (MAME (46, 30, 27, 115))")


def check_bonus_goro_run():
    """Goro's run after his balloon pops (test poke at step 794, as MAME frame 2500 with the bonus
    entered at 1706): 1-4 calls by round & 12; climbing his shaft (after a hop right when round & 12
    is 12) he pops balloon 6 or 7 if he reaches the top during the last call. Steps of the end pause
    and of the pop are the MAME frames minus 1706 (rounds 11 and 15 measured with the round index
    poked: pop at 2585 and 2638)."""
    cases = (
        # round, step the end pause starts, balloons left after the run (16 - Goro - Mappy's 2 - Goro's)
        (3, 794 + 27, 13),
        (7, 794 + 65, 13),
        (11, 794 + 85, 12),
        (15, 794 + 138, 12),
    )
    results = []
    with tempfile.TemporaryDirectory(prefix="bonus-goro-") as tmp_dir:
        for rnd, end_step, left in cases:
            trace = Path(tmp_dir) / f"r{rnd}.jsonl"
            env = dict(os.environ, MAPPY_TEST_POKE="794:goro=0,0,0")
            subprocess.run(
                [str(REIMPL_BIN), "--scene", "bonus", "--round", str(rnd), "--headless", "960",
                 "--trace-state", str(trace)],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env, check=True,
            )
            rows = [json.loads(line) for line in trace.read_text().splitlines() if line.strip()]
            first_pause = next((r["step"] for r in rows if r["scene_phase"] == "bonus_end_pause"), None)
            after = next((r["items_remaining"] for r in rows if r["step"] == end_step), None)
            results.append((rnd, first_pause, end_step, after, left))
    ok = all(fp == es and after == left for _, fp, es, after, left in results)
    check(ok, "bonus Goro run: end step and balloons left per round "
          + ", ".join(f"r{r}: {fp}/{es} {a}/{l}" for r, fp, es, a, l in results))


def check_name_entry():
    """Game over with a TOP 5 score (MAME: tests/masters/states/name-entry.inputs with the lives and
    score poked, 1300:2030=00,2037=25; reimpl: the same inputs 410 steps earlier, score 25000 and no
    lives poked at step 1000). The score goes in at rank 1 at 2323 as in MAME ($B97A), the lever
    changes the letters at 2614, 2641, 2658, 2675 and 2692 (MAME $BB24/$BB10 on the same frames),
    the name is ZD. and the title follows; with no button the entry times out and keeps '...'."""
    inputs = ROOT / "tests" / "masters" / "states" / "name-entry.inputs"
    lines = []
    for raw in inputs.read_text().splitlines():
        parts = raw.split()
        if parts and not parts[0].startswith("#"):
            lines.append(" ".join([str(int(parts[0]) - 410)] + parts[1:]))

    def run(input_lines, steps):
        with tempfile.TemporaryDirectory(prefix="name-entry-") as tmp_dir:
            inp = Path(tmp_dir) / "in.txt"
            inp.write_text("\n".join(input_lines) + "\n")
            trace = Path(tmp_dir) / "t.jsonl"
            env = dict(os.environ, MAPPY_TEST_POKE="1000:hud=25000,-1,0")
            subprocess.run([str(REIMPL_BIN), "--input", str(inp), "--headless", str(steps),
                            "--trace-state", str(trace)],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env, check=True)
            return [json.loads(line) for line in trace.read_text().splitlines() if line.strip()]

    rows = run(lines, 3100)
    changes = []
    prev = None
    for r in rows:
        key = (r["mode"], r["top5"][0] if r["top5"] else None)
        if key != prev:
            changes.append((r["step"] + 410, key))
        prev = key
    want = [
        (2323, ("name_entry", "25000 1 ...")),
        (2614, ("name_entry", "25000 1 Z..")),
        (2641, ("name_entry", "25000 1 ZA.")),
        (2658, ("name_entry", "25000 1 ZB.")),
        (2675, ("name_entry", "25000 1 ZC.")),
        (2692, ("name_entry", "25000 1 ZD.")),
        (3429, ("attract", "25000 1 ZD.")),
    ]
    check(changes[-len(want):] == want,
          f"name entry: rank 1 at 2323, letters as MAME, ZD. then the title ({changes[-len(want):]})")

    rows = run(lines[:4], 4800)
    end = next((r["step"] + 410 for r in rows if r["step"] > 2000 and r["mode"] == "attract"), None)
    check(end == 2323 + 2019 + 688 and rows[-1]["top5"][0] == "25000 1 ...",
          f"name entry times out at 4342 and keeps the blank initials (title at {end})")

    # Credits inserted before finishing name entry: goes to the credit screen at 3417 without sfx_coin.
    coin_lines = lines + ["2390 coin1 press", "2394 coin1 release"]
    rows = run(coin_lines, 3100)
    credit_row = next((r for r in rows if r["step"] + 410 >= 2323 and r["mode"] == "credit"), None)
    sfx_frames = [(r["step"] + 410, r["sfx"]) for r in rows if r["sfx"]]
    check(credit_row is not None and credit_row["step"] + 410 == 3417
          and credit_row["credits"] == 1 and credit_row["top5"][0] == "25000 1 ZD."
          and (2800, ["sfx_coin"]) in sfx_frames
          and all("sfx_coin" not in sfx for f, sfx in sfx_frames if f >= 3410),
          f"name entry with credit goes to credit screen at 3417 without extra sfx_coin ({credit_row and credit_row['step'] + 410})")


def check_name_entry_pixels():
    """Master(name-entry) is real play to TOP 5 row 5 (10840, round 2) with no RAM poke. reimpl
    reaches the same name entry from a round-2 game with the score poked and no life in reserve
    (its own play differs, so its GAME OVER and cats are not compared): from the cleared screen
    after GAME OVER (13955) the board scrolling in, Goro's walk, ENTER YOUR INITIALS!, the letters
    ZD. from the lever and button, the blinking row (with the frame lost as Goro gets home), Goro's
    hop and fall, the board scrolling out, CREDIT 0 and the title with the last score, frame for
    frame to 15299. Two values the game carries over from play are poked at the hand-over: Goro's
    walk counter ($2217 = 2) and the free-running countdown ($13B5 = $A2 at the hand-over)."""
    master_start = 11765   # reimpl frame 0 = master frame 11765 (13955 - 2190: the cleared screen)
    events = []
    for raw in (ROOT / "tests" / "masters" / "name-entry.inputs").read_text().splitlines():
        parts = raw.split("#", 1)[0].split()
        if parts and int(parts[0]) >= 14000:  # the name entry's lever and button
            events.append(f"{int(parts[0]) - master_start} {parts[1]} {parts[2]}")
    with tempfile.TemporaryDirectory(prefix="name-entry-px-") as tmp_dir:
        inp = Path(tmp_dir) / "in.txt"
        inp.write_text("395 coin1 press\n399 coin1 release\n460 start1 press\n464 start1 release\n"
                       + "\n".join(events) + "\n")
        env = dict(os.environ, MAPPY_TEST_POKE="1000:hud=10840,-1,0;2224:goroanim=2,0,0;2224:nametick=160,0,0")
        proc = subprocess.run(
            [sys.executable, str(COMPARE), "--program", str(REIMPL_BIN), "--master", "name-entry",
             "--master-start", str(master_start), "--input", str(inp), "--program-arg=--round",
             "--program-arg=2", "--from", "13955", "--to", "15299"],
            capture_output=True, text=True, timeout=300, env=env)
    out = (proc.stderr.strip() or proc.stdout.strip()).splitlines()
    line = out[0] if out else ""
    check(proc.returncode == 0 and "Matched 1345 frames (frames 13955-15299) with master name-entry" in line,
          f"reimpl/mappy matches Master(name-entry) 13955-15299, the name entry to the title: {line[:90]}")


def _load_poke_digests(name):
    frames = {}
    for raw in (ROOT / "tests" / "masters" / "pokes" / f"{name}.sha256").read_text().splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        key, value = line.split(None, 1)
        if key[0].isdigit():
            a, _, b = key.partition("-")
            for f in range(int(a), int(b or a) + 1):
                frames[f] = value
    return frames


def check_name_entry_credit_pixels():
    """Verify game end while credits remain against MAME rasters (and sound timing):
    1) name-entry-credit (15065-15165): coin inserted during name entry, board leaves, skips the
       title wait and enters the credit screen keeping 1UP and round flags, then Start1 clears
       1UP on the same step and starts StoryIntro with bgm_story_intro.
    2) game-over-credit (3800-3880): game over without TOP 5 while a credit remains."""
    ne_digests = _load_poke_digests("name-entry-credit")
    master_start = 11765
    events = ["395 coin1 press", "399 coin1 release", "460 start1 press", "464 start1 release"]
    for raw in (ROOT / "tests" / "masters" / "name-entry.inputs").read_text().splitlines():
        parts = raw.split("#", 1)[0].split()
        if parts and int(parts[0]) >= 14000:
            events.append(f"{int(parts[0]) - master_start} {parts[1]} {parts[2]}")
    events += [
        f"{14500 - master_start} coin1 press", f"{14504 - master_start} coin1 release",
        f"{15150 - master_start} start1 press", f"{15154 - master_start} start1 release",
    ]
    with tempfile.TemporaryDirectory(prefix="ne-credit-px-") as tmp_dir:
        inp = Path(tmp_dir) / "in.txt"
        inp.write_text("\n".join(events) + "\n")
        trace_path = Path(tmp_dir) / "t.jsonl"
        old_poke = os.environ.get("MAPPY_TEST_POKE")
        os.environ["MAPPY_TEST_POKE"] = "1000:hud=10840,-1,0;2224:goroanim=2,0,0;2224:nametick=160,0,0"
        try:
            bad = []
            with ReimplTrace(REIMPL_BIN, 15165 - master_start + 1,
                             arguments=["--input", str(inp), "--round", "2"]) as trace:
                for step, raster, _ in trace:
                    f = step + master_start
                    if 15065 <= f <= 15165 and hashlib.sha256(bytes(raster)).hexdigest() != ne_digests[f]:
                        bad.append(f)
            check(not bad,
                  f"reimpl/mappy matches MAME name-entry-credit 15065-15165 pixel for pixel (101 frames, bad={bad[:8]})")

            subprocess.run([str(REIMPL_BIN), "--input", str(inp), "--round", "2",
                            "--headless", str(15165 - master_start + 1), "--trace-state", str(trace_path)],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
            rows = [json.loads(line) for line in trace_path.read_text().splitlines() if line.strip()]
            sfx_by_f = {}
            for r in rows:
                non_stop = [s for s in r["sfx"] if s != "stop_all"]
                if non_stop:
                    sfx_by_f[r["step"] + master_start] = non_stop
            check(sfx_by_f.get(14500) == ["sfx_coin"]
                  and all(f not in sfx_by_f for f in range(15079, 15154))
                  and sfx_by_f.get(15154) == ["bgm_story_intro"],
                  f"name-entry-credit sound timing matches MAME (14500 sfx_coin, quiet 15079-15153, 15154 bgm_story_intro; got { {f: sfx_by_f.get(f) for f in (14500, 15080, 15081, 15150, 15154)} })")
        finally:
            if old_poke is None:
                os.environ.pop("MAPPY_TEST_POKE", None)
            else:
                os.environ["MAPPY_TEST_POKE"] = old_poke

    go_digests = _load_poke_digests("game-over-credit")
    with tempfile.TemporaryDirectory(prefix="go-credit-px-") as tmp_dir:
        go_events = []
        for raw in (ROOT / "tests" / "masters" / "game-over.inputs").read_text().splitlines():
            parts = raw.split("#", 1)[0].split()
            if parts and int(parts[0]) >= 410:
                go_events.append(f"{int(parts[0]) - 410} {parts[1]} {parts[2]}")
        go_events += [f"{820 - 410} coin1 press", f"{824 - 410} coin1 release"]
        inp = Path(tmp_dir) / "in.txt"
        inp.write_text("\n".join(go_events) + "\n")
        bad = []
        with ReimplTrace(REIMPL_BIN, 3880 - 410 + 1,
                         arguments=["--input", str(inp), "--cat-choices",
                                    str(ROOT / "tests" / "masters" / "game-over.cat-choices")]) as trace:
            for step, raster, _ in trace:
                f = step + 410
                if 3800 <= f <= 3880 and hashlib.sha256(bytes(raster)).hexdigest() != go_digests[f]:
                    bad.append(f)
        check(not bad,
              f"reimpl/mappy matches MAME game-over-credit 3800-3880 pixel for pixel (81 frames, bad={bad[:8]})")


def check_sound_events():
    """Item 10 (docs/name-entry-play-fixes.md): each sound starts and stops on the frame the game
    writes its command ($4040-$4056, the coin at $405E; tests/masters/NAME.sounds from
    tools/sound-diff.py record). The waveform is not compared. Runs: the four masters from power-on
    (with their inputs and cat picks), the name entry run of check_name_entry_pixels, and the bonus
    round from power-on (coin-start poked into round 3: the game at $2031/$2032, reimpl/ with its
    clear test poke, item 11) into round 4's play, with the cat picks of that run."""
    tool = ROOT / "tools" / "sound-diff.py"
    name_entry_inputs = ["395 coin1 press", "399 coin1 release", "460 start1 press", "464 start1 release"]
    for raw in (ROOT / "tests" / "masters" / "name-entry.inputs").read_text().splitlines():
        parts = raw.split("#", 1)[0].split()
        if parts and int(parts[0]) >= 14000:
            name_entry_inputs.append(f"{int(parts[0]) - 11765} {parts[1]} {parts[2]}")
    with tempfile.TemporaryDirectory(prefix="sound-diff-") as tmp_dir:
        inp = Path(tmp_dir) / "in.txt"
        inp.write_text("\n".join(name_entry_inputs) + "\n")
        runs = [
            ("idle", ["--to", "6311"], 42),
            ("coin-start", ["--to", "2999"], 17),
            ("game-over", ["--to", "3899"], 22),
            ("name-entry", ["--to", "13954"], 214),
            ("name-entry", ["--master-start", "11765", "--from", "13955", "--to", "15299", "--no-master-inputs",
                            "--input", str(inp), "--program-arg=--round", "--program-arg=2", "--env-poke",
                            "1000:hud=10840,-1,0;2224:goroanim=2,0,0;2224:nametick=160,0,0"], 3),
            ("bonus", ["--scenario", "coin-start", "--to", "4400", "--env-poke", "1040:clear=2,0,0",
                       "--program-arg=--cat-choices",
                       f"--program-arg={ROOT / 'tests' / 'masters' / 'bonus.cat-choices'}"], 27),
        ]
        for name, args, count in runs:
            proc = subprocess.run([sys.executable, str(tool), "compare", name, "--program", str(REIMPL_BIN)] + args,
                                  capture_output=True, text=True, timeout=600)
            out = (proc.stdout.strip() or proc.stderr.strip()).splitlines()
            line = out[0] if out else ""
            check(proc.returncode == 0 and line.startswith(f"Matched {count} sound events"),
                  f"sound commands of reimpl/mappy match {name} ({' '.join(args[:6])}): "
                  + (line if proc.returncode == 0 else " | ".join(out[:4]))[:160])


def check_cases():
    """Every test case in tests/cases/*.yaml compared by pixel-diff or poke-master (tools/lib/cases.py):
    the frames each case lists in `compared` match the MAME master pixel for pixel; the frames left
    out are in its `skip` with the reason. Custom cases name their own check function (checked_by)."""
    import cases
    for case in cases.load_cases():
        if case["compare"] == "custom":
            continue
        for ok, message in cases.compare(case, REIMPL_BIN):
            check(ok, message)


def check_reimpl_clean_source():
    """Guard against hardware/MAME/VBlank/frame-counter terminology leaking back into reimpl/src/."""
    reimpl_src = ROOT / "reimpl" / "src"
    files = sorted(p for p in reimpl_src.rglob("*") if p.is_file() and p.suffix in (".hpp", ".cpp"))
    check(len(files) > 0, f"reimpl/src contains C++ source files ({len(files)})")

    forbidden = re.compile(
        r"(\b(?:mame|vblank|vblanks|tilemap|tiles?|palettes?|rom|ram|vram|prom|6809|15xx|lfsr|spriteram|cpu|master|arcade)\b"
        r"|\bdip\s+switch(?:es)?\b"
        r"|\bpower-on\b"
        r"|\bstates\.yaml\b"
        r"|\bknowledge/"
        r"|\bsprite_slot\b"
        r"|\b(?:same_frame|take_same_frame_tiles|DoorClock|ChimneyClock|g_attract_hud|stale_score|stale_badges|bg_clip_w|HouseBuild|portrait_to_raw_raster)\b"
        r"|&\s*0xff\b"
        r"|\b(?:25344|192000)\b"
        r"|\battr\s+bit\b"
        r"|\bram_x\b"
        r"|\$[0-9A-Fa-f]{2,4}\b"
        r"|\bmp[x1]_[0-9a-z.]+\b"
        r"|\b\d+-frame\b"
        r"|\b\d+\s*frames?\b"
        r"|\bframes?\s+\d{3,4}\b"
        r"|\b\d{3,4}-\d{3,4}\b"
        r"|\(\d{3,4}\+\)"
        r"|\(\d+f\)"
        r"|\bpx/frame\b"
        r"|\bslots?\s+\d+\b"
        r"|\b(?:kClocksPerFrame|SlotDelta|SpriteSlotState|kGfxOffsets|num_slots_)\b)",
        re.IGNORECASE,
    )
    frame_var = re.compile(r"\b\w+_frames\b")
    allowed_literals = re.compile(r'"(?:RAM OK|ROM OK|ROM|house/extra_tiles)"')

    violations = []
    for path in files:
        rel = path.relative_to(ROOT)
        in_game_layer = rel.parts[2] in ("core", "world", "scenes", "platform") if len(rel.parts) > 2 else False
        for lineno, raw in enumerate(path.read_text().splitlines(), 1):
            masked = allowed_literals.sub('""', raw)
            match = forbidden.search(masked)
            if match:
                violations.append(f"{rel}:{lineno}: [{match.group(0)}]")
                continue
            if in_game_layer:
                fv = frame_var.search(masked)
                if fv:
                    violations.append(f"{rel}:{lineno}: [{fv.group(0)}]")

    detail = ", ".join(violations[:8]) + (" ..." if len(violations) > 8 else "")
    check(not violations,
          f"reimpl/src is free of hardware/VRAM/8-bit-register/MAME/VBlank terminology"
          + (f" ({len(violations)} found: {detail})" if violations else ""))


def main():
    check_reimpl_clean_source()
    if "--clean-source-only" in sys.argv[1:]:
        if failures:
            print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
            return 1
        print("\nAll clean-source architecture checks passed.")
        return 0
    check_frame_ranges()
    check_assets()
    check_reimpl_sprite_test()
    check_cases()
    check_coin_start_phase1()
    check_name_entry()
    check_name_entry_pixels()
    check_name_entry_credit_pixels()
    check_sound_events()
    check_play_scene_and_coin_start_gameplay()
    check_hurry_gosenzo_and_rounds()
    check_bonus_round()
    check_bonus_tally_perfect()
    check_bonus_goro_run()
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print("\nAll range-comparison and asset-rip checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
