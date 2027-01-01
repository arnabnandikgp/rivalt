"""Cross-check the fee sweep on identical signed v1 banks and two host models."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from sweep_fees import sweep_fees


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "sweep_fees"]
    if len({b["label"] for b in banks}) != len(banks):
        raise ValueError("Repeated fee sweep fixture")
    fields = ("program", "accounts", "ix", "pdas", "slot")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "sweep_fees_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    lines = host.stdout.splitlines()
    if len(lines) != len(banks):
        raise ValueError("Incomplete Lean host comparison")
    for b, args, line in zip(banks, inputs, lines, strict=True):
        if bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError("Unexpected fee sweep selector")
        receipt = sweep_fees(args)
        if receipt != {k: b[k] for k in receipt}:
            raise ValueError(f"Independent receipt mismatch for {b['label']}")
        post = receipt["post"]
        expected = dict(accepted=receipt["error"] is None, post=[r["data"] for r in post],
                        events=receipt["events"] if receipt["error"] is None else [], calls=receipt["calls"],
                        funds=[int(r["lamports"]) for r in post],
                        owners=[r["program"] for r in post])
        if json.loads(line) != expected:
            raise ValueError(f"Lean host mismatch for {b['label']}")
    results = {b["label"]: b["error"] for b in banks}
    assert len(banks) == 314
    orders = [b for b in banks if b["label"].startswith("order-")]
    assert len(orders) == 24 and all(b["error"] is None for b in orders)
    assert all(b["events"] == orders[0]["events"] for b in orders)
    for old in range(4):
        for n in range(9):
            assert (results[f"carry-{old}-{n}"] is None) == (old+n >= 4)
    for label in ("mixed", "prior-only", "exact", "all-active", "all-insurance",
                  "physical-exact", "trailing", "protocol-fits", "funded-exact"):
        assert results[label] is None, label
    for i in range(1, 15):
        for j in range(i):
            assert results[f"repeat-{i}-{j}"] is not None
    for label, code in (("sum-over", 6010), ("physical-over", 6013), ("wrong-decimals", 18),
                        ("frozen-8", 17), ("carry-invalid", 6010), ("read-only-12", 6028)):
        assert results[label] == {"Custom": code}, label
    late = {b["label"] for b in banks if b["calls"] and b["error"]}
    assert late == {"wrong-decimals", "physical-over", "frozen-5", "frozen-8"} | {
        f"sequence-{i}" for i in range(1, 8)}
    assert all(len(b["events"]) == 1 for b in banks if b["label"] in late)
    commits = sum(b["error"] is None for b in banks)
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "sweep_fees\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Checked all shard permutations, carry, conservation, two events, token call and rollback")
    if (HERE / "sweep_fees.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Fee sweep evidence changed")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable the reference model assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-sweep-fees.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            check=True)
    check(list(map(json.loads, result.stdout.splitlines())))
