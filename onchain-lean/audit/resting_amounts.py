"""Compare live-order arithmetic in Lean, the unified Rust core and rational Python.

Run from the repo with the Phase 2 LEAN_PATH. No signed or VM results here.
"""
from collections import Counter
from fractions import Fraction
import json
from math import ceil
from pathlib import Path
from random import Random
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MAX = (1 << 64) - 1


def rational(row):
    cancel, generation, current, rev, expected, placed, initial, left, risk, fee, qty, charge, total, partial = row
    if rev != expected or rev == MAX or risk + fee > total:
        return "refuse"
    siblings = total - risk - fee
    if cancel:
        return f"{rev + 1} 0 0 0 {siblings}"
    if generation != current or not 0 < charge <= fee or not 0 < qty <= left or (qty != left and not partial):
        return "refuse"
    after = left - qty
    held = ceil(Fraction(initial * after, placed))
    unspent = fee - charge if after else 0
    new = siblings + held + unspent
    if new > MAX:
        return "refuse"
    return f"{rev + 1} {after} {held} {unspent} {new}"


def samples():
    # Full and partial fills on small remainders expose cumulative rounding.
    for placed in range(1, 10):
        for left in range(1, placed + 1):
            for qty in range(1, left + 1):
                for initial in (0, 1, 2, 7, 11, 31, 47):
                    now = ceil(Fraction(initial * left, placed))
                    for cancel in (0, 1):
                        yield (cancel, 3, 3, 2, 2, placed, initial, left, now, 2, qty, 1, now + 13, 1)
    # Positive edge values, stale inputs, checked additions and revision exhaustion.
    for cancel in (0, 1):
        for i in (0, 1, 2, MAX - 1, MAX):
            for j in (0, 1, 2, MAX - 1, MAX):
                yield (cancel, 1, 1, i, i, 2, 2, 1, 1, 1, 1, 1, j, 0)
                yield (cancel, 1, 1, 1, 1, 3, MAX, 3, i, j, 1, 1, MAX, 1)
                yield (cancel, 1, 1, 1, 1, 3, 0, 1, 0, i, 1, j, MAX, 1)
                yield (cancel, 1, 1, 1, 1, 100000000, MAX-1, 100000000, MAX-1, 1, i, 1, MAX, 1)
    rng = Random(904)
    for _ in range(4096):
        placed = rng.randint(1, 100000000)
        left = rng.randint(1, placed)
        initial = rng.randrange(MAX)
        risk = ceil(Fraction(initial * left, placed))
        fee = rng.randint(1, min(MAX-risk, 10000))
        total = rng.randint(risk+fee, MAX)
        qty = rng.randint(1, left)
        rev = rng.randint(1, MAX-1)
        generation = rng.randint(1, MAX-1)
        yield (rng.randrange(2), generation, generation+rng.randrange(2), rev,
               rev+(rng.randrange(8) == 0), placed, initial, left, risk, fee,
               rng.choice([qty, left, 0, left+1]), rng.choice([fee, 1, fee+1]), total, rng.randrange(2))


def output(cmd, data):
    return subprocess.run(cmd, cwd=ROOT, text=True, check=True, input=data,
                          stdout=subprocess.PIPE).stdout.splitlines()


def compare():
    rows = list(dict.fromkeys(samples()))
    data = "".join(" ".join(str(int(x)) for x in row) + "\n" for row in rows)
    rust = output(["cargo", "build", "--locked", "--offline", "--lib", "--package",
                   "rivalt-v03-core", "--features", "unified", "--message-format=json"], "")
    library, = [Path(f) for line in rust for entry in [json.loads(line)]
                if entry.get("target", {}).get("name") == "rivalt_v03_core"
                for f in entry["filenames"] if f.endswith(".rlib")]
    with tempfile.TemporaryDirectory() as tmp:
        exe = Path(tmp) / "amounts"
        subprocess.run(["rustc", "--edition", "2021", "--extern", f"rivalt_v03_core={library}",
                        "-L", f"dependency={library.parent / 'deps'}", HERE / "resting_amounts.rs",
                        "-o", exe], cwd=ROOT, check=True)
        actual = output([exe], data)
    lean = output(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                   HERE / "RestingAmounts.lean"], data)
    counts = Counter()
    for row, first, second in zip(rows, actual, lean, strict=True):
        expected = rational(row)
        if expected != first or expected != second:
            raise ValueError(f"input {row}, expected {expected}, Rust {first}, Lean {second}")
        counts["cancel" if row[0] else "fill", "refuse" if expected == "refuse" else "accept"] += 1
    if len(counts) != 4:
        raise ValueError("missing outcome")
    print(len(rows), "unsigned financial-core arithmetic controls")
    for key in sorted(counts):
        print(*key, counts[key])


if __name__ == "__main__":
    compare()
