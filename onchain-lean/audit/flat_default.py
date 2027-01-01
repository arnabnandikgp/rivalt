"""Cross-check the flat default on identical signed v1 banks and two host models."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from flat_default import flat_default


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "insure_flat_default"]
    if len({b["label"] for b in banks}) != len(banks):
        raise ValueError("Repeated flat default fixture")
    fields = ("program", "accounts", "ix", "pdas", "slot", "now")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "flat_default_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    lines = host.stdout.splitlines()
    if len(lines) != len(banks):
        raise ValueError("Incomplete Lean host comparison")
    for b, args, line in zip(banks, inputs, lines, strict=True):
        if bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError("Unexpected flat default selector")
        receipt = flat_default(args)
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
    assert len(banks) == 471
    for label in ("refund", "exact", "carry", "zeroNet", "different", "trailing", "staged",
                  "pendingOrders", "paused", "recovery", "rollover", "boundary", "exhaustedGross",
                  "fullyFunded", "high", "large", "signed", "highDrawn", "capPool"):
        assert results[label] is None, label
    limbs = [b for b in banks if b["label"].startswith("limb-")]
    assert len(limbs) == 45 and all(not b["error"] for b in limbs)
    for i in range(1, 19):
        for j in range(i):
            assert results[f"repeat-{i}-{j}"] is not None
    for label, code in (("shortFunded", 6037), ("regressed", 6037), ("decimals", 18),
                        ("frozen11", 17), ("cash", 6012), ("invalidCash", 6013),
                        ("zero", 6033), ("record", 6023), ("unrestricted", 6034)):
        assert results[label] == {"Custom": code}, label
    late = {b["label"] for b in banks if b["calls"] and b["error"]}
    assert late == {"badDrawn", "badRefunded", "badWritten", "late", "decimals", "frozen11",
                    "frozen14"} | {f"exhausted-{i}" for i in (4, 7, 8, 12, 15, 16)}
    for b in banks:
        assert not b["error"] or (b["post"] == b["accounts"] and not b["events"])
        if b["label"] in {"refund", "zeroNet", "late"}:
            assert len(b["calls"]) == 2
        if b["label"] in {"exact", "noRefund", "decimals"}:
            assert len(b["calls"]) == 1
    commits = sum(b["error"] is None for b in banks)
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "insure_flat_default\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Checked flat debt, gross budget, funded draw, source-specific refund, event and rollback")
    if (HERE / "flat_default.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Flat default evidence changed")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable the reference model assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-flat-default.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            check=True)
    check(list(map(json.loads, result.stdout.splitlines())))
