#!/usr/bin/env python3
"""rom-probe: run MAME's headless debugger to study ROM code and RAM state.

    python3 tools/rom-probe.py dasm [--cpu all|maincpu|sub] [--annotate]
    python3 tools/rom-probe.py trace --from 0 --to 10 [--scenario idle] [--cpu maincpu]
    python3 tools/rom-probe.py watch 5000:500f --from 0 --to 805 [--op w]
    python3 tools/rom-probe.py ram --frames 801,802,1016,1017 --ranges 1000:27ff --diff

Raw disassembly, instruction traces, watch logs and RAM snapshots contain or
derive directly from ROM execution and are stored outside Git under
`build/probe/`. When `knowledge/maps/ram.yaml` or `knowledge/maps/symbols.yaml`
exist, output tables annotate known RAM addresses and ROM routines automatically.

When the probed frame range lies within a recorded master (`tests/masters/NAME.sha256`),
`rom-probe` checks the raster at the end of the run against the recorded digest
unless `--no-verify` is passed, proving the debug run stayed cycle-identical to
the master.
"""

import argparse
import hashlib
import os
import re
import subprocess
import sys
import tempfile
from collections import Counter
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))

from master import MASTERS, Master, MasterError  # noqa: E402

MAME = ROOT / "third_party" / "mame" / "mappy"
PROBE_LUA = ROOT / "tools" / "mame" / "probe.lua"
PROBE_OUT_DIR = ROOT / "build" / "probe"
MAPS_DIR = ROOT / "knowledge" / "maps"

DEFAULT_ROM_RANGES = {
    "maincpu": (0xA000, 0x6000),
    "sub": (0xE000, 0x2000),
}
DEFAULT_RAM_RANGES = {
    "maincpu": "1000:27ff",
    "sub": "0000:03ff",
}


class ProbeError(Exception):
    """Raised when MAME or a probe argument fails."""


def parse_hex(value):
    text = str(value).strip().lower()
    if text.startswith("0x"):
        text = text[2:]
    elif text.startswith("$"):
        text = text[1:]
    return int(text, 16)


def normalize_ranges(spec):
    parts = []
    for raw in spec.split(","):
        raw = raw.strip()
        if not raw:
            continue
        if ":" in raw:
            a_str, b_str = raw.split(":", 1)
            a, b = parse_hex(a_str), parse_hex(b_str)
        elif "-" in raw:
            a_str, b_str = raw.split("-", 1)
            a, b = parse_hex(a_str), parse_hex(b_str)
        else:
            a = b = parse_hex(raw)
        if not (0 <= a <= b <= 0xFFFF):
            raise ProbeError(f"Address range out of 16-bit bounds: {raw}")
        parts.append(f"{a:04x}:{b:04x}")
    if not parts:
        raise ProbeError("At least one address or range is required")
    return ",".join(parts)


def load_maps(cpu="maincpu"):
    """Load optional RAM and symbol annotations from knowledge/maps/."""
    ram_names = {}
    symbols = {}
    ram_file = MAPS_DIR / "ram.yaml"
    if ram_file.exists():
        data = yaml.safe_load(ram_file.read_text()) or {}
        for entry in data.get("entries", []):
            if entry.get("cpu", "maincpu") != cpu:
                continue
            addr = parse_hex(entry["address"])
            size = int(entry.get("size", 1))
            name = entry["name"]
            for offset in range(size):
                label = name if size == 1 else f"{name}+{offset}"
                ram_names[addr + offset] = label
    sym_file = MAPS_DIR / "symbols.yaml"
    if sym_file.exists():
        data = yaml.safe_load(sym_file.read_text()) or {}
        for entry in data.get("symbols", []):
            if entry.get("cpu", "maincpu") != cpu:
                continue
            addr = parse_hex(entry["address"])
            symbols[addr] = entry["name"]
    return ram_names, symbols


