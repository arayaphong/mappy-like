"""Shared engine-agnostic Intent-Verification Baseline codec, runner, and differ.

Records and verifies per-step game intent (state + 8 draw layers + sfx) from
`reimpl/mappy --headless --trace-intent` without SDL rendering, PNG/TTF/WAV
assets, ROMs, or MAME.
"""

import gzip
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_PROGRAM = ROOT / "reimpl" / "mappy"
DEFAULT_INTENT_DIR = ROOT / "tests" / "intent"
MASTERS_DIR = ROOT / "tests" / "masters"
FORMAT_VERSION = "mappy-intent-v1"
BASELINE_SUFFIX = ".intent.jsonl.gz"
FLOAT_TOL = 1e-6

LIB_DIR = Path(__file__).resolve().parent
if str(LIB_DIR) not in sys.path:
    sys.path.insert(0, str(LIB_DIR))
import cases as case_lib  # noqa: E402


class IntentError(Exception):
    pass


def baseline_path(name, intent_dir=DEFAULT_INTENT_DIR):
    return Path(intent_dir) / f"{name}{BASELINE_SUFFIX}"


def discover_baselines(intent_dir=DEFAULT_INTENT_DIR):
    d = Path(intent_dir)
    if not d.exists():
        return []
    names = []
    for p in sorted(d.glob(f"*{BASELINE_SUFFIX}")):
        if p.name.endswith(BASELINE_SUFFIX):
            names.append(p.name[: -len(BASELINE_SUFFIX)])
    return names


def build_case_run_spec(case):
    """Build deterministic headless run configuration for a case YAML dict."""
    name = case["name"]
    is_special_name_entry = (
        case.get("compare") == "custom"
        and case.get("scenario") == "name-entry"
        and case.get("checked_by") in ("check_name_entry_pixels", "check_name_entry_credit_pixels")
    )

    events = []
    if is_special_name_entry:
        off = 11765
        extra_cli = ["--round", "2"]
        poke_str = "1000:hud=10840,-1,0"
        events.extend([
            (395, "395 start1 press"),
            (399, "399 start1 release"),
            (460, "460 start1 press"),
            (464, "464 start1 release"),
        ])
        ne_inputs = MASTERS_DIR / "name-entry.inputs"
        if ne_inputs.exists():
            for raw in ne_inputs.read_text().splitlines():
                parts = raw.split("#", 1)[0].split()
                if len(parts) == 3 and int(parts[0]) >= 14000:
                    if parts[1] in ("coin1", "coin2", "service1", "start2", "p2_left", "p2_right", "p2_button"):
                        continue
                    step = int(parts[0]) - off
                    if step >= 0:
                        events.append((step, f"{step} {parts[1]} {parts[2]}"))
        for raw in case.get("extra_inputs") or []:
            parts = str(raw).split("#", 1)[0].split()
            if len(parts) == 3:
                if parts[1] in ("coin1", "coin2", "service1", "start2", "p2_left", "p2_right", "p2_button"):
                    continue
                step = int(parts[0]) - off
                if step >= 0:
                    events.append((step, f"{step} {parts[1]} {parts[2]}"))
        events.sort(key=lambda item: item[0])
    else:
        off = int(case.get("master_start", 410))
        extra_cli = []
        poke_str = str(case.get("reimpl_poke") or "")
        inputs_file = MASTERS_DIR / f"{case['scenario']}.inputs"
        raw_lines = list(inputs_file.read_text().splitlines() if inputs_file.exists() else [])
        raw_lines += [str(e) for e in (case.get("extra_inputs") or [])]
        events = case_lib.translate_master_events_for_reimpl(raw_lines, off)

    step_segments = []
    wanted_steps = set()
    for a, b in case["segments"]:
        s0 = int(a) - off
        s1 = int(b) - off
        if s0 < 0 or s1 < s0:
            raise IntentError(f"case {name}: invalid step range [{s0}, {s1}] (master_start={off})")
        step_segments.append([s0, s1])
        wanted_steps.update(range(s0, s1 + 1))

    if not step_segments:
        raise IntentError(f"case {name}: no segments to capture")

    last_step = step_segments[-1][1]
    if last_step < 0:
        raise IntentError(f"case {name}: negative last_step {last_step}")

    cat_rel = case.get("cat_choices") or ""
    cat_choices = (ROOT / cat_rel) if cat_rel else None

    return {
        "name": name,
        "master_start": off,
        "step_segments": step_segments,
        "wanted_steps": wanted_steps,
        "headless_steps": last_step + 1,
        "events": events,
        "poke_str": poke_str,
        "cat_choices": cat_choices,
        "extra_cli": extra_cli,
    }


