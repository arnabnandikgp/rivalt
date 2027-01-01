"""Cross-check the journal on identical signed v1 banks and two host models."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from journal_open import initialize


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "initialize_insurance_journal"]
    if len({b["label"] for b in banks}) != len(banks):
        raise ValueError("Repeated journal fixture")
    fields = ("program", "accounts", "ix", "pdas", "rate", "base")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "recovery_open_host.lean", "journal"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(dict(b, height=1, time="0"))+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    lines = host.stdout.splitlines()
    if len(lines) != len(banks):
        raise ValueError("Incomplete Lean host comparison")
    for b, args, line in zip(banks, inputs, lines, strict=True):
        if bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError("Unexpected journal selector")
        error, post, calls = initialize(args)
        if (error, post, calls, []) != (b["error"], b["post"], b["calls"], b["events"]):
            raise ValueError(f"Independent receipt mismatch for {b['label']}")
        expected = dict(accepted=error is None, called=bool(calls), post=[r["data"] for r in post],
                        events=[], funds=[int(r["lamports"]) for r in post],
                        owners=[r["program"] for r in post])
        if json.loads(line) != expected:
            raise ValueError(f"Lean host mismatch for {b['label']}")
    outcomes = {(b["error"] is None, len(b["calls"])) for b in banks}
    if outcomes != {(False, 0), *((ok, n) for ok in (False, True) for n in (1, 2, 3))}:
        raise ValueError("Missing creation or rollback")
    for label in ("one-lamport", "base-lamports", "exact-rent", "over-rent", "prefunded",
                  "drained-payer", "untouched-payer"):
        passed = next(b for b in banks if b["label"] == label)
        if passed["error"] is not None:
            raise ValueError(f"Missing prefunded success for {label}")
    results = {b["label"]: b["error"] for b in banks}
    if results["rent-one"] != "InsufficientFundsForRent" or results["field-4-42"] is not None:
        raise ValueError("Rent rollback or unvalidated vault-key boundary changed")
    if results["low-remainder"] != "InsufficientFundsForRent":
        raise ValueError("Changed low payer remainder boundary")
    if results["occupied-under-rent"] != {"Custom": 0}:
        raise ValueError("Changed occupied Allocate refusal")
    commits = sum(b["error"] is None for b in banks)
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "initialize_insurance_journal\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Fresh, prefunded and occupied destinations checked against both banks")
    if (HERE / "journal_open.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Journal evidence changed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-journal-open.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            check=True)
    check(list(map(json.loads, result.stdout.splitlines())))