def run_mame_probe(env_vars, mame=MAME, rom_path=ROOT, timeout=300):
    if not Path(mame).exists():
        raise ProbeError(f"MAME binary not found at {mame}; run `make mame` first")
    if not (Path(rom_path) / "mappy.zip").exists():
        raise ProbeError(f"mappy.zip not found in {rom_path}")
    with tempfile.TemporaryDirectory(prefix="rom-probe-") as tmp:
        tmp_path = Path(tmp)
        cmd = [
            str(Path(mame).resolve()), "mappy",
            "-rompath", str(Path(rom_path).resolve()),
            "-video", "none", "-sound", "none", "-nothrottle",
            "-skip_gameinfo", "-noreadconfig",
            "-debug", "-debugger", "none",
            "-homepath", str(tmp_path),
            "-cfg_directory", str(tmp_path / "cfg"),
            "-nvram_directory", str(tmp_path / "nvram"),
            "-autoboot_script", str(PROBE_LUA.resolve()),
        ]
        env = dict(os.environ)
        env.setdefault("SDL_VIDEODRIVER", "dummy")
        env.setdefault("SDL_AUDIODRIVER", "dummy")
        env.update({k: str(v) for k, v in env_vars.items()})
        proc = subprocess.run(
            cmd, cwd=tmp_path, env=env, stdin=subprocess.DEVNULL,
            capture_output=True, text=True, timeout=timeout,
        )
        if proc.returncode != 0:
            detail = (proc.stderr or proc.stdout).strip()
            raise ProbeError(f"MAME probe failed (exit {proc.returncode}): {detail}")
        return proc


def prepare_scenario(scenario_name, verify_frame, verify_enabled, masters_dir=MASTERS):
    """Return (inputs_path_or_empty, master_or_None, actual_verify_frame_or_None)."""
    if not scenario_name:
        return "", None, None
    try:
        master = Master(scenario_name, masters_dir)
    except MasterError:
        inputs = Path(masters_dir) / f"{scenario_name}.inputs"
        return (str(inputs.resolve()) if inputs.exists() else ""), None, None
    # Validate inputs file integrity via Master.inputs_text().
    master.inputs_text()
    inputs = master.inputs_path()
    inputs_str = str(inputs.resolve()) if inputs.exists() else ""
    if verify_enabled and verify_frame is not None and master.first <= verify_frame < master.end:
        return inputs_str, master, verify_frame
    return inputs_str, master, None


def verify_raster_digest(raster_path, master, frame):
    actual = hashlib.sha256(Path(raster_path).read_bytes()).hexdigest()
    expected = master.digest(frame)
    if actual != expected:
        raise ProbeError(
            f"Master mismatch at {master.name} frame {frame}: "
            f"got {actual[:16]}…, expected {expected[:16]}…"
        )


def cmd_dasm(args):
    out_dir = Path(args.out_dir) / "dasm"
    out_dir.mkdir(parents=True, exist_ok=True)
    targets = ["maincpu", "sub"] if args.cpu == "all" else [args.cpu]
    specs = []
    outputs = []
    for cpu in targets:
        if args.addr is not None:
            if args.cpu == "all":
                raise ProbeError("--addr requires --cpu maincpu or --cpu sub")
            addr = parse_hex(args.addr)
            length = parse_hex(args.length) if args.length else 0x100
            out_file = out_dir / f"{cpu}_{addr:04x}_{length:04x}.asm"
        else:
            addr, length = DEFAULT_ROM_RANGES[cpu]
            out_file = out_dir / f"{cpu}.asm"
        specs.append(f"{out_file.resolve()},{addr:x},{length:x},{cpu}")
        outputs.append((cpu, addr, length, out_file))

    run_mame_probe({"PROBE_MODE": "dasm", "PROBE_DASM_SPECS": ";".join(specs)},
                   mame=args.mame, rom_path=args.rom_path)

    for cpu, addr, length, out_file in outputs:
        lines = out_file.read_text(errors="replace").splitlines()
        print(f"{cpu}: ${addr:04X}-${addr + length - 1:04X} -> {out_file} ({len(lines)} lines)")
        if args.annotate:
            annotated = annotate_dasm(lines, cpu)
            ann_file = out_file.with_suffix(".annotated.asm")
            ann_file.write_text("\n".join(annotated) + "\n")
            print(f"  annotated -> {ann_file}")
    return 0


