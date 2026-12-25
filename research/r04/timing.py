"""Sensitivity to exogenous depth, waiting, funding, and mark paths.
One slot in this abstract sequence is a decision period, with no wall-clock interpretation.
"""
from collections import Counter
from itertools import product
import json

from compare import transfer
from reference import SCALE, at, book, fee, unwind, Rejected


def cycle(sign, t0, t1, late1, late2, gap, insurance, committed, rule):
    # Two funded potential buyers have separately committed cash. Only M quotes at first.
    w = book(sign,insurance=insurance,capital=(committed,))
    w.apply("configure_exposure_budget",1,30,0)
    w.apply("deposit","lp2",1500)
    w.apply("commit_maker_lane","lp2","lp2","N",1,1500,10,0)
    w.apply("takeover",1,"A","R0")
    cost = done = paid = 0
    side = "R0"
    if rule=="early" and t0 is not None:
        px = 1000 - sign*(80+t0)
        w = unwind(w,side,sign*4,px)
        cost,paid = 4*t0+fee(4,px),1
    if rule != "wait":
        z = transfer(w,"C",side)
        if z is None and t1 is not None and not paid and rule!="hold":
            px = 1000 - sign*(80+t1)
            nxt = unwind(w,side,sign*4,px)
            z = transfer(nxt,"C",side)
            # Post-hoc sensitivity. At t1 only, what if this owner declined a
            # refill that would breach maintenance another 85 atoms away?
            # No access to the t2 mark or bids. Keep t2 retries unchanged.
            if z and rule == "buffer":
                from copy import deepcopy
                stressed = deepcopy(z)
                stressed.apply("mark", 1, (1000 - sign*165)*SCALE, 0)
                if stressed.health(side)[1] <= 0:
                    z = None
            if z:
                cost,paid = 4*t1+fee(4,px),1
        if z:
            w,done=z,1
    on_time=done
    w.apply("mark",1,(1000-sign*gap)*SCALE,0)
    # Every bidder is rechecked at the new snapshot. If the debtor recovers, never force a transfer.
    recovered = int(not done and w.health("C")[1]>0)
    if not done and not recovered and rule!="hold":
        z = transfer(w,"C",side)
        if z is None and not paid:
            bids=sorted((d,k) for d,k in ((late1,"M"),(late2,"N")) if d is not None)
            for spread, maker in bids:
                px = 1000 - sign*(gap+spread)
                try:
                    candidate = unwind(w,side,sign*4,px,maker=maker)
                except Rejected:
                    continue
                z=transfer(candidate,"C",side)
                if z:
                    cost,paid=4*spread+fee(4,px),1
                    break
        if z:
            w,done=z,1
    w.audit()
    assert done == int(at(w,"C").lots==0)
    return dict(prompt=on_time,completed=done,recovered=recovered,waiting=1-done-recovered,
                cost=cost,traded=paid,draw=insurance-w.markets[1].insurance_funded,
                receiver_breached=int(w.health(side)[1]<=0),
                receiver_deficit=max(0,-w.health(side)[0]//SCALE),
                debtor_deficit=max(0,-w.health("C")[0]//SCALE))


def main():
    groups={}
    examples={}
    rules=("hold","early","now","wait","buffer")
    # Exogenous single-use four-lot quotes and repricing. A missing bid is None.
    for params in product((1,-1),(None,1),(None,1,10),(None,10),(None,0,5),
                          (0,80,120,165,210),(0,75),(1202,1602)):
        s,t0,t1,b1,b2,gap,cover,committed=params
        states={rule:cycle(*params,rule) for rule in rules}
        for name in ("all", "gap_"+str(gap),"capital_"+str(committed),"insurance_"+str(cover)):
            g=groups.setdefault(name,Counter())
            g["books"]+=1
            for role,row in states.items():
                for k,v in row.items():
                    g[role+"_"+k]+=v
            compare = {
                "early_beats_now":states["early"]["completed"]>states["now"]["completed"],
                "wait_misses":states["wait"]["waiting"]>states["now"]["waiting"],
                "wait_saves":states["wait"]["completed"] and states["now"]["completed"]
                             and states["wait"]["cost"]<states["now"]["cost"],
                "wait_avoids_transfer":states["wait"]["recovered"] and states["now"]["prompt"],
                "now_adds_receiver_breach":states["now"]["receiver_breached"]>states["hold"]["receiver_breached"],
            }
            for label,flag in compare.items():
                g[label]+=int(flag)
                if flag:
                    examples.setdefault(label,dict(inputs=params,outcomes=states))
    assert groups["all"]["wait_draw"]>0 and groups["all"]["books"]==1440
    assert all(k in examples for k in ("early_beats_now","wait_misses","wait_saves","wait_avoids_transfer"))
    print(json.dumps(dict(groups=groups, examples=examples),indent=2,sort_keys=True))


if __name__=="__main__":
    main()
