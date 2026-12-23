"""Reconcile signed receipts against an independent eager ledger and release control."""

from base64 import b64decode
from collections import Counter
import json
from pathlib import Path
import runpy
import subprocess

from reference import U, run

HERE = Path(__file__).resolve().parent
OUT = HERE / "evidence"
cells = runpy.run_path(str(HERE.parent / "gpr7/verify.py"))["cells"]
PINS = {
    "clearing": "e12be017172cc59fd2dfc314771ee34fe58778d4c19f7b29fec3c5bf94a35784",
    "maker-a": "3bfcaee865bd2348ca83f340332407fcd440731adb78942f02b83f9f383ddcaf",
    "maker-b": "d353c37e25bf03bf6d1b2c0d6d3a9da6e91d955e361142409a0888fc7a1dcb50",
    "timed-oracle": "d321bd4da1dfa3f8aa0ab0cd83415d541fa070ac6e693bf9b52f9567509d2423",
}
VALIDATOR = "58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e"


def verify(b):
    size = b["grouped"]
    raw = json.loads((OUT / f"offset-{size}.json").read_text())
    assert raw["programs"] == PINS and raw["validator_sha256"] == VALIDATOR
    r = raw["report"]
    n = size * 3 // 4
    m = size - n
    assert len(r["shards"]) == size
    assert int(r["partial"]) == b["drawn"]
    assert int(r["insurance"]) - int(r["partial"]) == b["insurer_left"]
    assert int(r["principal"]) == 16 * n - 8 - m and int(r["loss"]) == 3 * n
    assert list(map(int, r["group"])) == [n, n + 1, (b["deficit"] - 3 * n) * U]
    for stage in ("before", "after", "moved"):
        assert [list(map(int, x)) for x in r[stage]] == cells(r["shards"], stage)
    for name, extra in (("first", 3), ("second", 0)):
        prior = b["first_generation"] + extra
        assert list(map(int, r[name])) == [
            88,
            0,
            (2 * n + 1) * 32,
            (2 * n + 1) * 24,
            4 * prior // 3,
            prior,
        ]
    if size == 1500:
        scarce = json.loads((HERE.parent / "gpr8/evidence/scarce.json").read_text())["report"]
        for field in (
            "first",
            "second",
            "principal",
            "moved",
            "before",
            "after",
            "partial",
            "group",
            "loss",
            "shards",
            "vault",
            "insurance",
        ):
            assert r[field] == scarce[field], field
    event = b64decode(raw["commit_event_base64"], validate=True)
    assert len(event) == 164 and event[:8].hex() == "9fabdaba4360a81b"
    assert int.from_bytes(event[8:12], "little") == 14
    assert int.from_bytes(event[-8:], "little") > 0
    fields = [int.from_bytes(event[i : i + 16], "little", signed=True) for i in range(12, 156, 16)]
    assert fields == [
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
    observed = r["offset"]
    for key, ref in dict(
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
        assert int(observed[key]) == b[ref], key
    assert list(map(int, observed["terms"])) == [
        55 * U,
        0,
        b["gross"] * U,
        b["collected"] * U - b["dust"],
        33 * m * U,
        m * b["single"],
    ]
    assert b["cut"] == b["deficit"] * U + b["dust"]
    assert int(observed["large"]) == 2 * n + 2 - m
    assert b["affected"] == m + 1
    assert {k: v["n"] for k, v in raw["waves"].items()} == dict(
        fund=size, long=n, short=m, resolve=size - 1, redeem=m - 1
    )
    rows = raw["lifecycle"]
    assert len({z["signature"] for z in rows}) == len(rows)
    failed = Counter(
        (z["label"], i, err["Custom"])
        for z in rows
        if z["err"]
        for i, err in [z["err"]["InstructionError"]]
    )
    expected = [
        ("eligible claim blocked", 0, 6020),
        ("wallet needs current BTC", 0, 6027),
        ("one missing gain cell", 0, 6022),
        ("rollback mixed seal", 1, 6009),
        ("stale debit refuses trading", 0, 6023),
        ("mixed projection rollback", 2, 6023),
        ("missing long shard", 0, 6022),
        ("reject unordered owners", 0, 6027),
        ("reject replay of review", 0, 6023),
        ("reject stale close", 0, 6023),
        ("receiver recovered", 0, 6033),
        ("require all counters", 0, 6013),
        ("require complete wallet", 0, 6027),
        ("require survivor page", 0, 6022),
        ("rollback repeated seal", 1, 6034),
        ("reject second offset", 0, 6034),
        ("rollback duplicate materialization", 1, 6023),
        ("reject repeat materialization", 0, 6023),
        ("owner required", 0, 6001),
        ("no rounding up", 0, 6012),
        ("no repeat payout", 0, 6012),
        ("protect remaining lot", 0, 6012),
    ]
    if size >= 1500:
        expected.append(("reject stale lane revision", 0, 6023))
    assert failed == Counter(expected), (failed - Counter(expected), Counter(expected) - failed)
    ok = [z for z in rows if not z["err"]]
    ordered = [
        "seal both sides and wallet",
        "receiver deficit G2",
        "pay old flat award through G2",
        "review first",
        "atomic matched offset",
        "first older short",
        "pay protected and new",
        "large partial award",
    ]
    assert [z["label"] for z in ok if z["label"] in ordered] == ordered
    review = [z for z in ok if z["label"] in ("review first", "review batch")]
    assert len(review) * int(observed["width"]) == size
    commit = next(z for z in ok if z["label"] == "atomic matched offset")

    def cost(wave, *names):
        return raw["waves"][wave]["total_cu"] + sum(z["cu"] for z in ok if z["label"] in names)

    print(
        size,
        "rows",
        len(rows),
        "lifecycle",
        len(expected),
        "refused",
        sum(w["n"] for w in raw["waves"].values()),
        "burst",
    )
    print(
        "CU",
        dict(
            scan=sum(z["cu"] for z in review),
            atomic=commit["cu"],
            catchup=cost("resolve", "first older short"),
            claim=cost("redeem", "pay protected and new", "large partial award"),
        ),
    )


if __name__ == "__main__":
    data = run()
    assert json.loads((OUT / "reference.json").read_text()) == data
    control = subprocess.check_output(
        [HERE.parents[1] / "target/controls/debug/gpr10-control"], text=True
    )
    for b, row in zip(data["books"], control.splitlines(), strict=True):
        size = b["grouped"]
        assert list(map(int, row.split())) == [
            size,
            0,
            size // 4,
            10 * (size // 4),
            b["single"],
            b["large"],
            b["lock"],
            b["dust"],
        ]
        verify(b)
