"""Summarize one demo-sample CSV per revision over the same 20 x 12 draws."""
import argparse
import csv
import statistics
import sys

HOUSES = {"A": (1, 2, 16), "B": (4, 5, 6), "C": (8, 9, 10), "D": (12, 13, 14)}
TOTALS = ("items", "pairs", "door_bonus_hits", "waves", "waves_hit", "swept",
          "bell_drops", "bell_hits", "traps_opened", "cats_dropped", "player_dropped",
          "repeat_landings", "stops_1s")


def load(path):
    with open(path, newline="") as data:
        rows = [r for r in csv.DictReader(data) if int(r["visit"]) <= 12]
    rounds = {n for house in HOUSES.values() for n in house}
    seeds = {int(r["seed"]) for r in rows}
    draws = {(int(r["seed"]), int(r["visit"])): int(r["round"]) for r in rows}
    if len(seeds) != 20 or len(rows) != 240 or any(
        {draws.get((s, i)) for i in range(1, 13)} != rounds for s in seeds
    ):
        raise ValueError(f"{path}: expected 12 distinct normal rounds per seed")
    if any(r["result"] not in ("clear", "death") for r in rows):
        raise ValueError(f"{path}: unresolved demo")
    return draws, rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", nargs="+", metavar="REVISION=CSV")
    args = parser.parse_args()
    out = csv.writer(sys.stdout, lineterminator="\n")
    out.writerow(("revision", "group", "plays", "clears", "deaths_5s", "median_death_sec", *TOTALS))
    reference = None
    for source in args.inputs:
        revision, path = source.split("=", 1)
        draws, rows = load(path)
        if reference is not None and draws != reference:
            raise ValueError(f"{path}: different round order")
        reference = draws
        groups = {"all": set(draws.values()), **HOUSES}
        groups.update({str(n): (n,) for n in sorted(set(draws.values()))})
        for label, rounds in groups.items():
            subset = [r for r in rows if int(r["round"]) in rounds]
            deaths = [float(r["active_sec"]) for r in subset if r["result"] == "death"]
            out.writerow((revision, label, len(subset), len(subset) - len(deaths),
                          sum(t <= 5 for t in deaths), round(statistics.median(deaths), 4) if deaths else "",
                          *(sum(int(r[k]) for r in subset) for k in TOTALS)))


if __name__ == "__main__":
    main()