DASM_LINE_RE = re.compile(r"^\s*([0-9A-Fa-f]{4}):\s+(.*)$")
ADDR_OPERAND_RE = re.compile(r"\$([0-9A-Fa-f]{4})\b")


def annotate_dasm(lines, cpu):
    ram_names, symbols = load_maps(cpu)
    result = []
    for line in lines:
        m = DASM_LINE_RE.match(line)
        if not m:
            result.append(line)
            continue
        pc = int(m.group(1), 16)
        if pc in symbols:
            result.append(f"\n; === {symbols[pc]} (${pc:04X}) ===")
        notes = []
        for hit in ADDR_OPERAND_RE.finditer(m.group(2)):
            target = int(hit.group(1), 16)
            if target in symbols:
                notes.append(f"${target:04X}={symbols[target]}")
            elif target in ram_names:
                notes.append(f"${target:04X}={ram_names[target]}")
        if notes:
            result.append(f"{line:<44} ; {', '.join(notes)}")
        else:
            result.append(line)
    return result


TRACE_PC_RE = re.compile(r"^\s*([0-9A-Fa-f]{4}):\s+(\S+)(?:\s+(.*))?$")
TRACE_LOOP_RE = re.compile(r"^\s*\(loops for (\d+) instructions\)")


def summarize_trace(trace_path, cpu, top_n=20):
    _, symbols = load_maps(cpu)
    pc_counts = Counter()
    call_counts = Counter()
    mnemonics = {}
    logged = 0
    looped = 0
    prev_was_call = False
    with open(trace_path, "r", errors="replace") as handle:
        for line in handle:
            ml = TRACE_LOOP_RE.match(line)
            if ml:
                looped += int(ml.group(1))
                continue
            m = TRACE_PC_RE.match(line)
            if not m:
                continue
            pc = int(m.group(1), 16)
            op = m.group(2)
            rest = (m.group(3) or "").strip()
            logged += 1
            pc_counts[pc] += 1
            if pc not in mnemonics:
                mnemonics[pc] = f"{op} {rest}".strip()
            if prev_was_call:
                call_counts[pc] += 1
            prev_was_call = op.upper() in ("JSR", "BSR", "LBSR")

    sorted_pcs = sorted(pc_counts)
    blocks = []
    if sorted_pcs:
        start = prev = sorted_pcs[0]
        for pc in sorted_pcs[1:]:
            if pc <= prev + 5:
                prev = pc
            else:
                blocks.append((start, prev))
                start = prev = pc
        blocks.append((start, prev))

    return logged + looped, len(sorted_pcs), blocks, pc_counts.most_common(top_n), call_counts.most_common(top_n), mnemonics, symbols


