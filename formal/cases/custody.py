from itertools import product

from ledger import Account, Ledger, Leg, Rejected, SCALE

TAGS = range(4)
CAP, MAX = 10**15, 2**64 - 1
FINE = 10**6
UNIT = SCALE * FINE


def cases():
    for c, a, f, p, v, x, w in product(
            (0, 3, CAP), (0, 3, CAP-1, CAP, MAX), (0, 1), (0, 2),
            (0, 3, 6, CAP, MAX), (0, 1, 3, CAP, MAX), (0, 1)):
        delta = (-1 if w else 1) * x
        before = a + f + p
        after = before + delta
        valid = (x and c <= a and before <= min(CAP, v) and after <= CAP
                 and c + delta >= 0 and v + delta <= MAX)
        yield (0, c, a, f, p, v, x, w), (c+delta, a+delta, v+delta) if valid else None

    for n, r in product((-1, *range(13), CAP-1, CAP, CAP+1), (0, 1, 2, 3, 4, 255)):
        ins, carry = divmod(n+r, 4)
        yield (1, n, r), (ins, n-ins, carry) if 0 <= n <= CAP and r < 4 else None

    # Build the flat portfolio independently. Reference precision is 10^6
    # per atom. Rust and Lean receive exact unified ticks.
    for c, r, x, a, b in product((1, 3, 8), (0, 1, 3), (0, 1, 2, 8),
                                 (0, 1, SCALE//2, SCALE-1, SCALE+1),
                                 (0, 1, SCALE//2, SCALE-1, 2*SCALE)):
        w = Ledger({1: SCALE, 2: SCALE})
        w.accounts["owner"] = Account(cash=c, reserved=r,
            legs={1: Leg(trading=-a), 2: Leg(trading=-b)})
        expected = None
        if 0 <= r <= c:
            w._collect("owner", recognize_open=False)
            try:
                capacity = w._remaining_capacity("owner")
            except Rejected:
                capacity = 0
            if 0 < x <= capacity:
                one, two = w.markets.values()
                first = -(-a // SCALE)
                available = w.accounts["owner"].cash
                expected = (available, first, c-available-first,
                            (one.pool*SCALE + one.pool_fraction)*FINE,
                            (two.pool*SCALE + two.pool_fraction)*FINE,
                            one.dust*FINE, two.dust*FINE)
        yield (2, c, r, x, a*FINE, b*FINE), expected

    for s, v, p, x in product((0, 1, CAP), (0, 7, CAP-1, CAP), (0, 7, CAP), (0, 1, 2, CAP)):
        ok = 0 < x <= s and p <= v and v+x <= CAP
        yield (3, s, v, p, x), (s-x, v+x, p+x, 0, x*UNIT, x*UNIT) if ok else None
