#!/usr/bin/env python3
"""state-diff: compare MAME master RAM state against reimpl --trace-state step-by-step.

Runs unmodified MAME via tools/mame/probe.lua (PROBE_MODE=ram) and `reimpl/mappy`
with `--headless N --trace-state` on identical input scripts, then compares semantic
game state frame-by-frame (round, score, lives, scroll, items, doors, trampolines,
Mappy, Goro, and Meowky counts/positions).

Exit status:
  0  all compared frames match within tolerances
  1  one or more semantic divergences detected
  2  CLI usage error, missing binary/master, or runtime failure
"""

import argparse
import json
import math
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))

from master import MASTERS, Master, MasterError  # noqa: E402

MAME_BIN = ROOT / "third_party" / "mame" / "mappy"
PROBE_LUA = ROOT / "tools" / "mame" / "probe.lua"
DEFAULT_PROGRAM = ROOT / "reimpl" / "mappy"

RAM_RANGES = "1389:1389,1440:1453,2000:213f,2200:240f"


class StateDiffError(Exception):
    """Raised on CLI/tool setup or runtime failure (exit code 2)."""


def decode_bcd24_score(b0, b1, b2):
    """Decode MAME $2036..$2038 (score / 10 in big-endian 6-digit BCD) into integer score."""
    val = 0
    for byte in (b0, b1, b2):
        hi = (byte >> 4) & 0x0F
        lo = byte & 0x0F
        if hi > 9 or lo > 9:
            return None
        val = val * 100 + hi * 10 + lo
    return val * 10


def parse_mame_frame_state(mem):
    """Decode normalized semantic gameplay state from a MAME maincpu RAM snapshot."""
    u8 = lambda addr: mem.get(addr, 0)
    u16 = lambda addr: (u8(addr) << 8) | u8(addr + 1)

    scroll_px = float(256 - u8(0x1389))
    mappy_task_on = u8(0x1442) != 0
    round_num = u8(0x2031) + 1
    lives = u8(0x2030)
    stage_clear = u8(0x2032) != 0
    caught = u8(0x2033) != 0
    score = decode_bcd24_score(u8(0x2036), u8(0x2037), u8(0x2038))

    mappy_st = u8(0x2000)
    mappy_x = float(u16(0x2001)) + 1.0
    mappy_y = float(u8(0x2004)) + 16.0

    # Items: 10 slots x 9 bytes at $2040 ($FF terminator at $209A).
    items_remaining = 0
    for i in range(10):
        base = 0x2040 + i * 9
        if u8(base) == 0xFF:
            break
        if u8(base) == 0:
            items_remaining += 1

    # Trampolines: up to 8 slots x 8 bytes at $20A0 (byte +7 == $FF ends last slot).
    # Sorted by descending VRAM address word (+5..+6) -> ascending world X left-to-right.
    tramp_raw = []
    for i in range(8):
        base = 0x20A0 + i * 8
        b0 = u8(base)
        if b0 == 0xFF:
            break
        vram_hint = u16(base + 5)
        bounces = u8(base + 2)
        tramp_raw.append((vram_hint, bounces))
        if u8(base + 7) == 0xFF:
            break
    tramp_raw.sort(key=lambda item: -item[0])
    tramp_bounces = [b for _, b in tramp_raw]

    # Doors: up to 10 slots x 8 bytes at $20E0 (byte +7 == $FF ends last slot).
    doors_closed = 0
    doors_opening = 0
    doors_open = 0
    for i in range(10):
        base = 0x20E0 + i * 8
        if u8(base) == 0xFF:
            break
        st = u8(base + 1)
        if st == 0:
            doors_closed += 1
        elif st < 3:
            doors_opening += 1
        else:
            doors_open += 1
        if u8(base + 7) == 0xFF:
            break

    # Goro ($2200) and Meowky slots ($2230 + 48*i, 10 slots).
    goro_st = u8(0x2200)
    goro_active = goro_st not in (0xFE, 0xFF) and u16(0x2201) < 512
    goro = {
        "active": goro_active,
        "state_code": goro_st,
        "x": float(u16(0x2201)) + 1.0,
        "y": float(u8(0x2204)) + 16.0,
    }

    meowkies = []
    for i in range(10):
        base = 0x2230 + i * 48
        st = u8(base)
        if st != 0xFE and st != 0xFF:
            meowkies.append({
                "slot": i,
                "state_code": st,
                "x": float(u16(base + 1)) + 1.0,
                "y": float(u8(base + 4)) + 16.0,
            })

    return {
        "scroll_px": scroll_px,
        "mappy_task_on": mappy_task_on,
        "round": round_num,
        "lives": lives,
        "stage_clear": stage_clear,
        "caught": caught,
        "score": score,
        "items_remaining": items_remaining,
        "tramp_bounces": tramp_bounces,
        "doors_closed": doors_closed,
        "doors_opening": doors_opening,
        "doors_open": doors_open,
        "mappy": {
            "state_code": mappy_st,
            "x": mappy_x,
            "y": mappy_y,
        },
        "goro": goro,
        "meowkies": meowkies,
    }


