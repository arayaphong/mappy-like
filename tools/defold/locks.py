"""Regression locks of the Defold game (docs/defold-divergences.md): once the owner accepts a change
listed in defold/divergences.yaml, the Defold game's own results are recorded so later work cannot
break it.

  tests/intent-defold/NAME.intent.jsonl.gz   intent baseline recorded from the Defold game, same
                                             format as tests/intent/; NAME is a case of tests/cases/
                                             listed in an entry, or a Defold case below
  tests/defold-cases/NAME.yaml               a Defold case: a run written to show one accepted
                                             change (inputs in game steps), tied to an entry
  tests/still-defold.sha256                  "SHA256  LABEL" of the full sample set,
                                             captured from the Defold game (only digests: the
                                             pictures hold the game's images, which stay out of Git)
  tests/still-defold-reduced.sha256          "FULL A B  LABEL": the digest above, then the two
                                             reduced-colour digests still-diff.py falls back to
"""

import json
import os
import re
import subprocess
import tempfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
LOCK_DIR = ROOT / "tests" / "intent-defold"
DEFOLD_CASES = ROOT / "tests" / "defold-cases"
STILL_LOCKS = ROOT / "tests" / "still-defold.sha256"
REDUCED_LOCKS = ROOT / "tests" / "still-defold-reduced.sha256"
PROGRAM = ROOT / "tools" / "defold" / "mappy-headless"
CASE_FIELDS = {"name", "divergence", "purpose", "steps", "inputs", "round", "scene", "poke", "cat_choices"}


class LockError(Exception):
    pass


def lock_path(name):
    return LOCK_DIR / f"{name}.intent.jsonl.gz"


def locked_names():
    return {p.name[:-len(".intent.jsonl.gz")] for p in LOCK_DIR.glob("*.intent.jsonl.gz")}


def load_defold_cases():
    """name -> case dict, checked."""
    out = {}
    for path in sorted(DEFOLD_CASES.glob("*.yaml")):
        data = yaml.safe_load(path.read_text()) or {}
        where = f"tests/defold-cases/{path.name}"
        extra = set(data) - CASE_FIELDS
        if extra:
            raise LockError(f"{where}: unknown fields {sorted(extra)}")
        for key in ("name", "divergence", "purpose", "steps"):
            if not data.get(key) and data.get(key) != 0:
                raise LockError(f"{where}: missing {key}")
        if data["name"] != path.stem:
            raise LockError(f"{where}: name must be {path.stem}")
        m = re.fullmatch(r"(\d+)-(\d+)", str(data["steps"]))
        if not m or int(m.group(1)) > int(m.group(2)):
            raise LockError(f"{where}: steps must be A-B (the compared steps, A <= B)")
        data["segments"] = [[int(m.group(1)), int(m.group(2))]]
        events = []
        for raw in data.get("inputs") or []:
            parts = str(raw).split()
            if len(parts) != 3 or not parts[0].isdigit() or parts[2] not in ("press", "release"):
                raise LockError(f"{where}: input {raw!r} is not 'STEP BUTTON press|release'")
            events.append((int(parts[0]), " ".join(parts)))
        data["events"] = sorted(events, key=lambda e: e[0])
        out[data["name"]] = data
    return out


def run_defold_case(case, program=PROGRAM):
    """(spec, frames) of a Defold case, like intent_baseline.run_case_intent does for tests/cases/,
    but started the way the real game starts (--game-start)."""
    a, b = case["segments"][0]
    with tempfile.TemporaryDirectory(prefix=f"defold-case-{case['name']}-") as tmp:
        tmp = Path(tmp)
        inputs = tmp / "in.txt"
        trace = tmp / "intent.jsonl"
        inputs.write_text("".join(f"{line}\n" for _, line in case["events"]))
        cmd = [str(program), "--headless", str(b + 1), "--game-start",
               "--trace-intent", str(trace), "--input", str(inputs)]
        if case.get("round"):
            cmd += ["--round", str(case["round"])]
        if case.get("scene"):
            cmd += ["--scene", str(case["scene"])]
        if case.get("cat_choices"):
            cmd += ["--cat-choices", str(ROOT / case["cat_choices"])]
        env = dict(os.environ)
        env.pop("MAPPY_TEST_POKE", None)
        env.pop("MAPPY_TEST_SUBSTEPS", None)
        if case.get("poke"):
            env["MAPPY_TEST_POKE"] = str(case["poke"])
        proc = subprocess.run(cmd, cwd=ROOT, env=env, capture_output=True, text=True, timeout=600)
        if proc.returncode != 0:
            raise LockError(f"{case['name']}: the game failed ({(proc.stderr or proc.stdout).strip()[:300]})")
        frames = [row for row in map(json.loads, filter(str.strip, trace.read_text().splitlines()))
                  if a <= row["step"] <= b]
    if len(frames) != b - a + 1:
        raise LockError(f"{case['name']}: expected {b - a + 1} steps, got {len(frames)}")
    spec = {"name": case["name"], "master_start": 0, "step_segments": case["segments"]}
    return spec, frames


def read_still_locks():
    out = {}
    if STILL_LOCKS.exists():
        for line in STILL_LOCKS.read_text().splitlines():
            if line.strip() and not line.startswith("#"):
                digest, label = line.split(None, 1)
                out[label.strip()] = digest
    return out


def write_still_locks(locks):
    lines = ["# Defold sample set. Approved changes are listed in",
             "# defold/divergences.yaml: SHA-256 of the unfiltered 896x1152 RGB pixels (tools/defold/still-diff.py).",
             "# Refresh approved entries with still-diff.py --set --lock-meant."]
    lines += [f"{locks[label]}  {label}" for label in sorted(locks)]
    STILL_LOCKS.write_text("\n".join(lines) + "\n")


def read_reduced_locks():
    """label -> (full digest, reduced digest A, reduced digest B)."""
    out = {}
    if REDUCED_LOCKS.exists():
        for line in REDUCED_LOCKS.read_text().splitlines():
            if line.strip() and not line.startswith("#"):
                full, a, b, label = line.split()
                out[label] = (full, a, b)
    return out


def write_reduced_locks(locks):
    lines = ["# Fallback for tests/still-defold.sha256 when a renderer rounds a colour differently.",
             "# Full digest, then the digests with 32 levels per channel on two grids half a level apart.",
             "# Written by still-diff.py --set --lock-meant together with the full digests."]
    lines += [f"{' '.join(locks[label])}  {label}" for label in sorted(locks)]
    REDUCED_LOCKS.write_text("\n".join(lines) + "\n")
