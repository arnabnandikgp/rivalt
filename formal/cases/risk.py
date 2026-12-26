from fractions import Fraction
from itertools import product
from math import ceil

from ledger import Account, Ledger, Leg, SCALE

TAGS = range(3)


def cases():
    for q, odd, d, tail, i in product(range(-4, 5), (0, 1), range(-5, 6), (0, 1), (-123, 0, 77)):
        if not q and odd:
            continue
        b = 100 * SCALE * q + odd
        g = abs(d) * 95 * SCALE + tail
        row = (0, q, b, d, g, i)
        if not d:
            yield row, None
            continue
        l = Leg(q, Fraction(b, q) if q else Fraction())
        l.fill(d, Fraction(g, abs(d)), i)
        yield row, (l.lots, l.entry * l.lots, l.trading, l.funding, l.checkpoint * l.lots)

    for q, p, i, cash, flat in product((-3, -1, 1, 3), (89, 100, 110), (-1, 0, 1),
                                        (0, 5, 10, 15, 30, 301), (-2, 0, 2)):
        for r in sorted({0, cash, cash + 1}):
            row = (1, q, p, i, cash, r, flat)
            if r > cash:
                yield row, None
                continue
            w = Ledger({1: p * SCALE, 2: 100 * SCALE})
            w.markets[1].index = i * SCALE
            leg = Leg(q, Fraction(100 * SCALE))
            w.accounts["a"] = Account(cash, reserved=r, legs={1: leg, 2: Leg(trading=flat * SCALE)})
            eq, surplus, eligible, im = w.health("a")
            initial = ceil(im / SCALE)
            tick = (100 - Fraction(cash, q)) // 3
            yield row, (eq / SCALE, surplus * 10000 / SCALE, eligible // SCALE, initial,
                        eligible >= initial * SCALE, surplus <= 0,
                        (surplus / SCALE - flat) * 10000, tick, *divmod(tick, 64))

    # Average premium in 10^-21, boundary price in subatoms. Recover the
    # signed residue in the unreduced denominator from an exact fraction.
    for e, t, c, age, rate, cap in product((0, 1), (3599, 3600, 3609, 3610),
                                          (2879, 2880, 3600), (5, 6),
                                          (-10**21, -1, 0, 10**18 + 1, 10**21), (0, 5, 10000)):
        price = 999_999_999_999_999
        row = (2, e, t, c, age, rate, cap, price)
        kind = 1 if c < 2880 else 2 if age > 5 else 0
        if e != 1 or t < 3600 or (kind and t < 3610):
            yield row, None
        elif kind:
            yield row, (2, 0, 0, 1, kind)
        else:
            premium = Fraction(rate, 8 * 10**21)
            bound = Fraction(cap, 10000)
            exact = max(-bound, min(bound, premium)) * price * 10**6
            den = (10000 if abs(premium) > bound else 8 * c * 10**21) * 3600
            yield row, (2, int(exact), (exact - int(exact)) * den, den, kind)
