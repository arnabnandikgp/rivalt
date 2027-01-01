"""Cross-check the receipt finalization on identical signed v1 banks and two host models."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from receipt_final import receipt_final


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "finalize_receipt"]
    if len({b["label"] for b in banks}) != len(banks):
        raise ValueError("Repeated receipt finalization fixture")
    fields = ("program", "accounts", "ix", "pdas", "slot", "now")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-M", "2800", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "receipt_final_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    lines = host.stdout.splitlines()
    if len(lines) != len(banks):
        raise ValueError("Incomplete Lean host comparison")
    for b, args, line in zip(banks, inputs, lines, strict=True):
        if bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError("Unexpected receipt finalization selector")
        receipt = receipt_final(args)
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
    assert len(banks) == 290
    for label in ("mixed", "single", "exactDebt", "exactCredit", "short", "shortLoss", "shortGain",
                  "negativeTick", "historic", "smallLoss", "smallCarry", "depleted", "high", "trailing",
                  "highAmount", "debitLast", "maxBudget", "noInsurance", "lowPhysical", "excessVault",
                  "highPool", "highRefund", "fullWrite", "fullDrawn", "noCall", "positive"):
        assert results[label] is None, label
    for i in range(1, 14):
        for j in range(i):
            assert results[f"repeat-{i}-{j}"] is not None
    for label, code in (("badDeficit", 6013), ("badPrior", 6013), ("decimal", 18),
                        ("frozen5", 17), ("missing", 6012), ("invalidPool", 6013),
                        ("finalized", 6023), ("incomplete", 6013), ("mismatch", 6013)):
        assert results[label] == {"Custom": code}, label
    late = {b["label"] for b in banks if b["calls"] and b["error"]}
    assert late == {"overflowToken", "missingSettlement", "maxPool", "badRefund", "badWrite",
                    "earlySequence", "decimal", "frozen5", "frozen8"} | {
                        f"sequence-{i}" for i in (2, 6, 9, 10, 13)}
    for b in banks:
        assert not b["error"] or (b["post"] == b["accounts"] and not b["events"])
        if b["label"] in {"mixed", "high", "historic", "smallCarry"}:
            assert len(b["calls"]) == 1
        if b["label"] in {"exactDebt", "exactCredit", "depleted", "noInsurance", "smallLoss"}:
            assert not b["calls"]
    commits = sum(b["error"] is None for b in banks)
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "finalize_receipt\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Checked immutable interval, mutable progress, released reserve, refund, event and rollback")
    if (HERE / "receipt_final.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Receipt finalization evidence changed")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable the reference model assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-receipt-final.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            check=True)
    check(list(map(json.loads, result.stdout.splitlines())))
