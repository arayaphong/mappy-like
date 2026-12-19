#!/usr/bin/env python3
"""Tests for Phase 2 Intent-Verification Baseline codec, tool, fault detection, and media independence."""

import copy
import hashlib
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
import intent_baseline as ib  # noqa: E402

INTENT_CHECK = ROOT / "tools" / "intent-check.py"
PILOT_BELL = ROOT / "tests" / "intent" / "replay-pilot-s5-bell.intent.jsonl.gz"

failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


def check_codec_and_typing():
    # Strict equality must not equate bool and int.
    check(ib.equal_strict(0, False) is False, "equal_strict distinguishes 0 from False")
    check(ib.equal_strict(1, True) is False, "equal_strict distinguishes 1 from True")
    check(ib.equal_strict(1.0, 1.0000005) is True, "equal_strict applies float tolerance")
    check(ib.equal_strict(1.0, 1.001) is False, "equal_strict rejects float drift beyond tolerance")

    # Lossless delta round-trip with appearing/disappearing state keys and sfx transitions.
    spec = {
        "name": "synthetic",
        "master_start": 410,
        "step_segments": [[0, 2]],
    }
    frames = [
        {
            "step": 0,
            "state": {"mode": "play", "round": 1, "bonus_phase": "intro"},
            "draw": {"sprites": [{"image": "sprites/mappy", "frame": 0, "x": 10.0, "y": 20.0, "flip_h": False}]},
            "sfx": ["sfx_coin"],
        },
        {
            "step": 1,
            "state": {"mode": "play", "round": 1},
            "draw": {"sprites": [{"image": "sprites/mappy", "frame": 1, "x": 12.0, "y": 20.0, "flip_h": True}]},
            "sfx": [],
        },
        {
            "step": 2,
            "state": {"mode": "play", "round": 2, "extra": True},
            "draw": {"sprites": [{"image": "sprites/mappy", "frame": 1, "x": 12.0, "y": 20.0, "flip_h": True}]},
            "sfx": ["sfx_door"],
        },
    ]

    with tempfile.TemporaryDirectory(prefix="intent-codec-") as td:
        p1 = Path(td) / "a.intent.jsonl.gz"
        p2 = Path(td) / "b.intent.jsonl.gz"
        ib.write_baseline_gz(p1, spec, frames)
        ib.write_baseline_gz(p2, spec, frames)
        h1 = hashlib.sha256(p1.read_bytes()).hexdigest()
        h2 = hashlib.sha256(p2.read_bytes()).hexdigest()
        check(h1 == h2, "write_baseline_gz is bit-for-bit deterministic across writes")

        header, decoded = ib.read_baseline_gz(p1)
        check(
            header["total_steps"] == 3 and ib.equal_strict(decoded, frames),
            "delta round-trip preserves appearing/disappearing state keys and sfx exactly",
        )


def _find_index(items, pred):
    for i, item in enumerate(items):
        if pred(item):
            return i
    raise AssertionError("expected element not found in sample step")


