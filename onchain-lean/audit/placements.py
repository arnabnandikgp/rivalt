"""Compare signed Rust fixtures with a flat reference and the Lean row writer."""
from base64 import b64decode, b64encode
from collections import Counter
import json
from pathlib import Path
import subprocess
import sys

from cross_request import check_cross
from packed_selection import check_selection
from page_placement import check_pages
from placement_position import check_positions

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
from flat_placements import placement, snapshot_error


def main(rust):
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-placement.ts", rust],
                            cwd=ROOT, stdout=subprocess.PIPE, text=True, check=True)
    counts = Counter()
    records, resources, exits = [], [], []
    locations = set()
    banks = [json.loads(line) for line in result.stdout.splitlines()]
    check_selection([tx for tx in banks if tx["packed"]])
    check_positions(banks, snapshot_error)
    check_pages([tx for tx in banks if tx["packed"]], snapshot_error)
    check_cross([tx for tx in banks if not tx["packed"]], snapshot_error)
    for tx in banks:
        context = tx["packed"], tx["label"], tx["round"]
        prediction, record, entry = placement(tx["before"], tx["ix"], tx["slot"], tx["time"], tx["legacy"])
        for k, v in prediction.items():
            if tx[k] != v:
                if k == "post":
                    changed = [i for i, (a, b) in enumerate(zip(tx[k], v, strict=True)) if a != b]
                    raise ValueError(f"{context} post accounts {changed}")
                raise ValueError(f"{context} {k}: Rust {tx[k]}, predicted {v}")
        counts["packed" if tx["packed"] else "individual", "refuse" if tx["error"] else "commit"] += 1
        if entry:
            packed, complete, original = entry
            after = bytearray(original)
            after[101:109] = b64decode(tx["post"][7]["data"])[101:109]
            after[217:] = b64decode(tx["post"][8]["data"])[108:124]
            attempted = tx["events"][:-1] if record else tx["events"]
            exits.append((" ".join(map(str, [int(packed), int(complete), *original])),
                          str(tx["error"]["Custom"] if tx["error"] else 0),
                          b64encode(after).decode(),
                          "|".join("Program data: " + event for event in attempted)))
        if record:
            records.append(record)
            if tx["label"].startswith("location "):
                locations.add(int(tx["label"].split()[1]))
        resources.append((tx["wire"], tx["keys"], tx["cu"]))
    if locations != set(range(32)) or len(counts) != 4:
        raise ValueError("missing placement outcomes")
    lean = subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                           HERE / "PlacedRecords.lean"], input="".join(r[0]+"\n" for r in records),
                          text=True, capture_output=True, cwd=ROOT)
    if lean.returncode:
        raise ValueError(lean.stdout[-500:] + lean.stderr[-500:])
    expected = [part for r in records for part in r[1:]]
    if lean.stdout.splitlines() != expected:
        raise ValueError("Lean order, sibling bytes or event diverged")
    actual = subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                             HERE / "PlacementExit.lean"], input="".join(r[0]+"\n" for r in exits),
                            text=True, capture_output=True, cwd=ROOT)
    if actual.returncode:
        raise ValueError(actual.stdout[-500:] + actual.stderr[-500:])
    if actual.stdout.splitlines() != [part for r in exits for part in r[1:]]:
        raise ValueError("Lean completion counters or membership logs diverged")
    print(len(exits), "Lean exit controls", sum(x[1] != "0" for x in exits), "late refusals",
          sum(x[1] != "0" and bool(x[3]) for x in exits), "with retained logs")
    print(len(resources), "signed flat placements on local unified Rust", dict(counts))
    print("maxima bytes, keys, CU", *(max(v) for v in zip(*resources)))
    print(len(records), "Lean writer checks from pre-state and reference amounts")


if __name__ == "__main__":
    main(sys.argv[1])