def resolve_inputs(scenario, input_path, master_start):
    """Return (mame_input_path_or_empty, shifted_input_text)."""
    raw_path = None
    if input_path is not None:
        if not input_path.exists():
            raise StateDiffError(f"input file not found: {input_path}")
        raw_path = input_path
    elif scenario:
        try:
            master = Master(scenario, MASTERS)
            master.inputs_text()
            cand = master.inputs_path()
            raw_path = cand if cand.exists() else None
        except MasterError:
            cand = MASTERS / f"{scenario}.inputs"
            raw_path = cand if cand.exists() else None

    if raw_path is None:
        return "", ""

    shifted_lines = []
    for lineno, raw in enumerate(raw_path.read_text().splitlines(), 1):
        cleaned = raw.split("#", 1)[0].strip()
        if not cleaned:
            continue
        parts = cleaned.split()
        if len(parts) != 3:
            raise StateDiffError(f"{raw_path}:{lineno}: invalid input line: {raw!r}")
        frame = int(parts[0])
        if frame < master_start:
            raise StateDiffError(
                f"{raw_path}:{lineno}: input event at frame {frame} is before --master-start {master_start}"
            )
        shifted_lines.append(f"{frame - master_start} {parts[1]} {parts[2]}\n")

    return str(raw_path.resolve()), "".join(shifted_lines)


def run_mame_ram(from_frame, to_frame, mame_input, mame_bin, rom_path, tmp_dir):
    if not Path(mame_bin).exists():
        raise StateDiffError(f"MAME binary not found at {mame_bin}")
    if not (Path(rom_path) / "mappy.zip").exists():
        raise StateDiffError(f"mappy.zip not found in {rom_path}")

    out_tsv = tmp_dir / "mame_ram.tsv"
    cmd = [
        str(Path(mame_bin).resolve()), "mappy",
        "-rompath", str(Path(rom_path).resolve()),
        "-video", "none", "-sound", "none", "-nothrottle",
        "-skip_gameinfo", "-noreadconfig",
        "-debug", "-debugger", "none",
        "-homepath", str(tmp_dir),
        "-cfg_directory", str(tmp_dir / "cfg"),
        "-nvram_directory", str(tmp_dir / "nvram"),
        "-autoboot_script", str(PROBE_LUA.resolve()),
    ]
    env = dict(os.environ)
    env.setdefault("SDL_VIDEODRIVER", "dummy")
    env.setdefault("SDL_AUDIODRIVER", "dummy")
    env.update({
        "PROBE_MODE": "ram",
        "PROBE_CPU": "maincpu",
        "PROBE_RANGES": RAM_RANGES,
        "PROBE_FROM": str(from_frame),
        "PROBE_TO": str(to_frame),
        "PROBE_STEP": "1",
        "PROBE_OUT": str(out_tsv.resolve()),
        "PROBE_INPUT": mame_input,
    })
    proc = subprocess.run(
        cmd, cwd=tmp_dir, env=env, stdin=subprocess.DEVNULL,
        capture_output=True, text=True, timeout=300,
    )
    if proc.returncode != 0:
        detail = (proc.stderr or proc.stdout).strip()
        raise StateDiffError(f"MAME probe failed (exit {proc.returncode}): {detail}")

    snapshots = {}
    for line in out_tsv.read_text().splitlines():
        parts = line.split("\t")
        if parts[0] == "RAM":
            frame = int(parts[1])
            start = int(parts[2], 16)
            data = bytes.fromhex(parts[4])
            bucket = snapshots.setdefault(frame, {})
            for offset, b in enumerate(data):
                bucket[start + offset] = b
    return {f: parse_mame_frame_state(mem) for f, mem in snapshots.items()}


