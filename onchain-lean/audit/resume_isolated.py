"""Paired local-unified refusals. Historical reopenings are a separate control."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from resume_isolated import SELECTOR, private_control, unified


def code(error):
    if isinstance(error, dict):
        return error["Custom"]
    return {"InvalidInstructionData": 3, "MissingRequiredSignature": 8,
            "NotEnoughAccountKeys": 11}[error] << 32


def check(banks, historical):
    with (HERE / "handlers.tsv").open() as stream:
        entry, = [r for r in csv.DictReader(stream, delimiter="\t")
                  if r["instruction"] == "resume_isolated"]
    if entry["unified"] != "refuse" or entry["selector"] != SELECTOR.hex():
        raise ValueError("Reopening profile or selector changed")
    shards = {f"registers-{n}" for n in (1, 2, 4, 8, 16, 32)}
    private = shards | {"stale-epoch", "stale-revision", "two-lot", "three-atom"}
    expected = (private | {f"accounts-{n}" for n in range(20)}
                | {f"prefix-{n}" for n in range(40)}
                | {"unsigned", "readonly", "suffix", "extra-risk", "other-hold",
                   "pool", "escalated", "last-sequence", "max-epoch", "max-revision",
                   "max-lots", "max-floor"})
    if sorted(row["label"] for row in banks) != sorted(expected):
        raise ValueError("Missing or repeated signed resumption cases")
    inputs = [dict(accounts=b["accounts"], ix=b["ix"]) for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "resume_isolated_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(i) + "\n" for i in inputs),
                          stdout=subprocess.PIPE, check=True)
    controls = {}
    for b, args, line in zip(banks, inputs, host.stdout.splitlines(), strict=True):
        label = b["label"]
        if bytes(args["ix"][:8]) != SELECTOR[:len(args["ix"])]:
            raise ValueError(f"Wrong instruction at {label}")
        if label in shards and len(args["accounts"]) != 19 + int(label.split("-")[1]):
            raise ValueError(f"Wrong register count at {label}")
        if label.startswith("prefix-") and len(args["ix"]) != int(label.split("-")[1]):
            raise ValueError(f"Wrong instruction length at {label}")
        if label.startswith("accounts-") and len(args["accounts"]) != int(label.split("-")[1]):
            raise ValueError(f"Wrong account count at {label}")
        prediction = unified(args)
        if b["error"] is None or prediction != {k: b[k] for k in prediction}:
            raise ValueError(f"Unified refusal mismatch for {label}")
        if label in private and b["error"] != {"Custom": 6000}:
            raise ValueError(f"Expected the unified profile gate for {label}")
        prediction["code"] = code(prediction.pop("error"))
        if json.loads(line) != prediction:
            raise ValueError(f"Lean host mismatch for {label}")
        if "historical" in b:
            control = private_control(args)
            if control != {k: b["historical"][k] for k in control}:
                raise ValueError(f"Private control mismatch for {label}")
            controls[label] = b["historical"]["error"]
    if historical:
        wanted = {k: None for k in shards}
        wanted.update({"stale-epoch": {"Custom": 6034}, "stale-revision": {"Custom": 6034},
                       "two-lot": {"Custom": 6011}, "three-atom": {"Custom": 6013}})
        if controls != wanted:
            raise ValueError("Historical private replay changed")
        print("Historical control only: 6 reopenings, 4 refusals, no unified credits")
    elif controls:
        raise ValueError("Unexpected private results in unified run")
    row = [0, len(banks), len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "resume_isolated\t" + SELECTOR.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    if (HERE / "resume_isolated.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Resumption evidence changed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    parser.add_argument("--private-control", type=Path,
                        help="Optional historical local-recovery ELF from docs/design/recovery.md")
    args = parser.parse_args()
    command = ["node", "--import", "tsx", "tests/rpc-contract/lean-resume-isolated.ts",
               args.rust, args.fixtures]
    if args.private_control:
        command.append(str(args.private_control.resolve()))
    output = subprocess.run(command, cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True)
    check(list(map(json.loads, output.stdout.splitlines())), bool(args.private_control))
