"""Variant C. Isolated economic reference; no program or guardian authority is granted."""

import json
from copy import deepcopy
from fractions import Fraction

from mark_pair import refused
from mixed_exposure import setup, try_fallback
from proportional import ExposureBook, Rejected, SCALE, require


class GenerationBook(ExposureBook):
    def _apply(self, op, args):
        if op != "research_close_generation":
            return super()._apply(op, args)
        mid, epoch, debtor, price, index = args
        market = self.markets[mid]
        require(
            market.restricted
            and epoch == market.default_epoch
            and any(
                r[1:3] == (mid, epoch) and r[4] == debtor for r in self.default_evidence
            ),
            "verified market and default required",
        )
        require((price, index) == (market.price, market.index), "stale cutoff")
        require(
            self.accounts[debtor].legs[mid].lots and self.health(debtor)[0] < 0,
            "unresolved bankrupt exposure required",
        )
        require(
            not self.backstops and not self.maker_lanes,
            "unencumbered isolated trial only",
        )
        members = [
            (name, acct)
            for name, acct in self.accounts.items()
            if acct.isolated_market == mid
        ]
        require(
            all(
                acct.isolated_market == mid
                for acct in self.accounts.values()
                if mid in acct.legs
            ),
            "cross position requires a portfolio checkpoint",
        )
        require(
            all(
                self.accounts[name].isolated_market == mid
                for (name, _), o in self.orders.items()
                if o["open"] and o["mid"] == mid
            ),
            "unsupported cross order",
        )
        require(
            sum(acct.legs[mid].lots for _, acct in members if mid in acct.legs) == 0,
            "incomplete signed exposure",
        )
        for (name, _), order in self.orders.items():
            if order["open"] and order["mid"] == mid:
                self.accounts[name].reserved -= order["held"]
                order.update(open=False, held=0, rev=order["rev"] + 1)
        for name, acct in members:
            self.generations[name, mid] = self.generations.get((name, mid), 1) + 1
            leg = acct.legs.get(mid)
            if leg and leg.lots:
                prior = leg.claim(market)
                leg.fill(-leg.lots, price, index)
                require(leg.claim(market) == prior, "closing changed historical value")