def run_case_intent(case, program=DEFAULT_PROGRAM, assets_dir=None):
    """Run headless reimpl with --trace-intent for the given case dict."""
    prog = Path(program)
    if not prog.exists():
        raise IntentError(f"missing binary {prog}; run 'make reimpl' first")

    spec = build_case_run_spec(case)
    wanted = spec["wanted_steps"]

    with tempfile.TemporaryDirectory(prefix=f"intent-{spec['name']}-") as tmp:
        tmp_dir = Path(tmp)
        inp_path = tmp_dir / "in.txt"
        trace_path = tmp_dir / "intent.jsonl"
        inp_path.write_text("".join(f"{line}\n" for _, line in spec["events"]))

        cmd = [
            str(prog),
            "--headless", str(spec["headless_steps"]),
            "--trace-intent", str(trace_path),
            "--input", str(inp_path),
            *spec["extra_cli"],
        ]
        if spec["cat_choices"] is not None:
            cmd += ["--cat-choices", str(spec["cat_choices"])]
        if assets_dir is not None:
            cmd += ["--assets", str(assets_dir)]

        env = dict(os.environ)
        env.pop("MAPPY_TEST_POKE", None)
        env.pop("MAPPY_TEST_SUBSTEPS", None)
        if spec["poke_str"]:
            env["MAPPY_TEST_POKE"] = spec["poke_str"]

        proc = subprocess.run(cmd, cwd=ROOT, env=env, capture_output=True, text=True, timeout=180)
        if proc.returncode != 0:
            detail = (proc.stderr.strip() or proc.stdout.strip() or f"exit {proc.returncode}")
            raise IntentError(f"case {spec['name']}: reimpl failed ({detail})")

        frames = []
        with trace_path.open("r", encoding="utf-8") as fh:
            for raw in fh:
                if not raw.strip():
                    continue
                row = json.loads(raw)
                if row["step"] in wanted:
                    frames.append(row)

    frames.sort(key=lambda r: r["step"])
    if len(frames) != len(wanted):
        raise IntentError(
            f"case {spec['name']}: expected {len(wanted)} steps, got {len(frames)}"
        )
    return spec, frames


def equal_strict(a, b):
    """Deep JSON equality that distinguishes bool from int and applies float tolerance."""
    if isinstance(a, bool) or isinstance(b, bool):
        return type(a) is type(b) and a == b
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        if isinstance(a, float) or isinstance(b, float):
            return abs(float(a) - float(b)) <= FLOAT_TOL
        return a == b
    if type(a) is not type(b):
        return False
    if isinstance(a, list):
        return len(a) == len(b) and all(equal_strict(x, y) for x, y in zip(a, b))
    if isinstance(a, dict):
        return a.keys() == b.keys() and all(equal_strict(a[k], b[k]) for k in a)
    return a == b


def _fmt_val(v):
    return json.dumps(v, separators=(",", ":"), ensure_ascii=False)


def _element_label(exp_item, act_item):
    if isinstance(exp_item, dict) and isinstance(act_item, dict):
        for key in ("image", "kind"):
            if key in exp_item and key in act_item and exp_item[key] == act_item[key]:
                return f"({json.dumps(exp_item[key], ensure_ascii=False)})"
    return ""


def _walk_diffs(path, exp, act, out):
    if equal_strict(exp, act):
        return
    if isinstance(exp, dict) and isinstance(act, dict):
        keys = list(exp.keys()) + [k for k in act.keys() if k not in exp]
        for k in keys:
            child = f"{path}.{k}" if path else str(k)
            if k not in act:
                out.append(f"{child}: expected {_fmt_val(exp[k])}, got <missing>")
            elif k not in exp:
                out.append(f"{child}: expected <missing>, got {_fmt_val(act[k])}")
            else:
                _walk_diffs(child, exp[k], act[k], out)
        return
    if isinstance(exp, list) and isinstance(act, list):
        min_len = min(len(exp), len(act))
        if len(exp) != len(act):
            out.append(f"{path}.length: expected {len(exp)}, got {len(act)}")
            if len(exp) > len(act):
                out.append(f"{path}[{min_len}]: expected {_fmt_val(exp[min_len])}, got <missing>")
            else:
                out.append(f"{path}[{min_len}]: expected <missing>, got {_fmt_val(act[min_len])}")
        for i in range(min_len):
            if not equal_strict(exp[i], act[i]):
                label = _element_label(exp[i], act[i])
                _walk_diffs(f"{path}[{i}]{label}", exp[i], act[i], out)
        return
    out.append(f"{path}: expected {_fmt_val(exp)}, got {_fmt_val(act)}")


def diff_frames(expected_frame, actual_frame, max_diffs=10):
    """Return (total_diff_count, formatted_lines) across state, draw, and sfx."""
    all_diffs = []
    for section in ("state", "draw", "sfx"):
        exp_val = expected_frame.get(section)
        act_val = actual_frame.get(section)
        _walk_diffs(section, exp_val, act_val, all_diffs)
    return len(all_diffs), all_diffs[:max_diffs]


