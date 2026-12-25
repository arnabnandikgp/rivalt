"""Incidence and participation sensitivities. Quote atoms, except where labeled."""
from itertools import product
import json

from reference import SCALE, at, book, fee, refused, unwind


def close_at_bid(mark, depth):
    # Hypothetical full direct execution, not Rivalt's mark transfer.
    lots = 5
    residual = 105*lots + (mark-1000)*lots
    result = dict(mark=mark, depth=depth, equity_at_mark=residual)
    if depth >= lots:
        debit = lots + fee(lots, mark-1)
        result.update(trader_concession_and_fee=debit, after_direct=residual-debit)
    return result


def capital():
    # Only this sensitivity varies the authorized base and committed balance.
    cases = []
    for limit, cash in ((10, 1202), (10, 1290), (14, 1202), (14, 1289), (14, 1290)):
        w = book(caps=(limit,), capital=(cash,))
        w.apply("takeover", 1, "A", "R0")
        reason = "receiver capacity" if limit < 14 else "receiver funded margin"
        if limit < 14 or cash < 1290:
            refused(w, reason, w.apply, "takeover", 1, "C", "R0")
        else:
            w.apply("takeover", 1, "C", "R0")
            assert at(w, "R0").lots == 14
        cases.append(dict(limit=limit, cash=cash, complete=not at(w, "C").lots))
    return cases


def terms():
    # Flat price after the exit. Carry and hedge cost are illustrative independent
    # inputs. Funding is net paid (negative for a receipt). No conversion from SOL.
    out = []
    for days, annual_bps, hedge, funding in product((1, 7), (0, 1000), (0, 40), (-20, 0, 20)):
        capital_days = 110000 * days
        carry = (capital_days * annual_bps + 3650000 - 1) // 3650000
        charge = 4 + fee(4, 91999) + carry + hedge + funding
        out.append(dict(days=days, annual_bps=annual_bps, capital_days=capital_days,
                        capital_cost=carry, hedge_cost=hedge, funding_paid=funding,
                        required_compensation=charge))
    return out


def main():
    w = book(capital=(110000,), entry=100000, margin=10500, maker_cash=150000, maker_cap=9)
    w.apply("takeover", 1, "A", "R0")
    before = w.health("R0")[0]
    z = unwind(w, "R0", 4, 91999)
    z.apply("takeover", 1, "C", "R0")
    assert before - z.health("R0")[0] == 78*SCALE
    assert z.health("M")[0] - w.health("M")[0] == 4*SCALE
    assert z.markets[1].fees - w.markets[1].fees == 74
    direct = [close_at_bid(p, d) for p in (920, 895) for d in (4, 5)]
    assert [r.get("after_direct") for r in direct] == [None, 119, None, -6]
    # Flat funding, unhedged. R now owns ten instead of nine lots. Compare
    # receiver and debtor together before treating a change as a system saving.
    shocks = []
    for price in (92000, 91922, 92078, 91000, 93000):
        delta = price - 92000
        change = dict(receiver=delta-78, maker=4+4*delta, debtor=-5*delta, fee_counter=74)
        assert sum(change.values()) == 0
        shocks.append(dict(price=price, change_vs_hold=change))
    print(json.dumps(dict(direct=direct, standby=capital(), participation=terms(),
                          shock_incidence=shocks), sort_keys=True, indent=2))


if __name__ == "__main__":
    main()
