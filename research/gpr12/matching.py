"""Quantity-only host experiment with unique synthetic exposure ages.
No production priority rule is inferred from the synthetic order.
"""

from collections import Counter, defaultdict
from itertools import accumulate
import json
from books import make, SIZES, U, MARKS, Market, eager, Leg


def test(rows, price, index, trader_only):
    market = Market(price, index=index)
    due = Counter()
    candidates = defaultdict(list)
    positions = {}
    after_cash = {}
    order = {}
    needs = {}
    before = {}
    gap = collected = gross = 0
    for s in rows:
        g, d, c, ok = eager(s, market)
        gap += d
        gross += g
        collected += c
        after_cash[s.key] = s.cash - c
        leg = Leg(s.q, s.entry, s.cp, s.trade + s.prior, s.funding)
        before[s.key] = leg.claim(market)
        positions[s.key] = leg
        if not s.q:
            continue
        sign = 1 if s.q > 0 else -1
        if d:
            due[sign] += abs(s.q)
            needs[s.key] = -s.q
        elif ok and (not trader_only or s.kind != "maker"):
            # The generator's distinct creation ordinal models one opening time.
            candidates[sign].append((s.key, abs(s.q)))
    assert gross == gap + collected and sum(s.q for s in rows) == 0
    if not gap:
        return "solvent", 0, 0, 0
    if not needs:
        return "no_open_debtor", 0, 0, 0
    # Candidates are disjoint from insolvent sources. Count each matched lot once.
    for side, quantity in due.items():
        offers = sorted(candidates[-side])
        if sum(q for k, q in offers) < quantity:
            return "short_capacity", 0, 0, 0
        # Independent eager path consumes each source against the next eligible
        # counterparty. The prefix formula never walks the debtor edges.
        signed = Counter()
        i = 0
        for borrower, delta in sorted(needs.items()):
            if delta * side > 0:
                continue
            left = abs(delta)
            while left:
                k, q = offers[i]
                take = min(left, q - signed[k])
                left -= take
                signed[k] += take
                if signed[k] == q:
                    i += 1
        ends = accumulate(q for k, q in offers)
        for (k, q), end in zip(offers, ends):
            lots = min(q, max(0, quantity - end + q))
            assert lots == signed[k]
            if lots:
                order[k] = side * lots
    assert not set(order).intersection(needs)
    assert sum(order.values()) + sum(needs.values()) == 0
    for k, delta in (needs | order).items():
        leg = positions[k]
        leg.fill(delta, price, index)
        assert leg.claim(market) == before[k]
    assert sum(a.lots for a in positions.values()) == 0
    assert all(not positions[k].lots for k in needs)
    # A deliberately conservative diagnostic. Does the surviving exposure
    # clear exact maintenance even with all award support excluded?
    weak = sum(
        20 * after_cash[k] <= price * abs(a.lots)
        for k, a in positions.items()
        if a.lots
    )
    partial = sum(bool(positions[k].lots) for k in order)
    return "matched", sum(due.values()), partial, weak


def run():
    output = []
    for n in SIZES:
        for k in (0, 1, n // 100, n // 20, n // 4, n):
            rows = make(n, k)
            for trader_only in (False, True):
                results = [test(rows, p * U, f * U, trader_only) for p, f in MARKS]
                output.append(
                    dict(
                        size=n,
                        exceptions=k,
                        trader_only=trader_only,
                        outcomes=dict(Counter(a for a, b, c, d in results)),
                        lots=sum(b for a, b, c, d in results),
                        partial=sum(c for a, b, c, d in results),
                        weak_survivor_books=sum(d > 0 for a, b, c, d in results),
                    )
                )
    return output


if __name__ == "__main__":
    print(json.dumps(run(), sort_keys=True, indent=2))
