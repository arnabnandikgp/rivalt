"""Compare finalized resources and custody on the same five-position book."""
import hashlib
import json
import sys
from statistics import median
from pathlib import Path


def result(root, profit_priority):
    folder = root / "fills"
    terms = json.loads((folder / "gpr-result.json").read_text())
    replay = json.loads((folder / "gpr-replay.json").read_text())
    pair = terms["markPair"]
    assert pair["byProfit"] is profit_priority
    assert (pair["cashBefore"], pair["cashAfter"]) == ("149", "149")
    outcomes = {k: terms[k] for k in ("gross", "reserve", "deficit", "redeemed", "withdrawn", "remaining")}
    assert list(outcomes.values()) == [100, 80, 20, 80, 80, 0]
    assert replay["markCloses"] == replay["rolledBackPairs"] == 1
    assert replay["postgresPostings"] == 2 and replay["finalized"] == terms["audited"]
    names = (
        "verify open bankruptcy", "enter open recovery", "refuse substituted counterparty",
        "refuse omitted earlier competitor", "refuse stale pair observation",
        "late failure rolls back matched closure", "selected common-mark closure",
        "collect distressed funded cash", "remaining open exposure prevents flat seal",
        "remaining owner voluntarily closes hedge", "missing matched-close evidence refuses seal",
        "seal and reopen", "redeem old award", "withdraw historical funds",
    )
    by_name = {row["action"]: row for row in replay["resources"]}
    return {
        "binary_sha256": hashlib.sha256((root / "clearing.so").read_bytes()).hexdigest(),
        "registry_ordinal_zero_based": pair["ordinal"],
        "opposing_open_trading_gain_atoms": pair["realizedGain"],
        "opposing_funded_cash_before_atoms": int(pair["cashBefore"]),
        "opposing_funded_cash_after_atoms": int(pair["cashAfter"]),
        "lots_closed": 1, "aggregate_notional_atoms": pair["mark"],
        "financial_atoms": outcomes,
        "replay": {k: v for k, v in replay.items() if k != "resources"},
        "measurements": [by_name[n] for n in names],
    }


if __name__ == "__main__":
    directories = list(map(Path, sys.argv[1:]))
    if not directories or len(directories) % 2:
        raise SystemExit("Supply one canonical and one profit-prioritized run for each repeat")
    output = {
        "runtime": "signed Surfpool 1.7.0 RPC/WS and PostgreSQL 18.6",
        "book": "Two maker lanes, three trader positions, two eligible one-lot opposing longs, mark 200",
    }
    for index, label in enumerate(("canonical", "profit_priority")):
        runs = [result(directory, bool(index)) for directory in directories[index::2]]
        examples = []
        for run in runs:
            assert run["binary_sha256"] == runs[0]["binary_sha256"]
            assert run["financial_atoms"] == runs[0]["financial_atoms"]
            closure = next(r for r in run["measurements"] if r["action"] == "selected common-mark closure")
            examples.append({key: closure[key] for key in ("cu", "bytes", "accounts", "writable", "simulatedLoadedBytes")})
        output[label] = runs[0]
        output[label]["closure_samples"] = examples
        output[label]["closure_median_cu"] = median(r["cu"] for r in examples)
    print(json.dumps(output, indent=2))
