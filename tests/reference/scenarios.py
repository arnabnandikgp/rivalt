"""Run the P01 reference scenarios: python3 tests/reference/scenarios.py."""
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


def funded_relay(fully_allocated=False):
    """Two owner-signed fills per pair, with fee budgets kept separate from the trade PnL."""
    w = Ledger({0: price(100_000)})
    parties = ("A", "B", "C", "maker")
    for name, atoms in zip(parties, (1_004_100_000, 1_003_980_000, 1_054_080_000, cash(2_000))):
        w.apply("create_isolated", name, 0)
        w.apply("deposit", name, atoms)
    if fully_allocated:
        w.apply("deposit", "unrelated", cash(10_000_000) - w.vault)
        assert w.vault == cash(10_000_000) and w.surplus == 0
    w.markets[0].maker_stress_bps = 200
    samples = []

    def record(label):
        market = w.markets[0]
        claims = [w.accounts[p].legs[0].claim(market) if 0 in w.accounts[p].legs else 0 for p in parties]
        assert all(value == int(value) for value in claims)
        samples.append({"label": label, "cash": [str(w.accounts[p].cash) for p in parties[:3]],
                        "fees": str(market.fees), "pool": str(market.pool),
                        "claims": [str(int(x)) for x in claims]})

    def paired(buyer, seller, lots=Q//10):
        p = w.markets[0].price
        w.apply_atomic([("fill", buyer, "maker", 0, lots, p, 2),
                        ("fill", seller, "maker", 0, -lots, p, 2)])
        maker = w.accounts["maker"]
        assert maker.cash == cash(2000) and maker.legs[0].lots == 0 and maker.legs[0].claim(w.markets[0]) == 0

    return w, samples, record, paired


def golden_relayed():
    w, samples, record, paired = funded_relay()
    record("funded fixture")
    paired("A", "B")
    record("A buys and B sells")
    w.apply("mark", 0, price(105_000), 0)
    record("first mark increase")
    paired("C", "A")
    record("A closes against C")
    w.apply("collect", "B")
    record("B loss funds the market")
    w.apply_atomic([("pay", "A", 0, cash(500), cash(500)), ("withdraw", "A", cash(1500))])
    record("A leaves with 1500")
    w.apply("mark", 0, price(99_000), 0)
    record("rebound for short B")
    w.apply("collect", "C")
    record("C loss funds the market")
    before = deepcopy(w.__dict__)
    try:
        w.apply("pay", "B", 0, cash(600), cash(600))
    except Rejected:
        assert w.__dict__ == before
    else:
        raise AssertionError("open trading gain became spendable")
    record("open B cannot claim 600")
    paired("B", "C")
    record("B and C close")
    w.apply("pay", "B", 0, cash(600), cash(600))
    record("B receives six hundred")
    return samples


def cross_payment():
    w = Ledger({0: 100*SCALE, 1: 100*SCALE})
    for who in ("seed", "opposing", "claimant", "btc_maker", "eth_maker"):
        w.apply("deposit", who, 100)
    # Back the opening ETH pool with a separate loss and its final fractional atom.
    w.apply("fill", "seed", "opposing", 1, 1, 100*SCALE, 0)
    w.apply("mark", 1, 90*SCALE + SCALE//2, 0)
    w.apply("fill", "seed", "opposing", 1, -1, 90*SCALE + SCALE//2, 0)
    w.apply("collect", "seed")
    w.apply("mark", 1, 100*SCALE, 0)
    w.apply("fill", "claimant", "eth_maker", 1, 1, 100*SCALE, 2)
    w.apply("mark", 1, 150*SCALE, 0)
    w.apply("fill", "claimant", "eth_maker", 1, -1, 150*SCALE, 2)
    w.apply("fill", "claimant", "btc_maker", 0, 1, 100*SCALE, 2)
    w.apply("mark", 0, 95*SCALE, 0)

    def reject(actions):
        before = deepcopy(w.__dict__)
        try:
            w.apply_atomic(actions)
        except Rejected:
            assert w.__dict__ == before
            return
        raise AssertionError("unprepared or unfunded cross payment passed")

    payment = ("pay", "claimant", 1, 6, 6)
    reject([payment])
    w.apply("fill", "claimant", "btc_maker", 0, -1, 95*SCALE, 2)
    reject([payment])
    reject([("collect", "claimant"), ("pay", "claimant", 1, 50, 50)])
    w.apply_atomic([("collect", "claimant"), payment])
    return dict(cash=str(w.accounts["claimant"].cash),
                btc_pool=str(w.markets[0].pool), eth_pool=str(w.markets[1].pool),
                eth_fraction=str(w.markets[1].pool_fraction),
                balances=[str(w.accounts["claimant"].legs[i].trading//SCALE) for i in (0,1)])


def payout_limits():
    w, samples, record, paired = funded_relay(fully_allocated=True)
    def refused(*actions):
        before = deepcopy(w.__dict__)
        try:
            w.apply_atomic(actions)
        except Rejected:
            assert w.__dict__ == before
        else:
            raise AssertionError("unexpected successful payment or withdrawal")

    record("fully allocated ten million")
    paired("A", "B")
    record("A and B open")
    w.apply("mark", 0, price(105_000), 0)
    paired("C", "A")
    record("five hundred eligible with no pool")
    refused(("pay", "A", 0, cash(500), 1))
    w.apply("pay", "A", 0, cash(500), 0)
    record("no funded payout")
    w.apply("mark", 0, price(103_500), 0)
    w.apply("collect", "B")
    record("350 actually collected")
    w.apply("mark", 0, price(105_000), 0)
    refused(("pay", "A", 0, cash(500), cash(350)+1))
    w.apply("pay", "A", 0, cash(500), cash(350))
    record("150 remains unpaid")
    refused(("pay", "A", 0, cash(150), cash(150)))
    w.apply("collect", "B")
    record("recovered remaining 150")
    w.apply("pay", "A", 0, cash(150), cash(150))
    record("first claim fully paid")
    w.apply("mark", 0, price(110_000), 0)
    w.apply("collect", "B")
    record("500 backs the partial-close test")
    refused(("pay", "C", 0, cash(500), 1))
    paired("A", "C", lots=40_000)
    record("40 percent close realizes 200")
    leg = w.accounts["C"].legs[0]
    assert (leg.trading, leg.open_pnl(w.markets[0].price)) == (cash(200)*SCALE, cash(300)*SCALE)
    refused(("pay", "C", 0, cash(500), cash(200)+1))
    pay = ("pay", "C", 0, cash(500), cash(200))
    refused(pay, ("withdraw", "C", 591_100_001))
    record("failed withdrawal restores the 200 claim")
    w.apply_atomic([pay, ("withdraw", "C", 591_100_000)])
    record("300 open gain remains ineligible")
    refused(("pay", "C", 0, cash(300), 1))
    assert w.markets[0].restricted is False and w.markets[0].pool == cash(300)
    return samples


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
    parser.add_argument("scenario", nargs="?", default="all", choices=("all", "T06", "E01", "E02", "payout-limits", "cross-payment"))
    selected = parser.parse_args().scenario
    scenarios = {"T06": lambda: {"zero_fee": golden(), "two_bps": golden(2), "neutral_maker": golden_relayed()}, "E01": timing, "E02": scarce, "payout-limits": payout_limits, "cross-payment": cross_payment}
    print(json.dumps({name: fn() for name, fn in scenarios.items() if selected in ("all", name)}, indent=2))
