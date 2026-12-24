"""Recorded input ranges shared by Defold traces and coverage tools."""

import hashlib
import json
import re
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
CASES = ROOT / "tests" / "cases"
MASTERS = ROOT / "tests" / "masters"
NOT_CASES = {"unreachable.yaml"}
COMPARES = ("pixel-diff", "poke-master", "custom")
RANGE_RE = re.compile(r"^(\d+)(?:-(\d+))?$")


class CaseError(Exception):
    pass


def parse_range(text):
    m = RANGE_RE.match(str(text).strip())
    if not m:
        raise CaseError(f"bad frame range {text!r}")
    a = int(m.group(1))
    b = int(m.group(2) or a)
    if b < a:
        raise CaseError(f"bad frame range {text!r}")
    return a, b


def translate_master_events_for_defold(raw_lines, master_start=410):
    """Translate MAME master input lines for Free Play tools/defold/mappy-headless.

    Maps only the first coin1 press and its matching release to start1 so
    Attract -> CreditScene happens on the same step, and drops all later
    coin1/coin2/service1 events.
    """
    parsed = []
    order = 0
    for raw in raw_lines:
        parts = str(raw).split("#", 1)[0].split()
        if len(parts) != 3:
            continue
        step = int(parts[0]) - master_start
        if step < 0:
            continue
        parsed.append((step, order, parts[1], parts[2]))
        order += 1
    parsed.sort(key=lambda item: (item[0], item[1]))

    events = []
    coin1_mapped_pressed = False
    coin1_waiting_release = False
    for step, _order, btn, action in parsed:
        if btn == "coin1":
            if action == "press" and not coin1_mapped_pressed:
                coin1_mapped_pressed = True
                coin1_waiting_release = True
                events.append((step, f"{step} start1 press"))
            elif action == "release" and coin1_waiting_release:
                coin1_waiting_release = False
                events.append((step, f"{step} start1 release"))
            continue
        if btn in ("coin2", "service1", "start2", "p2_left", "p2_right", "p2_button"):
            continue
        events.append((step, f"{step} {btn} {action}"))
    return events


def segments_of(ranges):
    """Sorted, merged (a, b) ranges; ranges that touch are merged too."""
    out = []
    for a, b in sorted(parse_range(r) for r in ranges):
        if out and a <= out[-1][1] + 1:
            out[-1] = (out[-1][0], max(out[-1][1], b))
        else:
            out.append((a, b))
    return out


def skipped_frames(case):
    frames = set()
    for item in case.get("skip") or []:
        a, b = parse_range(item["frame"])
        frames.update(range(a, b + 1))
    return frames


def gaps(segments):
    """Frames between the first and last compared frame that are not compared."""
    out = set()
    for (_a, b), (c, _d) in zip(segments, segments[1:]):
        out.update(range(b + 1, c))
    return out


def load_case(path):
    data = yaml.safe_load(path.read_text()) or {}
    for key in ("name", "scenario", "compared", "compare"):
        if key not in data:
            raise CaseError(f"{path}: no {key}")
    if data["name"] != path.stem:
        raise CaseError(f"{path}: name {data['name']!r} is not the file name")
    if data["compare"] not in COMPARES:
        raise CaseError(f"{path}: compare must be one of {', '.join(COMPARES)}")
    if data["compare"] == "custom" and data.get("setup") != "name-entry":
        raise CaseError(f"{path}: unknown custom setup")
    data["segments"] = segments_of(data["compared"])
    if not data["segments"]:
        raise CaseError(f"{path}: compared is empty")
    data["mame_poke"] = [str(p) for p in (data.get("mame_poke") or [])]
    data["extra_inputs"] = [str(e) for e in (data.get("extra_inputs") or [])]
    data["master_start"] = int(data.get("master_start", 410))
    data["path"] = path
    data["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
    data["run_key"] = run_key(data)
    return data


def run_key(case):
    """SHA-256 of what decides the MAME run and the frames measured (not reasons or compare)."""
    what = {"scenario": case["scenario"], "mame_poke": case["mame_poke"],
            "extra_inputs": case["extra_inputs"], "segments": [list(s) for s in case["segments"]]}
    return hashlib.sha256(json.dumps(what, sort_keys=True).encode()).hexdigest()


def load_cases(names=None):
    paths = [p for p in sorted(CASES.glob("*.yaml")) if p.name not in NOT_CASES]
    if names:
        wanted = set(names)
        unknown = wanted - {p.stem for p in paths}
        if unknown:
            raise CaseError(f"no case {', '.join(sorted(unknown))} in tests/cases")
        paths = [p for p in paths if p.stem in wanted]
    return [load_case(p) for p in paths]


def poke_header(name):
    """The header lines of tests/masters/pokes/NAME.sha256 ({key: value})."""
    header = {}
    for raw in (MASTERS / "pokes" / f"{name}.sha256").read_text().splitlines():
        line = raw.split("#", 1)[0].strip()
        if line and not line[0].isdigit():
            key, _, value = line.partition(" ")
            header[key] = value.strip()
    return header
