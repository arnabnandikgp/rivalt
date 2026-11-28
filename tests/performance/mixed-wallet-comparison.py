"""Audit identical wallet demand under two market clocks from finalized local receipts."""
import argparse
import hashlib
import json
import subprocess
from collections import Counter, defaultdict
from decimal import Decimal
from pathlib import Path

SCALE = 10**9
B58 = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
REPRICE = hashlib.sha256(b"global:reprice").digest()[:8]


def read(path):
    return json.loads(path.read_text())


def instruction_data(encoded):
    value = 0
    for digit in encoded:
        value = value * 58 + B58.index(digit)
    return bytes(len(encoded) - len(encoded.lstrip("1"))) + value.to_bytes((value.bit_length() + 7) // 8, "big")


def rates(amount, offered, filled, elapsed_ms):
    def ratio(divisor):
        return format(Decimal(amount) / Decimal(str(divisor)), ".2f") if divisor else None
    return {"perOffer": ratio(offered), "perFill": ratio(filled), "perSecond": ratio(elapsed_ms / 1000)}


def marked_claim(maker, market):
    position = maker["position"]
    lots = int(position["lots"])
    funding_delta = int(market["fundingIndexScaled"]) - int(position["fundingCheckpointScaled"])
    return int(position["virtualScaled"]) + lots * (int(market["referencePrice"]) * SCALE - funding_delta)


def report(directory):
    boundary = read(directory / "mixed-boundaries.json")
    scheduled = read(directory / "scheduled-offers.json")
    capture = read(directory / "contention-windows.json")
    window, = capture["windows"]
    replay = read(directory / "contention-replay.json")
    state = read(directory / "sql-wallet-contention-snapshot.json")["state"]
    assert replay["revision"] == scheduled["revision"] == capture["revision"]
    trace = scheduled["trace"]
    assert len(trace) == len(window["entries"])
    assert boundary["traceHash"] == scheduled["traceHash"]
    assert hashlib.sha256(json.dumps(trace, separators=(",", ":")).encode()).hexdigest() == boundary["traceHash"]
    receipts = {}
    fees_outside_window = Counter()
    window_signatures = {row["signature"] for row in boundary["finalizedOrder"]}
    preflight = {sample["preflight"]["signature"] for sample in window["refreshes"] if sample["preflight"]}
    for path in directory.glob("wire-*.json"):
        original = read(path)
        derivative = path.with_name(path.name.replace("wire-", "transaction-"))
        if not derivative.exists():
            assert original["signature"] in preflight
            continue
        tx = read(derivative)
        signature = tx["transaction"]["signatures"][0]
        assert original["signature"] == signature and signature not in receipts
        receipts[signature] = tx
        if signature not in window_signatures:
            scope = "resting order placement and cancellation" if original["label"].startswith("mixed wallet ") else "provisioning and qualification"
            fees_outside_window[scope] += int(tx["meta"]["fee"])
    opening, closing = boundary["opening"], boundary["closing"]
    makers = opening["makers"]
    books = [[int(market["referencePrice"])] * 4 for market in opening["markets"]]
    identities = {(row["market"], n % 4): row for n, row in enumerate(makers)}
    price_accounts = {row["price"]: identity for identity, row in identities.items()}
    half = int(boundary["halfSpread"])
    orders = {row["signature"]: row for row in window["entries"] if row["signature"]}
    reasons = Counter(row["unsigned"] for row in window["entries"] if row["unsigned"])
    effects = json.loads(subprocess.check_output(
        ["node", "--import", "tsx", str(Path(__file__).with_name("mixed-wallet-fill-events.ts")), str(directory)],
        text=True))
    last_index = {row["capital"]: int(opening["markets"][row["market"]]["fundingIndexScaled"]) for row in makers}
    funding_pnl = Counter()
    net_lots, net_quote, maker_volume = Counter(), Counter(), Counter()
    volume = fees = fills = 0
    fees_by_market = Counter()
    by_role, paid_by = defaultdict(Counter), Counter()
    payers_by_role = defaultdict(Counter)
    spreads = []
    execution_offsets = []
    landed_index = [int(market["referencePrice"]) for market in opening["markets"]]
    distinct_books = 0
    order = sorted(boundary["finalizedOrder"], key=lambda row: (row["slot"], row["index"]))
    assert len({(tx["slot"], tx["index"]) for tx in order}) == len(order)
    assert len({tx["signature"] for tx in order}) == len(order)
    path_updates = []
    for landed in order:
        sig, label = landed["signature"], landed["label"]
        tx = receipts[sig]
        assert tx["slot"] == landed["slot"]
        msg, meta = tx["transaction"]["message"], tx["meta"]
        keys = msg["accountKeys"]
        network_fee = int(meta["fee"])
        if sig in orders:
            role = "trader"
        elif label.startswith(("mixed independent maker", "mixed coordinated makers")):
            role = "maker updates"
        elif label == "refresh independent sources only":
            role = "synthetic oracle"
        elif label == "mixed funding publication":
            role = "funding publisher"
        else:
            assert label == "mixed closing funding checkpoints", label
            role = "closing checkpoint"
        assert network_fee == 5000 * msg["header"]["numRequiredSignatures"], "Unexpected local priority or base fee"
        if role == "closing checkpoint":
            assert meta["err"] is None
            fees_outside_window[role] += network_fee
            continue
        by_role[role]["transactions"] += 1
        by_role[role]["lamports"] += network_fee
        paid_by[keys[0]] += network_fee
        payers_by_role[role][keys[0]] += network_fee
        if meta["err"] is not None:
            by_role[role]["landedFailures"] += 1
            reasons[role + " " + json.dumps(meta["err"], sort_keys=True)] += 1
            continue
        if role == "maker updates":
            for ix in msg["instructions"]:
                data = instruction_data(ix["data"])
                if data[:8] == REPRICE:
                    market, instance = price_accounts[keys[ix["accounts"][2]]]
                    books[market][instance] = int.from_bytes(data[24:32], "little")
        if role == "synthetic oracle":
            path_updates.append([int.from_bytes(instruction_data(ix["data"])[41:49], "little", signed=True)
                                 for ix in msg["instructions"] if len(instruction_data(ix["data"])) == 69])
            sources = path_updates[-1]
            assert sources[0] == sources[2] and sources[4] == sources[5]
            assert sources[1] == sources[3] == 1_000_000
            landed_index = [sources[0] // 1_000_000, sources[4] // 100_000]
        if role != "trader":
            continue
        row = orders[sig]
        assert row["error"] is None and row["blockIndex"] == landed["index"]
        assert capture["roles"][keys[0]] == f"payer {row['wallet']}"
        assert all(row[key] == trace[row["id"]][key] for key in trace[row["id"]])
        market, side, quantity = row["market"], row["side"], int(row["lots"])
        effect = effects.pop(sig)
        assert all(effect[key] == row[key] for key in ("market", "side", "lots", "gross", "fee", "legs"))
        fill_index = int(effect["fundingIndexScaled"])
        anchors = books[market]
        bid, ask = max(anchors) - half, min(anchors) + half
        distinct_books += len(set(anchors)) > 1
        spreads.append(ask - bid)
        expected = quantity * (ask if side == 0 else bid)
        assert int(row["gross"]) == expected, (row["id"], books, row["gross"], expected)
        index_notional = quantity * landed_index[market]
        adverse_offset = (expected - index_notional) * (1 if side == 0 else -1)
        execution_offsets.append(Decimal(adverse_offset * 10000) / index_notional)
        assert int(row["fee"]) == (expected + 4999) // 5000
        tolerance = quantity * 20
        target = int(row["target"])
        max_fee = (target + tolerance + 4999) // 5000
        assert int(row["fee"]) <= max_fee
        if side == 0:
            assert expected + int(row["fee"]) <= target + tolerance + max_fee
        else:
            assert expected - int(row["fee"]) >= target - tolerance - max_fee
        assert sum(int(leg["lots"]) for leg in row["legs"]) == quantity
        for leg in row["legs"]:
            capital = identities[market, leg["instance"]]["capital"]
            lots, gross = int(leg["lots"]), int(leg["gross"])
            assert gross == lots * (anchors[leg["instance"]] + (half if side == 0 else -half))
            funding_pnl[capital] -= net_lots[capital] * (fill_index - last_index[capital])
            last_index[capital] = fill_index
            net_lots[capital] += -lots if side == 0 else lots
            net_quote[capital] += gross if side == 0 else -gross
            maker_volume[capital] += gross
        fees_by_market[market] += int(row["fee"])
        volume += expected
        fees += int(row["fee"])
        fills += 1
    assert not effects
    assert fills and len(path_updates) == 3 and all(len(values) == 6 for values in path_updates)
    assert len(orders) == by_role["trader"]["transactions"]
    assert len(trace) == fills + by_role["trader"]["landedFailures"] + sum(row["unsigned"] is not None for row in window["entries"])
    funding_preflight = Counter(json.dumps(item["preflight"]["error"], sort_keys=True)
                               for item in window["refreshes"] if item["preflight"])
    coverage, fee_split = [], []
    for market, (start, end) in enumerate(zip(opening["markets"], closing["markets"], strict=True)):
        before, after = start["oracle"], end["oracle"]
        covered = int(after["coveredSeconds"]) - int(before["coveredSeconds"])
        skipped = int(after["skippedSeconds"]) - int(before["skippedSeconds"])
        assert covered + skipped == int(after["sampledAt"]) - int(before["sampledAt"]) > 0
        coverage.append({"coveredSeconds": covered, "observedSeconds": covered + skipped})
        ledger, = [v for v in state["ledgers"].values() if v["marketIndex"] == market]
        accrued = state["liquidity"]["feeAccounting"][ledger["market"]]
        total, pending = fees_by_market[market], int(accrued["pending"])
        assert total == sum(map(int, accrued["lanes"].values())) == int(accrued["classified"]) + pending
        assert total == int(ledger["fees"]) + int(ledger["insurance"])
        assert int(ledger["insurance"]) == (total - pending) // 4
        fee_split.append({"earned": str(total), "insuranceEntitlement": str(total // 4),
                          "bookedInsurance": ledger["insurance"], "pendingClassification": str(pending),
                          "retainedAfterInsurance": str(total - total // 4)})
    economics = []
    for start, end in zip(makers, closing["makers"], strict=True):
        capital, market = start["capital"], start["market"]
        assert capital == end["capital"] and int(start["position"]["lots"]) == 0
        assert net_lots[capital] == int(end["position"]["lots"])
        funded = int(end["cash"]) - int(start["cash"])
        unpaid = marked_claim(end, closing["markets"][market]) - marked_claim(start, opening["markets"][market])
        trading = net_quote[capital] + net_lots[capital] * int(closing["markets"][market]["referencePrice"])
        end_index = int(closing["markets"][market]["fundingIndexScaled"])
        funding_pnl[capital] -= net_lots[capital] * (end_index - last_index[capital])
        assert unpaid + funded * SCALE == trading * SCALE + funding_pnl[capital]
        economics.append({"capital": capital, "market": market, "lots": str(net_lots[capital]),
                          "grossAtoms": str(maker_volume[capital]), "fundedPnlAtoms": str(funded),
                          "unpaidChangeScaled": str(unpaid), "fundingPnlScaled": str(funding_pnl[capital])})
    assert fees == sum(int(split["earned"]) for split in fee_split)
    for role, costs in by_role.items():
        costs["payers"] = {payer: str(amount) for payer, amount in payers_by_role[role].items()}
        costs["rates"] = rates(costs["lamports"], len(trace), fills, boundary["elapsedMs"])
        costs["lamports"] = str(costs["lamports"])
    return {"arm": boundary["arm"], "traceHash": boundary["traceHash"], "program": scheduled["build"]["revision"],
            "harness": replay["revision"], "sourcePricePath": path_updates, "opening": opening,
            "offers": len(trace), "fills": fills, "filledCollateralAtoms": str(volume), "refusals": dict(reasons),
            "minMaxExecutableSpreadAtomsPerLot": [min(spreads), max(spreads)], "fillsWithDifferentMakerPrices": distinct_books,
            "minMaxExecutionCostVsIndexBpsBeforeFees": [format(fn(execution_offsets), ".4f") for fn in (min, max)],
            "fundingPreflightRefusals": dict(funding_preflight), "marketFunding": coverage, "marketFees": fee_split, "makerEconomics": economics, "pnlScale": str(SCALE),
            "actualLamportsByPayer": {payer:str(value) for payer,value in paid_by.items()}, "costByRole": by_role,
            "outsideWindowFeesLamports": {key:str(value) for key,value in fees_outside_window.items()}, "elapsedMs": boundary["elapsedMs"],
            "scenarios": {"assumedAdditional5000LamportsPerLandedTx": str(5000 * sum(cost["transactions"] for cost in by_role.values())),
                          "unobservedHedgeAt1bpOnMakerGrossAtoms": str(Decimal(volume) / 10000)},
            "replay": replay["reconciliation"]}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("coordinated", type=Path)
    parser.add_argument("independent", type=Path)
    args = parser.parse_args()
    left, right = report(args.coordinated), report(args.independent)
    assert (left["arm"], right["arm"]) == ("coordinated", "independent")
    for field in ("traceHash", "sourcePricePath", "harness", "program"):
        assert left[field] == right[field], field
    for a, b in zip(left.pop("opening")["makers"], right.pop("opening")["makers"], strict=True):
        assert a == b
    print(json.dumps([left, right], indent=2))