def book(side, bad, paired, orders=False):
    venue = GenerationBook({m: 100 * SCALE for m in range(1, 101)})
    venue.markets[1].im, venue.markets[1].mm = 30, 15
    for name, mid, cash in [
        ("debtor", 1, bad),
        ("opposite", 1, 10 * bad + 100),
        ("long", 1, 10 * paired + 100),
        ("short", 1, 10 * paired + 100),
        ("flat", 1, 100),
        ("btc", 2, 200),
    ]:
        venue.apply("create_isolated", name, mid)
        venue.apply("deposit", name, cash)
    venue.apply("fill", "debtor", "opposite", 1, side * bad, 100 * SCALE, 0)
    if paired:
        venue.apply("fill", "long", "short", 1, side * paired, 100 * SCALE, 0)
    if orders:
        for name, mid, qty, reduce in [
            ("opposite", 1, side, True),
            ("flat", 1, 1, False),
            ("btc", 2, 1, False),
        ]:
            venue.apply(
                "place_order",
                name,
                name,
                1,
                mid,
                qty,
                100 * SCALE,
                1,
                1,
                1000,
                reduce,
                None,
                False,
                100 + qty,
            )
    venue.apply("mark", 1, (100 - 2 * side) * SCALE, side * SCALE // 4)
    venue.apply("record_default", "debtor", 1)
    return venue


def incidence(initial, final):
    market = initial.markets[1]
    owners = 0
    removed = 0
    crystallized = Fraction()
    for name, a in initial.accounts.items():
        old = a.legs.get(1)
        if not old or name == "debtor":
            continue
        size = abs(old.lots - final.accounts[name].legs[1].lots)
        if size:
            owners += 1
            removed += size
            crystallized += (
                size
                * max(0, -old.open_pnl(market.price))
                / Fraction(abs(old.lots) * SCALE)
            )
    return {
        "healthy_lots_closed": removed,
        "healthy_positions_closed_or_reduced": owners,
        "healthy_open_trading_losses_realized_atoms": str(crystallized),
    }


def compare(side, bad, matched):
    initial = book(side, bad, matched)
    mark, index = initial.markets[1].price, initial.markets[1].index
    cases = {
        "classical": ("authorized_full_pair", 1, "debtor", "opposite"),
        "common_mark": ("research_mark_pair", 1, 1, "debtor", "opposite", mark, index),
        "proportional": ("research_proportional", 1, "debtor", mark, index),
        "whole_generation": ("research_close_generation", 1, 1, "debtor", mark, index),
    }
    result = {}
    for name, action in cases.items():
        venue = deepcopy(initial)
        venue.apply(*action)
        if name == "whole_generation":
            for who, acct in initial.accounts.items():
                assert acct.cash == venue.accounts[who].cash
                if 1 in acct.legs:
                    assert acct.legs[1].claim(initial.markets[1]) == venue.accounts[
                        who
                    ].legs[1].claim(venue.markets[1])
                    assert venue.accounts[who].legs[1].lots == 0
            assert venue.vault == initial.vault and venue.journal == initial.journal
            assert all(venue.markets[k] == initial.markets[k] for k in range(2, 101))
            assert venue.accounts["btc"] == initial.accounts["btc"]
            refused(venue, *action)
        row = incidence(initial, venue)
        row["debtor_equity_atoms"] = str(Fraction(venue.health("debtor")[0], SCALE))
        result[name] = row
    assert all(
        result[k]["healthy_lots_closed"] == bad
        for k in ("classical", "common_mark", "proportional")
    )
    assert result["whole_generation"]["healthy_lots_closed"] == bad + 2 * matched
    return {
        "side": side,
        "bankrupt_lots": bad,
        "other_matched_pairs_lots": matched,
        "healthy_lot_amplification": str(Fraction(bad + 2 * matched, bad)),
        "outcomes": result,
    }


def controls():
    initial = book(1, 1, 2, True)
    end = deepcopy(initial)
    m = end.markets[1]
    close = ("research_close_generation", 1, 1, "debtor", m.price, m.index)
    refused(end, *close[:-2], m.price + 1, m.index)
    refused(end, *close[:-1], m.index + 1)
    refused(end, "research_close_generation", 1, 2, "debtor", m.price, m.index)
    before = deepcopy(end.__dict__)
    try:
        end.apply_atomic([close, close])
    except Rejected:
        assert end.__dict__ == before
    else:
        raise AssertionError("repeated generation settlement accepted")
    end.apply(*close)
    for name in ("opposite", "flat"):
        assert initial.accounts[name].reserved > 0 and end.accounts[name].reserved == 0
        assert not end.orders[name, 1]["open"] and end.orders[name, 1]["rev"] == 2
        refused(end, "fill_order", "keeper", name, 1, 1, "short", m.price)
        refused(
            end,
            "place_order",
            name,
            name,
            2,
            1,
            1,
            m.price,
            1,
            1,
            1000,
            False,
            None,
            False,
            100,
        )
    assert (
        end.accounts["btc"] == initial.accounts["btc"]
        and end.orders["btc", 1] == initial.orders["btc", 1]
    )
    # The funded v0.3 takeover removes the debtor's exposure. Generation settlement
    # is then inadmissible even if a historical financial restriction still exists.
    funded = setup(GenerationBook, 1, 1)
    funded.apply("deposit", "backer", 100)
    funded.apply("configure_exposure_budget", 1, 2, 0)
    funded.apply("commit_backstop", "backer", "backer", "receiver", 1, 100, 2, 2, 10)
    funded.apply("set_initial_insurance_limit", 1, 3)
    funded.apply("insurance_top_up", 1, 3)
    assert try_fallback(funded)[0] == "funded_takeover"
    refused(funded, "research_close_generation", 1, 1, "debtor", 98 * SCALE, 0)
    return {
        "orders_retired": 2,
        "peer_order_retired": False,
        "peer_markets_unchanged": 99,
        "refused_after_funded_takeover": True,
        "replayed_and_stale_cutoffs_refused": True,
    }


if __name__ == "__main__":
    print(
        json.dumps(
            {
                "controls": controls(),
                "books": [
                    compare(side, bad, paired)
                    for side in (1, -1)
                    for bad, paired in [(1, 0), (1, 1), (1, 49), (75, 25), (1, 49999)]
                ],
            },
            indent=2,
        )
    )
