"""Replay the financial engine. Coverage is per selector, independent of case names."""

import argparse
import csv
import difflib
import subprocess
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
EXPECTED = HERE / "engine.tsv"


def replay(rust_dir: Path, owner: Path) -> str:
    with (HERE / "handlers.tsv").open() as register:
        group = [row for row in csv.DictReader(register, delimiter="\t") if row["pr"] == "3"]
    names = {row["selector"]: row["instruction"] for row in group}
    if len(group) != 34 or len(names) != len(group):
        raise ValueError("expected 34 distinct engine selectors")
    route = subprocess.run(
        ["lake", "env", "lean", "-DwarningAsError=true", "--run", "audit/EngineTable.lean"],
        cwd=HERE.parent, check=True, text=True, stdout=subprocess.PIPE,
    )
    entries = {}
    for line in route.stdout.splitlines():
        name, *tag = line.split()
        entries[bytes(map(int, tag)).hex()] = name
    if len(route.stdout.splitlines()) != len(names) or names != entries:
        raise ValueError("the Lean dispatcher differs from the registered selectors")
    cases = defaultdict(list)
    seen = set()
    clearing = rust_dir / "rivalt_v03_clearing.so"
    for driver, program in (("cash", owner), ("admin", owner.with_name("govern.so"))):
        cmd = ["node", "--import", "tsx", f"tests/rpc-contract/lean-{driver}.ts", clearing, program]
        if driver == "admin":
            cmd.extend(owner.with_name(f"{bank}.so") for bank in ("create", "register", "observe", "activate", "fund", "release"))
        else:
            cmd.append(owner.with_name("cash.so"))
        trace = subprocess.run(cmd, cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True)
        for line in trace.stdout.splitlines():
            name, result, calls, rust, size, keys, second, selector = line.split()
            if name in seen or selector not in names:
                raise ValueError(line)
            seen.add(name)
            lean = int(second)
            if min(int(rust), int(size), int(keys)) <= 0 or min(int(calls), lean) < 0:
                raise ValueError(line)
            if result not in ("commit", "rent") and not result.isdecimal():
                raise ValueError(line)
            cases[selector].append((result == "commit", lean, int(rust), int(size), int(keys)))
    table = ["instruction\tselector\tcommits\trefusals\tsecond_bank\tmax_lean_cu\tmax_rust_cu\tmax_bytes\tmax_keys"]
    for selector, instruction in sorted(names.items(), key=lambda item: item[1]):
        rows = cases[selector]
        commits = sum(row[0] for row in rows)
        dual = sum(row[1] > 0 for row in rows)
        if not 0 < commits < len(rows) or dual != len(rows):
            raise ValueError(f"incomplete signed replay for {instruction}")
        peaks = [max(row[i] for row in rows) for i in range(1, 5)]
        table.append("\t".join(map(str, (instruction, selector, commits, len(rows)-commits, dual, *peaks))))
    return "\n".join(table) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rust_dir", type=Path)
    parser.add_argument("owner", type=Path)
    parser.add_argument("--write", action="store_true", help="update the review snapshot")
    args = parser.parse_args()
    actual = replay(args.rust_dir.resolve(), args.owner.resolve())
    if args.write:
        EXPECTED.write_text(actual)
    expected = EXPECTED.read_text()
    if expected != actual:
        raise SystemExit("".join(difflib.unified_diff(
            expected.splitlines(True), actual.splitlines(True), "reviewed", "current"
        )))
    rows = list(csv.DictReader(actual.splitlines(), delimiter="\t"))
    for field in ("commits", "refusals", "second_bank"):
        print(field, sum(int(row[field]) for row in rows))
    print(len(rows), "selectors with signed comparisons")


if __name__ == "__main__":
    main()
