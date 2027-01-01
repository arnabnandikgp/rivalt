"""Cross-check the cohort liquidation on identical signed v1 banks and two host models."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from cohort_close import cohort_close


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "liquidate_cohort"]
    if len({b["label"] for b in banks}) != len(banks):
        raise ValueError("Repeated cohort liquidation fixture")
    fields = ("program", "accounts", "ix", "pdas", "slot", "now", "rate", "base")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-M", "2800", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "cohort_close_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    lines = host.stdout.splitlines()
    if len(lines) != len(banks):
        raise ValueError("Incomplete Lean host comparison")
    for b, args, line in zip(banks, inputs, lines, strict=True):
        if bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError("Unexpected cohort liquidation selector")
        receipt = cohort_close(args)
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
    assert len(banks) == 459
    for label in ("long", "short", "exactGain", "exactLoss", "shortGain", "shortLoss", "old",
                  "close", "flip", "shortFlip", "reduce", "closingGain", "closingLoss",
                  "fractionalClose", "fractionalCash", "maxFraction", "duplicatePageRead",
                  "negativeTick", "negativeShort", "pageBoundary", "lastOffset", "low", "nearHigh",
                  "shortLow", "maintenance", "shortMaintenance", "nonIntegralDraw", "noDraw",
                  "oneMember", "group", "orders", "noNotice", "capacity", "floor", "reduced",
                  "clockEdge", "sourceElsewhere", "reversed", "sharedDestination", "atInsurance",
                  "exactLimit", "epochRoll", "noTransfer", "prefund", "fullyFunded", "suffix"):
        assert results[label] is None, label
    for i in range(1, 24):
        for j in range(i+1, 24):
            assert results[f"alias-{i}-{j}"] is not None
    for label, code in (("high", 6011), ("shortHigh", 6011), ("below", 6011), ("reserved", 6011),
                        ("oneExtraSubatom", 6013), ("aboveMaintenance", 6039), ("underFloor", 6011),
                        ("oldGeneration", 6023), ("pageFull", 6024), ("latePosition", 6010),
                        ("genMax", 6010), ("noInsurance", 6037), ("needPool", 6035), ("refund", 6037)):
        assert results[label] == {"Custom": code}, label
    for b in banks:
        assert len(b["calls"]) <= 7
        if b["error"]:
            assert b["post"] == b["accounts"]
            if b["label"] in ("oldGeneration", "damagedOld", "pageFull"):
                assert [len(x) for x in b["events"]] == [373]
            elif b["label"] in ("latePosition", "lateNonce", "lateMargin"):
                assert [len(x) for x in b["events"]] == [373, 237 if b['label'] == 'latePosition' else 163]
            else:
                assert not b["events"]
        else:
            assert len(b["events"]) == 2 and len(b["events"][0]) == 373
            assert len(b["events"][1]) in (89, 163, 237)
            expected = {7, 10, 16, 17, 18, 20, 21} | set(range(23, len(b["accounts"])))
            if b["label"] != "fullyFunded":
                expected.add(0)
            if int.from_bytes(bytes(b["post"][20]["data"][298:306]), "little"):
                expected |= {3, 6, 9, 11}
            changed = {i for i, (x, y) in enumerate(zip(b["accounts"], b["post"], strict=True)) if x != y}
            assert changed == expected, b["label"]
    commits = sum(b["error"] is None for b in banks)
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "liquidate_cohort\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Checked cohort interval, capacity, exact cash, rent and draw, page writes, both events and rollback")
    if (HERE / "cohort_close.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Cohort liquidation evidence changed")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable the reference model assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-cohort-close.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            check=True)
    check(list(map(json.loads, result.stdout.splitlines())))