def check_fault_injection():
    header, exp_frames = ib.read_baseline_gz(PILOT_BELL)
    target_idx = _find_index(exp_frames, lambda f: f["step"] == 1659)

    def run_mutation(label, mutate_fn, required_substrings):
        # Deep-copy only the target step so shallow-copied unchanged lists in earlier steps are untouched.
        act_frames = list(exp_frames)
        act_frames[target_idx] = copy.deepcopy(exp_frames[target_idx])
        mutate_fn(act_frames[target_idx])
        res = ib.verify_frame_streams(header, exp_frames, act_frames, max_diffs=10)
        joined = " | ".join(res.get("diffs", ()))
        ok = (
            res["ok"] is False
            and res["step"] == 1659
            and all(sub in joined for sub in required_substrings)
        )
        check(ok, f"fault caught ({label}): step={res.get('step')} diffs={res.get('diffs')}")
        return res

    # 1. Sprite animation pose (frame)
    def mut_frame(fr):
        idx = _find_index(fr["draw"]["sprites"], lambda s: s["image"] == "sprites/mappy")
        fr["draw"]["sprites"][idx]["frame"] = 2

    run_mutation(
        "sprite frame",
        mut_frame,
        ["draw.sprites", '("sprites/mappy").frame', "expected 5, got 2"],
    )

    # 2. Sprite facing (flip_h)
    def mut_flip(fr):
        idx = _find_index(fr["draw"]["sprites"], lambda s: s["image"] == "sprites/mappy")
        fr["draw"]["sprites"][idx]["flip_h"] = True

    run_mutation(
        "sprite flip_h",
        mut_flip,
        ["draw.sprites", '("sprites/mappy").flip_h', "expected false, got true"],
    )

    # 3. Layer / Z-order swap
    def mut_zorder(fr):
        sp = fr["draw"]["sprites"]
        bi = _find_index(sp, lambda s: s["image"] == "sprites/bell")
        si = _find_index(sp, lambda s: s["image"] == "sprites/item_scores")
        sp[bi], sp[si] = sp[si], sp[bi]

    run_mutation(
        "z-order swap",
        mut_zorder,
        ["draw.sprites", ".image", '"sprites/bell"', '"sprites/item_scores"'],
    )

    # 4. Procedural trampoline deflection (dip)
    def mut_tramp_dip(fr):
        fr["draw"]["bg_trampolines"][4]["dip"] = 0.0

    run_mutation(
        "trampoline dip",
        mut_tramp_dip,
        ["draw.bg_trampolines[4].dip", "expected 0.667, got 0.0"],
    )

    # 5. Procedural door swing (progress)
    def mut_door_progress(fr):
        fr["draw"]["bg_doors"][-1]["progress"] = 1.0

    run_mutation(
        "door progress",
        mut_door_progress,
        ["draw.bg_doors", ".progress", "expected 3.0, got 1.0"],
    )

    # 6. Camera scroll (scroll_px)
    def mut_scroll(fr):
        fr["state"]["scroll_px"] = 228.0

    run_mutation(
        "camera scroll_px",
        mut_scroll,
        ["state.scroll_px", "expected 232.0, got 228.0"],
    )

    # 7. Actor position (state.mappy.y)
    def mut_actor_y(fr):
        fr["state"]["mappy"]["y"] = 58.0

    run_mutation(
        "actor position y",
        mut_actor_y,
        ["state.mappy.y", "expected 57.0, got 58.0"],
    )

    # 8. Sound event (sfx)
    def mut_sfx(fr):
        fr["sfx"] = []

    run_mutation(
        "sound event sfx",
        mut_sfx,
        ["sfx.length", "expected 1, got 0", '"sfx_door"'],
    )

    # End-to-end CLI negative check with a mutated baseline file on disk.
    with tempfile.TemporaryDirectory(prefix="intent-cli-neg-") as td:
        mut_frames = list(exp_frames)
        mut_frames[target_idx] = copy.deepcopy(exp_frames[target_idx])
        mut_frame(mut_frames[target_idx])
        spec = {
            "name": header["case"],
            "master_start": header["master_start"],
            "step_segments": header["segments"],
        }
        ib.write_baseline_gz(Path(td) / f"{header['case']}{ib.BASELINE_SUFFIX}", spec, mut_frames)
        proc = subprocess.run(
            [sys.executable, str(INTENT_CHECK), "verify", "replay-pilot-s5-bell", "--intent-dir", td],
            capture_output=True, text=True, timeout=60,
        )
        ok = (
            proc.returncode == 1
            and "[FAIL] replay-pilot-s5-bell: mismatch at step 1659" in proc.stdout
            and '("sprites/mappy").frame' in proc.stdout
        )
        check(ok, f"CLI verify reports exit 1 and field diff on mutated baseline (exit={proc.returncode})")


def check_media_independence():
    with tempfile.TemporaryDirectory(prefix="intent-media-free-") as td:
        fake_assets = Path(td) / "assets"
        shutil.copytree(ROOT / "assets" / "data", fake_assets / "data")
        # Place corrupted non-PNG/TTF/WAV placeholders to prove media files are never opened.
        (fake_assets / "sprites").mkdir(parents=True)
        (fake_assets / "sprites" / "mappy.png").write_bytes(b"NOT_A_PNG_FILE")
        (fake_assets / "fonts").mkdir(parents=True)
        (fake_assets / "fonts" / "mappy.ttf").write_bytes(b"NOT_A_TTF_FILE")
        (fake_assets / "audio").mkdir(parents=True)
        (fake_assets / "audio" / "sfx_door.wav").write_bytes(b"NOT_A_WAV_FILE")

        proc = subprocess.run(
            [sys.executable, str(INTENT_CHECK), "verify", "--assets", str(fake_assets)],
            capture_output=True, text=True, timeout=120,
        )
        ok = (
            proc.returncode == 0
            and "Verified 3/3 intent baselines (10418 steps)" in proc.stdout
        )
        check(
            ok,
            f"all 3 Pilot baselines pass with dummy/missing PNG/TTF/WAV assets (exit={proc.returncode})",
        )
        if not ok:
            print(proc.stdout, file=sys.stderr)
            print(proc.stderr, file=sys.stderr)


def main():
    check_codec_and_typing()
    check_fault_injection()
    check_media_independence()
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print("\nAll Phase 2 intent baseline checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
