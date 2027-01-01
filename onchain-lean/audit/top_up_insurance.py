"""Cross-check the insurance funding on identical signed v1 banks and two host models."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from top_up_insurance import top_up_insurance


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "top_up_insurance"]
    if len({b["label"] for b in banks}) != len(banks):
        raise ValueError("Repeated insurance funding fixture")
    fields = ("program", "accounts", "ix", "pdas", "slot")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "top_up_insurance_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    lines = host.stdout.splitlines()
    if len(lines) != len(banks):
        raise ValueError("Incomplete Lean host comparison")
    for b, args, line in zip(banks, inputs, lines, strict=True):
        if bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError("Unexpected insurance funding selector")
        receipt = top_up_insurance(args)
        if receipt != {k: b[k] for k in receipt}:
            raise ValueError(f"Independent receipt mismatch for {b['label']}")
        post = receipt["post"]
        expected = dict(accepted=receipt["error"] is None, post=[r["data"] for r in post],
                        events=receipt["events"], calls=receipt["calls"],
                        funds=[int(r["lamports"]) for r in post],
                        owners=[r["program"] for r in post])
        if json.loads(line) != expected:
            raise ValueError(f"Lean host mismatch for {b['label']}")
    results = {b["label"]: b["error"] for b in banks}
    for label in ("surplus", "first", "last", "full", "suffix", "size-3-93"):
        if results[label] is not None:
            raise ValueError(f"Missing insurance funding success for {label}")
    for label, code in (("zero", 6013), ("deficit", 6013), ("exhausted", 6010),
                        ("short", 1), ("decimals", 18), ("state-7-2", 17),
                        ("cap", 6009), ("vault-overflow", 6010), ("alias-6-7", 2040)):
        if results[label] != {"Custom": code}:
            raise ValueError(f"Changed insurance funding refusal for {label}")
    late = {b["label"] for b in banks if b["calls"] and b["error"]}
    if late != {"exhausted", "decimals", "state-6-2", "state-7-2", "empty", "short"}:
        raise ValueError("Unexpected set of provisional token transfers")
    commits = sum(b["error"] is None for b in banks)
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "top_up_insurance\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Checked source debit, physical vault, insurance credit, CPI and event against both banks")
    if (HERE / "top_up_insurance.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Insurance funding evidence changed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-top-up-insurance.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            check=True)
    check(list(map(json.loads, result.stdout.splitlines())))
