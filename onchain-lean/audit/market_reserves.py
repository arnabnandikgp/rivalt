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
from market_reserves import initialize_market_reserves

NAME = "initialize_market_reserves"


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == NAME]
    fields = ("program", "accounts", "ix", "pdas", "height", "rate", "base", "time")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run", HERE / "market_reserves_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True, input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    by_name = {}
    counts = Counter()
    for b, args, line in zip(banks, inputs, host.stdout.splitlines(), strict=True):
        label = b["label"]
        if label in by_name or bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError(f"Unexpected fixture {label}")
        by_name[label] = b
        error, post, inner = initialize_market_reserves(args)
        expected = dict(accepted=error is None, post=[r["data"] for r in post],
                        funds=[int(r["lamports"]) for r in post], owners=[r["program"] for r in post],
                        events=[])
        if json.loads(line) != expected:
            raise ValueError(f"Lean host mismatch for {label}")
        calls = [] if args["height"] == 1 else [dict(program=args["program"], data=args["ix"],
                accounts=[r["address"] for r in args["accounts"]])]
        if (error, post, calls + inner, []) != (b["error"], b["post"], b["calls"], b["events"]):
            raise ValueError(f"Independent receipt mismatch for {label}")
        counts[len(inner), error is None] += 1
    for n in range(1, 6):
        if (n, False) not in counts:
            raise ValueError(f"Missing rollback after {n} calls")
    for mask in range(16):
        b = by_name[f"mix {mask}"]
        if b["error"] or len(b["calls"]) != 5 + 2 * mask.bit_count():
            raise ValueError(f"Missing mixed prefund mask {mask}")
    for i in range(12):
        for j in range(i+1, 12):
            b = by_name[f"alias {i}/{j}"]
            if b["accounts"][i]["address"] != b["accounts"][j]["address"] or b["error"] is None:
                raise ValueError(f"Unexercised alias {i}/{j}")
    if {(b["height"], b["error"] is None) for b in banks} != {(1, True), (1, False),
                                                               (2, True), (2, False)}:
        raise ValueError("Missing depth outcome")
    if by_name["two to one"]["error"] != "InsufficientFundsForRent":
        raise ValueError("Missing rent rollback")
    for label in ("exact unchanged", "surplus unchanged", "one drained"):
        b = by_name[label]
        if b["error"] or b["post"][0]["lamports"] != ("0" if label == "one drained" else "1"):
            raise ValueError(f"Missing initial rent control {label}")
    commits = sum(num for (_, ok), num in counts.items() if ok)
    fields = [commits, len(banks)-commits, len(banks),
              *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = NAME + "\t" + selector.hex() + "\t" + "\t".join(map(str, fields))
    _, pinned = (HERE / "market_reserves.tsv").read_text().splitlines()
    if actual != pinned:
        raise ValueError(f"Changed signed replay totals: {actual}")
    print(actual)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust", type=Path)
    parser.add_argument("fixtures", type=Path)
    args = parser.parse_args()
    run = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-market-reserves.ts",
                          args.rust.resolve(), args.fixtures.resolve()],
                         cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True)
    check([json.loads(line) for line in run.stdout.splitlines()])
