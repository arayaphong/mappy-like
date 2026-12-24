#!/usr/bin/env python3
"""Tests for Intent-Verification Baseline codec, tool, fault detection, full 57-case coverage, and media independence."""

import copy
import gzip
import hashlib
import importlib.util
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))
import intent_baseline as ib  # noqa: E402

INTENT_CHECK = ROOT / "tools" / "intent-check.py"
TRANSITION_MATRIX = ROOT / "tools" / "transition-matrix.py"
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
        # Inject the fault into the current Defold trace, including accepted changes before this step.
        header, exp_frames = ib.read_baseline_gz(ROOT / "tests/intent-defold" / PILOT_BELL.name)
        target_idx = _find_index(exp_frames, lambda f: f["step"] == 1659)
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


def check_full_catalog_and_transition_sync():
    all_cases = ib.load_cases_by_names(None)
    stored = ib.discover_baselines()
    expected_names = sorted(c["name"] for c in all_cases)
    check(len(all_cases) == 57, f"tests/cases catalog contains 57 cases (got {len(all_cases)})")
    stored_set = set(stored)
    expected_set = set(expected_names)
    check(
        len(stored) == len(expected_names) and stored_set == expected_set,
        f"tests/intent matches all 57 cases with no missing or orphan baselines "
        f"(stored={len(stored)}, missing={sorted(expected_set - stored_set)}, extra={sorted(stored_set - expected_set)})",
    )

    header_errors = []
    total_steps = 0
    for case in all_cases:
        name = case["name"]
        gz_path = ib.baseline_path(name)
        if not gz_path.exists():
            header_errors.append(f"{name}: missing")
            continue
        spec = ib.build_case_run_spec(case)
        with gzip.open(gz_path, "rt", encoding="utf-8") as fh:
            header = json.loads(fh.readline())
        if (
            header.get("format") != ib.FORMAT_VERSION
            or header.get("case") != name
            or header.get("master_start") != spec["master_start"]
            or header.get("segments") != spec["step_segments"]
            or header.get("total_steps") != len(spec["wanted_steps"])
        ):
            header_errors.append(f"{name}: header mismatch {header}")
        else:
            total_steps += int(header["total_steps"])

    check(
        not header_errors and total_steps == 149745,
        f"all 57 baseline headers match YAML specs and total 149745 steps (total={total_steps}, errors={header_errors[:3]})",
    )

    tm_spec = importlib.util.spec_from_file_location("transition_matrix", TRANSITION_MATRIX)
    tm = importlib.util.module_from_spec(tm_spec)
    tm_spec.loader.exec_module(tm)
    tm_cases = sorted(
        c["name"]
        for c in all_cases
        if not (c["compare"] == "custom" and c["name"] in tm.NON_COLDBOOT_CUSTOM_CASES)
    )
    stored_set = set(stored)
    missing_tm = [name for name in tm_cases if name not in stored_set]
    check(
        len(tm_cases) == 56 and not missing_tm and "name-entry-tail" in stored_set,
        f"all {len(tm_cases)} transition-matrix cases plus name-entry-tail are covered in tests/intent (missing={missing_tm})",
    )

    with tempfile.TemporaryDirectory(prefix="intent-empty-") as td:
        proc = subprocess.run(
            [sys.executable, str(INTENT_CHECK), "verify", "--all", "--intent-dir", td],
            capture_output=True, text=True, timeout=60,
        )
        ok = (
            proc.returncode == 1
            and "missing baseline" in proc.stdout
            and "Verified 0/57 intent baselines (0 steps)" in proc.stdout
        )
        check(
            ok,
            f"CLI verify --all rejects empty intent dir with exit 1 and 0/57 count (exit={proc.returncode})",
        )


def check_media_independence():
    with tempfile.TemporaryDirectory(prefix="intent-media-free-") as td:
        fake_assets = Path(td) / "assets"
        shutil.copytree(ROOT / "assets" / "data", fake_assets / "data")
        # Place corrupted non-PNG/TTF/WAV placeholders to prove media files are never opened.
        (fake_assets / "sprites").mkdir(parents=True)
        (fake_assets / "sprites" / "mappy.png").write_bytes(b"NOT_A_PNG_FILE")
        (fake_assets / "fonts").mkdir(parents=True)
        (fake_assets / "fonts" / "PatrickHand-Regular.ttf").write_bytes(b"NOT_A_TTF_FILE")
        (fake_assets / "audio").mkdir(parents=True)
        (fake_assets / "audio" / "sfx_door.wav").write_bytes(b"NOT_A_WAV_FILE")

        proc = subprocess.run(
            [sys.executable, str(INTENT_CHECK), "verify", "--all", "--assets", str(fake_assets)],
            capture_output=True, text=True, timeout=360,
        )
        ok = (
            proc.returncode == 0
            and "Verified 57/57 intent baselines (149745 steps)" in proc.stdout
        )
        check(
            ok,
            f"all 57 intent baselines (149745 steps) pass with dummy/missing PNG/TTF/WAV assets (exit={proc.returncode})",
        )
        if not ok:
            print(proc.stdout, file=sys.stderr)
            print(proc.stderr, file=sys.stderr)


def main():
    check_codec_and_typing()
    check_fault_injection()
    check_full_catalog_and_transition_sync()
    check_media_independence()
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print("\nAll intent baseline checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
