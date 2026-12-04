"""W-G09 exact comparison. Transfer exposure at the mark and retain the source's deficit."""

from fractions import Fraction
from math import ceil

from generation_close import GenerationBook
from mark_pair import refused
from proportional import SCALE, require
from ledger import Leg


class ReceiverBook(GenerationBook):
    def _apply(self, op, args):
        if op != "research_uninsured_receiver":
            return super()._apply(op, args)
        mid, epoch, who, receiver, price, index = args
        market = self.markets[mid]
        source, destination = self.accounts[who], self.accounts[receiver]
        cap = self.backstops.get(receiver)
        require(
            who != receiver
            and market.restricted
            and epoch == market.default_epoch
            and any(
                r[1:3] == (mid, epoch) and r[4] == who for r in self.default_evidence
            ),
            "verified source and market required",
        )
        require(
            (price, index) == (market.price, market.index)
            and source.isolated_market == mid
            and destination.isolated_market == mid
            and cap
            and not market.insurance_funded,
            "bounded uninsured isolated case",
        )
        require(
            not self.orders
            and who not in self.maker_lanes
            and who not in self.backstops
            and (cap["exit_time"] is None or self.time < cap["exit_time"]),
            "ineligible commitment",
        )
        old = source.legs[mid]
        size = old.lots
        require(size and self.health(who)[0] < 0, "unresolved bankrupt exposure")
        incoming = destination.legs.setdefault(mid, Leg())
        require(
            not incoming.lots and not incoming.claim(market),
            "trial requires empty receiver",
        )
        incoming.fill(size, price, index)
        _, _, admission, im = self.health(receiver)
        require(
            abs(size) + cap["reserved_base"] <= cap["limit"]
            and admission >= (ceil(Fraction(im, SCALE)) + cap["stress"]) * SCALE,
            "receiver admission",
        )
        prior = old.claim(market)
        old.fill(-size, price, index)
        require(
            old.claim(market) == prior and incoming.claim(market) == 0,
            "historical value moved with exposure",
        )
        self.generations[who, mid] = self.generations.get((who, mid), 1) + 1
        self._collect(who, recognize_open=False)
        require(
            source.cash == 0 and old.claim(market) < 0,
            "exhausted unfunded source required",
        )


def scenario(side):
    venue = ReceiverBook({1: 100 * SCALE})
    venue.markets[1].im, venue.markets[1].mm = 30, 15
    for name, cash in (("debtor", 1), ("winner", 20)):
        venue.apply("create_isolated", name, 1)
        venue.apply("deposit", name, cash)
    venue.apply("fill", "debtor", "winner", 1, side, 100 * SCALE, 0)
    venue.apply("deposit", "backer", 100)
    venue.apply("configure_exposure_budget", 1, 2, 0)
    venue.apply("commit_backstop", "backer", "backer", "receiver", 1, 100, 2, 2, 10)
    mark = (100 - 2 * side) * SCALE
    venue.apply("mark", 1, mark, 0)
    venue.apply("record_default", "debtor", 1)
    refused(venue, "takeover", 1, "debtor", "receiver")
    refused(
        venue, "research_uninsured_receiver", 1, 1, "debtor", "receiver", mark + 1, 0
    )
    venue.apply("research_uninsured_receiver", 1, 1, "debtor", "receiver", mark, 0)
    require(venue.accounts["winner"].legs[1].lots == -side, "healthy hedge removed")
    assert (
        venue.accounts["receiver"].legs[1].lots == side
        and venue.accounts["receiver"].cash == 100
    )
    assert venue.markets[1].pool == 1 and venue.markets[1].insurance_funded == 0
    assert venue.accounts["debtor"].legs[1].claim(venue.markets[1]) == -SCALE
    assert venue.accounts["winner"].legs[1].claim(venue.markets[1]) == 2 * SCALE
    refused(venue, "research_close_generation", 1, 1, "debtor", mark, 0)
    refused(venue, "research_uninsured_receiver", 1, 1, "debtor", "receiver", mark, 0)
    venue.audit()
    return venue


if __name__ == "__main__":
    import json
    from reference.fixtures import snapshot

    print(
        json.dumps(
            {
                name: snapshot(scenario(side))
                for name, side in (("long", 1), ("short", -1))
            },
            indent=2,
            sort_keys=True,
        )
    )
