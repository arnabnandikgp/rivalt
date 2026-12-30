"""Match publication, creation and read-only quote receipts on both maker identities, by selector."""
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
from maker_receipts import create, expected, manage, quote


def replay(rust_dir, artifact, instruction, caller=None):
    with (HERE / "handlers.tsv").open() as f:
        selector, = [r["selector"] for r in csv.DictReader(f, delimiter="\t")
                     if r["program"] == "maker" and r["instruction"] == instruction]
    cmd = ["node", "--import", "tsx", "tests/rpc-contract/lean-maker.ts", rust_dir, artifact]
    if instruction == "create_book":
        cmd.append("--book")
    elif instruction == "quote":
        cmd.append("--quote")
    elif instruction == "manage":
        cmd.extend(["--manage", caller])
    signed = subprocess.run(cmd, cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True)
    banks = list(map(json.loads, signed.stdout.splitlines()))
    # Exclude observed effects, resource samples and scenario names from both predictions.
    fields = ("program", "accounts", "pdas", "ix", "time", "slot", "rate", "base")
    inputs = [{k: b[k] for k in fields} for b in banks]
    cmd = ["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run", HERE / "MakerBank.lean"]
    host = subprocess.run(cmd, cwd=ROOT, text=True, input="".join(json.dumps(b)+"\n" for b in inputs),
                          stdout=subprocess.PIPE, check=True)
    groups = {"maker-a": {}, "maker-b": {}}
    for bank, args, row in zip(banks, inputs, host.stdout.splitlines(), strict=True):
        side, label = bank["name"], bank["label"]
        if bytes(args["ix"][:8]).hex() != selector or label in groups[side]:
            raise ValueError(f"Unexpected selector or duplicate case {side} {label}")
        if instruction == "create_book":
            err, post, events, calls = create(args)
        elif instruction == "quote":
            err, reply = quote(args)
            post, events, calls = args["accounts"], [], []
            if bank["reply"] != reply:
                raise ValueError(f"Independent quote mismatch for {side} {label}")
        elif instruction == "manage":
            err, post, events, calls = manage(args, bank["nested"])
        else:
            err, post, events = expected(args)
            calls = []
        if (err, post, events, calls) != (bank["error"], bank["post"], bank["events"], bank["calls"]):
            raise ValueError(f"Independent receipt mismatch for {side} {label}")
        prediction = dict(accepted=err is None, post=[a["data"] for a in post],
                          funds=[int(a["lamports"]) for a in post],
                          owners=[a["program"] for a in post], events=events)
        if instruction == "create_book":
            prediction["committedEvents"] = events if err is None else []
        elif instruction == "quote":
            prediction["reply"] = reply
        if json.loads(row) != prediction:
            raise ValueError(f"Lean host mismatch for {side} {label}")
        groups[side][label] = bank
    first, second = groups.values()
    if not first or first.keys() != second.keys():
        raise ValueError("Expected the same set of cases for both maker identities")
    if any(first[k]["program"] == second[k]["program"] for k in first):
        raise ValueError("Expected distinct producer IDs")
    lines = []
    for side, group in groups.items():
        commits = sum(b["error"] is None for b in group.values())
        if not 0 < commits < len(group):
            raise ValueError(f"Missing {instruction} commits or refusals for {side}")
        if instruction == "create_book":
            attempts = {len(b["calls"]) for b in group.values() if b["error"] is not None}
            late = [b for b in group.values() if b["error"] == "InsufficientFundsForRent"]
            if len(late) != 2 or any(len(b["events"]) != 1 or len(b["calls"]) != 2 for b in late):
                raise ValueError(f"Missing post-event rent rollback for {side}")
            if attempts != {0, 1, 2}:
                raise ValueError(f"Missing creation refusal stage for {side}")
        if instruction == "manage":
            modes = {(g["nested"], g["error"] is None) for g in group.values()}
            if modes != {(True, True), (True, False), (False, False)}:
                raise ValueError(f"Missing maker CPI or direct refusal for {side}")
        peaks = [max(b[k] for b in group.values()) for k in ("lean", "rust", "size", "keys")]
        lines.append("\t".join(map(str, (side, instruction, selector, commits, len(group)-commits,
                                       len(group), *peaks))))
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("rust_dir", type=Path)
    parser.add_argument("publish", type=Path)
    parser.add_argument("book", type=Path)
    parser.add_argument("quote", type=Path)
    parser.add_argument("manage", type=Path)
    parser.add_argument("caller", type=Path)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    actual = "identity\tinstruction\tselector\tcommits\trefusals\tsecond_bank\tmax_lean_cu\tmax_rust_cu\tmax_bytes\tmax_keys\n"
    actual += replay(args.rust_dir.resolve(), args.publish.resolve(), "publish")
    actual += replay(args.rust_dir.resolve(), args.book.resolve(), "create_book")
    actual += replay(args.rust_dir.resolve(), args.quote.resolve(), "quote")
    actual += replay(args.rust_dir.resolve(), args.manage.resolve(), "manage", args.caller.resolve())
    if args.write:
        EXPECTED.write_text(actual)
    elif actual != EXPECTED.read_text():
        raise SystemExit("".join(difflib.unified_diff(EXPECTED.read_text().splitlines(True),
                                                       actual.splitlines(True))))
    print(actual, end="")
