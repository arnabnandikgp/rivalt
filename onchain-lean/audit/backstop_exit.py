"""Cross-check the backstop request on identical signed v1 banks and two host models."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from backstop_exit import request


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "request_backstop_exit"]
    if len({b["label"] for b in banks}) != len(banks):
        raise ValueError("Repeated backstop request fixture")
    fields = ("program", "accounts", "ix", "pdas", "now")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "backstop_exit_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    lines = host.stdout.splitlines()
    if len(lines) != len(banks):
        raise ValueError("Incomplete Lean host comparison")
    for b, args, line in zip(banks, inputs, lines, strict=True):
        if bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError("Unexpected backstop request selector")
        error, post, events = request(args)
        if (error, post, [], events) != (b["error"], b["post"], b["calls"], b["events"]):
            raise ValueError(f"Independent receipt mismatch for {b['label']}")
        expected = dict(accepted=error is None, post=[r["data"] for r in post],
                        events=events, funds=[int(r["lamports"]) for r in post],
                        owners=[r["program"] for r in post])
        if json.loads(line) != expected:
            raise ValueError(f"Lean host mismatch for {b['label']}")
    results = {b["label"]: b["error"] for b in banks}
    for label in ("last", "reserved", "suffix", "extra-slots", "cap-size-128"):
        if results[label] is not None:
            raise ValueError(f"Missing backstop success for {label}")
    for label, code in (("previous-1", 6038), ("priority", 6038),
                        ("sequence-18446744073709551615", 6010), ("extra-2", 2040)):
        if results[label] != {"Custom": code}:
            raise ValueError(f"Changed refusal for {label}")
    if results["slots-17"] != "InvalidAccountData":
        raise ValueError("Expected refusal for truncated vector")
    commits = sum(b["error"] is None for b in banks)
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "request_backstop_exit\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Checked notice, deadline, sequence, rollback and event against both banks")
    if (HERE / "backstop_exit.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Backstop notice evidence changed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-backstop-exit.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            check=True)
    check(list(map(json.loads, result.stdout.splitlines())))
