"""Independent funded-transfer versus exposure-reduction controls. Atoms, no price slippage."""

from fractions import Fraction
from itertools import permutations
import json
from reference import HERE, Leg, Market, U
import sys

sys.path.insert(0, str(HERE.parent / "gpr9"))
import live


def route(
    price,
    insurance,
    allowance,
    voluntary,
    backstop,
    maker,
    include_maker=False,
    reverse=False,
):
    # Both profitable shorts face the same mark. A is older than B.
    # D: +3 at 100, funded 12. A: -1 at 105. B: -2 at 97.5.
    # Other funded assets are not in the eligible waterfall.
    market = Market(price)
    legs = {"D": Leg(3, 100), "A": Leg(-1, 105), "B": Leg(-2, Fraction(195, 2))}
    cash = {"D": 12, "A": 100, "B": 200, "V": 10 * voluntary, "R": 10 * backstop}
    legs.update(V=Leg(), R=Leg())
    old, unrelated = 17, 103
    vault = sum(cash.values()) + insurance + old + unrelated

    def claims():
        return {k: int(v.claim(market)) for k, v in legs.items()}

    initial = claims()
    assert sum(initial.values()) == sum(leg.lots for leg in legs.values()) == 0
    gap = max(0, -initial["D"] - cash["D"])
    if not gap:
        return dict(result="recovered", price=price)
    draw = min(insurance, allowance, gap)
    matched = {}
    # Counterfactual independent levers. A taker must fund the incoming lots.
    # Capacity pays no pre-existing debt. No receiver is assigned an underwater basis.
    for k, cap in [("V", voluntary), ("R", backstop)]:
        qty = min(cap, legs["D"].lots, 10 * cash[k] // price)
        if qty:
            legs["D"].fill(-qty, price, 0)
            legs[k].fill(qty, price, 0)
            assert 10 * cash[k] >= qty * price and claims() == initial
            matched[k] = qty
    for k in "BA" if reverse else "AB":
        if not legs["D"].lots:
            break
        if (k == "B" and maker and not include_maker) or legs[k].open_pnl(price) < 0:
            continue
        assert 20 * (cash[k] + initial[k]) > price * abs(legs[k].lots)
        qty = min(-legs[k].lots, legs["D"].lots)
        legs[k].fill(qty, price, 0)
        legs["D"].fill(-qty, price, 0)
        matched[k] = qty
        assert claims() == initial
    if legs["D"].lots:
        return dict(result="hold", unmatched=legs["D"].lots)
    assert sum(leg.lots for leg in legs.values()) == 0
    available = cash["D"] + draw
    cash["D"] = 0
    gross = sum(max(g, 0) for g in initial.values())
    amounts = {k: g * available * U // gross for k, g in initial.items() if g > 0}
    dust = available * U - sum(amounts.values())
    assert 0 <= dust < len(amounts)
    assert U * (draw - gap + gross) - sum(amounts.values()) - dust == 0
    assert (
        vault * U
        == (sum(cash.values()) + insurance - draw + old + unrelated) * U
        + sum(amounts.values())
        + dust
    )
    for k, leg in legs.items():
        assert not leg.lots or 20 * cash[k] > price * abs(leg.lots)
    return dict(
        result="resolved",
        forced=matched.get("A", 0) + matched.get("B", 0),
        match=matched,
        draw=draw,
        loss=gap - draw,
        awards=amounts,
        dust=dust,
    )


def owner():
    # Four isolated scopes of owner X. The two gains and two losses are not cross-margin.
    # Plus another owner Y with one positive claim. Old rights use their own reserve.
    faces = [1, 4, 0, 0, 3]
    claims = [1, 4, -3, -5, 3]
    cash = [0, 0, 1, 4, 0]
    costs = [min(c, max(-v, 0)) for c, v in zip(cash, claims)]
    budget = sum(costs)
    assert sum(claims) == 0 and budget == 5 and costs[2:4] == [1, 4]
    old = 7

    def award(face):
        return face * budget // sum(faces)

    joint = award(5)
    assert joint == 3 and award(1) + award(4) == 2
    for order in permutations(range(5)):
        seen = set()
        issued = [0, 0]
        totals = [0, 0]
        for i in (*order, *reversed(order)):
            if i in seen:
                continue
            seen.add(i)
            k = int(i == 4)
            prev = totals[k]
            totals[k] += faces[i]
            issued[k] += award(totals[k]) - award(prev)
        assert issued == [joint, 1]
        assert old + sum(issued) + 1 == old + budget
    # One full release, one partial, a later event and final clearance.
    lock = [joint - award(c) for c in [0, 1, 3, 5]]
    assert lock == [3, 3, 2, 0]
    # Destination is left unspecified. A prior reserved unit cannot cover either debt.
    assert old == 7 and sum(-min(v, 0) for v in claims) - budget == 3
    return dict(orders=120, independent=2, joint=joint, locks=lock, old=old, dust=1)


def run():
    results = {}
    for cap in (0, 6, 18):
        for v, b in ((0, 0), (1, 0), (1, 1), (1, 2), (0, 3)):
            r = route(90, 18, cap, v, b, False)
            assert r["loss"] == 18 - cap and r["forced"] == 3 - v - b
            assert (
                r["awards"] == route(90, 18, cap, v, b, False, reverse=True)["awards"]
            )
            results[f"{cap}/{v}/{b}"] = r
    assert route(98, 18, 0, 0, 0, False)["result"] == "recovered"
    assert route(90, 18, 0, 0, 1, True) == dict(result="hold", unmatched=1)
    assert route(90, 18, 0, 0, 1, True, True)["forced"] == 2
    # Execute the older deterministic, fully covered group policy independently.
    shards = "01" * 250
    exhausted = live.replay(shards, [55] * 3, 0, False)
    funded = live.replay(shards, [55, 57, 56], 5000, True)
    rebound = live.rebound(shards, True)
    return dict(
        cases=results,
        owner=owner(),
        prior=dict(funded=funded, exhausted=exhausted, rebound=rebound),
    )


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
