"""Counterfactual only. Common-mark reduction previously approved for research.
No new authority, no draw beyond the exhausted cap, no partial ADL at bankruptcy.
"""

from fractions import Fraction as Q
from copy import deepcopy
from shock import expected, Market

U = 10**12


def pair(count, big_first):
    captured = []
    base = expected(count, lambda *args: captured.extend(deepcopy(args)))
    cash, legs, reserve, fees, vault, insurance, draw = captured
    n = base["n"]
    cutoff = Market(55)
    assert base["draw"] == draw == n // 3
    old = {k: a.trading for k, a in legs.items() if a.trading}
    assert sum(old.values()) == reserve
    failures = [k for k, a in legs.items() if cash[k] + a.claim(cutoff) < 0]
    eligible = [i for i in range(n, count)]
    eligible.insert(0 if big_first else len(eligible), "B")
    for k in eligible:
        a = legs[k]
        assert a.lots < 0 and a.open_pnl(55) >= 0
        assert 20 * (cash[k] + a.claim(cutoff)) > 55 * abs(a.lots)
    sales = iter(eligible)
    j = next(sales)
    trades = 0
    for k in failures:
        loser = legs[k]
        while loser.lots:
            if not legs[j].lots:
                j = next(sales)
            winner = legs[j]
            size = min(loser.lots, -winner.lots)
            before = (loser.lots + winner.lots, loser.claim(cutoff) + winner.claim(cutoff))
            loser.fill(-size, 55, 0)
            winner.fill(size, 55, 0)
            assert before == (loser.lots + winner.lots, loser.claim(cutoff) + winner.claim(cutoff))
            trades += 1
    if legs[j].lots == 0:
        j = next(sales)
    assert sum(a.lots for a in legs.values()) == 0 and legs[j].lots == -1
    assert sum(a.claim(cutoff) for a in legs.values()) == reserve
    assert sum(cash.values()) + fees + reserve == vault
    # Isolate only new face. The fresh collection from X also requires
    # its complete solvent BTC context as in the mixed control.
    delta = {k: int(a.claim(cutoff) - old.get(k, 0)) for k, a in legs.items()}
    assert delta["X"] == -33 and cash["X"] == 266
    paid = loss = 0
    for k, net in delta.items():
        if net < 0:
            collected = int(min(cash[k], -net))
            cash[k] -= collected
            paid += collected
            loss += -net - collected
    gross = sum(max(v, 0) for v in delta.values())
    assert gross == paid + loss and loss == 13 * n + 34
    # One distinct owner per new gain. Round once to internal units.
    awarded = {k: max(0, v) * paid * U // gross for k, v in delta.items()}
    dust = paid * U - sum(awarded.values())
    assert 0 <= dust < len(eligible)
    for k, a in legs.items():
        if a.lots:
            a.entry = Q(55)
        a.trading = old.get(k, 0) + Q(awarded[k], U)
    # Dust is disjoint from outstanding settlement claims.
    remaining = reserve + Q(sum(awarded.values()), U)
    assert sum(cash.values()) + fees + remaining + Q(dust, U) == vault
    assert sum(a.claim(cutoff) for a in legs.values()) == remaining
    assert all(a.trading >= old.get(k, 0) for k, a in legs.items())
    assert all(
        20 * (cash[k] + a.claim(cutoff)) > 55 * abs(a.lots) for k, a in legs.items() if a.lots
    )
    # Prorate retained locks on a partial close. Fractions here describe
    # ideal lock proportions only, without a new payout permission.
    retained = Q(old.get(j, 0)) + Q(awarded[j], U) * 33 / delta[j]
    return dict(
        rows=count,
        order="large first" if big_first else "small first",
        matched_edges=trades,
        disrupted=len(eligible) - int(big_first),
        remaining_short=j,
        remaining_old_lock=int(old.get(j, 0)),
        retained_lock=str(retained),
        old_face=int(reserve),
        funded=paid,
        face=gross,
        loss=loss,
        dust_units=dust,
        remaining_cross_cash=int(cash["X"]),
        drawable=0,
    )
