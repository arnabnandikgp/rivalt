"""Produce cutoff snapshots from committed actions in the independent v0.3 ledger.

Fixture amounts use the independent ledger unit of 10**-6 quote atoms. Only this adapter knows
the original ledger layout. Checked-in snapshots let Cargo run offline.
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tests/reference"))
from ledger import Ledger, SCALE


def account(w, name, cash, isolated=None):
    if isolated is not None:
        w.apply("create_isolated", name, isolated)
    w.apply("deposit", name, cash)


def trade(w, a, b, lots, price, mid=1):
    w.apply("fill", a, b, mid, lots, price * SCALE, 0)


def flat(cash=80, cross=False, extra=0, prepaid=False):
    w = Ledger({0: 200 * SCALE, 1: 100 * SCALE})
    account(w, "debtor", cash, 1)
    account(w, "alice", 60)
    account(w, "bob", 20, 1)
    if cross:
        account(w, "btc-maker", 100, 0)
        trade(w, "alice", "btc-maker", 1, 200, 0)
    for creditor in ("alice", "bob"):
        trade(w, creditor, "debtor", 1, 100)
    w.apply("mark", 1, 150 * SCALE, 0)
    for creditor in ("alice", "bob"):
        trade(w, creditor, "debtor", -1, 150)
    if extra:
        w.apply("recovery", 1, extra)
    if prepaid:
        for who in ("alice", "bob"):
            w.apply("pay", who, 1, 50, 50)
    if cross:
        w.apply("mark", 0, 100 * SCALE, 0)
    w.apply("record_default", "debtor", 1)
    return w


def funding(unpaid=False):
    w = Ledger({1: 100 * SCALE})
    account(w, "alice", 20, 1)
    account(w, "bob", 20, 1)
    account(w, "debtor", 10, 1)
    account(w, "short", 200, 1)
    trade(w, "alice", "short", 1, 100)
    trade(w, "bob", "debtor", 1, 100)
    w.apply("mark", 1, 200 * SCALE, 0)
    trade(w, "bob", "debtor", -1, 200)
    w.apply("record_default", "debtor", 1)
    w.apply("mark", 1, 200 * SCALE, (40 if unpaid else 20) * SCALE)
    w.apply("collect", "short")
    w.apply("collect", "debtor")
    if unpaid:
        w.apply("collect", "alice")
    return w


def empty_reserve():
    w = Ledger({1: 100 * SCALE})
    for who in ("debtor", "early", "later"):
        account(w, who, 20, 1)
    trade(w, "early", "debtor", 1, 100)
    w.apply("mark", 1, 120 * SCALE, 0)
    trade(w, "later", "early", 1, 120)
    w.apply("collect", "debtor")
    w.apply("pay", "early", 1, 20, 20)
    w.apply("mark", 1, 170 * SCALE, 0)
    trade(w, "later", "debtor", -1, 170)
    w.apply("record_default", "debtor", 1)
    return w


def receipt():
    w = Ledger({1: 100 * SCALE})
    account(w, "winner", 100, 1)
    account(w, "debtor", 100, 1)
    trade(w, "winner", "debtor", 1, 100)
    w.apply("mark", 1, 220 * SCALE, 0)
    trade(w, "winner", "debtor", -1, 220)
    w.apply("record_default", "debtor", 1)
    return w


def integral(value):
    assert int(value) == value
    return int(value)


def snapshot(w):
    w.audit()
    # Fixtures use one physical vault and no pre-existing receipt/lane balances.
    assert not (w.takeovers or w.resolution_cases or w.lane_fractions or w.residual_fractions)
    result = {"vault": w.vault * SCALE, "surplus": w.surplus * SCALE,
              "cash": {who: a.cash * SCALE for who, a in w.accounts.items()}, "markets": {}}
    for mid, m in w.markets.items():
        assert not (m.insurance_refund or m.dust or m.fees or m.insurance_funded)
        market = {"mark": m.price, "mm_bps": m.mm, "funding_index": m.index,
                  "pool": m.pool * SCALE + m.pool_fraction,
                  "evidence": [row[4] for row in w.default_evidence if row[1] == mid],
                  "journal": [dict(reason=j.reason, amount=integral(j.atoms * SCALE))
                              for j in w.journal if j.market == mid], "legs": {}}
        for who, a in w.accounts.items():
            assert a.reserved == 0
            if mid not in a.legs:
                continue
            leg = a.legs[mid]
            market["legs"][who] = dict(lots=leg.lots, realized=leg.trading,
                                       open=integral(leg.open_pnl(m.price)),
                                       funding=leg.funding + leg.pending(m.index),
                                       isolated=a.isolated_market == mid)
        result["markets"][mid] = market
    return result


def main():
    examples = {"flat": flat(), "cross": flat(cross=True), "funding": funding(), "receipt": receipt()}
    examples["empty_reserve"] = empty_reserve()
    examples["unpaid_funding"] = funding(unpaid=True)
    examples["covered"] = flat(extra=110)
    examples["prepaid"] = flat(extra=100, prepaid=True)
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    from mark_pair import select_opposite
    for name in ("alice", "bob"):
        examples["paired_" + name] = select_opposite(name)
    select_opposite("bob", candidate_entry=97)
    print(json.dumps({name: snapshot(venue) for name, venue in examples.items()},
                     indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
