"""Verify the signed evidence locally and publish only the economic projection."""

import json
import sys
from pathlib import Path
from oracle import U, anchors, digest, write


def verify_events(events):
    assert len(events) == 28
    by = {e["label"]: e for e in events}
    assert len(by) == 28
    result = {}
    for side in ("P", "G"):
        for case in ("cross", "second", "buffer"):
            prefix = f"journal {side} {case} "
            steps = [e for e in events if e["label"].startswith(prefix)]
            previous = None
            for event in steps:
                if event["error"] is not None:
                    assert event["digest"] == previous
                previous = event["digest"]
            event = by[prefix + "commit"]
            if side == "G":
                assert event["header"][2] == 1
                assert (
                    event["physical"]
                    != by[prefix.replace(" G ", " P ") + "commit"]["physical"]
                )
            else:
                assert event["header"][2] == 0

            def check(e, qty, price, index, cash, lock, flat):
                rows = [
                    [q, q * price, q * index, c * U, h, v, 0, 0]
                    for q, c, h, v in zip(qty, cash, lock, flat, strict=True)
                ]
                assert sum(qty) == 0
                assert rows == [list(map(int, r)) for r in e["effective"]]
                other = by[e["label"].replace(" G ", " P ")]
                assert (
                    e["totals"] == other["totals"]
                    and e["effective"] == other["effective"]
                )
                result[e["label"]] = e

            if case == "second":
                a = anchors()[5]
                b, d = a["first"]
                assert list(map(int, event["totals"][:3])) == [55 * U, 45 * U, 0]
                check(
                    event,
                    [0, 0, -1, 1, 0, 0, 0],
                    67 * U,
                    0,
                    [0, 16, 10, 8, 0, 0, 0],
                    [0, 0, d, 0, 0, 0, 0],
                    [0, b, 0, 0, 0, 0, 0],
                )
                after = by[prefix + "overlap"]
                assert list(map(int, after["totals"][:3])) == [36 * U, 34 * U, 1]
                t, r, y = a["awards"]
                funding = 115 * U // 10000
                check(
                    after,
                    [-1, 0, -1, 0, 1, 0, 1],
                    79 * U + funding,
                    funding,
                    [6, 16, 0, 8, 20, 0, 20],
                    [0, 0, a["remaining"], 0, t, 0, y],
                    [0, b, 0, r, 0, 0, 0],
                )
                if side == "G":
                    assert (
                        after["header"][2] == 2
                        and after["physical"] == event["physical"]
                    )
            else:
                funded = case == "buffer"
                cents = [
                    4000,
                    3000,
                    0,
                    1645 if funded else 1345,
                    45 if funded else -255,
                    100 if funded else 0,
                    0 if funded else -2900,
                    0 if funded else 100,
                    45 if funded else 100,
                ]
                assert [c * U // 100 for c in cents] == list(map(int, event["totals"]))
                check(
                    event,
                    [0, 0, 1, -1],
                    80 * U,
                    0,
                    [0, 30, 33 if funded else 30, 40],
                    [0, 0, 15 * U, 0],
                    [0, 15 * U, 0, 0],
                )
            if side == "G":
                applied = by[prefix + "apply"]
                assert applied["header"][2] == 0
                final = by[
                    prefix.replace(" G ", " P ")
                    + ("overlap" if case == "second" else "commit")
                ]
                assert applied["physical"] == final["physical"]
    return result


def verify_control(history):
    assert [r["label"] for r in history] == ["shock", "hold", "paired", "after-refusal"]
    for i, row in enumerate(history):
        paired = i >= 2
        btc, eth = row["inputs"]
        assert [
            (
                m["id"],
                int(m["price"]),
                int(m["index"]),
                m["hold"],
                m["maintenance"],
                m["initial"],
                int(m["pool"]),
            )
            for m in [btc, eth]
        ] == [
            (10, 71000000, 0, 0, 500, 1000, 0),
            (11, 80000000, 0, int(i > 0), 500, 1000, int(paired) * 10 * U),
        ]
        assert row["receiver"] == dict(
            market=10,
            maxAbsBase="1",
            reservedBase="0",
            stressAtoms="1",
            exitAfter="0",
            active=1,
            cash="30",
            q="0",
        )
        assert [
            (
                r["market"],
                int(r["q"]),
                int(r["basis"]),
                int(r["cash"]),
                int(r["trading"]),
            )
            for r in row["rows"]
        ] == [
            (11, 0, 0, 0, 0) if paired else (11, 1, 100 * U, 10, 0),
            (11, 0, 0, 30, 10 * U) if paired else (11, -1, -100 * U, 30, 0),
            (11, -1, -60 * U, 60, 0),
            (10, -1, -100 * U, 30, 0),
            (10, 0, 0, 600, 0),
            (11, 0, 0, 600, 0),
        ]
        assert [int(r["basis"]) for r in row["legs"]] == [100 * U, 60 * U]
        assert all(
            int(r["q"]) == 1
            and int(r["reservations"]) == r["openOrders"] == int(r["trading"]) == 0
            for r in row["legs"]
        )
        assert all(
            int(r["funding"]) == int(r["checkpoint"]) == 0
            for r in row["legs"] + row["rows"]
        )
        assert (
            int(row["cash"]) == 30
            and int(row["equity"]) == 21 * U
            and int(row["mm"]) == 755 * U // 100
        )
        assert (
            int(row["active"]) + int(row["settled"]) + 7
            == int(row["vault"])
            == int(history[0]["vault"])
        )
        assert (
            int(row["settled"]) == 10 * paired
            and int(row["active"]) == int(history[0]["active"]) - 10 * paired
        )
    assert dict(history[-1], label="paired") == history[-2]


def extract(name):
    root = Path(".local") / name
    f = root / "fills"
    data = json.loads((f / "cross17.json").read_text())
    chain = data["chain"]
    assert chain["schema"] == 7 and data["projection"] == [30, 71, 10, 1]
    verify_control(data["history"])
    events = verify_events(data["experiments"])
    last = chain["start"]
    slots = {}
    blocks = (f / "blocks.jsonl").read_text().splitlines()
    assert len(blocks) == chain["blocks"]
    for block in map(json.loads, blocks):
        assert (
            block["parentSlot"] == last["slot"]
            and block["previousBlockhash"] == last["blockhash"]
        )
        last = block
        for signature in block["signatures"]:
            slots[signature] = block["slot"]
    checks = data["checks"]
    assert len({r["signature"] for r in checks}) == len(checks) == 131
    projected = []
    for i, r in enumerate(checks):
        tx = json.loads((f / f"transaction-{i}.json").read_text())
        wire = json.loads((f / f"wire-{i}.json").read_text())
        assert r["version"] == 1 and r["wsErrorMatchesFinalized"] and r["bytes"] <= 4096
        assert tx["transaction"]["signatures"][0] == wire["signature"] == r["signature"]
        assert slots[r["signature"]] == tx["slot"]
        assert tx["meta"]["err"] == r["error"] == r["simulationError"]
        assert (
            tx["meta"]["computeUnitsConsumed"]
            == r["computeUnits"]
            <= r["computeUnitLimit"]
        )
        label = r["label"].removeprefix("portfolio individual ")
        code = r["error"]["InstructionError"][1]["Custom"] if r["error"] else None
        if i < 103:
            assert code == {5: 6011, 102: 6039}.get(i)
        else:
            e = data["experiments"][i - 103]
            assert (
                e["label"] == label
                and e["svmCU"] == r["computeUnits"]
                and e["error"] == code
            )
        projected.append(
            [label, tx["slot"], r["computeUnits"], r["bytes"], tx["meta"]["fee"], code]
        )
    hashes = {
        k: digest(root / (k + ".so"))
        for k in ["clearing", "maker-a", "maker-b", "timed-oracle", "journal"]
    }
    assert hashes["journal"] == digest(Path("target/gpr17/gpr17_bank.so"))
    return dict(
        artifacts=hashes,
        genesis=chain["genesis"],
        blocks=len(blocks),
        raw=digest(f / "cross17.json"),
        finalized=digest(f / "blocks.jsonl"),
        control=data["history"],
        events=events,
        actions=projected,
        refused=sum(r[-1] is not None for r in projected),
        journal_actions=28,
        profile=(root / "validator-version.txt").read_text().strip(),
    )


def compare(runs):
    assert len({r["genesis"] for r in runs}) == len(runs)
    for r in runs:
        for k in ["profile", "control", "events", "artifacts", "refused"]:
            assert r[k] == runs[0][k]
        assert [x[:1] + x[2:] for x in r["actions"]] == [
            x[:1] + x[2:] for x in runs[0]["actions"]
        ]
        for arm in ["P", "G"]:
            assert (
                int(r["events"]["journal " + arm + " cross commit"]["totals"][7]) == U
            )
    return dict(
        common={
            k: runs[0][k]
            for k in [
                "profile",
                "control",
                "events",
                "artifacts",
                "refused",
                "journal_actions",
            ]
        },
        columns=["label", "CU", "wire_bytes", "payer_fee_lamports", "error"],
        actions=[x[:1] + x[2:] for x in runs[0]["actions"]],
        banks=[
            dict(
                {k: r[k] for k in ["genesis", "blocks", "raw", "finalized"]},
                slots=[x[1] for x in r["actions"]],
            )
            for r in runs
        ],
    )


if __name__ == "__main__":
    out = compare([extract(x) for x in sys.argv[2:]])
    write(Path(sys.argv[1]), out)
    print(len(out["banks"]), len(out["actions"]), out["common"]["refused"])