def cmd_trace(args):
    if args.to_frame < args.from_frame or args.from_frame < 0:
        raise ProbeError("--from and --to must satisfy 0 <= from <= to")
    out_dir = Path(args.out_dir) / "trace"
    out_dir.mkdir(parents=True, exist_ok=True)
    stem = f"{args.scenario.replace('/', '_')}_{args.cpu}_{args.from_frame}_{args.to_frame}"
    pokes = parse_pokes(args.poke)
    if pokes:
        stem += poke_tag(pokes)
    raw_trace = out_dir / f"{stem}.tr"
    meta_out = out_dir / f"{stem}.meta.txt"
    raw_trace.parent.mkdir(parents=True, exist_ok=True)
    # After a poke the run leaves the master on purpose: verify the raster only before it.
    verify_at = args.to_frame if not pokes else min(pokes) - 1
    inputs_str, master, vframe = prepare_scenario(args.scenario, verify_at, not args.no_verify and verify_at >= 0)

    with tempfile.TemporaryDirectory(prefix="rom-probe-v-") as vdir:
        vraster = str(Path(vdir) / "verify.raw") if vframe is not None else ""
        env = {
            "PROBE_POKE": ";".join(f"{f}:" + ",".join(f"{a:x}={v:x}" for a, v in items)
                                   for f, items in sorted(pokes.items())),
            "PROBE_MODE": "trace",
            "PROBE_CPU": args.cpu,
            "PROBE_FROM": args.from_frame,
            "PROBE_TO": args.to_frame,
            "PROBE_RAW": str(raw_trace.resolve()),
            "PROBE_OUT": str(meta_out.resolve()),
            "PROBE_INPUT": inputs_str,
            "PROBE_VERIFY_RASTER": vraster,
            "PROBE_VERIFY_FRAME": vframe if vframe is not None else args.to_frame,
        }
        run_mame_probe(env, mame=args.mame, rom_path=args.rom_path, timeout=args.timeout)
        if vframe is not None:
            verify_raster_digest(vraster, master, vframe)

    total, unique_pcs, blocks, hot_pcs, hot_calls, mnemonics, symbols = summarize_trace(
        raw_trace, args.cpu, args.top
    )
    verified_note = f", verified frame {vframe} == {master.name}" if vframe is not None else ""
    print(f"Trace {args.scenario} ({args.cpu}) frames {args.from_frame}-{args.to_frame}{verified_note}")
    print(f"Raw trace: {raw_trace} ({total} instructions, {unique_pcs} unique PCs, {len(blocks)} code blocks)")
    print("\nExecuted PC blocks:")
    for a, b in blocks:
        label = f" ({symbols[a]})" if a in symbols else ""
        print(f"  ${a:04X}-${b:04X}{label}")
    if hot_calls:
        print(f"\nTop called entry points (up to {args.top}):")
        for pc, count in hot_calls:
            label = f" [{symbols[pc]}]" if pc in symbols else ""
            print(f"  ${pc:04X}{label}: {count} calls  ({mnemonics.get(pc, '')})")
    print(f"\nTop executed PCs (up to {args.top}):")
    for pc, count in hot_pcs:
        label = f" [{symbols[pc]}]" if pc in symbols else ""
        print(f"  ${pc:04X}{label}: {count}x  {mnemonics.get(pc, '')}")
    return 0


def poke_tag(pokes):
    """File name part for a poked run: the poke frames and a short hash of every poke, so runs
    with the same frames but other values do not share a file."""
    spec = ";".join(f"{f}:" + ",".join(f"{a:x}={v:x}" for a, v in items) for f, items in sorted(pokes.items()))
    return "_poke" + "_".join(str(f) for f in sorted(pokes)) + "_" + hashlib.sha256(spec.encode()).hexdigest()[:8]


def parse_pokes(specs):
    """--poke FRAME:ADDR=VAL[,ADDR=VAL] (hex ADDR/VAL, repeatable) -> {frame: [(addr, val)]}."""
    out = {}
    for spec in specs or []:
        frame_s, _, items = spec.partition(":")
        try:
            frame = int(frame_s)
            pairs = [(int(a, 16), int(v, 16)) for a, v in (item.split("=") for item in items.split(","))]
        except ValueError as exc:
            raise ProbeError(f"bad --poke {spec!r}: expected FRAME:ADDR=VAL[,ADDR=VAL]") from exc
        if frame < 1 or any(not 0 <= a <= 0xFFFF or not 0 <= v <= 0xFF for a, v in pairs):
            raise ProbeError(f"bad --poke {spec!r}: frame >= 1, address $0000-$FFFF, value $00-$FF")
        out.setdefault(frame, []).extend(pairs)
    return out


