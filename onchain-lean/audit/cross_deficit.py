"""Compare cross deficit outcomes against the independent ledger and Lean model."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from cross_deficit import record_cross_deficit


def check(banks, *, rust_only=False):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "record_cross_deficit"]
    if len({b["label"] for b in banks}) != len(banks):
        raise ValueError("Repeated cross deficit fixture")
    fields = ("program", "accounts", "ix", "pdas", "slot", "now", "base", "rate")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-M2650", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "cross_deficit_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    lines = host.stdout.splitlines()
    if len(lines) != len(banks):
        raise ValueError("Incomplete Lean host comparison")
    for b, args, line in zip(banks, inputs, lines, strict=True):
        if bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError("Unexpected cross deficit selector")
        receipt = record_cross_deficit(args)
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
    for label in ("long", "short", "flat", "funding", "lastAtom", "restrictedGain",
                  "reservations", "three", "order", "prior", "pending", "recovery", "finalSpace",
                  "clockEdge", "width16", "mixed16", "long-2", "marginShort", "preserved",
                  "lastCounters", "limit", "lastClaim"):
        if results[label] is not None:
            raise ValueError(f"Missing cross deficit transition for {label}")
    for label, code in (("discountOnly", 6033), ("allHeld", 6033), ("empty", 6033),
                        ("noRoom", 6042), ("marginLimit", 6010), ("staleStep", 6042),
                        ("stepLimit", 6010), ("staleMargin", 6042), ("width17", 6012),
                        ("lateMissing", 6027), ("lateCounter", 6010), ("lateLoss", 6010),
                        ("extraDomain", 6028), ("repeatedDomain", 6008), ("duplicate", 6027), ("unsorted", 6027), ("staleCredit", 6018),
                        ("laterReadonly", 6028), ("laterExtra", 6028), ("unused", 6028)):
        if results[label] != {"Custom": code}:
            raise ValueError(f"Changed cross deficit refusal for {label}")
    attempted = {b["label"]: len(b["events"]) for b in banks if b["error"] and b["events"]}
    if attempted != {"noRoom": 1, "stepLimit": 1, "marginLimit": 1, "unused": 1,
                     "sessionShort": 2, "laterReadonly": 1, "laterExtra": 2,
                     "extraDomain": 1, "lateCounter": 1, "lateLoss": 1}:
        raise ValueError("Attempted event prefix changed")
    commits = sum(b["error"] is None for b in banks)
    if rust_only:
        if any("lean" in b for b in banks):
            raise ValueError("Unexpected paired row in Rust baseline")
        print(f"Rust baseline and models only. {commits} commits, {len(banks)-commits} refusals, "
              f"{len(attempted)} refused with events, {max(b['rust'] for b in banks)} peak Rust CU")
        return
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "record_cross_deficit\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Checked all slots, market holds, post-policy surplus and attempted event prefixes")
    if (HERE / "cross_deficit.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Cross deficit evidence changed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures", nargs="?")
    parser.add_argument("--rust-only", action="store_true",
                        help="Run Rust and both models without claiming paired Lean ELF evidence")
    args = parser.parse_args()
    if args.rust_only == (args.fixtures is not None):
        parser.error("Pass the Lean fixture directory or explicitly select --rust-only")
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-cross-deficit.ts",
                             args.rust, "--rust-only" if args.rust_only else args.fixtures],
                            cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True)
    check(list(map(json.loads, result.stdout.splitlines())), rust_only=args.rust_only)
