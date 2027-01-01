"""Compare cancellation receipts. A Rust-only run never counts as paired Lean execution."""
import argparse
import csv
from base64 import b64decode
from collections import Counter
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from cancellations import cancel  # noqa: E402
from flat_placements import read, tag  # noqa: E402

PROFILES = ("cross", "legacy", "packed")
CASES = {
    *(f"mask {i}" for i in range(8)), *(f"padding {i}" for i in range(4)),
    "grant boundary", "order slot", "order time", "healthy keeper", "breach keeper",
    "equality", "just solvent", "owner", "old generation", "zero hold", "unspent risk", "stale revision", "last revision",
    "execution limit", "margin limit", "hold short", "extra witness", "appended arguments",
}

CROSS = {
    *(f"width {i}" for i in range(16)), *(f"full index {i}" for i in range(16)),
    "same market sibling", "slot short", "zero count",
}


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def run(directory, corrected=False, lean=None):
    command = ["node", "--import", "tsx", "tests/rpc-contract/lean-cancellation.ts",
               str(directory.resolve())]
    if corrected:
        command.append("--correction")
    if lean:
        command.append(str(lean.resolve()))
    result = subprocess.run(command, cwd=ROOT, stdout=subprocess.PIPE, text=True, check=True)
    return compare([json.loads(line) for line in result.stdout.splitlines()], corrected, bool(lean))


def compare(rows, corrected, paired):
    groups = {}
    for row in rows:
        key = row["profile"], row["label"], row["round"]
        require(key not in groups and key[-1] in (0, 1), ("unexpected attempt", key))
        groups[key] = row
        instruction = "cancel_packed_order" if key[0] == "packed" else "cancel_resting_order"
        require(b64decode(row["ix"])[:8] == tag(f"global:{instruction}"), ("wrong selector", key))
        ref = cancel(row["before"], row["ix"], row["slot"], row["time"], corrected=corrected)
        for field, expected in ref.items():
            require(expected == row[field], (key, field))
        require(0 < row["wire"] <= 4096 and 0 < row["keys"] <= 64, ("wire", key))
        require(0 < row["cu"] <= 1400000, ("Rust CU", key))
        require(("leanCu" in row) == paired, ("second bank", key))
        if paired:
            require(0 < row["leanCu"] <= 1400000, ("Lean CU", key))
        if row["round"]:
            prior = groups[key[0], key[1], 0]
            require(prior["error"] is None and prior["post"] == row["before"]
                    and prior["ix"] == row["ix"] and prior["messageHash"] != row["messageHash"],
                    ("repeat input", key))
            require(row["error"] == {"Custom": 6025}, ("repeat released", key))
    planned = {(p, c) for p in PROFILES for c in CASES} | {("cross", c) for c in CROSS}
    require({k[:2] for k in groups if k[-1] == 0} == planned, "cancellation coverage")
    for profile in PROFILES:
        require(groups[profile, "equality", 0]["error"] is None and
                groups[profile, "just solvent", 0]["error"] == {"Custom": 6001},
                ("maintenance boundary", profile))
        require(groups[profile, "old generation", 0]["error"] is None,
                ("old generation release", profile))
    for i in range(16):
        for label, size, index in ((f"width {i}", i, i//2), (f"full index {i}", 16, i)):
            tx = groups["cross", label, 0]
            data = [b64decode(a["data"]) for a in tx["before"]]
            require(read(data[4], 150, 4) == size, ("wrong width", label))
            if size:
                require(tx["error"] is None and read(data[4], 154+96*index, 4) == read(data[2], 42, 4),
                        ("wrong selected slot", label))
            else:
                require(tx["error"] == {"Custom": 6027}, "empty margin")
    require({k[:2] for k in groups if k[-1]} ==
            {k[:2] for k, r in groups.items() if not r["error"]}, "missing repeat")
    return groups


def difference(pinned, corrected):
    expected = {(p, f"mask {i}", 0) for p in PROFILES for i in (1, 2, 5, 6)}
    changes = set()
    for key in pinned.keys() & corrected.keys():
        a, b = pinned[key], corrected[key]
        require(all(a[k] == b[k] for k in ("messageHash", "before", "slot", "time", "ix")),
                ("different control input", key))
        if a["error"] != b["error"]:
            changes.add(key)
        else:
            require(a["post"] == b["post"] and a["events"] == b["events"],
                    ("different control output", key))
    require(changes == expected, ("unexplained correction differences", changes ^ expected))
    for only, other in ((pinned, corrected), (corrected, pinned)):
        for p, c, n in only.keys() - other.keys():
            require(n == 1 and (p, c, 0) in changes and other[p, c, 0]["error"],
                    ("unpaired attempt", p, c, n))


def summarize(groups, name, paired):
    with (HERE / "cancel-rust.tsv").open() as f:
        baseline = [row for row in csv.DictReader(f, delimiter="\t") if row["rust"] == name]
    require([row["profile"] for row in baseline] == list(PROFILES), ("manifest", name))
    if paired:
        with (HERE / "cancel-paired.tsv").open() as f:
            comparisons = [row for row in csv.DictReader(f, delimiter="\t") if row["rust"] == name]
        require([row["profile"] for row in comparisons] == list(PROFILES), ("paired manifest", name))
    for profile in PROFILES:
        rows = [v for k, v in groups.items() if k[0] == profile]
        commits = sum(r["error"] is None for r in rows)
        late = Counter(r["error"]["Custom"] for r in rows if r["error"] and r["events"])
        require((commits, len(rows)) == ((49, 114) if profile == "cross" else (17, 47)),
                ("outcome coverage", name, profile))
        require(late == ({} if profile == "cross" else {6010: 1, 6028: 1}), "late log coverage")
        maxima = [max(r[k] for r in rows) for k in ("cu", "wire", "keys")]
        counts = [commits, len(rows)-commits, sum(r["round"] for r in rows), sum(late.values()), *maxima]
        control = baseline[PROFILES.index(profile)]
        expected = [int(control[f]) for f in ("commits", "refusals", "repeats", "late_logs",
                                              "max_rust_cu", "max_bytes", "max_keys")]
        require(counts == expected, ("changed signed results", name, profile, counts))
        peak = max(r["leanCu"] for r in rows) if paired else "-"
        if paired:
            require(comparisons[PROFILES.index(profile)] == dict(control, max_lean_cu=str(peak)),
                    ("changed paired results", name, profile))
        print(name, profile, *counts, peak, sep="\t")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable the reference model assertions")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rust", type=Path, help="pinned local-unified deploy directory")
    parser.add_argument("--correction", type=Path, help="separate 9958e4c0 control directory")
    parser.add_argument("--lean", type=Path, help="optional comparison ELF for the pinned semantics")
    parser.add_argument("--lean-corrected", type=Path, help="optional comparison ELF for the correction")
    args = parser.parse_args()
    if args.lean_corrected and not args.correction:
        parser.error("--lean-corrected requires --correction")
    pinned = run(args.rust, lean=args.lean)
    print("rust\tprofile\tcommits\trefusals\trepeats\tlate_logs\tmax_rust_cu\tmax_bytes\tmax_keys\tmax_lean_cu")
    summarize(pinned, "pinned", bool(args.lean))
    if args.correction:
        correction = run(args.correction, True, args.lean_corrected)
        difference(pinned, correction)
        summarize(correction, "9958e4c0", bool(args.lean_corrected))
