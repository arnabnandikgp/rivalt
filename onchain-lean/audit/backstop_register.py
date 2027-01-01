"""Check registration against the independent journal, Lean host and both signed banks."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from backstop_register import project


def check(banks):
    with (HERE / "handlers.tsv").open() as stream:
        selector, = [bytes.fromhex(r["selector"]) for r in csv.DictReader(stream, delimiter="\t")
                     if r["instruction"] == "register_backstop"]
    results = {b["label"]: b["error"] for b in banks}
    assert len(results) == len(banks) == 273
    assert all(results[f"allocation-{i}"] is None for i in range(27))
    assert all(results[f"repeat-{i}-{j}"] is not None for i in range(2, 11) for j in range(i))
    assert all(results[f"slots-{i}"] is None for i in (1, 2, 15, 16, 17, 32))
    for label in ("fresh", "maxima", "exact", "small", "suffix", "payer-drained",
                  "payer-tiny-unchanged", "topup-all", "last-leg-76", "last-leg-0"):
        assert results[label] is None, label
    for label, code in (("same-signer", 2040), ("assigned-over", 6011), ("topup-late", 6009),
                        ("source-overflow", 6010), ("last-leg-95", 6006)):
        assert results[label] == {"Custom": code}, label
    assert results["payer-tiny-partial"] == "InsufficientFundsForRent"
    assert results["truncated-slots"] == "InvalidAccountData"

    fields = ("program", "accounts", "ix", "pdas", "slot", "rate", "base")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
           HERE / "backstop_register_host.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True,
                          input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    for b, args, line in zip(banks, inputs, host.stdout.splitlines(), strict=True):
        label = b["label"]
        assert bytes(args["ix"][:8]) == selector[:len(args["ix"])], label
        error, post, calls, events = project(**args)
        assert error == b["error"], (label, error, b["error"])
        assert post == b["post"] and calls == b["calls"] and events == b["events"], label
        expected = dict(accepted=error is None, post=[r["data"] for r in post],
                        events=events, funds=[int(r["lamports"]) for r in post],
                        owners=[r["program"] for r in post])
        assert json.loads(line) == expected, (label, "Lean host")
    commits = sum(b["error"] is None for b in banks)
    row = [commits, len(banks)-commits, len(banks),
           *(max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys"))]
    actual = "register_backstop\t" + selector.hex() + "\t" + "\t".join(map(str, row))
    print(actual)
    print("Verified allocations, payer debit, budget, funded movement, ordered events and rollback")
    if (HERE / "backstop_register.tsv").read_text().splitlines()[1:] != [actual]:
        raise ValueError("Backstop registration evidence changed")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable the reference model assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("rust")
    parser.add_argument("fixtures")
    args = parser.parse_args()
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-backstop-register.ts",
                             args.rust, args.fixtures], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            check=True)
    check(list(map(json.loads, result.stdout.splitlines())))
