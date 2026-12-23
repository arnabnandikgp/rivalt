"""Compare real signed outcomes, not the presence of a benchmark log."""

from base64 import b64decode
from collections import Counter
from functools import lru_cache
from hashlib import sha256
import json
from pathlib import Path
import runpy
import sys

import index
import progress
import epochs

HERE = Path(__file__).resolve().parent
OUT = HERE / "evidence"
OLD = HERE.parent / "gpr10"
sys.path.insert(0, str(OLD))
from reference import U, crash  # noqa: E402

control = runpy.run_path(str(OLD / "compare.py"))
book = lru_cache(None)(crash)
ELF = dict(
    direct="9610189fc03f98370f9f1a902e6b6d5c3b0ee474bcda839248af96ffaa7e1bea",
    fused="bcdb10da89b03f6ed265c36705116c48ae49486d8c6634918eb7e43444cd7bdd",
)
ELF["other"] = ELF["direct"]
ELF["control"] = control["PINS"]["clearing"]


def load(kind, n):
    r = json.loads((OUT / f"{kind}-{n}.json").read_text())
    assert r["programs"] == dict(control["PINS"], clearing=ELF[kind])
    assert r["validator_sha256"] == control["VALIDATOR"]
    rows = r["lifecycle"]
    assert len(rows) == len(set(t["signature"] for t in rows))
    for t in r["waves"].values():
        assert t["n"] <= t["stages"]["assigned"] == sum(t["workers"].values())
    return r


def failed(r):
    return Counter(
        (t["label"], idx, e["Custom"])
        for t in r["lifecycle"]
        if t["err"]
        for idx, e in [t["err"]["InstructionError"]]
    )


def event(r, b):
    wire = b64decode(r["commit_event_base64"], validate=True)
    assert len(wire) == 164 and wire[:8] == sha256(b"event:MatchedAtMark").digest()[:8]
    assert int.from_bytes(wire[8:12], "little") == 14 and int.from_bytes(wire[-8:], "little") > 0
    assert [
        int.from_bytes(wire[i : i + 16], "little", signed=True) for i in range(12, 156, 16)
    ] == [
        b["matched"],
        55 * U,
        b["first_generation"] * U,
        b["gross"] * U,
        b["collected"] * U,
        b["deficit"] * U,
        b["cut"],
        b["dust"],
        b["lock"],
    ]


def verify(kind, size):
    r = load(kind, size)
    b = book(size)
    event(r, b)
    rows = r["lifecycle"]
    good = [x for x in rows if x["err"] is None]
    obs = r["report"]
    z = obs["offset"]
    assert len(obs["shards"]) == size
    for tag in ("before", "after", "moved"):
        assert [list(map(int, x)) for x in obs[tag]] == control["cells"](obs["shards"], tag)
    assert int(obs["partial"]) == b["drawn"]
    assert int(obs["insurance"]) - int(obs["partial"]) == b["insurer_left"]
    assert int(z["reviewMs"]) == 0 and not any("review" in t["label"] for t in rows)
    assert len(z["changes"]) == 3
    assert [int(x["free"]) for x in z["changes"]] == [0, 1, 2]
    assert [int(x["cash"]) for x in z["changes"]] == [
        int(z["changes"][0]["cash"]) - i for i in range(3)
    ]
    assert all(int(x["to"]) == int(x["from"]) + 1 for x in z["changes"])
    assert len({x["source"] for x in z["changes"]}) == 1
    assert all(x["to"] == y["from"] for x, y in zip(z["changes"], z["changes"][1:]))
    assert [
        x["label"]
        for x in good
        if x["label"] in ("same page cash release", "atomic matched offset")
    ] == ["same page cash release"] * 3 + ["atomic matched offset"]
    n = size * 3 // 4
    m = size // 4
    cells = z["covered"]
    assert sum(v for k, v in cells[:2]) == n and sum(v for k, v in cells[2:]) == m
    assert sum(k for k, v in cells) == size + 1 and all(k >= v for k, v in cells)
    for field, key in dict(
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
        assert int(z[field]) == b[key], field
    assert list(map(int, z["terms"])) == [
        55 * U,
        0,
        b["gross"] * U,
        b["collected"] * U - b["dust"],
        33 * m * U,
        m * b["single"],
    ]
    assert {k: w["n"] for k, w in r["waves"].items()} == dict(
        fund=size, long=n, short=m, resolve=size - 1, redeem=m - 1
    )
    predecessor = json.loads((OLD / "evidence" / f"offset-{min(5000, size)}.json").read_text())
    refusals = failed(predecessor)
    del refusals["reject unordered owners", 0, 6027]
    del refusals["reject replay of review", 0, 6023]
    assert failed(r) == refusals
    if size <= 5000:
        assert predecessor["commit_event_base64"] == r["commit_event_base64"]
        for tag in ("first", "second", "group", "shards", "vault", "partial", "insurance"):
            assert obs[tag] == predecessor["report"][tag]
        for name in ("long", "short", "resolve", "redeem"):
            for k in ("writable", "keys", "bytes", "common"):
                assert r["waves"][name][k] == predecessor["waves"][name][k], (name, k)
    (a,) = [x for x in good if x["label"] == "atomic matched offset"]

    def cost(tag, *labels):
        return r["waves"][tag]["total_cu"] + sum(x["cu"] for x in good if x["label"] in labels)

    return dict(
        kind=kind,
        positions=size,
        matched=b["matched"],
        gap=b["deficit"],
        protected=b["first_generation"],
        paid=b["total_payment"],
        dust=b["dust"],
        cu=a["cu"],
        ms=round(a["confirmed_ms"]),
        keys=a["keys"],
        writes=a["writes"],
        bytes=a["bytes"],
        loaded_sim=a["simulated_loaded_bytes"],
        members=cost("resolve", "first older short"),
        payments=cost("redeem", "pay protected and new", "large partial award"),
        long=r["waves"]["long"]["cu"]["median"],
        short=r["waves"]["short"]["cu"]["median"],
        failure_checks=sum(failed(r).values()),
        burst=sum(x["n"] for x in r["waves"].values()),
    )


def cases():
    ctrl = load("control", 500)
    assert ctrl["report"]["offset"]["stoppedAt"] == 10
    for tag in ("review after cash release", "retry stale page", "restart with zero cursor"):
        assert failed(ctrl)[tag, 0, 6023] == 1
    assert any(x["label"] == "same page cash release" and not x["err"] for x in ctrl["lifecycle"])
    other = load("other", 500)
    assert failed(other)["uncovered owner stays pending", 0, 6027] == 1 and other["report"][
        "offset"
    ] == {"refused": True}
    for r in (ctrl, other):
        assert all(x["label"] != "atomic matched offset" for x in r["lifecycle"])
    for model in (progress, index, epochs):
        assert model.run() == json.loads((OUT / (model.__name__ + ".json")).read_text())
    return [verify("direct", n) for n in progress.SIZES] + [verify("fused", 500)]


if __name__ == "__main__":
    print(json.dumps(cases(), indent=2))