def cmd_watch(args):
    if args.to_frame < args.from_frame or args.from_frame < 0:
        raise ProbeError("--from and --to must satisfy 0 <= from <= to")
    ranges = normalize_ranges(args.ranges)
    out_dir = Path(args.out_dir) / "watch"
    out_dir.mkdir(parents=True, exist_ok=True)
    safe_r = ranges.replace(":", "-").replace(",", "_")
    out_file = out_dir / f"{args.scenario.replace('/', '_')}_{args.cpu}_{args.op}_{safe_r}_{args.from_frame}_{args.to_frame}.tsv"
    pokes = parse_pokes(args.poke)
    # After a poke the run leaves the master on purpose: verify the raster only before it.
    verify_at = args.to_frame if not pokes else min(pokes) - 1
    inputs_str, master, vframe = prepare_scenario(args.scenario, verify_at, not args.no_verify and verify_at >= 0)
    if pokes:
        safe_p = poke_tag(pokes)
        out_file = out_file.with_name(out_file.stem + safe_p + out_file.suffix)

    with tempfile.TemporaryDirectory(prefix="rom-probe-v-") as vdir:
        vraster = str(Path(vdir) / "verify.raw") if vframe is not None else ""
        env = {
            "PROBE_POKE": ";".join(f"{f}:" + ",".join(f"{a:x}={v:x}" for a, v in items)
                                   for f, items in sorted(pokes.items())),
            "PROBE_MODE": "watch",
            "PROBE_CPU": args.cpu,
            "PROBE_WATCH_OP": args.op,
            "PROBE_RANGES": ranges,
            "PROBE_FROM": args.from_frame,
            "PROBE_TO": args.to_frame,
            "PROBE_MAX_EVENTS": args.max_events,
            "PROBE_OUT": str(out_file.resolve()),
            "PROBE_INPUT": inputs_str,
            "PROBE_VERIFY_RASTER": vraster,
            "PROBE_VERIFY_FRAME": vframe if vframe is not None else args.to_frame,
        }
        run_mame_probe(env, mame=args.mame, rom_path=args.rom_path, timeout=args.timeout)
        if vframe is not None:
            verify_raster_digest(vraster, master, vframe)

    ram_names, symbols = load_maps(args.cpu)
    rows = []
    events = []
    for line in out_file.read_text().splitlines():
        parts = line.split("\t")
        if parts[0] == "S":
            _, op, pc_s, addr_s, cnt, f_first, f_last, v_first, v_last, sp_s = parts
            rows.append((
                int(cnt), op, int(pc_s, 16), int(addr_s, 16),
                int(f_first), int(f_last), int(v_first, 16), int(v_last, 16), int(sp_s, 16)
            ))
        elif parts[0] == "E":
            events.append(parts[1:])

    rows.sort(key=lambda r: (r[3], -r[0], r[2]))
    verified_note = f", verified frame {vframe} == {master.name}" if vframe is not None else ""
    print(f"Watch {args.scenario} ({args.cpu}, op={args.op}) ranges {ranges} "
          f"frames {args.from_frame}-{args.to_frame}{verified_note}")
    print(f"Log: {out_file} ({len(rows)} unique (op, PC, addr) pairs, {len(events)} sampled events)")
    for cnt, op, pc, addr, f0, f1, v0, v1, sp in rows[:args.top]:
        rname = f" ({ram_names[addr]})" if addr in ram_names else ""
        sname = f" [{symbols[pc]}]" if pc in symbols else ""
        frames_s = f"f{f0}" if f0 == f1 else f"f{f0}..{f1}"
        vals_s = f"${v0:02X}" if v0 == v1 else f"${v0:02X}..${v1:02X}"
        print(f"  {op} ${addr:04X}{rname:<20} by ${pc:04X}{sname:<18} "
              f"{cnt:6d}x  {frames_s:<12} val={vals_s} (S=${sp:04X})")
    if len(rows) > args.top:
        print(f"  ... ({len(rows) - args.top} more rows in {out_file})")
    if args.show_events and events:
        print(f"\nFirst {min(args.show_events, len(events))} events:")
        for f_s, op, pc_s, addr_s, val_s, sp_s in events[:args.show_events]:
            addr = int(addr_s, 16)
            pc = int(pc_s, 16)
            rname = f" ({ram_names[addr]})" if addr in ram_names else ""
            sname = f" [{symbols[pc]}]" if pc in symbols else ""
            print(f"  f{f_s:>4} {op} ${addr:04X}{rname} = ${val_s} at ${pc:04X}{sname} (S=${sp_s})")
    return 0


