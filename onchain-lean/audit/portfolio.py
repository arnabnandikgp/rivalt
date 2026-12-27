"""Full withdrawal row comparisons against the independent ledger and unified Rust."""

from collections import Counter
from fractions import Fraction
from math import ceil
from random import Random

from cash import ROOT, replay
from ledger import Account, Ledger, Leg, SCALE

FINE = 10**6
ATOM = SCALE * FINE


def reference(cash, held, amount, rows):
    bank = Ledger({x[0]: x[6] // FINE for x in rows})
    a = Account(cash=cash, reserved=held)
    bank.accounts["owner"] = a
    for mid, q, b, t, f, j, _, i, im, mm in rows:
        market = bank.markets[mid]
        market.index, market.im, market.mm = i // FINE, im, mm
        a.legs[mid] = Leg(q, Fraction(b, q * FINE) if q else Fraction(),
                          j // (q * FINE) if q else 0, t // FINE, f // FINE)
    if amount <= 0 or amount > bank.withdrawable("owner"):
        return None
    bank._collect("owner", recognize_open=False)
    expected = [a.cash]
    paid = 0
    for mid, market in bank.markets.items():
        leg = a.legs[mid]
        credit = market.pool * SCALE + market.pool_fraction
        debit = ceil(Fraction(paid + credit, SCALE)) - ceil(Fraction(paid, SCALE))
        paid += credit
        expected.extend((mid, leg.lots, int(leg.lots * leg.entry * FINE),
                         leg.trading * FINE, leg.funding * FINE,
                         leg.lots * leg.checkpoint * FINE, debit, credit * FINE,
                         market.dust * FINE))
    return tuple(expected)


def cases():
    rng = Random(426)
    # Include identical successful and rejected neighborhoods for each width.
    for count in range(17):
        for _ in range(10):
            rows = []
            for mid in sorted(rng.sample(range(1000), count)):
                q = rng.randint(-3, 3)
                basis = q * rng.randint(90, 110) * ATOM
                trading, funding, checkpoint, index = (
                    rng.randint(-2*SCALE, 2*SCALE)*FINE for _ in range(4))
                rows.append((mid, q, basis, trading, funding, checkpoint*q,
                             rng.randint(85, 115)*ATOM, index, rng.randint(500, 2000), 500))
            cash, held = 5000, rng.randrange(100)
            # Find the reference boundary without using the implementation under test.
            lo, hi = 0, cash + 1
            while lo + 1 < hi:
                amount = (lo + hi) // 2
                if reference(cash, held, amount, rows) is None:
                    hi = amount
                else:
                    lo = amount
            for n in (1, lo, hi, cash + 1):
                yield (cash, held, n, *(v for row in rows for v in row)), reference(cash, held, n, rows)

    # Independent exact expectations below the reference ledger's precision.
    flat = (1, 0, 0, -1, 0, 0, ATOM, 0, 1000, 500)
    second = (2, 0, 0, 0, -1, 0, ATOM, 0, 1000, 500)
    yield (3, 1, 1, *flat, *second), (2, 1, 0, 0, 0, 0, 0, 1, 1, 0,
                                        2, 0, 0, 0, 0, 0, 0, 1, ATOM-2)
    yield (3, 1, 2, *flat, *second), None
    yield (3, 0, 1, *second, *flat), None
    yield (3, 0, 1, *flat, *flat), None
    yield (3, 0, 1, *(v for mid in range(17) for v in (mid, *flat[1:]))), None
    for idx, bad in [(2, 1), (3, 10**32+1), (5, 1), (6, ATOM-1), (7, 10**21+1),
                     (8, 10001), (9, 1001)]:
        row = list(flat)
        row[idx] = bad
        yield (3, 0, 1, *row), None


def main():
    tests = list(cases())
    data = "".join(" ".join(map(str, row))+"\n" for row, _ in tests)
    lean = replay(["lake", "env", "lean", "-DwarningAsError=true", "--run",
                   "audit/PortfolioReplay.lean"], ROOT / "onchain-lean", data)
    rust = replay(["cargo", "run", "--quiet", "--locked", "-p", "rivalt-v03-core",
                   "--features", "unified", "--example", "formal_portfolio"], ROOT, data)
    counts = Counter()
    for (row, expected), actual, host in zip(tests, lean, rust, strict=True):
        if actual != expected or host != expected:
            raise SystemExit(f"{row}\nreference {expected}\nLean {actual}\nRust {host}")
        counts[(len(row)-3)//10, expected is not None] += 1
    if any(not counts[n, ok] for n in range(17) for ok in (False, True)):
        raise SystemExit("Need accepted and refused withdrawals at each width")
    accepted = sum(n for (_, ok), n in counts.items() if ok)
    print(f"{len(tests)} portfolios matched, {accepted} accepted, {len(tests)-accepted} refused")


if __name__ == "__main__":
    main()
