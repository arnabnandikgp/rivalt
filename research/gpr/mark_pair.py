"""Exact matched-book comparison of classical ADL and the approved common-mark candidate."""
from copy import deepcopy
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Rejected, SCALE, require
from test_adl import AuthorizedPairLedger


class MarkPair(AuthorizedPairLedger):
    profit_priority = False

    def accepts_open_pnl(self, pnl):
        return pnl >= 0

    def eligible_opposites(self, debtor, mid):
        market = self.markets[mid]
        quantity = self.accounts[debtor].legs[mid].lots
        for name, account in self.accounts.items():
            if name == debtor or account.isolated_market != mid or account.reserved:
                continue
            leg = account.legs.get(mid)
            if (leg and leg.lots * quantity < 0 and self.accepts_open_pnl(leg.open_pnl(market.price))
                    and self.health(name)[1] > 0):
                yield name, leg

    def selected(self, debtor, mid):
        market = self.markets[mid]
        quantity = self.accounts[debtor].legs[mid].lots
        eligible = [name for name, leg in self.eligible_opposites(debtor, mid) if leg.lots == -quantity]
        if not eligible:
            return None
        if self.profit_priority:
            return max(eligible, key=lambda name: self.accounts[name].legs[mid].open_pnl(market.price))
        return eligible[0]

    def _apply(self, op, args):
        if op != "research_mark_pair":
            return super()._apply(op,args)
        mid, epoch, debtor, counterparty, mark, index = args
        m = self.markets[mid]
        require(m.restricted and epoch == m.default_epoch and
                any(market == mid and e == epoch and source == debtor
                    for _,market,e,_,source,_ in self.default_evidence), "verified pending debtor required")
        require((mark,index)==(m.price,m.index), "stale common valuation")
        require(debtor != counterparty and self.health(debtor)[0] < 0 and not self.backstops,
                "verified bankrupt source and no committed receiver required in fixture")
        require(not self.orders and all(self.accounts[name].isolated_market==mid and
                self.accounts[name].reserved==0 for name in (debtor,counterparty)), "unencumbered isolated pair")
        left,right = (self.accounts[name].legs[mid] for name in (debtor,counterparty))
        require(left.lots and left.lots==-right.lots and self.health(counterparty)[1]>0,
                "full matched healthy opposite required")
        require(self.accepts_open_pnl(right.open_pnl(mark)), "ineligible opposing open trading profit")
        require(counterparty == self.selected(debtor, mid), "different earlier eligible source")
        for name,leg in ((debtor,left),(counterparty,right)):
            value = leg.claim(m)
            leg.fill(-leg.lots,mark,index)
            require(leg.claim(m)==value, "common close changed economic value")
            self.generations[name,mid]=self.generations.get((name,mid),1)+1
        self._collect(debtor,recognize_open=False)


def refused(w,*action):
    before=deepcopy(w.__dict__)
    try:
        w.apply(*action)
    except Rejected:
        assert before==w.__dict__
        return
    raise AssertionError(action)


class ProfitPriorityPair(MarkPair):
    """Counterfactual comparator with registration order breaking equal-profit ties."""
    profit_priority = True


def opposing_book(model, candidate_entry, sole_losing=False):
    """Earlier Bob and later Alice hold shorts; optional voluntary close leaves only Bob."""
    venue = model({1: 100 * SCALE})
    venue.markets[1].im, venue.markets[1].mm = 30, 15
    for name, cash in (("debtor", 1), ("bob", 40), ("alice", 40), ("long", 40)):
        venue.apply("create_isolated", name, 1)
        venue.apply("deposit", name, cash)
    # Zero fees isolate the change in claim timing for the cross-language oracle.
    venue.apply("fill", "alice", "debtor", 1, -1, 100 * SCALE, 0)
    venue.apply("mark", 1, candidate_entry * SCALE, 0)
    venue.apply("fill", "long", "bob", 1, 1, candidate_entry * SCALE, 0)
    if sole_losing:
        venue.apply("fill", "alice", "long", 1, 1, candidate_entry * SCALE, 0)
    if candidate_entry != 98:
        venue.apply("mark", 1, 98 * SCALE, 0)
    venue.apply("record_default", "debtor", 1)
    return venue


