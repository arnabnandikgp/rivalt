"""Classify every signed account intersection in the three native eight-trader bursts."""
import argparse
import itertools
import json
from pathlib import Path
from statistics import median
from math import ceil


def read(path):
    return json.loads(path.read_text())


def access(receipt):
    message = receipt["transaction"]["message"]
    header, keys = message["header"], message["accountKeys"]
    assert receipt["version"] == 1 and receipt["meta"]["err"] is None
    assert not any((receipt["meta"].get("loadedAddresses") or {}).values())
    signed = header["numRequiredSignatures"]
    write = set(keys[:signed - header["numReadonlySignedAccounts"]])
    write.update(keys[signed:len(keys) - header["numReadonlyUnsignedAccounts"]])
    return write, set(keys) - write


def classify(directory):
    receipts = {}
    for file in directory.glob("transaction-*.json"):
        tx = read(file)
        receipts[tx["transaction"]["signatures"][0]] = tx
    output = []
    for run in read(directory / "results.json"):
        source = read(directory / (run["filename"] + ".json"))
        rows = [row for row in source["rows"] if row["action"] == "fill"]
        locks = [access(receipts[row["signature"]]) for row in rows]
        assert all(set(row["writable"]) == lock[0] for row, lock in zip(rows, locks))
        pairs = []
        for a, b in itertools.combinations(range(len(rows)), 2):
            wa, ra = locks[a]
            wb, rb = locks[b]
            pairs.append(dict(a=a, b=b, ww=sorted(wa & wb), wr=sorted(wa & rb | wb & ra)))
        cu = sorted(row["cu"] for row in rows)
        def quantile(p):
            return cu[ceil(len(cu) * p) - 1]
        output.append(dict(workload=run["kind"], samples=len(rows), pairs=len(pairs),
                           independent=sum(not (p["ww"] or p["wr"]) for p in pairs),
                           cu=dict(median=median(cu), p95=quantile(.95), p99=quantile(.99), maximum=max(cu)),
                           common_writers=sorted(set.intersection(*(w for w, _ in locks))),
                           workers=run["workers"], bytes=run["bytes"], loaded=run["loaded"],
                           static_accounts=run["total"], writable=run["writable"],
                           confirmed_ms=run["elapsedMs"], signatures=[r["signature"] for r in rows],
                           intersections=pairs))
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("native", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.write_text(json.dumps(classify(args.native), indent=2) + "\n")
