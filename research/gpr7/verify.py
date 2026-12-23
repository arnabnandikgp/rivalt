"""Check signed summaries against an independent eager per-source reconstruction."""

import json
from pathlib import Path

from book import expected
import market
import bounds
import review
import overlap

HERE = Path(__file__).resolve().parent
PINS = {
    "release": "aa6b6ed07c6f6d8275d78cd6062fd20d4957189310c691831aca70b0eedf5dae",
    "previous": "a91b5d4e84fc873e3d9cbe2c484e9679003e0987b742d6aa99fbdb18b9dbae9a",
    "mixed": "e32cc6f0903d092b13909ffe28a2857b6458f4a89131fa9b3a37d6c1a2e26248",
}


def load(name):
    return json.loads((HERE / "evidence" / (name + ".json")).read_text())


def cells(owners, stage):
    split = len(owners) * 3 // 4
    assert set(owners) == {"0", "1"}
    out = [[0, 1 if stage == "before" else 2, 0, 0, 0, 0] for _ in range(4)]
    for i, shard in enumerate(owners):
        long = i < split
        first = stage == "moved" and i == 0
        cash = 55 if stage == "before" and long else 23 - int(first)
        q = 2 if first else 1 if long else -1
        price = 120 if stage == "before" else 88
        award = 24 if not long and stage != "before" else 0
        row = out[int(shard) + (0 if long else 2)]
        row[0] += 1
        row[2] += q
        row[3] += q * price - cash - award
        row[4] += cash
        row[5] += cash
    return out


def check(name):
    raw = load(name)
    r = raw["report"]
    count = 1500 if name == "wide" else 500
    mode = "mixed" if name == "wide" else name
    assert r["mode"] == mode and len(r["shards"]) == count
    assert raw["programs"]["clearing"] == PINS[mode]
    e = expected(count)
    for k in ["n", "m", "fee", "insurance", "principal"]:
        assert int(r[k]) == e[k]
    assert int(r["partial"]) == e["draw"]
    n = e["n"]
    waves = {"fund": count, "long": n, "short": count - n}
    errors = {"eligible claim blocked": (0, 6020)}
    stages = ["before"]
    steps = raw["lifecycle"]

    def ok(label):
        matches = [v for v in steps if v["label"] == label and v["err"] is None]
        assert len(matches) == 1, label
        return matches[0]

    ok("verified default")
    ok("unrelated BTC remains active")
    if mode == "release":
        errors["insurance insufficient"] = (0, 6037)
    elif mode == "previous":
        errors["GPR6 refuses mixed review"] = (0, 6013)
    else:
        if name == "wide":
            ok("healthy lane releases during default")
            ok("restore committed capital during default")
            errors["reject stale lane revision"] = (0, 6023)
        errors.update(
            {
                "wallet needs current BTC": (0, 6027),
                "one missing gain cell": (0, 6022),
                "rollback mixed seal": (1, 6009),
                "stale debit refuses trading": (0, 6023),
                "mixed projection rollback": (2, 6023),
                "refuse duplicate winner": (0, 6023),
            }
        )
        waves["convert"] = count - 2
        stages += ["after", "moved"]
        assert int(r["cross"]) == e["cross"] and int(r["owed"]) == e["maker"]
        assert int(r["loss"]) == 3 * n and int(r["remaining"]) == e["locked"]
        for k, left in [("first", e["locked"] + e["flat"]), ("second", e["locked"]), ("final", 0)]:
            assert list(map(int, r[k])) == [88, 0, e["face"], e["reserve"], left * 4 // 3, left]
        seal = ok("seal both sides and wallet")
        assert (seal["keys"], seal["writes"], seal["bytes"]) == (43, 25, 1588)
        steps_in_order = [
            "one debit projection",
            "fresh trade after projection",
            "maker closes at cutoff",
            "release maker award",
            "receiver deficit G2",
            "pay old flat award through G2",
            "project winner through G2",
        ]
        indices = [steps.index(seal)] + [steps.index(ok(label)) for label in steps_in_order]
        assert indices == sorted(indices)
        cu = raw["waves"]["convert"]["total_cu"] + sum(
            ok(k)["cu"] for k in (steps_in_order[0], steps_in_order[-1])
        )
        print(
            count,
            "members, transfer CU",
            seal["cu"],
            "all delayed updates",
            cu,
            "gap / draw / award",
            e["debt"],
            e["draw"],
            e["reserve"],
        )
    for stage in stages:
        assert [list(map(int, v)) for v in r[stage]] == cells(r["shards"], stage)
    assert {k: v["n"] for k, v in raw["waves"].items()} == waves
    assert sum(x["n"] for x in raw["rounds"]) == sum(waves.values())
    for w in raw["waves"].values():
        assert sum(w["workers"].values()) == w["stages"]["assigned"]
        assert min(w["stages"][k] for k in ("admitted", "assigned", "worker")) >= w["n"]
        assert len(w["signature_digest"]) == 64 and w["total_cu"] > 0
    assert len({r["signature"] for r in steps}) == len(steps)
    assert all(v["cu"] > 0 and v["bytes"] > 0 and 0 < v["writes"] <= v["keys"] for v in steps)
    failed = [(v["label"], v["err"]["InstructionError"]) for v in steps if v["err"]]
    assert len(failed) == len(errors)
    assert {k: (i, e["Custom"]) for k, (i, e) in failed} == errors
    return raw


def run():
    assert __debug__, "verification requires assertions"
    release = check("release")
    for k in ("previous", "mixed", "wide"):
        v = check(k)
        assert v["validator_sha256"] == release["validator_sha256"]
        for program in ("maker-a", "maker-b", "timed-oracle"):
            assert v["programs"][program] == release["programs"][program]
        if k != "wide":
            for field in ("shards", "before", "fee", "insurance", "vault", "principal", "partial"):
                assert release["report"][field] == v["report"][field]
    assert review.run() == load("review")
    assert [overlap.event(n) for n in (500, 1500)] == load("overlap")
    assert market.matrix() == load("market")
    assert bounds.run() == load("bounds")
    print(
        "All four signed summaries, mixed books, changing wallet inputs and overlapping rights agree."
    )


if __name__ == "__main__":
    run()
