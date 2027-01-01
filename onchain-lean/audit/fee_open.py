"""Compare the signed Rust and Lean banks, Lean host and independent Python ledger."""
import argparse
from collections import Counter
from copy import deepcopy
from hashlib import sha256
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from fee_open import initialize_fee_counter

NAME = "initialize_fee_counter"


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == NAME]
    fields = ("program", "accounts", "ix", "pdas", "height", "rate", "base", "time")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run", HERE / "recovery_open_host.lean", "fresh-only"]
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
    if set(counts) != {(1, True), (1, False), (0, False)}:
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
    commits = counts[1, True]
    fields = [commits, len(banks)-commits, len(banks),
              *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = NAME + "\t" + selector.hex() + "\t" + "\t".join(map(str, fields))
    _, pinned = (HERE / "fee_open.tsv").read_text().splitlines()
    if actual != pinned:
        raise ValueError(f"Changed signed replay totals: {actual}")
    print(actual)


def boundary(banks):
    """Record observed differences outside the fresh comparison, with full CPI checks."""
    actual = ["control\tstarting_lamports\trust_charge\trust_ending_lamports\trust_calls\trust_error\tlean_error"]
    for b in banks:
        label = b["label"]
        payer, market, dst, system = b["accounts"]
        current = int(dst["lamports"])
        charge = max(0, b["rent"] - current)
        post = deepcopy(b["accounts"])
        calls = []
        if charge:
            payload = (2).to_bytes(4, "little") + charge.to_bytes(8, "little")
            calls.append(dict(program=system["address"], data=list(payload),
                              accounts=[payer["address"], dst["address"]]))
        allocate = (8).to_bytes(4, "little") + (59).to_bytes(8, "little")
        calls.append(dict(program=system["address"], data=list(allocate), accounts=[dst["address"]]))
        occupied = label == "existing"
        if not occupied:
            calls.append(dict(program=system["address"], data=[1, 0, 0, 0]+b["program"],
                              accounts=[dst["address"]]))
            post[0]["lamports"] = str(int(payer["lamports"]) - charge)
            bump, = b["pdas"][1]["seeds"][-1]
            data = list(sha256(b"account:FeeCounter").digest()[:8]) + [7, bump, b["ix"][8]]
            post[2].update(program=b["program"], lamports=str(current + charge),
                           data=data + market["address"] + [0]*16)
        rust, lean = b["rust"], b["lean"]
        if (rust["error"], rust["calls"], rust["post"]) != ({"Custom": 0} if occupied else None,
                                                            calls, post):
            raise ValueError(f"Rust prefund result changed for {label}")
        if (lean["error"], lean["calls"], lean["post"]) != ("InvalidAccountData", [], b["accounts"]):
            raise ValueError(f"Fresh-only result changed for {label}")
        actual.append("\t".join(map(str, [label, current, charge, post[2]["lamports"], len(calls),
                                            "Custom(0)" if occupied else "none", lean["error"]])))
    if actual != (HERE / "fee_open_boundary.tsv").read_text().splitlines():
        raise ValueError(f"Changed prefund controls: {actual}")
    print(f"Observed {len(banks)} prefunded differences outside the fresh scope")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust", type=Path)
    parser.add_argument("fixtures", type=Path)
    args = parser.parse_args()
    run = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-fee-open.ts",
                          args.rust.resolve(), args.fixtures.resolve()],
                         cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True)
    check([json.loads(line) for line in run.stdout.splitlines()])
    control = subprocess.run([*run.args, "--boundary"], cwd=ROOT, text=True,
                             stdout=subprocess.PIPE, check=True)
    boundary([json.loads(line) for line in control.stdout.splitlines()])
