"""Reconstruct the two cuts with P01 positions. No Rust or on-chain payout formula."""

from collections import Counter
from copy import deepcopy
from fractions import Fraction as Q
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "gpr7"))
from book import expected, Market

U = 10**12


def replay(size, extra, shared, releases, price=55):
    state = []
    first = expected(size, lambda *args: state.extend(deepcopy(args)))
    cash, legs, reserve, fees, vault, insurance, draw = state
    n = 3 * size // 4
    assert draw == size - n and first["loss"] > 0
    # The cold longs have the same G1 loss of 32, each fully funded.
    # Carry each surplus deposit unchanged through that cut.
    for k in range(1, extra + 1):
        assert cash[k] == 23 and legs[k].lots == 1 and legs[k].entry == 88
        cash[k] += 1
        vault += 1
    cash["B"] -= releases
    cash["free"] = releases
    assert legs["C"].trading == 3
    legs["C"].trading = 0
    reserve -= 3
    cash["C"] += 3
    prior = {k: a.trading for k, a in legs.items()}
    assert sum(prior.values()) == reserve == 24 * (size - n)
    p = Market(price)
    dust = 0
    journal = []

    def audit():
        assert sum(a.lots for a in legs.values()) == 0
        assert sum(a.claim(p) for a in legs.values()) - reserve + sum(journal) == 0
        assert (
            sum(cash.values()) + fees + reserve + dust == vault
            and min(cash.values()) >= 0
        )
        assert cash["free"] == releases

    audit()
    debtors = [k for k, a in legs.items() if a.claim(p) + cash[k] < 0]
    assert set(debtors) == set(range(n)) | {"R"}
    sellers = [
        k
        for k, a in legs.items()
        if a.lots < 0
        and a.open_pnl(price) >= 0
        and 20 * (cash[k] + a.claim(p)) > -price * a.lots
    ]
    sellers.sort(key=lambda k: not prior[k])
    before = {k: -legs[k].lots for k in sellers}
    matched = sum(legs[k].lots for k in debtors)
    left = matched
    for k in debtors:
        legs[k].fill(-legs[k].lots, price, 0)
    for k in sellers:
        q = min(before[k], left)
        legs[k].fill(q, price, 0)
        left -= q
    assert not left and legs["B"].lots == -1 and legs["X"].lots == 1
    audit()
    gains = Counter()
    faces = {}
    collected = gap = 0

    def owner(k):
        return size - 2 if shared and k == size - 1 else k

    for k, a in legs.items():
        v = a.claim(p) - prior[k]
        if v > 0:
            gains[owner(k)] += v
            faces[k] = v
        elif v < 0:
            paid = min(cash[k], -v)
            cash[k] -= paid
            collected += paid
            gap += -v - paid
        a.trading = prior[k]
        if a.lots:
            a.entry = Q(price)
    assert set(sellers) == set(faces)
    gross = sum(gains.values())
    assert gross == collected + gap
    budget = {k: int(g * U * collected / gross) for k, g in gains.items()}
    per_source = {k: int(g * U * collected / gross) for k, g in faces.items()}
    carry = sum(budget.values()) - sum(per_source.values())
    if carry:
        assert shared and carry == 1
        return {"carry": carry}
    for k, f in faces.items():
        legs[k].trading += Q(per_source[k], U)
    dust = collected - Q(sum(budget.values()), U)
    assert 0 <= dust * U < len(budget)
    cut = gross - Q(sum(budget.values()), U)
    journal.extend([-gap, cut, -dust])
    reserve += collected - dust
    audit()
    lock = -(-budget["B"] // before["B"])
    paid = {}
    for k in sellers:
        paid[k] = int(legs[k].trading - (Q(lock, U) if k == "B" else 0))
        legs[k].trading -= paid[k]
        cash[k] += paid[k]
        reserve -= paid[k]
    audit()
    assert legs["B"].trading * U >= lock
    assert all(cash[k] == 0 for k in debtors)
    return dict(
        matched=matched,
        first_generation=int(sum(prior.values())),
        gross=int(gross),
        collected=int(collected),
        deficit=int(gap),
        cut=int(cut * U),
        dust=int(dust * U),
        single=per_source[n],
        large=budget["B"],
        lock=lock,
        small_payment=paid[n],
        big_payment=paid["B"],
        total_payment=sum(paid.values()),
        owners=len(budget),
        small_residual=int(sum(legs[k].trading for k in range(n, size)) * U),
        remaining_cash=int(cash["X"]),
        reserve_units=int(reserve * U),
        drawn=draw,
        insurer_left=int(insurance),
    )
