"""Depth-specific direct and nested replay. No runtime-height binding claim."""
import argparse
from copy import deepcopy
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from order_receipts import close_page


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "close_order_page"]
    fields = ("program", "accounts", "ix", "pdas", "height")
    inputs = [{k: b[k] for k in fields} for b in banks]
    # Outside the signed fixtures, also test exact u64 capacity and overflow.
    base = next(b for b in inputs if len(b["accounts"]) == 2 and close_page(b)[0] is None)
    for overflow in (False, True):
        extra = deepcopy(base)
        payer, page = extra["accounts"]
        payer["lamports"] = str((1 << 64) - int(page["lamports"]) - 1 + int(overflow))
        if close_page(extra)[0] != ("ArithmeticOverflow" if overflow else None):
            raise ValueError("Incorrect model boundary")
        inputs.append(extra)
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run", HERE / "OrderBank.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True, input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    for i, (args, line) in enumerate(zip(inputs, host.stdout.splitlines(), strict=True)):
        error, post = close_page(args)
        expected = dict(accepted=error is None, post=[r["data"] for r in post], events=[],
                        funds=[int(r["lamports"]) for r in post], owners=[r["program"] for r in post])
        if json.loads(line) != expected:
            raise ValueError(f"Lean host mismatch at {i}")
        if i >= len(banks):
            continue
        b = banks[i]
        if bytes(b["ix"][:8]) != selector[:len(b["ix"])]:
            raise ValueError("Unexpected instruction bytes")
        calls = [] if args["height"] == 1 else [dict(program=args["program"], data=args["ix"],
                accounts=[r["address"] for r in args["accounts"]])]
        if (error, post, calls, []) != (b["error"], b["post"], b["calls"], b["events"]):
            raise ValueError(f"Independent receipt mismatch for {b['label']}")
    if len(set(b["label"] for b in banks)) != len(banks):
        raise ValueError("Repeated order fixture")
    if {(b["height"], b["error"] is None) for b in banks} != {(1, True), (1, False), (2, False)}:
        raise ValueError("Missing depth outcome")
    masks = {int.from_bytes(b["accounts"][1]["data"][107:109], "little")
             for b in banks if b["error"] == {"Custom": 6012}}
    if not {1 << i for i in range(16)}.issubset(masks):
        raise ValueError("Missing occupied slot")
    if any(b["error"] != {"Custom": 6025} for b in banks if b["height"] == 2):
        raise ValueError("Nested call did not reach the depth guard")
    commits = sum(b["error"] is None for b in banks)
    fields = [commits, len(banks)-commits, len(banks),
              *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "close_order_page\t" + selector.hex() + "\t" + "\t".join(map(str, fields))
    if (HERE / "orders.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError(f"Order evidence changed: {actual}")
    print(actual)
    print("Two additional unsigned model boundaries. Runtime depth supplied to Lean by fixtures.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-orders.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True)
    banks = list(map(json.loads, result.stdout.splitlines()))
    check(banks)
    with (Path(args.fixtures) / "order-cases.tsv").open("w") as stream:
        keys = ["label", "height", "rust", "lean", "size", "keys"]
        out = csv.DictWriter(stream, fieldnames=keys, delimiter="\t", extrasaction="ignore")
        out.writeheader()
        out.writerows(banks)
