"""Equal economic eligibility for paired and proportional reduction; broader oracle only."""
import json
from copy import deepcopy
from fractions import Fraction

from proportional import ExposureBook, SCALE, Rejected


class BroaderCohort(ExposureBook):
    def accepts_open_pnl(self, pnl):
        return True


def setup(model, alice_size, side):
    book = model({1:100*SCALE})
    book.markets[1].im, book.markets[1].mm = 30, 15
    for owner in ["debtor","bob","alice","healthy","early"]:
        book.apply("create_isolated",owner,1)
        book.apply("deposit",owner,1 if owner=="debtor" else 40)
    for owner in ["debtor","healthy"]:
        book.apply("fill",owner,"early",1,2*side,100*SCALE,0)
    if alice_size:
        book.apply("fill","early","alice",1,side*alice_size,100*SCALE,0)
    entry = (100-3*side)*SCALE
    book.apply("mark",1,entry,0)
    book.apply("fill","early","bob",1,side*(4-alice_size),entry,0)
    book.apply("mark",1,(100-2*side)*SCALE,0)
    book.apply("record_default","debtor",1)
    return book


def try_fallback(book):
    # Try genuine release-A operations. Each failed attempt rolls back the complete ledger.
    receipts = []
    for receiver in book.backstops:
        before = deepcopy(book.__dict__)
        try:
            book.apply("takeover", 1, "debtor", receiver)
            return "funded_takeover", receipts
        except Rejected as error:
            assert book.__dict__ == before
            receipts.append(str(error))
    for name,account in book.accounts.items():
        leg=account.legs.get(1)
        if not leg or leg.lots*book.accounts["debtor"].legs[1].lots>=0:
            continue
        before=deepcopy(book.__dict__)
        try:
            book.apply("authorized_full_pair",1,"debtor",name)
            return "classical_adl",receipts
        except Rejected as error:
            assert book.__dict__==before
            receipts.append(str(error))
    return "pending",receipts


def run(model,alice_size,side,insure=False):
    book=setup(model,alice_size,side)
    market=book.markets[1]
    if insure:
        book.apply("deposit","backer",100)
        book.apply("configure_exposure_budget",1,2,0)
        book.apply("commit_backstop","backer","backer","receiver",1,100,2,2,10)
        book.apply("set_initial_insurance_limit",1,3)
        book.apply("insurance_top_up",1,3)
    initial=deepcopy(book)
    eligible=list(book.eligible_opposites("debtor",1))
    assert all(book.health(n)[1]>0 for n in ["bob",*(["alice"] if alice_size else [])])
    total=sum(abs(leg.lots) for _,leg in eligible)
    if model is ExposureBook:
        assert total==alice_size
    else:
        assert total==4
    mark=market.price
    actions=[]
    if total<2:
        if not insure:
            try:
                book.apply("research_proportional",1,"debtor",mark,0)
            except Rejected as error:
                assert str(error)=="insufficient eligible exposure" and book.__dict__==initial.__dict__
            else:
                raise AssertionError("insufficient cohort closed")
        result,actions=try_fallback(book)
    else:
        book.apply("research_proportional",1,"debtor",mark,0)
        result="proportional"
    delta={}
    for n in ("alice","bob"):
        old=initial.accounts[n].legs.get(1)
        leg=book.accounts[n].legs.get(1)
        delta[n]=0 if not leg else abs(old.lots-leg.lots)
        if model is ExposureBook and n=="bob":
            assert book.accounts[n]==initial.accounts[n]
            assert book.generations.get((n,1))==initial.generations.get((n,1))
    bob=book.accounts["bob"].legs[1]
    if result=="proportional":
        assert sum(delta.values())==2 and book.health("debtor")[0]==-3*SCALE
        for n,a in book.accounts.items():
            assert a.cash==initial.accounts[n].cash and book.health(n)[0]==initial.health(n)[0]
    elif result=="funded_takeover":
        assert book.accounts["receiver"].legs[1].lots==2*side and book.accounts["debtor"].legs[1].lots==0
        assert book.markets[1].insurance_funded==0 and book.takeovers[-1]["deficit"]==3*SCALE
    else:
        assert sum(delta.values())==0 and book.__dict__==initial.__dict__ and len(actions)>0
    assert book.accounts["early"]==initial.accounts["early"]
    book.audit()
    return dict(side="long" if side==1 else "short",alice_position=alice_size,bob_position=4-alice_size,
        policy="nonnegative" if model is ExposureBook else "broader_reference_only",
        eligible_lots=total, coefficient_remaining=str(Fraction(total-2,total)) if total>=2 else None,
        closed_lots=delta, bob_realized_atoms=str(Fraction(bob.trading,SCALE)),
        debtor_lots_after=book.accounts["debtor"].legs[1].lots,
        receiver_lots_after=book.accounts["receiver"].legs[1].lots if insure else 0,
        insurance_used_atoms=3-book.markets[1].insurance_funded if insure else 0,
        resolution=result, fallback_refusals=actions)


if __name__=="__main__":
    rows=[]
    for side in (1,-1):
        for qty in (0,1,2,3):
            for model in (ExposureBook,BroaderCohort):
                rows.append(run(model,qty,side))
        rows.append(run(ExposureBook,1,side,True))
    print(json.dumps(rows,indent=2))
