"""Counterfactual loss realization on the same registered book under two eligibility rules."""
import json
from copy import deepcopy

from mark_pair import MarkPair, SCALE, opposing_book, refused


class IncludingLosses(MarkPair):
    """Mathematical comparator. Registry identity, quantity and healthy-opposite checks still apply."""

    def accepts_open_pnl(self, pnl):
        return True


def observation(book):
    account = book.accounts["bob"]
    market = book.markets[1]
    leg = account.legs[1]
    assert leg.trading % SCALE == 0 and leg.open_pnl(market.price) % SCALE == 0
    return dict(funded_cash=account.cash, lots=leg.lots, realized=int(leg.trading // SCALE),
                unrealized=int(leg.open_pnl(market.price) // SCALE))


def compare(sole_losing):
    outcomes = {}
    approved_book = opposing_book(MarkPair, candidate_entry=97, sole_losing=sole_losing)
    for model, policy in [(MarkPair, "eligible_nonnegative"), (IncludingLosses, "including_losses")]:
        book = opposing_book(model, candidate_entry=97, sole_losing=sole_losing)
        assert approved_book.__dict__ == book.__dict__
        assert observation(book) == dict(funded_cash=40, lots=-1, realized=0, unrealized=-1)
        assert book.health("bob")[1] > 0
        target = book.selected("debtor", 1)
        assert target == ("bob" if model is IncludingLosses else None if sole_losing else "alice")
        def close(candidate):
            return ("research_mark_pair", 1, 1, "debtor", candidate, 98*SCALE, 0)
        if target != "bob":
            refused(book, *close("bob"))
        if target:
            book.apply(*close(target))
        after_pair = observation(book)
        unresolved_lots = book.accounts["debtor"].legs[1].lots
        assert book.markets[1].restricted and unresolved_lots == int(target is None)
        assert after_pair["funded_cash"] == 40
        assert after_pair["realized"] == (-1 if target == "bob" else 0)

        # One timeline pays any realized debt immediately. A second allows the price to recover first.
        collected = deepcopy(book)
        if after_pair["realized"] < 0:
            collected.apply("collect", "bob")
        assert collected.accounts["bob"].cash == (39 if target == "bob" else 40)
        prior_pool = book.markets[1].pool
        assert collected.markets[1].pool - prior_pool == int(target == "bob")
        book.apply("mark", 1, 97*SCALE, 0)
        at_entry = observation(book)
        assert at_entry["unrealized"] == 0
        assert at_entry["realized"] == (-1 if target == "bob" else 0)
        book.audit()
        collected.audit()
        outcomes[policy] = dict(closed=target, debtor_lots_still_open=unresolved_lots,
            bob_after_pair=after_pair, bob_cash_after_collecting_realized_debt=collected.accounts["bob"].cash,
            bob_at_97_before_collection=at_entry)
    return outcomes


if __name__ == "__main__":
    print(json.dumps({"mark": 98, "bob_short_entry": 97, "alice_short_entry": 100,
                      "two_opposites": compare(False), "sole_losing_opposite": compare(True)}, indent=2))
