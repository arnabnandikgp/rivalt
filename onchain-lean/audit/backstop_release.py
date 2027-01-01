"""Cross-check the backstop release on identical signed v1 banks and two host models."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from backstop_release import release


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "release_backstop"]
    if len({b["label"] for b in banks}) != len(banks):
        raise ValueError("Repeated backstop release fixture")
    fields = ("program", "accounts", "ix", "pdas", "now", "slot")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "backstop_release_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    lines = host.stdout.splitlines()
    if len(lines) != len(banks):
        raise ValueError("Incomplete Lean host comparison")
    for b, args, line in zip(banks, inputs, lines, strict=True):
        if bytes(args["ix"][:8]) != selector[:len(args["ix"])]:
            raise ValueError("Unexpected backstop release selector")
        error, post, events = release(args)
        if (error, post, [], events) != (b["error"], b["post"], b["calls"], b["events"]):
            raise ValueError(f"Independent receipt mismatch for {b['label']}")
        expected = dict(accepted=error is None, post=[r["data"] for r in post],
                        events=events, funds=[int(r["lamports"]) for r in post],
                        owners=[r["program"] for r in post])
        if json.loads(line) != expected:
            raise ValueError(f"Lean host mismatch for {b['label']}")
    results = {b["label"]: b["error"] for b in banks}
    for label in ("at-deadline", "only-carry", "empty", "full-fraction", "exact-carry", "return-all",
                  "orders-only", "slots-17", "witness-8-7-6"):
        if results[label] is not None:
            raise ValueError(f"Missing backstop success for {label}")
    for label, code in (("now-54", 6038), ("late-limit", 6009), ("no-pool", 6013),
                        ("orders-fraction", 6012), ("field-4-81", 6023),
                        ("counter-1", 6010), ("alias-2", 2040)):
        if results[label] != {"Custom": code}:
            raise ValueError(f"Changed refusal for {label}")
    provisional = {b["label"] for b in banks if b["error"] is not None and b["events"]}
    if not {"late-limit", "counter-1", "counter-2", "counter-3", "counter-5"} <= provisional:
        raise ValueError("Missing post-residual refusal")
    commits = sum(b["error"] is None for b in banks)
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "release_backstop\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Checked release, capacity, principal, residual carries, ordered events and rollback against both banks")
    if (HERE / "backstop_release.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Backstop release evidence changed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-backstop-release.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            check=True)
    check(list(map(json.loads, result.stdout.splitlines())))
