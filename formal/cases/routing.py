from itertools import product
from fractions import Fraction
from math import ceil

from ledger import Account, Ledger, Leg, SCALE

TAGS = range(2)


def funded(cash, q, gross, maker=False):
    w = Ledger({1: 2500 * SCALE})
    leg = Leg()
    leg.fill(q, Fraction(gross * SCALE, abs(q)), 0)
    w.accounts["a"] = Account(cash, legs={1: leg})
    _, _, eligible, initial = w.health("a")
    stress = 25 * abs(q) if maker else 0
    return eligible >= (ceil(initial / SCALE) + stress) * SCALE


# A budget refusal can carry the unlimited winner as diagnostic data.
SEARCH_LIMIT = -1


def evaluate(kind, buy, cash, capital, state, a, b, c, second, limit, cap, missing):
    prices, funds = (a, b, c), (capital, second, 555)
    side = 1 if buy else -1
    candidates = []
    for lots in product(range(3), repeat=3):
        if sum(lots) != 2 or (kind and lots != (1, 1, 0)):
            continue
        ids = tuple(i for i in range(3) if lots[i])
        if state and lots[0]:
            continue
        gross = sum(p*q for p, q in zip(prices, lots))
        fee = ceil(Fraction(2*gross, 10000))
        net = gross + side*fee
        if fee > cap or side*net > side*limit:
            continue
        rank = (side*net, len(ids), ids, -lots[ids[0]])
        ok = funded(cash-fee, side*2, gross) and all(
            funded(funds[i], -side*lots[i], prices[i]*lots[i], True) for i in ids)
        candidates.append((rank, ok, (*lots, gross, fee, net, cash-fee, side*2, side*gross)))

    # Singles precede pairs, then registration order. An admission is
    # necessary exactly when no earlier funded candidate dominates this one.
    eligible = [(rank, fill) for rank, ok, fill in candidates if ok]
    checks = sum(not any(prev[1:] < rank[1:] and prev < rank for prev, _ in eligible)
                 for rank, _, _ in candidates)
    winner = min(eligible)[1] if eligible else None
    return checks, winner if winner and not (missing and winner[0]) else None


def cases():
    books = ((2500, 2500, 2500, 275), (2499, 2500, 2501, 275), (2501, 2500, 2499, 275),
             (2500, 2501, 2500, 275), (2501, 2501, 2501, 275), (2500, 2499, 2500, 555),
             (2500, 2500, 2501, 275))
    for kind, buy, cash, capital, state, book, tight, cap, missing in product(
            TAGS, (0, 1), (501, 505), (0, 275, 555), (0, 1, 2), books, (False, True), (1, 2), (0, 1)):
        limit = 5000 + (1 if buy else -1) * (1 if tight else 5)
        row = (kind, buy, cash, capital, state, *book, limit, cap, missing)
        checks, winner = evaluate(*row)
        yield row, (SEARCH_LIMIT, *(winner or ())) if checks > 4 else winner
