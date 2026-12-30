"""Compare the same signed capital instruction in two banks, Python and host Lean."""
import argparse
import csv
import difflib
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
EXPECTED = HERE / "capital.tsv"
sys.path.insert(0, str(ROOT / "tests/reference"))
from capital_receipts import retire


def replay(rust_dir, artifact):
    with (HERE / "handlers.tsv").open() as f:
        selector, = [r["selector"] for r in csv.DictReader(f, delimiter="\t")
                     if r["program"] == "clearing" and r["instruction"] == "retire_maker"]
    driver = ["node", "--import", "tsx", "tests/rpc-contract/lean-capital.ts", rust_dir, artifact]
    result = subprocess.run(driver, cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True)
    banks = list(map(json.loads, result.stdout.splitlines()))
    # Give neither prediction the label, transaction result nor CU sample.
    fields = ("program", "accounts", "pdas", "ix", "time", "slot", "rate", "base")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run", HERE / "MakerBank.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True, input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    seen = set()
    for bank, args, row in zip(banks, inputs, host.stdout.splitlines(), strict=True):
        label = bank["label"]
        if bytes(args["ix"][:8]).hex() != selector or label in seen:
            raise ValueError(f"Wrong selector or repeated case {label}")
        seen.add(label)
        error, post = retire(args)
        if error != bank["error"] or post != bank["post"]:
            raise ValueError(f"Independent retirement mismatch for {label}")
        expected = dict(accepted=error is None, post=[a["data"] for a in post], events=[],
                        owners=[a["program"] for a in post], funds=[int(a["lamports"]) for a in post])
        if json.loads(row) != expected:
            raise ValueError(f"Lean host mismatch for {label}")
    commits = sum(b["error"] is None for b in banks)
    if not 0 < commits < len(banks) or any(min(b["rust"], b["lean"]) <= 0 for b in banks):
        raise ValueError("Incomplete capital comparison")
    peaks = [max(b[k] for b in banks) for k in ("lean", "rust", "size", "keys")]
    header = "instruction\tselector\tcommits\trefusals\tsecond_bank\tmax_lean_cu\tmax_rust_cu\tmax_bytes\tmax_keys\n"
    return header + "\t".join(map(str, ("retire_maker", selector, commits, len(banks)-commits, len(banks), *peaks))) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rust_dir", type=Path)
    parser.add_argument("artifact", type=Path)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    actual = replay(args.rust_dir.resolve(), args.artifact.resolve())
    if args.write:
        EXPECTED.write_text(actual)
    elif actual != EXPECTED.read_text():
        raise SystemExit("".join(difflib.unified_diff(EXPECTED.read_text().splitlines(True),
                                                       actual.splitlines(True))))
    print(actual, end="")
