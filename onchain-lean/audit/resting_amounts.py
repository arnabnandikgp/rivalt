"""Compare live-order arithmetic in Lean, the unified Rust core and rational Python.

Run from the repo with the Phase 2 LEAN_PATH. No signed or VM results here.
"""
from collections import Counter
from fractions import Fraction
from itertools import product
import json
from math import ceil
from pathlib import Path
from random import Random
import struct
import subprocess
import tempfile

from portfolio_orders import compare_portfolios, compare_previews
from route_inputs import compare_records, compare_routes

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


TICKS = 10**12
QUANTUM = 10**6


def reserve(row):
    (cash, fraction, other, q, entry, trading, mark, qty, limit, fee, generation, initial,
     restricted, reduce, second, price, loss) = row
    if not generation or not fee or other > cash:
        return "refuse"
    if not (0 <= fraction < TICKS and cash*TICKS+fraction <= 10**15*TICKS
            and 0 < abs(qty) <= 10**8 and max(abs(q), abs(second), abs(q+qty)) <= 10**8
            and min(limit, mark, price) > 0 and max(limit, mark, price) <= 10**15
            and (not q or 1 <= entry <= 10**15) and 0 <= initial <= 10000
            and max(abs(trading), abs(loss)) <= 10**32):
        return "refuse"
    if q*qty < 0:
        # Both entry and execution prices in this projection are integral
        # per lot. A close realizes the price difference on the smaller size.
        closed = min(abs(q), abs(qty)) * (1 if q > 0 else -1)
        if abs(trading + closed*(limit-entry)*QUANTUM) > 10**32:
            return "refuse"
    if reduce:
        if q * qty >= 0 or abs(qty) > abs(q):
            return "refuse"
    elif restricted:
        return "refuse"

    def health(size, basis):
        # Mark both complete legs, then round initial margin once.
        weighted = abs(size)*mark*initial + abs(second)*price*1375
        im = ceil(Fraction(weighted, 10000*QUANTUM))
        first = (size*mark - basis)*QUANTUM + trading
        equity = (cash-other)*TICKS + fraction + min(0, first) + min(0, -loss)
        return im, Fraction(equity, TICKS)

    before, eligible = health(q, q*entry)
    after, projected = health(q+qty, q*entry + qty*limit)
    risk = max(0, after-before) + max(0, ceil(eligible-projected))
    total = other + risk + fee
    if total > cash or (not reduce and eligible < before + risk + fee):
        return "refuse"
    return f"{risk} {total}"


def prices():
    # Signed one-lot limit of 100. Include one subatom on either side.
    for mark in (80*QUANTUM, 100*QUANTUM-1, 100*QUANTUM, 100*QUANTUM+1):
        for cash in (10, 11, 12, 28, 29, 30, 40):
            for held in (0, 1, 11):
                yield (cash, 0, held, 0, 0, 0, mark, 1, 100*QUANTUM, 1, 1, 1000,
                       0, 0, 0, 100*QUANTUM, 0)
    base = (200, 0, 0, 1, 100*QUANTUM, 0, 100*QUANTUM, -1, 100*QUANTUM, 1, 1,
            1000, 0, 0, 0, 100*QUANTUM, 0)
    for index, values in (
        (0, (10**15, 10**15+1)), (1, (TICKS-1, TICKS)),
        (3, (-10**8-1, -10**8, 10**8, 10**8+1)), (4, (0, 1, 10**15, 10**15+1)),
        (5, (-10**32-1, -10**32, 10**32, 10**32+1)), (6, (0, 1, 10**15, 10**15+1)),
        (7, (-10**8-1, -10**8, 0, 10**8, 10**8+1)), (8, (0, 1, 10**15, 10**15+1)),
        (9, (MAX,)), (11, (-1, 10000, 10001)), (14, (10**8, 10**8+1)),
        (15, (0, 1, 10**15, 10**15+1)), (16, (-10**32-1, -10**32, 10**32, 10**32+1)),
    ):
        for value in values:
            yield (*base[:index], value, *base[index+1:])
    for qty, delta, cash, frac in product((-1, 1), (-1, 1), (200, 10**15), (0, 1)):
        row = list(base)
        row[0], row[1], row[3], row[5], row[7], row[8] = cash, frac, -qty, 10**32, qty, base[8]+delta
        yield tuple(row)
    rng = Random(905)
    for _ in range(4096):
        q = rng.randint(-10, 10)
        qty = rng.choice([n for n in range(-12, 13) if n])
        cash = rng.randint(5, 500)
        mark = 100*QUANTUM + rng.randint(-20, 20)
        yield (cash, rng.randrange(TICKS), rng.randint(0, cash+1), q,
               rng.randint(85, 115)*QUANTUM, rng.randint(-TICKS, TICKS), mark, qty,
               rng.randint(80, 120)*QUANTUM, rng.choice([0, 1, 2, 11, 17]),
               rng.choice([0, 1, 5, MAX]), rng.choice([0, 999, 1000, 1375, 10000]),
               rng.randrange(4) == 0, rng.randrange(3) == 0, rng.randint(-5, 5),
               rng.randint(80, 120)*QUANTUM, rng.randint(-TICKS, TICKS))


