from fractions import Fraction
from itertools import product
from math import ceil

from ledger import Account, Ledger, Leg, SCALE

TAGS = range(3)
UNIT = 10**12


def cases():
    # Solve for the source's break-even execution price from cash and entry.
    for q, move, i, c, z, same in product((-3, -1, 1, 3), (-1, 0, 10), (-2, 0, 2),
                                           (0, 1, UNIT, 10 * UNIT), (-2, 0, 2), (False, True)):
        other = -q if same else -2*q
        p = 100 - move * (1 if q > 0 else -1)
        row = (0, q, other, p, i, c, z)
        execution = (100 + i) * UNIT - Fraction(c, q)
        loss = (execution - p * UNIT) * q
        profit = other * (p - 100) * UNIT
        left = other * (execution - (100 + i) * UNIT) + z * UNIT
        if not same or loss <= 0 or profit < loss or left < 0:
            yield row, None
            continue
        yield row, (abs(q), abs(q) * execution, loss, left, c, 7*UNIT + c, c, c, 0)

    # Transfer valuation ends before allocating any residual or insurance.
    for q, p, cash, reserved in product((-3, -1, 1, 3), (89, 100, 111), (0, 5, 6, 15, 40), (0, 1)):
        initial = ceil(Fraction(abs(q)*p, 10))
        for k in (initial + 1, initial + 2):
            row = (1, q, p, cash, k, reserved)
            w = Ledger({1: p*SCALE})
            old = Leg(q, Fraction(100*SCALE))
            new = Leg()
            w.accounts["a"] = Account(cash, legs={1: old})
            w.accounts["b"] = Account(k, reserved=1, legs={1: new})
            eq, surplus, _, _ = w.health("a")
            new.fill(q, p*SCALE, 0)
            old.fill(-q, p*SCALE, 0)
            _, _, eligible, im = w.health("b")
            if surplus > 0 or abs(new.lots) + reserved > 3 or eligible < (ceil(im/SCALE) + 1)*SCALE:
                yield row, None
            else:
                yield row, (new.lots, new.entry * new.lots / SCALE, old.lots, old.entry * old.lots / SCALE,
                            old.trading // SCALE, eq / SCALE, surplus * 10000 / SCALE)

    # Compute net token cost independently of the intermediate reservation.
    for f, bound, prior, k, e, match in product((0, 1, UNIT, UNIT+1, 2*UNIT+1),
                                                (1, UNIT, UNIT+1, 2*UNIT+1),
                                                (0, 1, UNIT-1), (1, 3), (2, 3, 4), (0, 1)):
        row = (2, f, bound, prior, k, e, match)
        draw = ceil(Fraction(bound, UNIT))
        used = 1 if e == 3 else 0
        if not 0 < f <= bound or not match or e < 3 or draw > k or draw + used > 3:
            yield row, None
            continue
        cost = ceil(Fraction(f-prior, UNIT))
        change = (cost-draw)*UNIT
        yield row, (f, 0, -f, draw*UNIT, 0, draw*UNIT, draw*UNIT, 0, change, change, 0,
                    e, draw+used, k+2-cost, k-cost, 2+cost, UNIT+f, prior+cost*UNIT-f)
