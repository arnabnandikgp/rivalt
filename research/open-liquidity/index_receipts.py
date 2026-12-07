"""Export the specified whole, finalized scenario without test key material."""
import argparse
import hashlib
import json
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("directory", type=Path)
parser.add_argument("registration", type=int)
parser.add_argument("genesis")
parser.add_argument("output", type=Path)
args = parser.parse_args()
all_rows = [json.loads(line) for line in (args.directory / "finalized.jsonl").read_text().splitlines()]
balance = json.loads((args.directory / f"lifecycle-{args.registration}.json").read_text())
config = balance["config"]
opening = "fund sponsor PDA, independent trader, test collateral"
first = next(i - 1 for i, item in enumerate(all_rows) if
             item["row"]["label"] == "initialize sponsor configuration" and config in item["row"]["keys"])
assert all_rows[first]["row"]["label"] == opening
end = next((i for i in range(first + 1, len(all_rows)) if all_rows[i]["row"]["label"] == opening), len(all_rows))
chosen = all_rows[first:end]
proof = []
for result in chosen:
    row, meta = result["row"], result["meta"]
    assert row["err"] == meta["err"]
    proof.append({**{k: row[k] for k in ("label", "sig", "slot", "version", "bytes", "cu", "depth", "err")},
                  "staticKeys": len(row["keys"]), "writableKeys": len(row["writable"]),
                  "receiptSha256": hashlib.sha256(json.dumps(result, sort_keys=True).encode()).hexdigest()})
out = {"genesis": args.genesis, "balance": balance, "rows": proof,
       "successfulCU": sum(x["cu"] for x in proof if x["err"] is None),
       "successfulTransactions": sum(x["err"] is None for x in proof)}
args.output.write_text(json.dumps(out, indent=2) + "\n")
print(f"{args.output}: {len(proof)} receipts, {out['successfulTransactions']} successful")
