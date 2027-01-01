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


def close_cases():
    # Whole and partial closes in both directions, including negative
    # nonintegral basis per lot and a reversal through zero.
    for sign in (-1, 1):
        for n in (1, 3, 10**8):
            for k in sorted({1, max(1, n-1), n, min(10**8, n+1)}):
                for off in (0, 1, -1):
                    q, qty = sign*n, -sign*k
                    mark = 100*QUANTUM if n < 10**8 else 10**15-1
                    basis = sign*(n*mark+off)*QUANTUM
                    row = (q, basis, 123, -7, -q, mark, 11, 0)
                    yield (10**15, 0, 3, qty, mark, 1, 0, int(k <= n), 0), [row]
        # A one-quantum trade at a coefficient boundary.
        for credit in (-(10**32), 10**32):
            for off in (-1, 0, 1):
                for funding in (False, True):
                    row = (3*sign, sign*(3*UNIT+QUANTUM), 0 if funding else credit,
                           credit if funding else 0, 0, QUANTUM, off, 1375)
                    yield (100, 1, 0, -sign, QUANTUM+off, 1, 0, 1, 0), [row]
        # Same direction, at and over the new position limit.
        for n in (0, 1, 10**8-1, 10**8):
            row = (sign*n, sign*n*UNIT, 0, 0, 0, QUANTUM, 0, 0)
            yield (3, 0, 1, sign, QUANTUM, 1, 0, 0, 0), [row]
    for n in (2, 8, 16):
        rows = [(3, 3*UNIT+QUANTUM, 5, -9, 3, QUANTUM, -3, 1000)]*n
        for i in (0, n-1):
            for fee in (0, 1):
                yield (1000, 0, 0, -2, QUANTUM, fee, 0, 0, i), rows


def preview_reference(order, rows):
    _, _, _, qty, price, _, _, _, target = order
    q, basis, trade, funding, checkpoint, _, index, _ = rows[target]
    after = q+qty
    pending = funding+checkpoint-q*index
    realized = 0
    if q*qty < 0:
        closed = min(abs(q), abs(qty))
        proceeds = closed*price*(1 if q > 0 else -1)
        realized = (proceeds-ceil(Fraction(basis*closed, abs(q)*QUANTUM)))*QUANTUM
    cost = basis+qty*price*QUANTUM+realized
    if abs(after) > 10**8 or max(abs(trade+realized), abs(pending)) > 10**32:
        return "invalid refuse"
    fields = (after, cost, trade+realized, pending, after*index)
    return " ".join(map(str, fields))+" "+reference(order, rows)


def compare_previews(exe, output):
    cases = list(close_cases())
    data = "".join(" ".join(str(x) for x in (*order, *(v for row in rows for v in row))) + "\n"
                   for order, rows in cases)
    rust = output([exe, "preview"], data)
    lean = output(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                   HERE / "PortfolioOrders.lean", "preview"], data)
    counts = Counter()
    for (order, rows), a, b in zip(cases, rust, lean, strict=True):
        expected = preview_reference(order, rows)
        if a != expected or b != expected:
            raise ValueError(f"preview {order}, rows {rows}, reference {expected}, Rust {a}, Lean {b}")
        counts["invalid" if a == "invalid refuse" else "pricing_refusal" if a.endswith("refuse")
               else "approved"] += 1
    if len(counts) != 3:
        raise ValueError("missing preview outcome")
    print(len(cases), "unsigned preview and pricing cases", dict(counts))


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