def write_baseline_gz(path, spec, frames):
    """Write a bit-for-bit reproducible delta-encoded gzipped JSONL baseline."""
    dest = Path(path)
    dest.parent.mkdir(parents=True, exist_ok=True)
    header = {
        "format": FORMAT_VERSION,
        "case": spec["name"],
        "master_start": spec["master_start"],
        "segments": spec["step_segments"],
        "total_steps": len(frames),
    }

    with dest.open("wb") as raw_fh:
        with gzip.GzipFile(filename="", mode="wb", fileobj=raw_fh, compresslevel=9, mtime=0) as gz:
            gz.write((json.dumps(header, separators=(",", ":"), ensure_ascii=False) + "\n").encode("utf-8"))
            prev_state = None
            prev_draw = None
            for row in frames:
                st = row["state"]
                dr = row["draw"]
                sfx = row.get("sfx") or []
                if prev_state is None:
                    rec = {"step": row["step"], "k": 1, "state": st, "draw": dr}
                    if sfx:
                        rec["sfx"] = sfx
                else:
                    ds = {
                        k: v for k, v in st.items()
                        if k not in prev_state or not equal_strict(prev_state[k], v)
                    }
                    dels = [k for k in prev_state if k not in st]
                    dd = {
                        k: v for k, v in dr.items()
                        if k not in prev_draw or not equal_strict(prev_draw[k], v)
                    }
                    rec = {"step": row["step"]}
                    if ds:
                        rec["state"] = ds
                    if dels:
                        rec["del_state"] = dels
                    if dd:
                        rec["draw"] = dd
                    if sfx:
                        rec["sfx"] = sfx
                prev_state = st
                prev_draw = dr
                gz.write((json.dumps(rec, separators=(",", ":"), ensure_ascii=False) + "\n").encode("utf-8"))


def read_baseline_gz(path):
    """Read and reconstruct full per-step frames from a delta-encoded baseline."""
    src = Path(path)
    if not src.exists():
        raise IntentError(f"missing baseline {src}")

    frames = []
    with gzip.open(src, "rt", encoding="utf-8") as fh:
        header_line = fh.readline()
        if not header_line:
            raise IntentError(f"{src}: empty baseline file")
        header = json.loads(header_line)
        if header.get("format") != FORMAT_VERSION:
            raise IntentError(
                f"{src}: unsupported format {header.get('format')!r} (expected {FORMAT_VERSION!r})"
            )

        prev_state = None
        prev_draw = None
        for raw in fh:
            if not raw.strip():
                continue
            entry = json.loads(raw)
            if entry.get("k") == 1 or prev_state is None:
                curr_state = dict(entry["state"])
                curr_draw = dict(entry["draw"])
            else:
                curr_state = dict(prev_state)
                for k in entry.get("del_state", ()):
                    curr_state.pop(k, None)
                if "state" in entry:
                    curr_state.update(entry["state"])
                curr_draw = dict(prev_draw)
                if "draw" in entry:
                    curr_draw.update(entry["draw"])
            curr_sfx = list(entry.get("sfx", ()))
            frames.append({
                "step": entry["step"],
                "state": curr_state,
                "draw": curr_draw,
                "sfx": curr_sfx,
            })
            prev_state = curr_state
            prev_draw = curr_draw

    if len(frames) != header.get("total_steps"):
        raise IntentError(
            f"{src}: header total_steps={header.get('total_steps')} but reconstructed {len(frames)}"
        )
    return header, frames


def verify_frame_streams(header, exp_frames, act_frames, max_diffs=10):
    """Compare expected and actual reconstructed intent frame lists."""
    master_start = int(header.get("master_start", 0))
    if len(exp_frames) != len(act_frames):
        min_len = min(len(exp_frames), len(act_frames))
        step = exp_frames[min_len]["step"] if len(exp_frames) > min_len else (
            act_frames[min_len]["step"] if len(act_frames) > min_len else -1
        )
        return {
            "ok": False,
            "step": step,
            "ref_frame": step + master_start if step >= 0 else -1,
            "diff_count": 1,
            "diffs": [f"steps.length: expected {len(exp_frames)}, got {len(act_frames)}"],
        }

    for exp, act in zip(exp_frames, act_frames):
        if exp["step"] != act["step"]:
            step = exp["step"]
            return {
                "ok": False,
                "step": step,
                "ref_frame": step + master_start,
                "diff_count": 1,
                "diffs": [f"step: expected {exp['step']}, got {act['step']}"],
            }
        count, lines = diff_frames(exp, act, max_diffs=max_diffs)
        if count > 0:
            step = exp["step"]
            return {
                "ok": False,
                "step": step,
                "ref_frame": step + master_start,
                "diff_count": count,
                "diffs": lines,
            }

    return {"ok": True, "steps_verified": len(exp_frames)}


def load_cases_by_names(names=None):
    return case_lib.load_cases(names)
