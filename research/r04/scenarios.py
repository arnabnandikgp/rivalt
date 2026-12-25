"""Directed contrasts with actual reference transfers and audited synthetic exit actions."""
from copy import deepcopy
from fractions import Fraction
import json

from reference import (Ledger, SCALE, at, book, available, integer, market, refused,
                       unwind, fee, native_replay)


def taken(**kwargs):
    w = book(**kwargs)
    w.apply("takeover",1,"A","R0")
    return w


def answer(w, mid=1):
    w.audit()
    m = w.markets[mid]
    keys = [k for k,a in w.accounts.items() if a.isolated_market == mid]
    return dict(q={k:at(w,k,mid).lots for k in keys},
                equity={k:integer(Fraction(w.health(k)[0],SCALE)) for k in keys},
                fees=m.fees, insurance=m.insurance_funded, pool=m.pool,
                held=m.restricted, totals=[integer(t) for t in w.totals()[mid]])


def reallocate():
    # Counterfactual consensual block at mark, seller pays the ordinary fee.
    w = taken(wave=(5,5),caps=(6,4),capital=(722,482))
    for k in w.backstops:
        refused(w,"receiver capacity",w.apply,"takeover",1,"C",k)
    before = answer(w)
    z = deepcopy(w)
    z.sequence += 1
    px = z.markets[1].price
    for k,q in (("R0",-4),("R1",4)):
        from reference import Leg
        z.accounts[k].legs.setdefault(1,Leg()).fill(q,px,0)
        assert abs(at(z,k).lots) <= z.backstops[k]["limit"]
    debit = fee(4,px//SCALE)
    z.accounts["R0"].cash -= debit
    z.markets[1].fees += debit
    z.markets[1].lifetime_fees += debit
    for k in z.backstops:
        assert z.health(k)[2] >= z.health(k)[3]+2*SCALE
    z.audit()
    moved = answer(z)
    z.apply("takeover",1,"C","R0")
    assert [at(z,k).lots for k in z.backstops] == [6,4]
    return dict(before=before, redistributed=moved, after=answer(z))


def main():
    cases={"native_reference":native_replay(),"redistribution":reallocate()}
    w = taken(alternate=True)
    w.apply("mark",1,1080*SCALE,0)
    w.apply("takeover",1,"C","R0")
    assert at(w,"R0").lots == 4 and w.markets[1].fees == 6
    cases["opposite_flow"] = answer(w)

    w = taken()
    refused(w,"consent",unwind,w,"R0",4,919,owner="someone else")
    refused(w,"strict reduction",unwind,w,"R0",10,919)
    refused(w,"strict reduction",unwind,w,"R0",-1,921)
    w.apply("notice_backstop","b0","R0")
    w.time = 10
    refused(w,"notice effective",w.apply,"takeover",1,"C","R0")
    w = unwind(w,"R0",9,919)
    refused(w,"still has obligations",w.apply,"release_backstop","b0","R0")
    before = answer(w)
    w.apply("collect","R0",False)
    w.apply("release_backstop","b0","R0")
    recovered=w.accounts["b0"].cash
    assert recovered==1202-9-fee(9,919)
    w.apply("withdraw","b0",recovered)
    cases["notice"]=dict(before_collection=before,withdrawn=recovered)

    z = taken(capital=(922,))
    z = unwind(z,"R0",4,919)
    assert available(z,"R0")[0]==4
    refused(z,"receiver funded margin",z.apply,"takeover",1,"C","R0")
    cases["lost_headroom"]=answer(z)
    z = unwind(z,"R0",1,919)
    z.apply("takeover",1,"C","R0")
    cases["sold_another_lot"]=answer(z)

    # Split voluntary sale succeeds, takeover then waits. Do not charge the sale twice.
    z = unwind(taken(),"R0",4,919)
    z.apply("mark",1,1000*SCALE,0)
    refused(z,"healthy",z.apply,"takeover",1,"C","R0")
    cases["intervening_rebound"]=answer(z)
    z.apply("mark",1,920*SCALE,0)
    z.apply("takeover",1,"C","R0")
    assert z.markets[1].fees==7
    z.apply("mark",1,790*SCALE,0)
    assert z.health("R0")[0] == -103*SCALE
    cases["second_shock"]=answer(z)

    # A queued second victim can exhaust insurance despite restored physical room.
    for cover in (74,75):
        z = unwind(taken(insurance=cover),"R0",4,919)
        z.apply("mark",1,880*SCALE,0)
        assert z.health("C")[0] == -75*SCALE
        if cover==74:
            refused(z,"insufficient funded insurance",z.apply,"takeover",1,"C","R0")
            z.apply("record_default","C",1)
            refused(z,"consent",unwind,z,"R0",1,879)
        else:
            z.apply("takeover",1,"C","R0")
            assert not z.markets[1].insurance_funded
        cases["cover_"+str(cover)] = answer(z)

    # Shared physical custody, two markets, a large unrelated deposit in one run only.
    episodes=[]
    for eth_funds, unrelated in ((1202,0),(1402,0),(1402,1_000_000)):
        w=Ledger({1:1000*SCALE,2:1000*SCALE})
        market(w,1,1,(9,5),(10,),(1202,),insurance=74)
        market(w,2,-1,(9,5),(10,),(eth_funds,),insurance=75,prefix="eth")
        if unrelated:
            w.apply("deposit","outside",unrelated)
        for mid,prefix,sign in ((1,"",1),(2,"eth",-1)):
            w.apply("takeover",mid,prefix+"A",prefix+"R0")
            w=unwind(w,prefix+"R0",sign*4,1000-sign*81,maker=prefix+"M",mid=mid)
        w.apply("mark",1,880*SCALE,0)
        w.apply("mark",2,1120*SCALE,0)
        refused(w,"insufficient funded insurance",w.apply,"takeover",1,"C","R0")
        w.apply("record_default","C",1)
        if eth_funds==1202:
            refused(w,"receiver funded margin",w.apply,"takeover",2,"ethC","ethR0")
            cases["insufficient_short_margin"]=answer(w,2)
            continue
        w.apply("takeover",2,"ethC","ethR0")
        if unrelated:
            w.apply("withdraw","outside",unrelated)
        episodes.append([answer(w,1),answer(w,2)])
        assert w.markets[1].insurance_funded==74 and w.markets[2].insurance_funded==0
        assert w.markets[1].restricted and not w.markets[2].restricted
    assert episodes[0]==episodes[1]
    cases["two_markets"]=episodes[0]

    # Best fit is a heuristic, not a guarantee once a third arrival exists.
    from compare import take
    for ordering in (("R0","R1","R0"),("R1","R0","R0")):
        # 6 and 4. A=2, C=4. A third victim of 4 follows.
        w=book(wave=(2,4),caps=(6,4),capital=(722,482))
        w.apply("mark",1,1000*SCALE,0)
        w.apply("create_isolated","D",1)
        w.apply("deposit","D",421)
        w.apply("deposit","B",441)
        w.apply("fill","D","M",1,4,1000*SCALE,2)
        w.apply("fill","B","M",1,-4,1000*SCALE,2)
        w.apply("mark",1,920*SCALE,0)
        if ordering[0]=="R1":
            for k in ("A","C","D"):
                w,lane=take(w,k,1)
            assert lane is None
            cases["third_fit"]=answer(w)
        else:
            for k,lane in zip(("A","C","D"),ordering):
                w.apply("takeover",1,k,lane)
            cases["third_alternative"]=answer(w)

    print(json.dumps(cases,indent=2,sort_keys=True))


if __name__=="__main__":
    main()
