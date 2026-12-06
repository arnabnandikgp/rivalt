"""Read the archived observations used for the final research decision. No network or writes."""

import gzip
import json
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load_json(name):
    with gzip.open(ROOT / name, "rt") as source:
        return json.load(source)


def read_rows(name):
    with gzip.open(ROOT / name, "rt") as source:
        return [json.loads(line) for line in source]


def release_trace():
    rows = read_rows("raw/release-l17.jsonl.gz")
    assert len(rows) == 768
    assert Counter(r["outcome"] for r in rows) == {"limit": 328, "fill": 440}
    assert sum(bool(r["witness"]) for r in rows) == 672
    misses = [r for r in rows if r["witness"] and r["outcome"] == "limit"]
    assert len(misses) == 232 and sum(bool(r["passed"]) for r in misses) == 140
    assert all(len(r["admissions"]) == 5 and r["admissions"][-1]["remaining"] == 0 for r in misses)
    print("L17: 672 feasible, 440 fills, 232 feasible work-limit refusals, 140 with incumbents")


def discovery():
    rows = read_rows("phase5/results/discovery.jsonl.gz")
    assert len(rows) == 1920
    for policy, executed, signed in [("depth", 57, 65), ("alternatives", 152, 157)]:
        cohort = [r for r in rows if r["drift"] and r["mode"] == policy]
        assert len({(r["seed"], r["n"]) for r in cohort}) == len(cohort) == 240
        assert sum(r["full"] is not None for r in cohort) == 165
        assert sum(r["signed"] is not None for r in cohort) == signed
        assert sum(r["landed"] is not None for r in cohort) == executed
    print("Drifting discovery: 57/165 depth, 152/165 alternatives, 152/157 signed alternatives")


def native():
    bank = load_json("phase5/results/research-final.json.gz")
    control = load_json("phase5/results/control-final.json.gz")
    assert bank["hashes"]["clearing.so"] == "5df97715e471cf768be15d19c53847276cee945559167aeee8d8311b11571ea1"
    assert control["hashes"]["clearing.so"] == "41232215aca8213eeef8079d5d04d65ac57540411084dafd790b34c25732db3d"
    assert bank["genesis"] != control["genesis"]
    assert bank["matched"] == control["matched"] and len(bank["matched"]) == 16
    for row in bank["matched"]:
        before, after = row["before"], row["after"]
        for i, lots in enumerate(row["lots"]):
            delta = int(after["makers"][i]["core"]["q"]) - int(before["makers"][i]["core"]["q"])
            assert delta == (-lots if row["buy"] else lots)
    receipts = bank["audit"]
    assert len({r["signature"] for r in receipts}) == len(receipts) == 76
    assert all(r["version"] == 1 for r in receipts)
    counts = Counter()
    for row in receipts:
        if row["err"] is not None:
            counts["refused"] += 1
            assert not row["events"]
            continue
        events = row["events"]
        if not events["routes"]:
            assert row["label"].startswith("maker reprice ")
            counts["publication"] += 1
            continue
        route, = events["routes"]
        label = row["label"]
        strict = label.startswith(("route paired 6 ", "route paired 7 "))
        explicit = label.startswith("explicit-")
        if strict or explicit:
            assert not events["menus"] and route["explicit"] == explicit
            counts["control_fill"] += 1
            continue
        assert not route["explicit"]
        menu, = events["menus"]
        assert route["nonce"] == menu["nonce"]
        for key in ("lots", "gross"):
            actual = [int(leg[key]) for leg in route["legs"]]
            expected = list(map(int, menu[key]))
            assert len(actual) <= len(expected) == 3
            assert actual + [0] * (len(expected) - len(actual)) == expected
            assert sum(actual) == int(route[key])
        counts["menu_fill"] += 1
    assert counts == {"menu_fill": 42, "control_fill": 20, "refused": 12, "publication": 2}
    rollback, = [r for r in receipts if "rollback after" in r["label"]]
    assert rollback["err"] == {"InstructionError": [1, {"Custom": 6025}]}
    diagnostic = rollback["revertedEvents"]
    assert (len(diagnostic["routes"]), len(diagnostic["menus"]), len(diagnostic["fills"])) == (1, 1, 3)
    print("Native: 16 matched allocations and states, 42 menu fills, 20 strict/explicit fills, 12 refusals, 2 updates")


if __name__ == "__main__":
    release_trace()
    discovery()
    native()
