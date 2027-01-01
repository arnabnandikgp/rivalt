"""Compare the signed Rust and Lean banks, Lean host and independent Python ledger."""
import argparse
from collections import Counter
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from prefund import initialize_fee_counter

NAME = "initialize_fee_counter"


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == NAME]
    fields = ("program", "accounts", "ix", "pdas", "height", "rate", "base", "time")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run", HERE / "recovery_open_host.lean", "fee"]
    host = subprocess.run(cmd, cwd=ROOT, text=True, input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    by_name = {}
    counts = Counter()
    for b, args, line in zip(banks, inputs, host.stdout.splitlines(), strict=True):
        label = b["label"]
        if label in by_name or bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError(f"Unexpected fixture {label}")
        by_name[label] = b
        error, post, inner = initialize_fee_counter(args)
        expected = dict(accepted=error is None, called=bool(inner), post=[r["data"] for r in post],
                        funds=[int(r["lamports"]) for r in post], owners=[r["program"] for r in post],
                        events=[])
        if json.loads(line) != expected:
            raise ValueError(f"Lean host mismatch for {label}")
        calls = [] if args["height"] == 1 else [dict(program=args["program"], data=args["ix"],
                accounts=[r["address"] for r in args["accounts"]])]
        if (error, post, calls + inner, []) != (b["error"], b["post"], b["calls"], b["events"]):
            raise ValueError(f"Independent receipt mismatch for {label}")
        counts[len(inner), error is None] += 1
    if set(counts) != {(0, False), (1, True), (1, False), (2, True),
                       (2, False), (3, True), (3, False)}:
        raise ValueError("Missing allocation or rollback category")
    for shard in range(256):
        b = by_name[f"shard {shard}"]
        if b["ix"][8] != shard or b["error"] != (None if shard < 4 else {"Custom": 6011}):
            raise ValueError(f"Shard {shard} was not exercised")
    for i in range(4):
        for j in range(i+1, 4):
            b = by_name[f"alias {i}/{j}"]
            if b["accounts"][i]["address"] != b["accounts"][j]["address"] or b["error"] is None:
                raise ValueError(f"Unexercised alias {i}/{j}")
    if {(b["height"], b["error"] is None) for b in banks} != {(1, True), (1, False),
                                                               (2, True), (2, False)}:
        raise ValueError("Missing depth outcome")
    if not any(b["error"] == "InsufficientFundsForRent" for b in banks):
        raise ValueError("Missing bank rent rollback")
    commits = sum(num for (_, ok), num in counts.items() if ok)
    rent = 187 * by_name["one"]["rate"]
    for label, balance in (("fresh", 0), ("one", 1), ("under", rent-1), ("exact", rent),
                           ("above", rent+1), ("over", 1500000)):
        b = by_name[label]
        if b["error"] or int(b["accounts"][2]["lamports"]) != balance or (
                int(b["post"][2]["lamports"]) != max(balance, rent)):
            raise ValueError(f"Unexercised opening balance {label}")
        if balance >= rent:
            same = by_name[label + " unchanged"]
            if (same["error"] or same["accounts"][0]["lamports"] != "1" or
                    same["post"][0] != same["accounts"][0]):
                raise ValueError(f"Missing unchanged below-rent payer for {label}")
    for label, n in (("existing", 1), ("occupied", 2)):
        b = by_name[label]
        if b["error"] != {"Custom": 0} or len(b["calls"]) != n or b["post"] != b["accounts"]:
            raise ValueError(f"Missing occupied destination rollback for {label}")
    fields = [commits, len(banks)-commits, len(banks),
              *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = NAME + "\t" + selector.hex() + "\t" + "\t".join(map(str, fields))
    _, pinned = (HERE / "prefund.tsv").read_text().splitlines()
    if actual != pinned:
        raise ValueError(f"Changed signed replay totals: {actual}")
    print(actual)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust", type=Path)
    parser.add_argument("fixtures", type=Path)
    args = parser.parse_args()
    run = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-prefund.ts",
                          args.rust.resolve(), args.fixtures.resolve()],
                         cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True)
    check([json.loads(line) for line in run.stdout.splitlines()])
