"""Whole-lot proportional exposure research. Exact targets use rational arithmetic."""
import json
import random
import sys
from copy import deepcopy
from fractions import Fraction
from itertools import product
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Rejected, SCALE, require
from test_adl import AuthorizedPairLedger


def awards(lots, wanted):
    """Registry order is the order of the supplied canonical lot vector."""
    total = sum(lots)
    require(lots and all(n >= 0 for n in lots) and 0 < wanted <= total, "invalid reduction")
    ideal = [Fraction(q * wanted, total) for q in lots]
    allocated = [int(x) for x in ideal]
    rank = sorted(range(len(lots)), key=lambda i: (-(ideal[i] - allocated[i]), i))
    for i in rank[:wanted - sum(allocated)]:
        allocated[i] += 1
    assert sum(allocated) == wanted
    assert all(0 <= a <= n and abs(a - t) < 1 for a,n,t in zip(allocated,lots,ideal))
    return allocated


def vectors():
    cases = [(list(lots), bad) for lots in product(range(4), repeat=3) for bad in range(1, sum(lots)+1)]
    rng = random.Random(318)
    for _ in range(128):
        lots = [rng.randrange(1,100) for _ in range(rng.randrange(2,32))]
        cases.append((lots,rng.randint(1,sum(lots))))
    return [(lots,bad,awards(lots,bad)) for lots,bad in cases]


class ExposureBook(AuthorizedPairLedger):
    def _apply(self, op, args):
        if op != "research_proportional":
            return super()._apply(op, args)
        mid, debtor, price, index = args
        market = self.markets[mid]
        distressed = self.accounts[debtor].legs[mid]
        require(market.restricted and any(e[1:3] == (mid,market.default_epoch) and e[4] == debtor
                for e in self.default_evidence), "recorded isolated bankruptcy")
        require((price,index) == (market.price,market.index) and self.health(debtor)[0] < 0,
                "current depreciated account required")
        require(not self.orders and not self.backstops and not self.maker_lanes, "unencumbered trial")
        sign = 1 if distressed.lots > 0 else -1
        opposite = [(name, a.legs[mid]) for name,a in self.accounts.items()
                    if mid in a.legs and a.legs[mid].lots * sign < 0]
        require(distressed.lots and all(self.accounts[n].isolated_market==mid and self.health(n)[1]>0
                and leg.open_pnl(price)>=0 for n,leg in opposite), "supported homogeneous book")
        quantities = awards([abs(leg.lots) for _,leg in opposite], abs(distressed.lots))
        affected = [(distressed, distressed.lots)] + [
            (leg, -sign*qty) for (_,leg),qty in zip(opposite,quantities) if qty]
        for leg,closed in affected:
            prior = leg.claim(market)
            # Eager closing of the selected lots at the mark. Only their funding becomes realized.
            old_index, old_due = leg.checkpoint, leg.funding
            leg.fill(-closed,price,index)
            leg.funding = old_due + closed * (old_index-index)
            leg.checkpoint = old_index if leg.lots else 0
            require(leg.claim(market) == prior, "forced close changed economic claim")


def economic_case(side, sizes, bad, zero_gain=False):
    venue = ExposureBook({1:100*SCALE})
    market = venue.markets[1]
    market.im,market.mm = 30,15
    shorts = [f"opposite-{i}" for i in range(len(sizes))]
    for name in ["debtor",*shorts,"healthy","early"]:
        venue.apply("create_isolated",name,1)
        venue.apply("deposit",name, max(1,bad) if name=="debtor" else 1000)
    remaining = bad
    for name,size in zip(shorts,sizes):
        taken = min(size,remaining)
        if taken:
            venue.apply("fill", "debtor", "early" if zero_gain else name, 1, side*taken, 100*SCALE,0)
        if size>taken:
            venue.apply("fill","healthy","early" if zero_gain else name,1,side*(size-taken),100*SCALE,0)
        remaining -= taken
    mark = (100-2*side)*SCALE
    index = side*SCALE//4
    venue.apply("mark",1,mark,index)
    if zero_gain:
        for name,size in zip(shorts,sizes):
            venue.apply("fill","early",name,1,side*size,mark,0)
    venue.apply("record_default","debtor",1)
    prior = deepcopy(venue)
    try:
        venue.apply("research_proportional",1,"debtor",mark+1,index)
    except Rejected:
        assert venue.__dict__ == prior.__dict__
    else:
        raise AssertionError("accepted stale mark")
    action = ("research_proportional", 1, "debtor", mark, index)
    try:
        venue.apply_atomic([action, action])
    except Rejected:
        assert venue.__dict__ == prior.__dict__
    else:
        raise AssertionError("committed an already-closed lot twice")
    venue.apply(*action)
    assert venue.accounts["debtor"].legs[1].lots == 0 and venue.health("debtor")[0] < 0
    assert venue.markets[1].restricted and venue.markets[1].pool == 0
    assert venue.journal == prior.journal and venue.vault == prior.vault
    for name in venue.accounts:
        a,b = prior.accounts[name], venue.accounts[name]
        assert a.cash == b.cash and venue.health(name)[0] == prior.health(name)[0]
        if 1 in a.legs:
            assert a.legs[1].claim(prior.markets[1]) == b.legs[1].claim(venue.markets[1])
    closed = [abs(prior.accounts[n].legs[1].lots-venue.accounts[n].legs[1].lots) for n in shorts]
    assert closed == awards(sizes,bad)
    return dict(debtor_side="long" if side>0 else "short", eligible_sizes=sizes, bankrupt_lots=bad,
                opposing_open_gain_at_close="zero" if zero_gain else "positive", closed=closed,
                funding_index= index, mark_atoms=mark//SCALE, funding_scale=SCALE,
                ideal_lots=[str(Fraction(bad*q,sum(sizes))) for q in sizes],
                unresolved_deficit_atoms=str(-venue.health("debtor")[0]/Fraction(SCALE)),
                changes_to_funded_cash_atoms=0)


if __name__ == "__main__":
    if sys.argv[1:] == ["--vectors"]:
        print(json.dumps(vectors(),separators=(",",":")))
    else:
        books = [economic_case(s, sizes, bad, zero) for s in (1,-1)
            for sizes,bad,zero in [([1,1],1,True),([1,2,4],3,False),([6,4,10],10,False),([1,2],3,False)]]
        print(json.dumps(books,indent=2))
