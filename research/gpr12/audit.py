"""Offline audit of the compact signed-bank evidence, including failed transactions."""

import json
from collections import Counter
from pathlib import Path
import runpy
import sys

from replay import U, replay

HERE = Path(__file__).resolve().parent
OUT = HERE / "evidence"
sys.path.insert(0, str(HERE.parent / "gpr11"))
parent = runpy.run_path(str(HERE.parent / "gpr11/audit.py"))
control = parent["control"]
IMAGE = "47c92b61fca2a1b9abae85f53e9f89d505170e8aab20e5d440af980e1a8e3f7b"

# name, trial, rows, additional funded atoms, alternate root, shared owner
CASES = [
    ("restart12", "restart", 500, 0, False, False),
    ("direct", "direct", 500, 0, False, False),
    ("clean12", "clean", 500, 0, False, False),
    ("root12", "root", 500, 0, True, False),
    ("cash12b", "cash", 500, 1, False, False),
    ("shared12b", "shared", 500, 0, True, True),
    ("pair12", "pair", 500, 1, True, True),
    ("many12", "many", 500, 6, False, False),
    ("mixed12", "mixed", 1500, 1, True, False),
    ("large12", "mixed", 5000, 1, True, False),
    ("wide12b", "mixed", 10000, 1, True, False),
]


def load(name, kind):
    r = json.loads((OUT / f"{name}.json").read_text())
    pin = parent["ELF"].get("control" if kind == "restart" else kind, IMAGE)
    assert r["programs"] == dict(control["PINS"], clearing=pin)
    assert r["validator_sha256"] == control["VALIDATOR"]
    assert len({w["signature"] for w in r["lifecycle"]}) == len(r["lifecycle"])
    for v in r["waves"].values():
        assert v["n"] <= v["stages"]["assigned"] == sum(v["workers"].values())
    return r


def check_hold():
    a = load("other", "other")
    baseline = parent["load"]("other", 500)
    assert a["report"] == baseline["report"]
    assert parent["failed"](a) == parent["failed"](baseline)
    assert a["report"]["offset"] == {"refused": True}
    assert all(t["label"] != "atomic matched offset" for t in a["lifecycle"])
    return a


