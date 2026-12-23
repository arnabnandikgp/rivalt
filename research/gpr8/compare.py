"""Compare the signed transcripts, eager projections and host experiments."""

from pathlib import Path
import csv
import json
import sys

import history
import index
import offset
import population
import writers
from shock import shock, expected
import runpy

HERE = Path(__file__).resolve().parent
cells = runpy.run_path(str(HERE.parent / "gpr7/verify.py"))["cells"]
OUT = HERE / "evidence"
PIN = "f10afdd76801e914d17eadfccd0c433bb704c2062fa847f635227b0a6017ade0"
U = 10**12


def native(name, count):
    funded = name != "scarce"
    raw = json.loads((OUT / (name + ".json")).read_text())
    assert raw["programs"]["clearing"] == PIN
    r = raw["report"]
    book = expected(count)
    ref = shock(count)
    n = book["n"]
    assert len(r["shards"]) == count
    for stage in ("before", "after", "moved"):
        assert [list(map(int, x)) for x in r[stage]] == cells(r["shards"], stage)
    extra = ref["prior_draw_adjustment"] if funded else 0
    assert int(r["principal"]) == book["principal"] - extra
    assert int(r["partial"]) == book["draw"] + extra
    assert int(r["insurance"]) == book["insurance"]
    assert int(r["owed"]) == book["maker"]
    retained = ref["old_locked"] + book["flat"]
    assert list(map(int, r["first"])) == [
        88,
        0,
        book["face"],
        book["reserve"],
        retained * 4 // 3,
        retained,
    ]
    steps = raw["lifecycle"]

    def ok(label):
        assert len([t for t in steps if t["label"] == label and t["err"] is None]) == 1

    ok("unrelated BTC remains active")
    ok("seal both sides and wallet")
    errors = {
        "eligible claim blocked": (0, 6020),
        "wallet needs current BTC": (0, 6027),
        "one missing gain cell": (0, 6022),
        "rollback mixed seal": (1, 6009),
        "stale debit refuses trading": (0, 6023),
        "mixed projection rollback": (2, 6023),
    }
    if count >= 1500:
        errors["reject stale lane revision"] = (0, 6023)
    if funded:
        errors.update(
            {"short one rolls back both cells": (2, 6037), "missing prior seal": (0, 6034)}
        )
        for name in (
            "last atom",
            "two cells and committed receiver",
            "old flat after insured wave",
            "finalize both groups",
        ):
            ok(name)
        w = r["wave"]
        for field, key in (
            ("lots", "lots"),
            ("deficit", "deficit"),
            ("oldLocked", "old_locked"),
            ("principal", "fresh_receiver"),
            ("settled", "settlement"),
        ):
            assert int(w[field]) == ref[key]
        draws = [v[3] - 55 * v[2] for v in cells(r["shards"], "moved")[:2]]
        assert draws == list(map(int, w["draws"])) and sum(draws) == ref["group_gap"]
        assert w["memberWrites"] == 0
    else:
        errors.update({"missing long shard": (0, 6022), "refuse duplicate winner": (0, 6023)})
        ok("receiver deficit G2")
        ok("pay old flat award through G2")
        assert list(map(int, r["group"])) == [n, n + 1, ref["group_gap"] * U]
        assert int(r["loss"]) + ref["group_gap"] == ref["deficit"]
        assert int(r["remaining"]) == ref["old_locked"] and int(r["final"][-1]) == 0
    assert len({t["signature"] for t in steps}) == len(steps)
    failures = [t for t in steps if t["err"]]
    assert len(failures) == len(errors)
    for t in failures:
        i, err = t["err"]["InstructionError"]
        assert errors[t["label"]] == (i, err["Custom"])
    assert {k: v["n"] for k, v in raw["waves"].items()} == {
        "fund": count,
        "long": n,
        "short": count - n,
        "convert": count if funded else count - 2,
    }
    for stage in raw["waves"].values():
        assert min(stage["stages"][k] for k in ("admitted", "assigned", "worker")) >= stage["n"]
        assert stage["total_cu"] > 0 and len(stage["signature_digest"]) == 64
    assert sum(r["n"] for r in raw["rounds"]) == sum(s["n"] for s in raw["waves"].values())
    print(
        count,
        "funded" if funded else "scarce",
        ref["borrowers"],
        "borrowers",
        ref["deficit"],
        "gap",
        len(steps),
        "lifecycle transactions",
    )


def results():
    return dict(
        writers=writers.run(),
        original=[shock(n) for n in (500, 1500)],
        matched=[offset.pair(n, order) for n in (500, 1500) for order in (True, False)],
        overlap=[
            dict(length=i, allowance=a, **history.sequence(i, a))
            for i in range(1, 6)
            for a in (0, 60, 240)
        ],
    )


def main():
    assert __debug__
    for base, n in [("scarce", 1500), ("funded", 500), ("wide", 1500)]:
        native(base, n)
    for key, values in (("population", population.run()), ("index", index.run())):
        with (OUT / (key + ".csv")).open() as f:
            assert list(csv.DictReader(f)) == [
                {k: str(v) if v is not None else "" for k, v in row.items()} for row in values
            ]
    rendered = json.dumps(results(), indent=2, sort_keys=True) + "\n"
    if sys.argv[1:] == ["--write"]:
        (OUT / "histories.json").write_text(rendered)
    assert (OUT / "histories.json").read_text() == rendered
    print(
        "Signed receipts, release math, cohort envelopes, payout history and offset sensitivities agree."
    )


if __name__ == "__main__":
    main()
