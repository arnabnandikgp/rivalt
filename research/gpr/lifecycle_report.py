"""Measure the complete signed qualification trace, including refusals and setup traffic."""

from hashlib import sha256
from pathlib import Path
import json
import sys


def trial(path, successful):
    rows = []
    for src in sorted(
        (path / "fills").glob("wire-*.json"), key=lambda f: int(f.stem.split("-")[1])
    ):
        wire = json.loads(src.read_text())
        tx = json.loads(
            src.with_name(src.name.replace("wire-", "transaction-")).read_text()
        )
        assert tx["transaction"]["signatures"][0] == wire["signature"]
        rows.append(
            dict(
                label=wire["label"].removeprefix("portfolio GPR "),
                slot=tx["slot"],
                second=tx["blockTime"],
                refused=tx["meta"]["err"] is not None,
                cu=tx["meta"]["computeUnitsConsumed"],
            )
        )

    def one(label):
        hits = [
            i for i, r in enumerate(rows) if r["label"] == label and not r["refused"]
        ]
        assert len(hits) == 1, label
        return hits[0]

    first = one("authenticate mark 150")
    gate = one("verify deficit and collect 80")
    closure = max(
        i
        for i, r in enumerate(rows[:gate])
        if r["label"].startswith("close long at ") and not r["refused"]
    )
    stages = {
        "negative_equity_at_authenticated_mark": first,
        "last_voluntary_close": closure,
        "verified_default_and_collection": gate,
        "guardian_recovery": one("guardian opens explicit recovery"),
    }
    if successful:
        stages.update(
            seal=one("seal and reopen"),
            fresh_fill=one("fresh same-market fill with old reserve outstanding"),
            last_historical_payment=one("redeem final old award"),
        )

    def costs(end):
        selected = rows[gate : end + 1]
        return dict(
            attempted=len(selected),
            committed=sum(not r["refused"] for r in selected),
            refused=sum(r["refused"] for r in selected),
            total_cu=sum(r["cu"] for r in selected),
            committed_cu=sum(r["cu"] for r in selected if not r["refused"]),
        )

    measurements = {
        key: {
            "slots_from_default": rows[i]["slot"] - rows[gate]["slot"],
            "local_block_seconds_from_default": rows[i]["second"]
            - rows[gate]["second"],
        }
        for key, i in stages.items()
    }
    replay = json.loads((path / "fills/gpr-replay.json").read_text())
    if successful:
        assert (
            replay["postgresPostings"] == 4
            and replay["redeemed"] == 80
            and replay["remaining"] == 0
        )
    else:
        assert not any(
            r["label"] == "seal and reopen" and not r["refused"] for r in rows
        )
        assert replay["postgresPostings"] == 0
    return {
        "clearing_sha256": sha256((path / "clearing.so").read_bytes()).hexdigest(),
        "historical_payments_replayed": replay["postgresPostings"],
        "stages": measurements,
        "default_through_first_new_fill": costs(stages["fresh_fill"])
        if successful
        else None,
        "default_through_last_payment": costs(stages["last_historical_payment"])
        if successful
        else None,
        "default_through_end_of_fixture": costs(len(rows) - 1),
    }


if __name__ == "__main__":
    five, eight, fractional = map(Path, sys.argv[1:])
    print(
        json.dumps(
            {
                "clock": "Local Surfpool blockTime in whole seconds and slots. Includes ALT and page setup, negative controls, provisional budgets, audits between transactions and unrelated test actions. These intervals are qualification traces, not uninterrupted service benchmarks.",
                "five": trial(five, True),
                "eight": trial(eight, True),
                "fractional_refused": trial(fractional, False),
            },
            indent=2,
        )
    )