def check(name, kind, size, extra, alt, shared):
    r = load(name, kind)
    obs = r["report"]
    z = obs["offset"]
    restart = kind == "restart"
    rows = r["lifecycle"]
    successful = [w for w in rows if w["err"] is None]
    labels = Counter(w["label"] for w in successful)
    assert labels["same page cash release"] == (1 if restart else 3)
    assert (
        labels["unrelated BTC remains active"]
        == labels["pay old flat award through G2"]
        == 1
    )
    assert labels["atomic matched offset"] == 1
    (a,) = [w for w in successful if w["label"] == "atomic matched offset"]
    assert labels["renew BTC before cross fill"] == int(size >= 10000)
    b = replay(size, extra, shared, labels["same page cash release"])
    parent["event"](r, b)
    failures = parent["failed"](parent["load"]("direct", size))
    n = 3 * size // 4
    m = size - n
    assert len(obs["shards"]) == size
    assert int(obs["partial"]) == b["drawn"] == m
    assert int(obs["insurance"]) - m == b["insurer_left"]
    assert int(obs["principal"]) == 16 * n - 8 - m
    assert int(obs["loss"]) == 3 * n
    assert list(map(int, obs["group"])) == [n, n + 1, (b["deficit"] - 3 * n) * U]
    assert b["owners"] == m + 1 - int(shared)
    predecessor = parent["load"]("direct", size)
    assert int(obs["vault"]) == int(predecessor["report"]["vault"]) + extra
    if not extra:
        assert r["commit_event_base64"] == predecessor["commit_event_base64"]
    for tag in ("first", "second"):
        assert obs[tag] == predecessor["report"][tag]
    for tag in ("before", "after", "moved"):
        expected = control["cells"](obs["shards"], tag)
        for k in range(1, extra + 1):
            cell = expected[int(obs["shards"][k])]
            cell[3] -= 1
            cell[4] += 1
            cell[5] += 1
        assert [list(map(int, c)) for c in obs[tag]] == expected
    if kind == "root":
        failed = check_hold()["report"]
        assert all(obs[k] == failed[k] for k in failed if k != "offset")
    if restart:
        assert z["width"] == 10 and labels["review batch"] == 49
        assert labels["review first"] == labels["restart at committed cursor"] == 1
        for tag, code in [
            ("reject unordered owners", 6027),
            ("reject replay of review", 6023),
            ("review after cash release", 6023),
            ("retry stale page", 6023),
            ("restart with zero cursor", 6023),
        ]:
            failures[tag, 0, code] += 1
    else:
        assert z["reviewMs"] == 0 and not any("review" in label for label in labels)
        changes = z["changes"]
        assert [int(x["free"]) for x in changes] == [0, 1, 2]
        assert [int(x["cash"]) for x in changes] == [
            int(changes[0]["cash"]) - i for i in range(3)
        ]
        assert len({x["source"] for x in changes}) == 1
        assert all(int(x["to"]) == int(x["from"]) + 1 for x in changes)
        assert all(x["to"] == y["from"] for x, y in zip(changes, changes[1:]))
        cover = z["covered"]
        assert [sum(v for k, v in side) for side in (cover[:2], cover[2:])] == [
            n - extra,
            m - int(alt),
        ]
        assert sum(k for k, v in cover) == size + 1
        assert all(k >= v for k, v in cover)
        if kind != "direct":
            assert z["trial"] == kind and int(z["added"]) == extra
            assert z["exceptions"] == extra + int(alt)
            hints = [0] * 4
            for k in range(1, extra + 1):
                hints[int(obs["shards"][k])] += 1
            if alt:
                hints[2 + int(obs["shards"][-1])] += 1
            assert z["hints"] == hints
            assert z["tail"] == 3 * extra + 4 * int(alt) + int(shared)
            assert a["keys"] == 41 + z["tail"] and a["writes"] == 20
            assert a["bytes"] == 1638 + 33 * z["tail"]
            assert int(z["lite"]["cu"]) == a["cu"]
            assert z["lite"]["accounts"] == 36 + z["tail"] - int(alt and not shared)
            assert z["lite"]["rollback"] == 6034 and z["lite"]["changed"] == 15
            if z["exceptions"]:
                for tag, code in [
                    ("omit exact tail", 6027),
                    ("repeat exact witness", 6008),
                    ("substitute certified long", 6027),
                ]:
                    failures[tag, 0, code] += 1
            if kind == "pair":
                assert replay(size, extra, True, 0, 45) == {"carry": 1}
                failures["hold indivisible owner carry", 0, 6012] += 1
            if kind == "many":
                failures["over exact capacity", 0, 6011] += 1
    assert parent["failed"](r) == failures
    assert {k: w["n"] for k, w in r["waves"].items()} == dict(
        fund=size, long=n, short=m, resolve=size - 1, redeem=m - 1
    )
    for key, reference in dict(
        lots="matched",
        paid="collected",
        award="single",
        big="large",
        lock="lock",
        dust="dust",
        prior="first_generation",
        remainingWallet="remaining_cash",
        full="small_payment",
        unlocked="big_payment",
        released="total_payment",
        residual="small_residual",
    ).items():
        assert int(z[key]) == b[reference], key
    assert list(map(int, z["terms"])) == [
        55 * U,
        0,
        b["gross"] * U,
        b["collected"] * U - b["dust"],
        33 * m * U,
        m * b["single"],
    ]
    assert b["cut"] == b["deficit"] * U + b["dust"]

    def cost(tag, *also):
        return r["waves"][tag]["total_cu"] + sum(
            w["cu"] for w in successful if w["label"] in also
        )

    return dict(
        trial=kind,
        size=size,
        extra=extra,
        exceptions=extra + int(alt),
        review_ms=z["reviewMs"],
        cu=a["cu"],
        ms=round(a["confirmed_ms"]),
        keys=a["keys"],
        writes=a["writes"],
        bytes=a["bytes"],
        simulated_loaded=a["simulated_loaded_bytes"],
        lite=z.get("lite"),
        review_cu=sum(
            w["cu"]
            for w in successful
            if w["label"]
            in ("review batch", "review first", "restart at committed cursor")
        ),
        openings=cost("long") + cost("short"),
        post=cost("resolve", "first older short")
        + cost("redeem", "pay protected and new", "large partial award"),
        burst=sum(w["n"] for w in r["waves"].values()),
        refusals=sum(failures.values()),
        financial=b,
    )


if __name__ == "__main__":
    check_hold()
    print(json.dumps([check(*c) for c in CASES], indent=2, sort_keys=True))