def select_opposite(chosen, candidate_entry=98):
    model = ProfitPriorityPair if chosen == "alice" else MarkPair
    venue = opposing_book(model, candidate_entry)
    action = ("research_mark_pair", 1, 1, "debtor", chosen, 98 * SCALE, 0)
    if chosen == "bob" and candidate_entry == 98:
        refused(venue, "research_mark_pair", 1, 1, "debtor", "alice", 98*SCALE, 0)
    if chosen == "bob" and candidate_entry < 98:
        # Healthy in funded terms despite losing money on the current short.
        assert venue.health(chosen)[1] > 0
        refused(venue, *action)
        assert venue.accounts[chosen].legs[1].lots == -1
    else:
        venue.apply(*action)
        assert venue.accounts[chosen].legs[1].lots == 0
        assert venue.accounts[chosen].cash == 40 and venue.markets[1].pool == 1
    venue.audit()
    return venue


def scenario(side, replacement, prepaid):
    w=MarkPair({1:100*SCALE})
    m=w.markets[1]
    m.im,m.mm=30,15
    for name,cash in (("debtor",1),("early",40),("opposite",40)):
        w.apply("create_isolated",name,1)
        w.apply("deposit",name,cash)
    w.apply("fill","early","debtor",1,-side,100*SCALE,2)
    price=(100-2*side)*SCALE
    w.apply("mark",1,price,0)
    if replacement:
        w.apply("fill","early","opposite",1,side,price,2)
    name="opposite" if replacement else "early"
    if prepaid:
        w.apply("recovery",1,2)
        w.apply("pay","early",1,2,2)
    w.apply("record_default","debtor",1)
    assert w.health("debtor")[0]==-SCALE
    prior_claim=w.accounts[name].legs[1].claim(w.markets[1])
    classic=deepcopy(w)
    action=("authorized_full_pair",1,"debtor",name)
    if replacement:
        refused(classic,*action)
    else:
        classic.apply(*action)
    classic_sacrifice=prior_claim-classic.accounts[name].legs[1].claim(classic.markets[1])
    initial_cash=w.accounts[name].cash
    cash_paid_earlier=w.accounts["early"].cash
    lots=w.accounts[name].legs[1].lots
    refused(w,"research_mark_pair",1,1,"debtor",name,price+1,0)
    refused(w,"research_mark_pair",1,2,"debtor",name,price,0)
    w.apply("research_mark_pair",1,1,"debtor",name,price,0)
    mark_sacrifice=prior_claim-w.accounts[name].legs[1].claim(w.markets[1])
    assert w.accounts[name].cash==initial_cash and w.accounts[name].legs[1].lots==0
    assert w.accounts["debtor"].cash==0
    assert w.accounts["debtor"].legs[1].claim(w.markets[1])==-SCALE
    require(w.markets[1].pool==1,"only the debtor's atom entered the pool")
    eligible=sum(max(0,a.legs[1].claim(w.markets[1])) for a in w.accounts.values() if 1 in a.legs)
    assert eligible==(0 if prepaid else 2*SCALE)
    if eligible:
        w.apply_atomic([("writeoff_flat",1,1,"debtor"),("impair_only_claim",1,1,"debtor","early")])
        assert w.accounts["early"].legs[1].claim(w.markets[1])==SCALE
    else:
        assert w.markets[1].restricted and w.accounts["early"].cash==cash_paid_earlier
    # Signed exposure left in the alternative determines the value of the removed hedge.
    next_mark=price-2*side*SCALE
    prior_q=classic.accounts[name].legs[1].lots
    assert prior_q==(lots if replacement else 0)
    assert classic_sacrifice==(0 if replacement else SCALE) and mark_sacrifice==0
    impaired=sum(j.atoms for j in w.journal if j.reason=="claim_impairment")
    still_owed=-w.accounts["debtor"].legs[1].claim(w.markets[1])/SCALE
    w.audit()
    classic.audit()
    return dict(side="long" if side==1 else "short", opposing_open_gain=0 if replacement else 2,
                prior_gain_paid=prepaid, classical_forced_lots=abs(lots-prior_q),
                mark_forced_lots=abs(lots), classical_sacrifice_atoms=int(classic_sacrifice/SCALE),
                mark_price_sacrifice_atoms=int(mark_sacrifice/SCALE), counterparty_funded_cash_change=w.accounts[name].cash-initial_cash,
                hedge_pnl_difference_at_followup_atoms=int(prior_q*(next_mark-price)/SCALE),
                historical_profit_impairment_atoms=int(impaired), deficit_still_pending_atoms=int(still_owed))


