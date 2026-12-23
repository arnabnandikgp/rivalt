"""Reconstruct the local signed experiments without taking expected amounts from them."""

from collections import Counter
from pathlib import Path
import json
import runpy
import sys

from activity import activity, scheduling, high_water
from live import replay, rebound, stalled, expected

HERE = Path(__file__).resolve().parent
cells = runpy.run_path(str(HERE.parent / "gpr7/verify.py"))["cells"]
OUT = HERE / "evidence"
TIGHT = "a891302783daaff094c8e913a883c52d6fc73710900369d748b540d57d566c44"
BANK = "28d6839bd4b73cc4cbb48c038cb807a10109889f429bef92138f9ba56440974f"
REBOUND = "c45e9b76f3c92d99999eafc1aade046920c7c0bda24bb24547f18f51b89cce20"
VALIDATOR = "58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e"
U = 10**12


def check(name):
    raw = json.loads((OUT / (name + ".json")).read_text())
    r = raw["report"]
    assert raw["programs"]["clearing"] == {"rebound": REBOUND, "tight": TIGHT}.get(name, BANK)
    assert raw["validator_sha256"] == VALIDATOR
    count = 500 if name == "funded" else 1500
    shards = r["shards"]
    assert len(shards) == count
    for stage in ("before", "after", "moved"):
        assert [list(map(int, x)) for x in r[stage]] == cells(shards, stage)
    n = count * 3 // 4
    gap = 13 * n + 34
    live = name == "live"
    funded = name in ("live", "wide", "funded")
    book = expected(count)
    old = book["locked"]
    used = book["insurance"] if funded else book["draw"]
    assert [int(r[k]) for k in ("insurance", "principal", "partial", "owed")] == [
        book["insurance"],
        16 * n - 8 - used,
        used,
        book["maker"],
    ]
    for key, v in (("first", old + 3), ("second", old)):
        assert list(map(int, r[key])) == [88, 0, book["face"], book["reserve"], 4 * v // 3, v]
    assert list(map(int, r["group"])) == [n, n + 1, (gap - 3 * n) * U]
    assert int(r["loss"]) == 3 * n
    w = r["wave"]
    assert int(w["deficit"]) == gap
    steps = raw["lifecycle"]
    assert len({x["signature"] for x in steps}) == len(steps)
    ok = [x["label"] for x in steps if not x["err"]]
    errors = Counter(
        (x["label"], i, err["Custom"])
        for x in steps
        if x["err"]
        for i, err in [x["err"]["InstructionError"]]
    )
    need = [
        ("eligible claim blocked", 0, 6020),
        ("wallet needs current BTC", 0, 6027),
        ("one missing gain cell", 0, 6022),
        ("rollback mixed seal", 1, 6009),
        ("stale debit refuses trading", 0, 6023),
        ("mixed projection rollback", 2, 6023),
        ("missing long shard", 0, 6022),
        ("premature reopening", 0, 6020),
    ]
    if count >= 1500:
        need.append(("reject stale lane revision", 0, 6023))
    ordered = [
        "unrelated BTC remains active",
        "seal both sides and wallet",
        "receiver deficit G2",
        "pay old flat award through G2",
    ]
    waves = {"fund": count, "long": n, "short": count - n}
    if name in ("rebound", "tight"):
        model = rebound(shards, name == "tight")
        if name == "tight":
            assert w["envelope"] == model["envelope"]
            assert "publish mark 96" not in ok[ok.index("receiver deficit G2") :]
        else:
            need.append(("inconclusive mixed cell bounds", 0, 6020))
        assert int(w["spent"]) == 0 and int(w["remaining"]) == book["insurance"] - used
        assert int(w["oldLocked"]) == old
        need.extend(
            [
                ("one long still has a deficit", 0, 6020),
                ("need recorded source", 0, 6036),
            ]
        )
    elif not funded:
        model = replay(shards, [], 0, False)
        assert (
            model["insurance"] == int(w["remaining"])
            and int(w["supplied"]) == gap
            and w["status"] == "pending"
        )
        assert "reconcile and reopen" not in ok
        need.append(("funded but cap exhausted", 0, 6037))
    else:
        model = replay(shards, [55, 56 if live else 55, 55], gap, live)
        waves["convert"] = count
        need.extend([("new deficit prevents reopening", 0, 6020), ("missing prior seal", 0, 6034)])
        ordered.append("last atom")
        if live:
            need.extend(
                [
                    ("first group one short", 0, 6037),
                    ("premature reopening", 0, 6020),
                    ("premature reopening", 0, 6020),
                    ("reject stale receiver on continuation", 0, 6023),
                    ("rollback last step and stale gate", 1, 6023),
                ]
            )
            ordered += [
                "resolve shard zero",
                "fund next at current mark",
                "resolve shard one at new mark",
                "fund remaining receiver",
                "resolve first receiver",
            ]
        else:
            need.append(("short one rolls back both cells", 2, 6037))
            ordered.append("two cells and committed receiver")
        assert [int(w[k]) for k in ("principal", "lots", "spent", "settled", "oldLocked")] == [
            10 * (2 * n + 1),
            2 * n + 1,
            model["draw"] - used,
            model["pool"],
            model["old"],
        ]
        assert list(map(int, w["draws"])) == [x["draw"] for x in model["events"][:2]]
        assert w["order"] == [0, 1] and w["memberWrites"] == 0
    if name != "blocked":
        need.extend(
            [
                ("reject stale reopening", 0, 6023),
                ("need all counters", 0, 6013),
                ("need wallet peer price", 0, 6027),
                ("need surviving cells", 0, 6022),
                ("rollback reopening", 1, 6034),
                ("reject replay after reopening", 0, 6034),
            ]
        )
        assert [int(w["reopening"][k]) for k in ("revision", "next")] == [4, 5]
        ordered.append("reconcile and reopen")
    if funded:
        if count >= 1500:
            assert {k: int(v) for k, v in w["resumed"].items()} == model["resumed"]
            ordered.append("ordinary fill before member catchup")
        ordered.append("finalize both groups")
    assert errors == Counter(need), errors - Counter(need)
    assert all(ok.count(label) == 1 for label in ordered)
    assert sorted(ordered, key=ok.index) == ordered
    assert {k: x["n"] for k, x in raw["waves"].items()} == waves
    for x in raw["waves"].values():
        assert x["total_cu"] > 0 and len(x["signature_digest"]) == 64
        assert min(x["stages"][k] for k in ("assigned", "admitted", "worker")) >= x["n"]
    assert sum(x["n"] for x in raw["rounds"]) == sum(waves.values())
    print(
        name,
        len(steps),
        len(steps) - len(ok),
        "expected refusals",
        sum(waves.values()),
        "batch transactions",
    )
    return model


def main():
    narrow = json.loads((OUT / "funded.json").read_text())["report"]["shards"]
    full = json.loads((OUT / "wide.json").read_text())["report"]["shards"]
    out = {name: check(name) for name in ("blocked", "funded", "wide", "live", "rebound", "tight")}
    out["activity"] = [activity(s, 9) for s in (narrow, full)]
    out["caps"] = stalled(full)
    out["high_water"] = high_water()
    out["work"] = [
        scheduling(48, 192, writer)
        for writer in ("mark", "hot", "hot_round_robin", "hot_eager", "rotation", "eager")
    ]
    path = OUT / "reference.json"
    text = json.dumps(out, indent=2, sort_keys=True) + "\n"
    if sys.argv[1:] == ["--write"]:
        path.write_text(text)
    assert path.read_text() == text


if __name__ == "__main__":
    main()
