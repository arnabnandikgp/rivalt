"""Compare isolated default outcomes against the independent ledger and Lean model."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from default_pending import record_default_pending


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "record_default_pending"]
    if len({b["label"] for b in banks}) != len(banks):
        raise ValueError("Repeated isolated default fixture")
    fields = ("program", "accounts", "ix", "pdas", "slot", "now", "base", "rate")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "default_pending_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    lines = host.stdout.splitlines()
    if len(lines) != len(banks):
        raise ValueError("Incomplete Lean host comparison")
    for b, args, line in zip(banks, inputs, lines, strict=True):
        if bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError("Unexpected isolated default selector")
        receipt = record_default_pending(args)
        if receipt != {k: b[k] for k in receipt}:
            raise ValueError(f"Independent receipt mismatch for {b['label']}")
        post = receipt["post"]
        expected = dict(accepted=receipt["error"] is None, post=[r["data"] for r in post],
                        events=receipt["events"],
                        funds=[int(r["lamports"]) for r in post],
                        owners=[r["program"] for r in post])
        if json.loads(line) != expected:
            raise ValueError(f"Lean host mismatch for {b['label']}")
    results = {b["label"]: b["error"] for b in banks}
    for label in ("long", "short", "individual", "flat", "flatShortfall", "flatIndividual",
                  "flatNoTick", "individualRecord", "indexedOrders", "join", "joinNoCount",
                  "newEpoch", "lastEpoch", "lateState", "tiny", "group", "writable", "prefunded",
                  "surplus", "paid", "empty", "halt", "boundary", "limit", "lowPage",
                  "stateSuffix", "snapshotSuffix", "isolatedSuffix", "executionSuffix"):
        if results[label] is not None:
            raise ValueError(f"Missing default record for {label}")
    for label, code in (("wrongEpoch", 6034), ("wrongJoin", 6034), ("already", 6020),
                        ("exhaustedSequence", 6010), ("exhaustedRevision", 6010),
                        ("exhaustedEpoch", 6010), ("exhaustedJoinEpoch", 6010),
                        ("exhaustedJoinPolicy", 6010), ("inactive", 6007), ("flatSolvent", 6033),
                        ("solvent", 6033), ("stale", 6018), ("retired", 6023), ("recovery", 6034),
                        ("extra", 6028), ("due", 6019), ("noPage", 6022), ("occupied", 0),
                        ("stateSuffixInactive", 6007), ("snapshotSuffixInactive", 6020),
                        ("isolatedSuffixInactive", 6005), ("executionSuffixCohort", 6023)):
        if results[label] != {"Custom": code}:
            raise ValueError(f"Changed default refusal for {label}")
    if results["floor"] != "InsufficientFundsForRent":
        raise ValueError("Missing final rent rollback")
    commits = sum(b["error"] is None for b in banks)
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "record_default_pending\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Checked payer rent, risk revision, deficit record, System calls and ordered event against both banks")
    if (HERE / "default_pending.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Default record evidence changed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-default-pending.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            check=True)
    check(list(map(json.loads, result.stdout.splitlines())))
