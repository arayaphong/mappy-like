"""Reads defold/divergences.yaml: the intentional differences of the Defold game from the baseline
(docs/defold-divergences.md). Used by tests/check_defold_divergences.py and still-diff.py."""

import datetime
import re
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / "defold" / "divergences.yaml"
FIELDS = {"id", "date", "title", "why", "files", "intent", "still", "test", "other"}


class RegistryError(Exception):
    pass


def load(path=REGISTRY, case_names=None, still_labels=None):
    """Returns the list of entries, checked. case_names / still_labels, when given, are the
    names an entry may refer to."""
    data = yaml.safe_load(Path(path).read_text()) or {}
    entries = data.get("divergences")
    if not isinstance(entries, list):
        raise RegistryError(f"{path}: needs a list 'divergences' (empty: divergences: [])")
    seen = set()
    for n, e in enumerate(entries, 1):
        where = f"{path.name} entry {n}"
        if not isinstance(e, dict):
            raise RegistryError(f"{where}: not a mapping")
        extra = set(e) - FIELDS
        if extra:
            raise RegistryError(f"{where}: unknown fields {sorted(extra)}")
        for key in ("id", "date", "title", "why"):
            if not e.get(key):
                raise RegistryError(f"{where}: missing {key}")
        if not re.fullmatch(r"D\d{3,}", str(e["id"])):
            raise RegistryError(f"{where}: id {e['id']!r} is not D001, D002, ...")
        if e["id"] in seen:
            raise RegistryError(f"{where}: id {e['id']} used twice")
        seen.add(e["id"])
        if not isinstance(e["date"], datetime.date):
            raise RegistryError(f"{e['id']}: date must be YYYY-MM-DD")
        if not e.get("intent") and not e.get("still") and not e.get("test") and not e.get("other"):
            raise RegistryError(f"{e['id']}: says nothing about which checks differ (intent, still, test or other)")
        for item in e.get("intent") or []:
            if not isinstance(item, dict) or set(item) != {"case", "from_step"}:
                raise RegistryError(f"{e['id']}: each intent item needs exactly case and from_step")
            if not isinstance(item["from_step"], int) or item["from_step"] < 0:
                raise RegistryError(f"{e['id']}: from_step of {item['case']} must be a step number")
            if case_names is not None and item["case"] not in case_names:
                raise RegistryError(f"{e['id']}: no case named {item['case']} in tests/cases/")
        if e.get("test") and not (ROOT / e["test"]).is_file():
            raise RegistryError(f"{e['id']}: no test {e['test']}")
        for label in e.get("still") or []:
            if still_labels is not None and label not in still_labels:
                raise RegistryError(f"{e['id']}: no still picture labelled {label} in still-diff.py --set")
    return entries


def intent_from_steps(entries):
    """case -> (earliest from_step, [ids])."""
    out = {}
    for e in entries:
        for item in e.get("intent") or []:
            step, ids = out.get(item["case"], (None, []))
            step = item["from_step"] if step is None else min(step, item["from_step"])
            out[item["case"]] = (step, ids + [e["id"]])
    return out


def still_labels(entries):
    """still label -> [ids]."""
    out = {}
    for e in entries:
        for label in e.get("still") or []:
            out.setdefault(label, []).append(e["id"])
    return out
