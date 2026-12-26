"""Summarize independent private-bank gates. Never import raw transactions into documentation."""
import argparse
from hashlib import sha256
import json
from pathlib import Path


def get(path):
    return json.loads(path.read_text())


def check(condition, detail):
    if not condition:
        raise ValueError(detail)


def application(path):
    signatures = set()
    success = 0
    for name in ("", "risk-inputs", "reserves", "fills", "durable-orders", "funding"):
        directory = path / name
        files = list(directory.glob("transaction-*.json"))
        check(files, name + " receipts")
        if name:
            check(get(directory / "replay.json"), name + " projection")
        for i in range(len(files)):
            receipt = get(directory / f"transaction-{i}.json")
            sig = receipt["transaction"]["signatures"][0]
            check(sig not in signatures and receipt["version"] == 1, "duplicate or non-v1 receipt")
            signatures.add(sig)
            success += int(receipt["meta"]["err"] is None)
    keeper = get(path / "funding/keeper-restart.json")
    check(keeper["originals"] == keeper["events"] == 1 and int(keeper["to"]) == int(keeper["from"])+1,
          "funding original")
    svm = get(path / "funding/svm.json")
    hourly = get(path / "funding/hourly.json")
    check(len(svm["marketObservations"]) == 10 and len(hourly["outcomes"]) == 2, "funding forks")
    return dict(receipts=len(signatures), successes=success, rejected=len(signatures)-success,
                keeper_events=keeper["events"], svm_checks=len(svm["checks"]),
                hourly_accepts=hourly["accepted"], hourly_refusals=hourly["refused"])


def native(path):
    capture = get(path / "finalized-evidence.json")
    projection = get(path / "postgres-recovery.json")
    check(capture["blocks"] == projection["blocks"] and projection["passes"] == 2, "native replay")
    rows = projection["journal"]
    for kind, key in [("fill", "fills"), ("fold", "folds")]:
        check(sum(r["count"] for r in rows if r["kind"] == kind) == capture[key], key)
    check(sum(r["count"] for r in rows if r["policy"] == "2") == capture["menus"], "menu count")
    series = get(path / "locks.json")
    check(len(series) == 5 and all(s["matched"]["offered"] == s["samples"] == 8 and
                                   s["matched"]["missed"] == 0 for s in series), "incomplete comparison")
    return dict(elf=sha256((path / "clearing.so").read_bytes()).hexdigest(),
                fills=capture["fills"], menus=capture["menus"], blocks=capture["blocks"],
                independent=[s["independent"] for s in series])


def endurance(path, rehearsal):
    root = path / "endurance"
    result = get(root / "result.json")
    n = result["minutes"]
    check(1 <= n <= 1440 and (n == 1440 or rehearsal), "24 hours required")
    check(result["completed24h"] == (n == 1440) and result["elapsed"] >= n*60_000
          and result["wallEnd"]-result["wallStart"] >= n*60_000, "elapsed time")
    check(result["cycles"] == n+1 and result["finalizedMovements"] == 2*(n+1), "cycle totals")
    progress = [json.loads(s) for s in (root / "progress.jsonl").read_text().splitlines()]
    check([x["tick"] for x in progress] == list(range(n+1)), "missing interval")
    ids = get(path / "custody.json")["identities"]
    seen = set()
    last = -1
    for i, point in enumerate(progress):
        check(point["free"] >= 2**31 and point["skew"] < 30_000 and point["ms"] < 60_000, "cadence")
        for side in (0, 1):
            receipt = get(root / f"minute-{i}" / f"transaction-{side+int(i == 0)}.json")
            meta, tx = receipt["meta"], receipt["transaction"]
            sig = tx["signatures"][0]
            check(meta["err"] is None and sig not in seen and receipt["slot"] >= last, "original")
            last = receipt["slot"]
            seen.add(sig)
            balances = []
            for key in ("preTokenBalances", "postTokenBalances"):
                balances.append({tx["message"]["accountKeys"][r["accountIndex"]]:
                                 int(r["uiTokenAmount"]["amount"]) for r in meta[key]})
            delta = (1 + i % 7) * (1 - 2*side)
            for account, change in [("wallet", -delta), ("vault", delta)]:
                addr = ids[account]
                check(balances[1][addr]-balances[0][addr] == change, "unexpected SPL movement")
        check(last == point["lastSlot"], "slot checkpoint")
    return {k: result[k] for k in ("completed24h", "elf", "minutes", "cycles", "finalizedMovements", "p95", "maximum")}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("application", "native", "endurance"):
        parser.add_argument("--"+name, type=Path, required=True)
    parser.add_argument("--rehearsal", action="store_true", help="allow a shorter duration, always label it")
    args = parser.parse_args()
    print(json.dumps(dict(application=application(args.application), native=native(args.native),
                          endurance=endurance(args.endurance, args.rehearsal)), indent=2))
