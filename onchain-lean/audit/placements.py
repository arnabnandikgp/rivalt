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


def price(banks, balances):
    inputs, targets = [], []
    for tx in banks:
        prior = balances[id(tx)]
        if prior == "refuse":
            continue
        bank = tx["before"]
        risk = b64decode(bank[5]["data"])
        margin = b64decode(bank[7]["data"])
        if tx["packed"]:
            address = b64decode(bank[8]["data"])[10:42]
            margin = next(b64decode(a["data"]) for a in bank[10:] if b64decode(a["key"]) == address)
        elif int.from_bytes(margin[150:154], "little") > 1:
            raise ValueError("expected single market")
        data = risk+margin+b64decode(tx["ix"])
        inputs.append(" ".join(map(str, [int(tx["packed"]), prior.split()[1], *data])))
        targets.append(id(tx))
    result = subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                             HERE / "FlatQuote.lean"], input="\n".join(inputs)+"\n",
                            cwd=ROOT, text=True, capture_output=True)
    if result.returncode:
        raise ValueError(result.stdout[-500:]+result.stderr[-500:])
    quotes = dict(zip(targets, result.stdout.splitlines(), strict=True))
    print(len(quotes), "Lean flat quotes after reader checks,",
          sum(x == "refuse" for x in quotes.values()), "financial refusals")
    return quotes


def main(rust):
    result = subprocess.run(["node", "--import", "tsx", "tests/rpc-contract/lean-placement.ts", rust],
                            cwd=ROOT, stdout=subprocess.PIPE, text=True, check=True)
    counts = Counter()
    records, resources, exits = [], [], []
    locations = set()
    banks = [json.loads(line) for line in result.stdout.splitlines()]
    check_selection([tx for tx in banks if tx["packed"]])
    check_positions(banks, snapshot_error)
    balances, masks = check_pages([tx for tx in banks if tx["packed"]], snapshot_error)
    balances.update(check_cross([tx for tx in banks if not tx["packed"]], snapshot_error))
    quotes = price(banks, balances)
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
        quote = quotes.get(id(tx), "refuse")
        if entry:
            packed, complete, original, risk, total = entry
            if quote != f"{risk} {total}":
                raise ValueError(f"{context} Lean quote {quote}, reference {risk} {total}")
            after = bytearray(original)
            after[101:109] = b64decode(tx["post"][7]["data"])[101:109]
            after[217:] = b64decode(tx["post"][8]["data"])[108:124]
            attempted = tx["events"][:-1] if record else tx["events"]
            used = masks[id(tx)] if packed else 0
            count = len(tx["before"])-10
            if (used == 2**count-1) != complete:
                raise ValueError(f"{context} unexpected used-account mask {used}")
            exits.append((" ".join(map(str, [int(packed), count, used, *original])),
                          str(tx["error"]["Custom"] if tx["error"] else 0),
                          b64encode(after).decode(),
                          "|".join("Program data: " + event for event in attempted)))
        elif quote != "refuse":
            raise ValueError(f"{context} unexpected Lean quote {quote}")
        if record:
            args, data, image, event = record
            records.append((" ".join(map(str, [*args, *quote.split(), *data])), image, event))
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
    print(len(records), "Lean writer checks using Lean quote amounts")


if __name__ == "__main__":
    main(sys.argv[1])