def cmd_ram(args):
    ranges = normalize_ranges(args.ranges or DEFAULT_RAM_RANGES[args.cpu])
    if args.frames:
        frame_list = [int(x.strip()) for x in args.frames.split(",") if x.strip()]
        if not frame_list or any(f < 0 for f in frame_list):
            raise ProbeError("--frames must be non-negative integers")
        from_f, to_f = min(frame_list), max(frame_list)
        frames_env = ",".join(str(f) for f in sorted(set(frame_list)))
        tag = f"f{'-'.join(str(f) for f in frame_list[:4])}"
    else:
        if args.from_frame is None or args.to_frame is None or args.to_frame < args.from_frame:
            raise ProbeError("Specify --frames F1,F2,... or --from A --to B")
        from_f, to_f = args.from_frame, args.to_frame
        frames_env = ""
        tag = f"{from_f}_{to_f}_s{args.step}"

    out_dir = Path(args.out_dir) / "ram"
    out_dir.mkdir(parents=True, exist_ok=True)
    safe_r = ranges.replace(":", "-").replace(",", "_")
    out_file = out_dir / f"{args.scenario.replace('/', '_')}_{args.cpu}_{safe_r}_{tag}.tsv"
    pokes = parse_pokes(args.poke)
    # After a poke the run leaves the master on purpose: verify the raster only before it.
    verify_at = to_f if not pokes else min(pokes) - 1
    inputs_str, master, vframe = prepare_scenario(args.scenario, verify_at, not args.no_verify and verify_at >= 0)
    if pokes:
        out_file = out_file.with_name(out_file.stem + poke_tag(pokes) + out_file.suffix)

    with tempfile.TemporaryDirectory(prefix="rom-probe-v-") as vdir:
        vraster = str(Path(vdir) / "verify.raw") if vframe is not None else ""
        env = {
            "PROBE_POKE": ";".join(f"{f}:" + ",".join(f"{a:x}={v:x}" for a, v in items)
                                   for f, items in sorted(pokes.items())),
            "PROBE_MODE": "ram",
            "PROBE_CPU": args.cpu,
            "PROBE_RANGES": ranges,
            "PROBE_FROM": from_f,
            "PROBE_TO": to_f,
            "PROBE_STEP": args.step,
            "PROBE_FRAMES": frames_env,
            "PROBE_OUT": str(out_file.resolve()),
            "PROBE_INPUT": inputs_str,
            "PROBE_VERIFY_RASTER": vraster,
            "PROBE_VERIFY_FRAME": vframe if vframe is not None else to_f,
        }
        if args.rasters:
            # The screen of every frame in the range, as FRAME.raw (for a picture of a poked run,
            # which has no stored master).
            Path(args.rasters).mkdir(parents=True, exist_ok=True)
            env.update({"PROBE_RASTER_DIR": str(Path(args.rasters).resolve()),
                        "PROBE_RASTER_FROM": from_f, "PROBE_RASTER_TO": to_f})
        run_mame_probe(env, mame=args.mame, rom_path=args.rom_path, timeout=args.timeout)
        if vframe is not None:
            verify_raster_digest(vraster, master, vframe)

    ram_names, _ = load_maps(args.cpu)
    snapshots = {}  # frame -> {addr: byte}
    regs_by_frame = {}
    for line in out_file.read_text().splitlines():
        parts = line.split("\t")
        if parts[0] == "REGS":
            f = int(parts[1])
            regs_by_frame[f] = " ".join(parts[2:])
        elif parts[0] == "RAM":
            f, start_s, _, hex_s = int(parts[1]), parts[2], parts[3], parts[4]
            start = int(start_s, 16)
            data = bytes.fromhex(hex_s)
            bucket = snapshots.setdefault(f, {})
            for i, b in enumerate(data):
                bucket[start + i] = b

    frames_sorted = sorted(snapshots)
    verified_note = f", verified frame {vframe} == {master.name}" if vframe is not None else ""
    print(f"RAM {args.scenario} ({args.cpu}) ranges {ranges} ({len(frames_sorted)} snapshots){verified_note}")
    print(f"Snapshot file: {out_file}")

    if args.diff and len(frames_sorted) >= 2:
        all_addrs = sorted(snapshots[frames_sorted[0]])
        changed = []
        for addr in all_addrs:
            seq = [snapshots[f][addr] for f in frames_sorted]
            if len(set(seq)) > 1:
                changed.append((addr, seq))
        print(f"Changed addresses across frames {frames_sorted}: {len(changed)} of {len(all_addrs)}")
        for addr, seq in changed[:args.top]:
            rname = f" ({ram_names[addr]})" if addr in ram_names else ""
            if len(frames_sorted) <= 8:
                vals = " -> ".join(f"f{f}:${v:02X}" for f, v in zip(frames_sorted, seq))
            else:
                transitions = [f"f{frames_sorted[0]}:${seq[0]:02X}"]
                for idx in range(1, len(seq)):
                    if seq[idx] != seq[idx - 1]:
                        transitions.append(f"f{frames_sorted[idx]}:${seq[idx]:02X}")
                vals = " -> ".join(transitions[:8])
                if len(transitions) > 8:
                    vals += f" ... ({len(transitions) - 1} changes)"
            print(f"  ${addr:04X}{rname:<22}: {vals}")
        if len(changed) > args.top:
            print(f"  ... ({len(changed) - args.top} more changed addresses in {out_file})")
    else:
        for f in frames_sorted:
            print(f"\nFrame {f}  [{regs_by_frame.get(f, '')}]")
            mem_map = snapshots[f]
            addrs = sorted(mem_map)
            shown = 0
            idx = 0
            while idx < len(addrs):
                base = addrs[idx] & ~0x0F
                row = [mem_map.get(base + k) for k in range(16)]
                if any(v is not None and (v != 0 or args.all_zeros) for v in row):
                    hex_cols = " ".join("--" if v is None else f"{v:02X}" for v in row)
                    labels = [f"+{k:X}={ram_names[base + k]}" for k in range(16) if (base + k) in ram_names]
                    note = f"  ; {', '.join(labels)}" if labels else ""
                    print(f"  ${base:04X}: {hex_cols}{note}")
                    shown += 1
                    if shown >= args.top:
                        print(f"  ... (truncated at {args.top} rows; full dump in {out_file})")
                        break
                while idx < len(addrs) and (addrs[idx] & ~0x0F) == base:
                    idx += 1
    return 0


