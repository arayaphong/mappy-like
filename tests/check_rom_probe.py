#!/usr/bin/env python3
"""Tests for tools/rom-probe.py and knowledge/ files.

1. Offline checks (always run):
   - range/hex argument validation rejects malformed inputs
   - knowledge/ Markdown files (if present) have required YAML frontmatter fields
   - knowledge/maps/*.yaml (if present) parse cleanly and have unique addresses

2. Live MAME debugger checks (--with-mame, ~5 seconds):
   - `dasm` disassembles maincpu (11,097 lines) and sub (3,619 lines) outside Git
   - `trace` records cold-boot instructions at $F504 and matches the `idle` master raster
   - `watch` catches exact CURPC addresses of initial LS259 latch writes ($5002..$500A)
   - `ram` replays `coin-start.inputs` and matches the `coin-start` master raster at frame 806
   - `watch --poke` sets a trampoline red on `idle` and sees Mappy break it (states.yaml
     trampoline.bounces 3 -> 4), with the raster checked against the master before the poke
"""

import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
PROBE = ROOT / "tools" / "rom-probe.py"
KNOWLEDGE = ROOT / "knowledge"
REQUIRED_FRONTMATTER = {"id", "title", "category", "confidence", "sources", "updated"}
VALID_CONFIDENCE = {"verified", "partial", "hypothesis"}

failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


def run_probe(*args, out_dir=None):
    cmd = [sys.executable, str(PROBE), *args]
    if out_dir is not None:
        cmd.extend(["--out-dir", str(out_dir)])
    return subprocess.run(cmd, capture_output=True, text=True, timeout=120)


def check_bad_arguments():
    cases = [
        ("reversed range", ["watch", "2000:1000", "--from", "0", "--to", "1"]),
        ("address overflow", ["watch", "10000", "--from", "0", "--to", "1"]),
        ("reversed frames", ["trace", "--from", "5", "--to", "2"]),
        ("dasm addr with all cpus", ["dasm", "--cpu", "all", "--addr", "a000"]),
        ("poke without value", ["watch", "20a0", "--from", "0", "--to", "1", "--poke", "5:20a0"]),
        ("poke value over a byte", ["watch", "20a0", "--from", "0", "--to", "1", "--poke", "5:20a0=100"]),
        ("poke at frame 0", ["watch", "20a0", "--from", "0", "--to", "1", "--poke", "0:20a0=1"]),
    ]
    with tempfile.TemporaryDirectory() as tmp:
        for label, argv in cases:
            res = run_probe(*argv, out_dir=tmp)
            check(res.returncode == 2, f"bad arguments ({label}) refused with exit 2 (got {res.returncode})")


def check_knowledge_files():
    if not KNOWLEDGE.exists():
        return
    md_files = sorted(p for p in KNOWLEDGE.rglob("*.md") if p.name != "README.md")
    for path in md_files:
        rel = path.relative_to(ROOT)
        text = path.read_text()
        if not text.startswith("---\n"):
            check(False, f"{rel}: missing YAML frontmatter")
            continue
        end = text.find("\n---\n", 4)
        if end < 0:
            check(False, f"{rel}: unterminated YAML frontmatter")
            continue
        try:
            meta = yaml.safe_load(text[4:end]) or {}
        except yaml.YAMLError as err:
            check(False, f"{rel}: invalid YAML frontmatter: {err}")
            continue
        missing = REQUIRED_FRONTMATTER - set(meta)
        conf_ok = meta.get("confidence") in VALID_CONFIDENCE
        sources_ok = isinstance(meta.get("sources"), list) and len(meta["sources"]) >= 1
        check(not missing and conf_ok and sources_ok,
              f"{rel}: frontmatter valid (id={meta.get('id')}, confidence={meta.get('confidence')})")

    ram_yaml = KNOWLEDGE / "maps" / "ram.yaml"
    if ram_yaml.exists():
        data = yaml.safe_load(ram_yaml.read_text()) or {}
        entries = data.get("entries", [])
        seen = set()
        dupes = []
        bad_conf = []
        for item in entries:
            key = (item.get("cpu", "maincpu"), int(str(item["address"]).lstrip("$"), 16))
            if key in seen:
                dupes.append(f"{key[0]}:${key[1]:04X}")
            seen.add(key)
            if item.get("confidence") not in VALID_CONFIDENCE:
                bad_conf.append(item.get("name"))
        check(bool(entries) and not dupes and not bad_conf,
              f"knowledge/maps/ram.yaml: {len(entries)} entries, dupes={dupes}, bad_confidence={bad_conf}")

    sym_yaml = KNOWLEDGE / "maps" / "symbols.yaml"
    if sym_yaml.exists():
        data = yaml.safe_load(sym_yaml.read_text()) or {}
        symbols = data.get("symbols", [])
        seen = set()
        dupes = []
        for item in symbols:
            key = (item.get("cpu", "maincpu"), int(str(item["address"]).lstrip("$"), 16))
            if key in seen:
                dupes.append(f"{key[0]}:${key[1]:04X}")
            seen.add(key)
        check(bool(symbols) and not dupes,
              f"knowledge/maps/symbols.yaml: {len(symbols)} symbols, dupes={dupes}")


def check_live_probe():
    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        res = run_probe("dasm", "--annotate", out_dir=tmp_path)
        main_asm = tmp_path / "dasm" / "maincpu.asm"
        sub_asm = tmp_path / "dasm" / "sub.asm"
        check(
            res.returncode == 0
            and main_asm.exists()
            and sub_asm.exists()
            and len(main_asm.read_text().splitlines()) == 11097
            and len(sub_asm.read_text().splitlines()) == 3619,
            "dasm produces 11,097 maincpu lines and 3,619 sub lines",
        )

        res = run_probe("trace", "--from", "0", "--to", "2", out_dir=tmp_path)
        check(
            res.returncode == 0
            and "verified frame 2 == idle" in res.stdout
            and "$F504-" in res.stdout,
            "trace captures cold boot from $F504 and matches idle master at frame 2",
        )

        res = run_probe("watch", "5000:500f", "--from", "0", "--to", "1", out_dir=tmp_path)
        check(
            res.returncode == 0
            and "W $5002" in res.stdout
            and "by $F506" in res.stdout
            and "W $500A" in res.stdout
            and "by $F50C" in res.stdout,
            "watch reports exact CURPC for initial LS259 latch writes",
        )

        res = run_probe("ram", "--scenario", "coin-start", "--frames", "805,806",
                        "--ranges", "1370:137f", "--diff", out_dir=tmp_path)
        check(
            res.returncode == 0 and "verified frame 806 == coin-start" in res.stdout,
            "ram replays coin-start.inputs and matches coin-start master at frame 806",
        )

        res = run_probe("watch", "20a8:20af", "--scenario", "idle", "--from", "2080", "--to", "2160",
                        "--poke", "2080:20aa=3", "--show-events", "20", out_dir=tmp_path)
        check(
            res.returncode == 0
            and "verified frame 2079 == idle" in res.stdout
            and "f2148 W $20A9 (trampoline_table+9) = $0B at $EA19" in res.stdout
            and "f2148 W $20AA (trampoline_table+10) = $04 at $C696" in res.stdout,
            "watch --poke: Mappy lands on a trampoline poked red and breaks it (idle 2148)",
        )


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--with-mame", action="store_true",
                        help="also run MAME debugger checks (~5 seconds)")
    args = parser.parse_args()

    check_bad_arguments()
    check_knowledge_files()
    if args.with_mame:
        check_live_probe()

    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print(f"\nAll rom-probe and knowledge checks passed ({'with' if args.with_mame else 'without'} MAME).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
