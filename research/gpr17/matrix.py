"""GPR17 preregistration. Expand matched tasks, never execute a bank or model."""

import argparse
import csv
import hashlib
import io
import itertools
import json
import sys
from collections import Counter
from typing import NamedTuple


class Bundle(NamedTuple):
    phase: str
    case: str
    size: str
    seed: int
    order: str

    @property
    def id(self):
        return f"{self.phase}/{self.case}/{self.size}/{self.seed}"


# Each token denotes a required battery. Details and inner sweeps in RUNBOOK.md.
VECTORS = """rebound true_second protected_flat partial_flip two_vintages
    old_vs_new owner_split fractional reserve_peer cross_shock funded_first
    no_exit flat_debt exposure_only""".split()
PATHS = """drop squeeze reversal oscillation stair gap funding_flip clustered
    flat_heavy maker_shortfall cross_contagion thin_depth""".split()
BOOKS = ["isolated", "mixed"]
LARGE = ["dispersion", "one_cell", "moving_overlap", "mixed_margin"]
FLOW = ["explicit", "strict", "menu", "orders", "cash", "interleaved"]
ORDER = ["".join(p) for p in itertools.permutations("APG")]


def bundles():
    for case, arm in [("control", "A"), ("early", "L"), ("late", "L")]:
        yield Bundle("baseline", case, "six", 0, arm)
    for case in VECTORS:
        yield Bundle("oracle", case, "minimal", 0, "APGF")
    for case in ["accounting", "rights", "membership", "risk", "progress"]:
        yield Bundle("proof", case, "bounded", 0, "PG")
    for case in [
        "capital",
        "orders",
        "portfolio",
        "lots",
        "census",
        "timing",
        "makers",
        "history",
    ]:
        yield Bundle("sweep", case, "grid", 0, "APGF")
    for stage, count, offset in [("development", 4, 100), ("decision", 64, 17000)]:
        for path, book, i in itertools.product(PATHS, BOOKS, range(count)):
            yield Bundle(stage, path, book, offset + i, ORDER[i % 6] + "F")
    for case in VECTORS:
        yield Bundle("svm", case, "minimal", 0, "APG")
    for i, case in enumerate(
        [
            "rebound",
            "true_second",
            "orders",
            "maker_shortfall",
            "portfolio",
            "withdraw",
            "reconnect",
            "no_exit",
        ]
    ):
        yield Bundle("rpc", case, "integrated", 0, ORDER[i % 6])
    for case in [
        "interrupted",
        "unstable",
        "exhausted",
        "retirement",
        "same_owner",
        "hedge",
    ]:
        yield Bundle("operations", case, "500", 0, "APG")
    for case, n in itertools.product(LARGE, [100, 1000, 10000]):
        for i, order in enumerate(ORDER):
            yield Bundle("native", case, str(n), 27000 + i, order)
    for case, load in itertools.product(FLOW, ["low", "busy"]):
        for i, order in enumerate(ORDER):
            yield Bundle("normal", case, load, 37000 + i, order)
    for case in ["register", "footprint", "independence", "reproduce"]:
        yield Bundle("review", case, "whole", 0, "APG")


def render():
    out = io.StringIO()
    writer = csv.writer(out, lineterminator="\n")
    writer.writerow(["id", *Bundle._fields])
    for row in bundles():
        writer.writerow([row.id, *row])
    return out.getvalue()


def summary():
    rows = list(bundles())
    ids = {row.id for row in rows}
    if len(ids) != len(rows):
        raise ValueError("Duplicate matched task")
    return {
        "format": 1,
        "bundles": len(rows),
        "by_phase": dict(Counter(row.phase for row in rows)),
        "by_arm": dict(Counter(a for row in rows for a in row.order)),
        "manifest_sha256": hashlib.sha256(render().encode("utf-8")).hexdigest(),
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--csv", action="store_true", help="print one row per matched task"
    )
    if parser.parse_args().csv:
        sys.stdout.write(render())
    else:
        print(json.dumps(summary(), indent=2))
