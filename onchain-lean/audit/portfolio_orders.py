"""Pricing after validating complete portfolios, directions and previews."""
from collections import Counter
from fractions import Fraction
from math import ceil
from pathlib import Path
from random import Random

HERE = Path(__file__).resolve().parent
UNIT = 10**12
QUANTUM = 10**6
MAX = 2**64 - 1


def reference(order, rows):
    cash, fraction, held, qty, limit, fee, restricted, reduce, selected = order

    def health(fill):
        collateral = Fraction((cash-held)*UNIT+fraction, UNIT)
        margin = Fraction()
        for i, (q, basis, trade, funding, checkpoint, mark, index, rate) in enumerate(rows):
            lots = qty if fill and i == selected else 0
            # An order at its limit changes marked value by its signed
            # cash flow and inventory. Funding on new lots starts now.
            net = trade + funding + checkpoint - q*index - basis - lots*limit*QUANTUM
            exposure = (q+lots)*mark*QUANTUM
            collateral += min(0, Fraction(net+exposure, UNIT))
            margin += Fraction(abs(exposure)*rate, 10000*UNIT)
        return ceil(margin), collateral

    old, available = health(False)
    new, projected = health(True)
    risk = max(0, new-old) + ceil(max(0, available-projected))
    total = held + fee + risk
    if not fee or total > cash or (not reduce and (restricted or available < old+fee+risk)):
        return "refuse"
    return f"{risk} {total}"


def samples():
    rng = Random(7282)
    for n in range(1, 17):
        for i in range(n):
            rows = []
            for j in range(n):
                q = rng.choice((-6, -2, 1, 5)) if j == i else rng.randint(-8, 8)
                mark = rng.randint(85, 115)*QUANTUM + rng.randrange(-4, 5)
                basis = q*rng.randint(80, 120)*UNIT
                rows.append((q, basis, rng.randrange(-UNIT, UNIT), rng.randrange(-UNIT, UNIT),
                             q*rng.randrange(-UNIT, UNIT), mark, rng.randrange(-UNIT, UNIT),
                             rng.choice((0, 1, 999, 1000, 1375, 10000))))
            q, _, _, _, _, mark, _, _ = rows[i]
            sign = 1 if q > 0 else -1
            for qty, fee, restrict, reduce, cash in (
                (sign, 2, 0, 0, 100000), (-q, 1, 1, 1, 500),
                (-q-sign, 3, 0, 0, 100000), (-sign, 1, 0, 1, 2),
                (sign, MAX, 0, 0, 100000), (-q, 1, 1, 0, 100000),
                (sign, 0, 0, 0, 100000), (sign, 1, 0, 0, 500),
            ):
                yield (cash, rng.randrange(UNIT), 2, qty, mark+sign, fee, restrict, reduce, i), rows

    # Exact one-tick funded admission and aggregate ceiling boundaries.
    for loss in (0, 1, UNIT-1, UNIT, UNIT+1):
        for fraction in (0, 1, UNIT-1):
            for cash in (2, 3, 4, 5):
                yield (cash, fraction, 1, 1, 1, 1, 0, 0, 0), [
                    (1, QUANTUM, 0, 0, 0, 1, 0, 1),
                    (-1, -QUANTUM, -loss, 0, 0, 1, 0, 1),
                ]
    # An existing gain offsets adverse execution on its own market only.
    for gain in (-1, 0, 1, 5*UNIT-1, 5*UNIT, 5*UNIT+1):
        for side in (-1, 1):
            for i in (0, 1):
                yield (100, 0, 0, side, (100+5*side)*QUANTUM, 1, 0, 0, i), [
                    (0, 0, gain, 0, 0, 100*QUANTUM, 0, 0),
                    (0, 0, 0, 0, 0, 100*QUANTUM, 0, 0),
                ]
    # A prior loss too large for a u64 whole-atom charge. Only the
    # mandatory hold applies on a valid reduction of the same exposure.
    for neg in (-1, 1):
        row = (neg*10**8, neg*10**29, -10**32, 0, neg*10**29, 10**15, 10**21, 10000)
        for reduce in (0, 1):
            yield (1, 0, 0, -neg, 10**15, 1, 0, reduce, 15), [row]*16


def compare_portfolios(exe, output):
    cases = list(samples())
    data = "".join(" ".join(str(x) for x in (*order, *(v for row in rows for v in row))) + "\n"
                   for order, rows in cases)
    rust = output([exe, "portfolio"], data)
    machine = output(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                      HERE / "PortfolioOrders.lean"], data)
    outcomes = Counter()
    for (order, rows), first, second in zip(cases, rust, machine, strict=True):
        result = reference(order, rows)
        if result != first or result != second:
            raise ValueError(f"order {order}, rows {rows}, reference {result}, Rust {first}, Lean {second}")
        outcomes[len(rows), result != "refuse"] += 1
    for n in range(1, 17):
        if not outcomes[n, False] or not outcomes[n, True]:
            raise ValueError(f"missing portfolio outcome at {n} markets")
    accepted = sum(v for (_, ok), v in outcomes.items() if ok)
    print(len(cases), "unsigned portfolio machine cases", accepted, "approved",
          len(cases)-accepted, "refused", "16 markets", outcomes[16, True], outcomes[16, False])
