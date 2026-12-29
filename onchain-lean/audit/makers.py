"""Match independent publication receipts on both maker identities, by selector."""
import argparse
import csv
import difflib
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
EXPECTED = HERE / "makers.tsv"
sys.path.insert(0, str(ROOT / "tests/reference"))
from maker_receipts import expected


def replay(rust_dir, publish):
    with (HERE / "handlers.tsv").open() as f:
        selector, = [r["selector"] for r in csv.DictReader(f, delimiter="\t")
                     if r["program"] == "maker" and r["instruction"] == "publish"]
    cmd = ["node", "--import", "tsx", "tests/rpc-contract/lean-maker.ts", rust_dir, publish]
    signed = subprocess.run(cmd, cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True)
    banks = list(map(json.loads, signed.stdout.splitlines()))
    # Exclude observed effects, resource samples and scenario names from both predictions.
    fields = ("program", "accounts", "pdas", "ix", "time", "slot")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run", HERE / "MakerBank.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True, input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    groups = {"maker-a": {}, "maker-b": {}}
    for bank, args, row in zip(banks, inputs, host.stdout.splitlines(), strict=True):
        side, label = bank["name"], bank["label"]
        if bytes(args["ix"][:8]).hex() != selector or label in groups[side]:
            raise ValueError(f"Unexpected selector or duplicate case {side} {label}")
        err, post, events = expected(args)
        if (err, post, events) != (bank["error"], bank["post"], bank["events"]):
            raise ValueError(f"Independent receipt mismatch for {side} {label}")
        if json.loads(row) != dict(accepted=err is None, post=[a["data"] for a in post], events=events):
            raise ValueError(f"Lean host mismatch for {side} {label}")
        groups[side][label] = bank
    first, second = groups.values()
    if not first or first.keys() != second.keys():
        raise ValueError("Expected the same set of cases for both maker identities")
    if any(first[k]["program"] == second[k]["program"] for k in first):
        raise ValueError("Expected distinct producer IDs")
    lines = ["identity\tinstruction\tselector\tcommits\trefusals\tsecond_bank\tmax_lean_cu\tmax_rust_cu\tmax_bytes\tmax_keys"]
    for side, group in groups.items():
        commits = sum(b["error"] is None for b in group.values())
        if not 0 < commits < len(group):
            raise ValueError(f"Missing publication commits or refusals for {side}")
        peaks = [max(b[k] for b in group.values()) for k in ("lean", "rust", "size", "keys")]
        lines.append("\t".join(map(str, (side, "publish", selector, commits, len(group)-commits,
                                       len(group), *peaks))))
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust_dir", type=Path)
    parser.add_argument("publish", type=Path)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    actual = replay(args.rust_dir.resolve(), args.publish.resolve())
    if args.write:
        EXPECTED.write_text(actual)
    elif actual != EXPECTED.read_text():
        raise SystemExit("".join(difflib.unified_diff(EXPECTED.read_text().splitlines(True),
                                                       actual.splitlines(True))))
    print(actual, end="")
