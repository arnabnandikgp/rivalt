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


def expected(kind, buy, cash, capital, state, a, b, c, second, limit, cap, missing):
    prices, funds = (a, b, c), (capital, second, 555)
    side = 1 if buy else -1
    accepted = []
    for lots in product(range(3), repeat=3):
        if sum(lots) != 2 or (kind and lots != (1, 1, 0)):
            continue
        ids = tuple(i for i in range(3) if lots[i])
        if (state and lots[0]) or any(not funded(funds[i], -side*lots[i], prices[i]*lots[i], True)
                                      for i in ids):
            continue
        gross = sum(p*q for p, q in zip(prices, lots))
        fee = ceil(Fraction(2*gross, 10000))
        net = gross + side*fee
        if fee > cap or side*net > side*limit or not funded(cash-fee, side*2, gross):
            continue
        rank = (side*net, len(ids), ids, -lots[ids[0]])
        accepted.append((rank, (*lots, gross, fee, net, cash-fee, side*2, side*gross)))
    if accepted:
        _, winner = min(accepted)
        if not missing or not winner[0]:
            return winner
    return None


def cases():
    books = ((2500, 2500, 2500, 275), (2499, 2500, 2501, 275), (2501, 2500, 2499, 275),
             (2500, 2501, 2500, 275), (2501, 2501, 2501, 275), (2500, 2499, 2500, 555),
             (2500, 2500, 2501, 275))
    for kind, buy, cash, capital, state, book, tight, cap, missing in product(
            TAGS, (0, 1), (501, 505), (0, 275, 555), (0, 1, 2), books, (False, True), (1, 2), (0, 1)):
        limit = 5000 + (1 if buy else -1) * (1 if tight else 5)
        row = (kind, buy, cash, capital, state, *book, limit, cap, missing)
        yield row, expected(*row)