def run_reimpl_state(program, steps, shifted_input_text, tmp_dir):
    if not Path(program).exists():
        raise StateDiffError(f"reimpl binary not found: {program}")
    inp_path = tmp_dir / "reimpl.inputs"
    inp_path.write_text(shifted_input_text)
    trace_path = tmp_dir / "reimpl_state.jsonl"
    cmd = [
        str(Path(program).resolve()),
        "--headless", str(steps),
        "--input", str(inp_path),
        "--trace-state", str(trace_path),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
    if proc.returncode != 0:
        detail = (proc.stderr or proc.stdout).strip()
        raise StateDiffError(f"reimpl failed (exit {proc.returncode}): {detail}")

    records = {}
    for line in trace_path.read_text().splitlines():
        if not line.strip():
            continue
        obj = json.loads(line)
        records[int(obj["step"])] = obj
    return records


def compare_states(mame_by_frame, reimpl_by_step, from_frame, to_frame, master_start, pos_tol, step_offset):
    divergences = []
    first_by_metric = {}
    matched_frames = 0
    compared_frames = 0

    def record(frame, metric, mame_val, reimpl_val, detail):
        divergences.append({
            "frame": frame,
            "step": frame - master_start + step_offset,
            "metric": metric,
            "mame": mame_val,
            "reimpl": reimpl_val,
            "detail": detail,
        })
        if metric not in first_by_metric:
            first_by_metric[metric] = divergences[-1]

    for frame in range(from_frame, to_frame + 1):
        step = frame - master_start + step_offset
        ms = mame_by_frame.get(frame)
        rs = reimpl_by_step.get(step)
        if ms is None or rs is None:
            raise StateDiffError(
                f"missing state snapshot at frame {frame} (step {step}): "
                f"mame={'yes' if ms else 'no'}, reimpl={'yes' if rs else 'no'}"
            )
        compared_frames += 1
        frame_ok = True

        # Only compare playfield state when reimpl is inside interactive Play mode
        # (MAME boot/attract addresses differ before game starts).
        if rs["mode"] != "play":
            if rs["mode"] == "attract":
                record(frame, "mode", "in_game", rs["mode"], "reimpl is still in attract while MAME is in game")
                frame_ok = False
            if frame_ok:
                matched_frames += 1
            continue

        phase = rs["scene_phase"]
        if phase in ("respawn_ready", "game_over"):
            if rs["round"] != ms["round"]:
                record(frame, "round", ms["round"], rs["round"], f"round mismatch ({ms['round']} vs {rs['round']})")
                frame_ok = False
            if rs["lives"] != ms["lives"]:
                record(frame, "lives", ms["lives"], rs["lives"], f"lives mismatch ({ms['lives']} vs {rs['lives']})")
                frame_ok = False
            if frame_ok:
                matched_frames += 1
            continue

        if rs["round"] != ms["round"]:
            record(frame, "round", ms["round"], rs["round"], f"round mismatch ({ms['round']} vs {rs['round']})")
            frame_ok = False
        if rs["lives"] != ms["lives"]:
            record(frame, "lives", ms["lives"], rs["lives"], f"lives mismatch ({ms['lives']} vs {rs['lives']})")
            frame_ok = False
        if ms["score"] is not None and rs["score"] != ms["score"]:
            record(frame, "score", ms["score"], rs["score"], f"score mismatch ({ms['score']} vs {rs['score']})")
            frame_ok = False
        if rs["caught"] != ms["caught"] and phase == "active_play":
            record(frame, "caught", ms["caught"], rs["caught"], f"caught flag mismatch ({ms['caught']} vs {rs['caught']})")
            frame_ok = False
        if rs["items_remaining"] != ms["items_remaining"]:
            record(frame, "items_remaining", ms["items_remaining"], rs["items_remaining"],
                   f"items remaining ({ms['items_remaining']} vs {rs['items_remaining']})")
            frame_ok = False

        if rs["scroll_px"] is not None and abs(rs["scroll_px"] - ms["scroll_px"]) > 2.5:
            record(frame, "scroll_px", ms["scroll_px"], round(rs["scroll_px"], 2),
                   f"camera scroll ({ms['scroll_px']} vs {rs['scroll_px']:.1f})")
            frame_ok = False

        # Mappy coordinates (skip when Mappy hasn't entered visible playfield yet).
        rm = rs["mappy"]
        if rm is not None and rm["state"] != "hidden":
            dx = abs(rm["x"] - ms["mappy"]["x"])
            dy = abs(rm["y"] - ms["mappy"]["y"])
            if dx > pos_tol or dy > pos_tol:
                record(
                    frame,
                    "mappy_pos",
                    [ms["mappy"]["x"], ms["mappy"]["y"]],
                    [round(rm["x"], 2), round(rm["y"], 2)],
                    f"Mappy pos MAME=({ms['mappy']['x']:.1f},{ms['mappy']['y']:.1f}) "
                    f"reimpl=({rm['x']:.1f},{rm['y']:.1f}) delta=({dx:.1f},{dy:.1f})",
                )
                frame_ok = False

        # Compare enemies & doors/trampolines when live AI & actors are on stage.
        if phase in ("active_play", "caught_and_death", "round_clear"):
            reimpl_goro = next((c for c in rs["cats"] if c["kind"] == "goro"), None)
            if ms["goro"]["active"] and reimpl_goro is not None and reimpl_goro["active"]:
                if not reimpl_goro["swept"]:
                    gx = abs(reimpl_goro["x"] - ms["goro"]["x"])
                    gy = abs(reimpl_goro["y"] - ms["goro"]["y"])
                    if gx > pos_tol or gy > pos_tol:
                        record(
                            frame,
                            "goro_pos",
                            [ms["goro"]["x"], ms["goro"]["y"]],
                            [round(reimpl_goro["x"], 2), round(reimpl_goro["y"], 2)],
                            f"Goro pos MAME=({ms['goro']['x']:.1f},{ms['goro']['y']:.1f}) "
                            f"reimpl=({reimpl_goro['x']:.1f},{reimpl_goro['y']:.1f})",
                        )
                        frame_ok = False

            reimpl_meowky_cnt = sum(1 for c in rs["cats"] if c["kind"] == "meowky" and c["active"])
            if reimpl_meowky_cnt != len(ms["meowkies"]):
                record(frame, "meowky_count", len(ms["meowkies"]), reimpl_meowky_cnt,
                       f"active Meowky count ({len(ms['meowkies'])} vs {reimpl_meowky_cnt})")
                frame_ok = False
            else:
                for i, mk in enumerate(ms["meowkies"]):
                    rk = [c for c in rs["cats"] if c["kind"] == "meowky" and c["active"]][i]
                    if not rk["swept"]:
                        mx = abs(rk["x"] - mk["x"])
                        my = abs(rk["y"] - mk["y"])
                        if mx > pos_tol or my > pos_tol:
                            record(
                                frame,
                                f"meowky_{i}_pos",
                                [mk["x"], mk["y"]],
                                [round(rk["x"], 2), round(rk["y"], 2)],
                                f"Meowky#{i} MAME=({mk['x']:.1f},{mk['y']:.1f}) reimpl=({rk['x']:.1f},{rk['y']:.1f})",
                            )
                            frame_ok = False

            reimpl_doors_open = sum(1 for d in rs["doors"] if d["open"] or d["opening"])
            mame_doors_open = ms["doors_open"] + ms["doors_opening"]
            if reimpl_doors_open != mame_doors_open:
                record(frame, "doors_open", mame_doors_open, reimpl_doors_open,
                       f"open/opening door count ({mame_doors_open} vs {reimpl_doors_open})")
                frame_ok = False

            reimpl_tramps = [t["bounces"] for t in rs["trampolines"]]
            if len(reimpl_tramps) == len(ms["tramp_bounces"]) and phase == "active_play":
                for idx, (mb, rb) in enumerate(zip(ms["tramp_bounces"], reimpl_tramps)):
                    # In MAME, broken bounce wraps/resets byte+2 after breaking.
                    if rb < 4 and mb != rb:
                        record(frame, f"trampoline_{idx}_bounces", mb, rb,
                               f"trampoline[{idx}] bounces ({mb} vs {rb})")
                        frame_ok = False

        if frame_ok:
            matched_frames += 1

    return {
        "from_frame": from_frame,
        "to_frame": to_frame,
        "master_start": master_start,
        "step_offset": step_offset,
        "compared_frames": compared_frames,
        "matched_frames": matched_frames,
        "divergence_count": len(divergences),
        "first_by_metric": first_by_metric,
        "divergences": divergences[:200],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--program", type=Path, default=DEFAULT_PROGRAM,
                        help="reimpl binary to trace (default: reimpl/mappy)")
    parser.add_argument("--scenario", default="coin-start",
                        help="recorded scenario name under tests/masters/ (default: coin-start)")
    parser.add_argument("--input", type=Path,
                        help="custom MAME-frame input script overriding --scenario")
    parser.add_argument("--from", dest="from_frame", type=int, default=1134,
                        help="first MAME frame to compare (default: 1134)")
    parser.add_argument("--to", dest="to_frame", type=int, default=1600,
                        help="last MAME frame to compare, inclusive (default: 1600)")
    parser.add_argument("--master-start", type=int, default=410,
                        help="MAME frame corresponding to reimpl step 0 (default: 410)")
    parser.add_argument("--pos-tol", type=float, default=4.0,
                        help="position tolerance in pixels (default: 4.0)")
    parser.add_argument("--step-offset", type=int, default=0,
                        help="extra alignment offset added to (frame - master_start) (default: 0)")
    parser.add_argument("--show-first", type=int, default=15,
                        help="maximum per-metric first divergences to print (default: 15)")
    parser.add_argument("--json-out", type=Path,
                        help="write full structured diff report as JSON")
    parser.add_argument("--mame", type=Path, default=MAME_BIN)
    parser.add_argument("--rom-path", type=Path, default=ROOT)
    args = parser.parse_args()

    try:
        if args.master_start < 0:
            raise StateDiffError("--master-start must be >= 0")
        if args.from_frame < args.master_start:
            raise StateDiffError(f"--from ({args.from_frame}) cannot be earlier than --master-start ({args.master_start})")
        if args.to_frame < args.from_frame:
            raise StateDiffError(f"--to ({args.to_frame}) must be >= --from ({args.from_frame})")
        if args.pos_tol < 0.0 or not math.isfinite(args.pos_tol):
            raise StateDiffError("--pos-tol must be a non-negative finite number")

        mame_input, shifted_text = resolve_inputs(args.scenario, args.input, args.master_start)
        reimpl_steps = (args.to_frame - args.master_start) + max(0, args.step_offset) + 2

        with tempfile.TemporaryDirectory(prefix="state-diff-") as td:
            tmp_dir = Path(td)
            mame_states = run_mame_ram(
                args.from_frame, args.to_frame, mame_input, args.mame, args.rom_path, tmp_dir
            )
            reimpl_states = run_reimpl_state(args.program, reimpl_steps, shifted_text, tmp_dir)

        report = compare_states(
            mame_states,
            reimpl_states,
            args.from_frame,
            args.to_frame,
            args.master_start,
            args.pos_tol,
            args.step_offset,
        )
    except (StateDiffError, MasterError, ValueError, OSError, subprocess.SubprocessError) as exc:
        print(f"state-diff error: {exc}", file=sys.stderr)
        return 2

    if args.json_out is not None:
        args.json_out.parent.mkdir(parents=True, exist_ok=True)
        args.json_out.write_text(json.dumps(report, indent=2) + "\n")

    print(
        f"state-diff frames {report['from_frame']}-{report['to_frame']} "
        f"(master_start={report['master_start']}): "
        f"{report['matched_frames']}/{report['compared_frames']} frames matched, "
        f"{len(report['first_by_metric'])} diverging metrics"
    )
    for idx, (metric, item) in enumerate(report["first_by_metric"].items()):
        if idx >= args.show_first:
            print(f"  ... ({len(report['first_by_metric']) - args.show_first} more metrics)")
            break
        print(f"  [first {metric}] frame {item['frame']} (step {item['step']}): {item['detail']}")

    return 0 if report["divergence_count"] == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