def selection_sweep():
    """Twelve independently initialized books with the same four registration ranks."""
    result = {}
    for model in (MarkPair, ProfitPriorityPair):
        removed = [0] * 4
        payable, locked = 0, 0
        forgone = [0] * 4
        for trial in range(12):
            early_gain = trial % 4
            venue = model({1: 100 * SCALE})
            venue.markets[1].im, venue.markets[1].mm = 30, 15
            sellers = [f"short-{rank}" for rank in range(4)]
            for who in ["debtor", *sellers, *[f"long-{n}" for n in range(3)]]:
                venue.apply("create_isolated", who, 1)
                venue.apply("deposit", who, 1 if who == "debtor" else 40)
            venue.apply("fill", sellers[early_gain], "debtor", 1, -1, 100*SCALE, 0)
            venue.apply("mark", 1, 98*SCALE, 0)
            for n, who in enumerate(s for s in sellers if s != sellers[early_gain]):
                venue.apply("fill", f"long-{n}", who, 1, 1, 98*SCALE, 0)
            venue.apply("record_default", "debtor", 1)
            chosen = venue.selected("debtor", 1)
            prior = deepcopy(venue)
            venue.apply("research_mark_pair", 1, 1, "debtor", chosen, 98*SCALE, 0)
            assert all(venue.accounts[s].cash == prior.accounts[s].cash for s in sellers)
            legs = [venue.accounts[s].legs[1] for s in sellers]
            market = venue.markets[1]
            face = sum(leg.claim(market) for leg in legs)
            reserve = venue.markets[1].pool
            assert face == 2*SCALE and reserve == 1
            payable += reserve * sum(leg.trading for leg in legs) // face
            locked += reserve * sum(leg.open_pnl(market.price) for leg in legs) // face
            venue.apply("mark", 1, 96*SCALE, 0)
            prior.apply("mark", 1, 96*SCALE, 0)
            for i, who in enumerate(sellers):
                old, new = prior.accounts[who].legs[1], venue.accounts[who].legs[1]
                removed[i] += abs(old.lots-new.lots)
                forgone[i] += int((old.claim(prior.markets[1])-new.claim(venue.markets[1]))/SCALE)
            venue.audit()
        assert sum(removed)==12 and sum(forgone)==24 and payable+locked==12
        result["profit_priority" if model.profit_priority else "canonical"] = dict(
            independent_defaults=12, forced_lots_by_registration_rank=removed,
            foregone_hedge_pnl_at_96_atoms_by_rank=forgone,
            immediately_payable_atoms=int(payable), locked_awards_atoms=int(locked))
    return result


if __name__=="__main__":
    result = selection_sweep() if sys.argv[1:] == ["--selection"] else [
        scenario(side, swap, prepaid) for side in [1,-1]
        for swap,prepaid in [(True,False),(True,True),(False,False)]
    ]
    print(json.dumps(result,indent=2))
