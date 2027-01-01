"""Cross-check the receipt materialization on identical signed v1 banks and two host models."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from receipt_material import receipt_material


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "materialize_receipt"]
    if len({b["label"] for b in banks}) != len(banks):
        raise ValueError("Repeated receipt materialization fixture")
    fields = ("program", "accounts", "ix", "pdas", "slot", "now")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-M", "2800", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "receipt_material_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    lines = host.stdout.splitlines()
    if len(lines) != len(banks):
        raise ValueError("Incomplete Lean host comparison")
    for b, args, line in zip(banks, inputs, lines, strict=True):
        if bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError("Unexpected receipt materialization selector")
        receipt = receipt_material(args)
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
    assert len(banks) == 254
    for label in ("trader", "maker", "backstop", "makerFraction", "backstopFraction", "loss",
                  "tinyLoss", "zero", "tinyGain", "carry", "short", "shortLoss", "shortMaker",
                  "exactDebt", "exactCredit", "low", "belowHigh", "shortLow", "shortBelowHigh",
                  "negativeTick", "last", "lastLoss", "openOrderCount", "cancelled", "marginLimit",
                  "keepFull", "ledgerLimit", "debitLast", "lossWithoutFunds", "bump-8"):
        assert results[label] is None, label
    for i in range(1, 9):
        for j in range(i):
            assert results[f"repeat-{i}-{j}"] is not None
    for label, code in (("atHigh", 6023), ("shortHigh", 6023), ("belowLow", 6023),
                        ("lastMismatch", 6023), ("reserved", 6023), ("paidCap", 6023),
                        ("debtCap", 6023), ("traderFraction", 6006), ("badFraction", 6013),
                        ("wrongResidual", 6002), ("unexpectedResidual", 6028),
                        ("marginOverflow", 6010), ("ledgerOverflow", 6013), ("noFunds", 6013)):
        assert results[label] == {"Custom": code}, label
    for b in banks:
        assert not b["calls"]
        if b["error"]:
            assert b["post"] == b["accounts"] and not b["events"]
        else:
            assert [len(x) for x in b["events"]] == [163, 225]
            expected = {2, 3, 4, 5, 7, 8} if len(b["accounts"]) == 9 else {2, 3, 4, 5, 7}
            changed = {i for i, (x, y) in enumerate(zip(b["accounts"], b["post"], strict=True)) if x != y}
            assert changed == expected
    commits = sum(b["error"] is None for b in banks)
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "materialize_receipt\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Checked member valuation, exact dust, reservations, progress, both events and rollback")
    if (HERE / "receipt_material.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Receipt materialization evidence changed")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable the reference model assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-receipt-material.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            check=True)
    check(list(map(json.loads, result.stdout.splitlines())))
