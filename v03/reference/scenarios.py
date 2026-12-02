"""Run the P01 reference scenarios: python3 v03/reference/scenarios.py."""
import argparse
from copy import deepcopy
from fractions import Fraction
import json
from math import ceil

from ledger import Ledger, Rejected, SCALE

USD = 10**6
# A scenario lot is one BTC lot. A USD/BTC price is 10^6 subatoms/lot.
Q = 10**6


def price(usd):
    return usd * SCALE


def cash(usd):
    return usd * USD


def golden(fee=0):
    w = Ledger({0: price(100_000)})
    # Risk-increasing fills must still meet full IM after actual fees.
    for name, atoms in (("A", cash(1000) + (2_000_000 if fee else 0)), ("B", cash(1000)),
                        ("C", cash(1050) + (2_100_000 if fee else 0))):
        w.apply("deposit", name, atoms)
    w.apply("fill", "A", "B", 0, Q//10, price(100_000), fee)
    w.apply("mark", 0, price(105_000), 0)
    w.apply("fill", "C", "A", 0, Q//10, price(105_000), fee)
    w.apply("collect", "B")
    assert w.totals()[0] == (0, cash(500)*SCALE, cash(500)*SCALE, 0)
    w.apply("pay", "A", 0, cash(500), cash(500))
    a_withdrawal = cash(1500)
    w.apply("withdraw", "A", a_withdrawal)
    w.apply("mark", 0, price(99_000), 0)
    w.apply("collect", "C")
    assert w.totals()[0] == (0, cash(600)*SCALE, cash(600)*SCALE, 0)
    before = deepcopy(w.__dict__)
    try:
        w.apply("pay", "B", 0, cash(600), 1)
    except Rejected:
        assert before == w.__dict__
    else:
        raise AssertionError("open profit funded")
    w.apply("fill", "B", "C", 0, Q//10, price(99_000), fee)
    w.apply("pay", "B", 0, cash(600), cash(600))
    assert w.totals()[0] == (0, 0, 0, 0)
    assert w.accounts["B"].cash == cash(1100) - (1_980_000 if fee else 0)
    assert w.accounts["C"].cash == cash(450)
    assert w.markets[0].fees == (6_080_000 if fee else 0)
    return {"withdrawn_atoms": str(a_withdrawal), "ending_vault_atoms": str(w.vault),
            "fees_atoms": str(w.markets[0].fees), "commits": w.sequence}


def timing():
    w = Ledger({0: price(100)})
    for trader in ("collected", "untouched", "maker"):
        w.apply("deposit", trader, cash(100 if trader == "maker" else 30))
    for trader in ("collected", "untouched"):
        w.apply("fill", trader, "maker", 0, Q, price(100), 0)
    w.apply("mark", 0, price(80), 0)
    dip = deepcopy(w)
    w.apply("collect", "collected")
    w.apply("mark", 0, price(100), 0)
    rows = {}
    for who in ("collected", "untouched"):
        a = w.accounts[who]
        l = a.legs[0]
        e, h, eligible, im = w.health(who)
        surplus = eligible - ceil(im / SCALE) * SCALE
        # A flat-priced additional buy at 10% IM in the zero-fee fixture.
        incremental_notional = max(0, surplus) * 10
        key = l.entry - l.checkpoint - Fraction(a.cash*SCALE + l.trading + l.funding, l.lots)
        rows[who] = dict(cash_atoms=str(a.cash), realized_subatoms=str(l.trading+l.funding),
                         open_subatoms=str(l.open_pnl(w.markets[0].price)), equity_subatoms=str(e),
                         maintenance_surplus_subatoms=str(h), key_subatoms_per_lot=str(key),
                         admission_subatoms=str(eligible), incremental_notional_subatoms=str(incremental_notional),
                         withdrawal_atoms=str(w.withdrawable(who)))
    assert rows["collected"]["withdrawal_atoms"] == "0"
    assert rows["untouched"]["withdrawal_atoms"] == str(cash(20))
    assert rows["collected"]["maintenance_surplus_subatoms"] == rows["untouched"]["maintenance_surplus_subatoms"]
    for label, at_dip, at_rebound in (("demand_only", ["collected"], []),
                                     ("interval_at_dip", ["collected","untouched"], []),
                                     ("interval_after_rebound", [], ["collected","untouched"])):
        clocked = deepcopy(dip)
        for who in at_dip:
            clocked.apply("collect", who)
        clocked.apply("mark", 0, price(100), 0)
        for who in at_rebound:
            clocked.apply("collect", who)
        rows[label] = [str(clocked.withdrawable(who)) for who in ("collected","untouched")]
    return rows


def proportional(debts, budget):
    """Research comparator only. Largest remainder, ascending ID breaks ties."""
    budget = min(budget, sum(debts.values()))
    if not budget:
        return dict.fromkeys(debts, 0)
    exact = {m: Fraction(d*budget, sum(debts.values())) for m, d in debts.items()}
    paid = {m: int(x) for m, x in exact.items()}
    order = sorted(debts, key=lambda m: (paid[m] - exact[m], m))
    for m in order[:budget-sum(paid.values())]:
        paid[m] += 1
    return paid


def scarce():
    w = Ledger({0: price(100), 1: price(100)})
    for who in ("cross", "maker0", "maker1"):
        w.apply("deposit", who, cash(60 if who == "cross" else 100))
    for mid in (1, 0):  # adverse insertion order
        w.apply("fill", "cross", "maker"+str(mid), mid, Q, price(100), 0)
    for mid in (1, 0):
        w.apply("mark", mid, price(50), 0)
    alternate = deepcopy(w)
    w.apply("collect", "cross")
    w.apply("collect", "cross")
    debts = {}
    for mid, l in alternate.accounts["cross"].legs.items():
        l.prepare(alternate.markets[mid])
        debts[mid] = -(l.trading+l.funding)//SCALE
    shares = proportional(debts, alternate.accounts["cross"].cash)
    # One hypothetical atomic collection against the same complete snapshot.
    for mid, atoms in shares.items():
        alternate.accounts["cross"].legs[mid].apply_payment(-atoms)
        alternate.accounts["cross"].cash -= atoms
        alternate.markets[mid].pool += atoms
    alternate.audit()
    outcomes = {}
    for policy, world in (("market_id", w), ("proportional_experiment", alternate)):
        a = world.accounts["cross"]
        pools = [world.markets[m].pool for m in sorted(debts)]
        remaining = [-a.legs[m].trading//SCALE for m in sorted(debts)]
        assert sum(pools) == cash(60) and sum(remaining) == cash(40) and a.cash == 0
        outcomes[policy] = {"pool_atoms": list(map(str, pools)), "remaining_debt_atoms": list(map(str, remaining)),
                            "equity_subatoms": str(world.health("cross")[0])}
    assert proportional({0: 3, 1: 2}, 1) == {0: 1, 1: 0}
    # Splitting two atoms into two calls can change the result through rounding.
    assert proportional({0: 1, 1: 3}, 2) == {0: 1, 1: 1}
    assert proportional({0: 1, 1: 3}, 1) == proportional({0: 1, 1: 2}, 1) == {0: 0, 1: 1}
    return outcomes


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("scenario", nargs="?", default="all", choices=("all", "T06", "E01", "E02"))
    selected = parser.parse_args().scenario
    scenarios = {"T06": lambda: {"zero_fee": golden(), "two_bps": golden(2)}, "E01": timing, "E02": scarce}
    print(json.dumps({name: fn() for name, fn in scenarios.items() if selected in ("all", name)}, indent=2))
