"""Exact matched-book comparison of classical ADL and the approved common-mark candidate."""
from copy import deepcopy
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests/reference"))
from ledger import Rejected, SCALE, require
from test_adl import AuthorizedPairLedger


class MarkPair(AuthorizedPairLedger):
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


if __name__=="__main__":
    print(json.dumps([scenario(side,swap,prepaid) for side in [1,-1] for swap,prepaid in
                      [(True,False),(True,True),(False,False)]],indent=2))