def build_parser():
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--mame", type=Path, default=MAME)
    common.add_argument("--rom-path", type=Path, default=ROOT)
    common.add_argument("--out-dir", type=Path, default=PROBE_OUT_DIR)
    common.add_argument("--timeout", type=int, default=300)
    common.add_argument("--no-verify", action="store_true",
                        help="skip checking the end-of-run raster against tests/masters/NAME.sha256")

    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    p_dasm = sub.add_parser("dasm", parents=[common], help="disassemble CPU ROMs to build/probe/dasm/")
    p_dasm.add_argument("--cpu", choices=("all", "maincpu", "sub"), default="all")
    p_dasm.add_argument("--addr", help="start hex address (single CPU only)")
    p_dasm.add_argument("--length", help="hex byte length (default: 0x100 when --addr is set)")
    p_dasm.add_argument("--annotate", action="store_true",
                        help="also write .annotated.asm using knowledge/maps/")
    p_dasm.set_defaults(func=cmd_dasm)

    p_trace = sub.add_parser("trace", parents=[common], help="record executed instructions over frames")
    p_trace.add_argument("--scenario", default="idle")
    p_trace.add_argument("--cpu", choices=("maincpu", "sub"), default="maincpu")
    p_trace.add_argument("--from", dest="from_frame", type=int, required=True)
    p_trace.add_argument("--to", dest="to_frame", type=int, required=True)
    p_trace.add_argument("--top", type=int, default=20)
    p_trace.add_argument("--poke", action="append", metavar="FRAME:ADDR=VAL[,ADDR=VAL]",
                         help="write bytes (hex) just before FRAME runs (as for watch)")
    p_trace.set_defaults(func=cmd_trace)

    p_watch = sub.add_parser("watch", parents=[common], help="watch memory reads/writes over frames")
    p_watch.add_argument("ranges", help="hex address or START:END[,START:END...]")
    p_watch.add_argument("--scenario", default="idle")
    p_watch.add_argument("--cpu", choices=("maincpu", "sub"), default="maincpu")
    p_watch.add_argument("--op", choices=("w", "r", "rw"), default="w")
    p_watch.add_argument("--from", dest="from_frame", type=int, required=True)
    p_watch.add_argument("--to", dest="to_frame", type=int, required=True)
    p_watch.add_argument("--top", type=int, default=40)
    p_watch.add_argument("--max-events", type=int, default=2000)
    p_watch.add_argument("--poke", action="append", metavar="FRAME:ADDR=VAL[,ADDR=VAL]",
                         help="write bytes (hex) just before FRAME runs, to start from a chosen state "
                              "(repeatable; the raster is verified only before the first poke)")
    p_watch.add_argument("--show-events", type=int, default=0,
                         help="print the first N individual access events")
    p_watch.set_defaults(func=cmd_watch)

    p_ram = sub.add_parser("ram", parents=[common], help="read or diff RAM per VBlank")
    p_ram.add_argument("--scenario", default="idle")
    p_ram.add_argument("--cpu", choices=("maincpu", "sub"), default="maincpu")
    p_ram.add_argument("--ranges", help="hex START:END[,...] (default: work RAM of CPU)")
    p_ram.add_argument("--frames", help="comma-separated frame numbers, e.g. 801,802,1016,1017")
    p_ram.add_argument("--from", dest="from_frame", type=int)
    p_ram.add_argument("--to", dest="to_frame", type=int)
    p_ram.add_argument("--step", type=int, default=1)
    p_ram.add_argument("--diff", action="store_true", help="list addresses that change across frames")
    p_ram.add_argument("--all-zeros", action="store_true", help="include all-zero 16-byte rows")
    p_ram.add_argument("--top", type=int, default=60)
    p_ram.add_argument("--rasters", metavar="DIR",
                       help="also write each frame's screen in the range to DIR/FRAME.raw (BGRA 288x224)")
    p_ram.add_argument("--poke", action="append", metavar="FRAME:ADDR=VAL[,ADDR=VAL]",
                       help="write RAM before the frame's update (repeatable; the raster is verified only before the first poke)")
    p_ram.set_defaults(func=cmd_ram)

    return parser


def main():
    parser = build_parser()
    args = parser.parse_args()
    try:
        return args.func(args)
    except (ProbeError, MasterError, OSError) as error:
        print(f"rom-probe: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