def flat_boundaries():
    """Include small remainders, the full product range and exact cash edges."""
    for qty, mark, limit, rate in product(
        (-10**8-1, -10**8, -1, 0, 1, 10**8, 10**8+1),
        (1, QUANTUM-1, QUANTUM, QUANTUM+1, 10**15),
        (0, 1, QUANTUM, 10**15, 10**15+1), (0, 1, 9999, 10000)
    ):
        yield (10**15, 0, 1, 0, 0, 0, mark, qty, limit, 1, 1, rate, 0, 0, 0, QUANTUM, 0)
    for qty, mark, limit in ((1, 1, 2), (-1, 2, 1), (7, 1234567, 1234568), (-7, 1234568, 1234567)):
        for fee, prior in product((0, 1, MAX), (0, 1, 10**15, MAX)):
            for cash in (0, 1, 2, 3, 4, 5, 10**15, 10**15+1):
                yield (cash, 0, prior, 0, 0, 0, mark, qty, limit, fee, 1, 1000, 0, 0, 0, QUANTUM, 0)


def check_machine(rows, rust):
    encoded, expected = [], []
    for row, result in zip(rows, rust, strict=True):
        (cash, fraction, other, q, entry, trading, mark, qty, limit, fee, generation, initial,
         restricted, reduce, second, price, loss) = row
        if (fraction or q or trading or second or loss or not 1 <= price <= 10**15
                or not 1 <= mark <= 10**15 or not 0 <= initial <= 10000):
            continue
        # Projection after reader and snapshot approval. Unread header bytes
        # are deliberately absent from the economic comparison.
        risk, position, msg = bytearray(243), bytearray(157), bytearray(152)
        struct.pack_into("<Q", risk, 135, mark)
        struct.pack_into("<H", risk, 177, initial)
        risk[213] = int(restricted)
        struct.pack_into("<Q", position, 45, cash)
        struct.pack_into("<BQ", msg, 10, int(reduce), limit)
        struct.pack_into("<BQ", msg, 67, int(qty > 0), abs(qty))
        struct.pack_into("<Q", msg, 84, fee)
        struct.pack_into("<Q", msg, 108, generation)
        encoded.append(" ".join(map(str, (1, other, *risk, *position, *msg))))
        expected.append((row, result))
    machine = output(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                      HERE / "FlatQuote.lean"], "\n".join(encoded)+"\n")
    for actual, (row, result) in zip(machine, expected, strict=True):
        if actual != result:
            raise ValueError(f"machine pricing {row}, Lean {actual}, Rust {result}")
    print(len(expected), "flat machine projections", sum(v != "refuse" for v in machine), "approved")


def compare_prices(exe):
    rows = list(dict.fromkeys([*prices(), *flat_boundaries()]))
    data = "".join(" ".join(str(int(x)) for x in row) + "\n" for row in rows)
    rust = output([exe, "place"], data)
    check_machine(rows, rust)
    lean = output(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                   HERE / "RestingPrices.lean"], data)
    counts = Counter()
    for row, first, second in zip(rows, rust, lean, strict=True):
        expected = reserve(row)
        if expected != first or expected != second:
            raise ValueError(f"placement {row}, expected {expected}, Rust {first}, Lean {second}")
        counts["refuse" if expected == "refuse" else "accept"] += 1
    if len(counts) != 2:
        raise ValueError("missing placement outcome")
    print(len(rows), "unsigned financial-core placement controls", dict(counts))


def compare_terms():
    # Compare exact lot totals and positive epoch fields on decoded candidate slices.
    cases = {}
    for exact, n in product((0, 1), range(5)):
        for lots in product((0, 1, 2, MAX), repeat=n if n <= 3 else 0):
            for ordered, epochs, qty in product((True, False), (1, 0), (2, 3, MAX)):
                data = b"".join(struct.pack("<IQQQQQ", i+1 if ordered else 1, 1, 2, 3, epochs, v)
                                for i, v in enumerate(lots))
                split = sum(lots) == qty and sum(x > 0 for x in lots) <= 2
                valid = 1 <= n <= 3 and (ordered or n == 1) and epochs and (split if exact else not any(lots))
                cases[" ".join(map(str, [n, qty, exact, *data]))] = str(int(valid))
    answers = output(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                      HERE / "RestingTermsCheck.lean"], "\n".join(cases) + "\n")
    for (row, expected), got in zip(cases.items(), answers, strict=True):
        if got != expected:
            raise ValueError(f"candidate slice {row}, expected {expected}, Lean {got}")
    print(len(cases), "unsigned candidate slices", answers.count("1"), "accepted")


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
        compare_prices(exe)
        compare_previews(exe, output)
        compare_portfolios(exe, output)
        compare_routes(exe, output)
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
    compare_terms()
    compare_records(output)
