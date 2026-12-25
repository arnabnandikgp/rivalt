"""Matched two-shock capital budgets. No future quote receives credit."""
from collections import Counter, defaultdict
from functools import lru_cache
from itertools import product
import json
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]/"tests/reference"))
from ledger import Ledger, SCALE

HERE = Path(__file__).resolve().parent
BOOKS = [(a,b) for a,b in product(range(1,7),repeat=2) if a+b <= 10]
SPLITS = ((10,), (6,4), (5,5), (4,3,3))
BUDGET = (100,400,600)
DEPART = ("all","receiver_away","notice_between")
RULES = ("first","fit","reserve")
SHOCKS = tuple(product((1,-1),(120,160),(230,270,310),(110,150),(230,260)))
checks = {}


@lru_cache(None)
def admission(cap,cash,q,old,px,delta):
    claim = q*(px-old)
    equity = cash+claim
    surplus = equity*10000-abs(q)*px*500
    required = (abs(q+delta)*px+9)//10+2
    ok = abs(q+delta)<=cap and cash+min(0,claim)>=required
    checks[cap,cash,q,old,px,delta] = (equity,surplus,int(ok))
    return equity,surplus,ok


def capital(caps,insurance):
    return [(lim,(2600-insurance)*lim//10) for lim in caps]


def path(book,shock,lanes,cover,departure,rule,force_first=None,trace=None):
    a,b = book
    s,gap,shock2,m,n = shock
    px,last=1000-s*gap,1000-s*shock2
    # Each victim first reaches exact maintenance on its designated wave.
    assert 20*(m-gap)<=px and 20*(n-gap)>px and 20*(n-shock2)<=last
    needs=(max(0,gap-m)*a,max(0,shock2-n)*b)
    first=[]
    for i,(cap,cash) in enumerate(lanes):
        if i==0 and departure=="receiver_away":
            continue
        if admission(cap,cash,0,px,px,s*a)[2] and needs[0]<=cover:
            left=min(cap,10*(cash-2)//px)-a
            # The second account's size is known, its future price is not.
            # Prefer leaving an independent lane that can accept it at the
            # largest absolute mark in the declared range, then more buffer.
            separate=any(j!=i and admission(c,k,0,1310,1310,s*b)[2]
                         for j,(c,k) in enumerate(lanes)
                         if j!=0 or departure=="all")
            priority={"first":(i,), "fit":(left,i),
                      "reserve":(not separate,-cash,i)}[rule]
            if force_first is None or force_first==i:
                first.append((priority,i))
    if not first:
        # Continue marking both original exposures after a missed first transfer.
        return (0,0,0,(shock2-m)*a+needs[1],0)
    _,chosen=min(first)
    if trace is not None:
        trace.append(chosen)
    cap,cash=lanes[chosen]
    equity,surplus,_=admission(cap,cash,s*a,px,last,s*b)
    distressed=int(surplus<=0)
    second=False
    if sum(needs)<=cover:
        for j,(limit,balance) in enumerate(lanes):
            if j==0 and departure!="all":
                continue
            previous=s*a if j==chosen else 0
            if admission(limit,balance,previous,px,last,s*b)[2]:
                if trace is not None:
                    trace.append(j)
                second=True
                break
    shortfall=max(0,-equity)+(0 if second else needs[1])
    return (1+int(second),int(second and not distressed),distressed,shortfall,
            needs[0]+int(second)*needs[1])


def verify_rust():
    data="".join(" ".join(map(str,k))+"\n" for k in checks)
    result=subprocess.run(["cargo","run","--quiet","--offline","--locked",
                           "--manifest-path",str(HERE/"Cargo.toml")],
                          input=data,text=True,stdout=subprocess.PIPE,check=True)
    for (k,want),line in zip(checks.items(),result.stdout.splitlines(),strict=True):
        assert tuple(map(int,line.split()))==want,(k,line,want)


def ledger_checks():
    count = Counter()
    for book,shock,split,cover,departure,rule in product(
            ((1,1),(4,1),(1,4),(3,2)),
            ((-1,120,310,110,260),(1,160,310,110,230),(-1,120,230,150,260)),
            ((6,4),(5,5)),BUDGET,DEPART,("fit","reserve")):
        lanes=capital(split,cover)
        s,gap,gap2,m,n=shock
        route=[]
        result=path(book,shock,lanes,cover,departure,rule,trace=route)
        w=Ledger({1:1000*SCALE})
        act=w.apply
        act("insurance_top_up",1,cover)
        act("set_initial_insurance_limit",1,cover)
        act("configure_exposure_budget",1,10,0)
        for i,(limit,cash) in enumerate(lanes):
            act("deposit","p"+str(i),cash)
            act("commit_backstop","p"+str(i),"p"+str(i),"R"+str(i),1,cash,limit,2,10)
        act("create_isolated","hedge",1)
        act("deposit","hedge",sum(book)*300)
        for who,q,margin in zip("AC",book,(m,n)):
            act("create_isolated",who,1)
            act("deposit",who,q*margin)
            act("fill",who,"hedge",1,s*q,1000*SCALE,0)
        if departure!="all":
            act("notice_backstop","p0","R0")
        for t,(who,g) in enumerate(zip("AC",(gap,gap2))):
            if departure=="receiver_away" or (t and departure=="notice_between"):
                act("advance_clock",10)
            act("mark",1,(1000-s*g)*SCALE,0)
            if t<len(route):
                act("takeover",1,who,"R"+str(route[t]))
        distressed=any(w.health(r)[1]<=0 for r in w.backstops)
        short=sum(max(0,-w.health(k)[0]) for k in w.accounts)//SCALE
        assert result==(len(route),int(len(route)==2 and not distressed),int(distressed),
                       short,cover-w.markets[1].insurance_funded), (result,route)
        w.audit()
        count["paths"]+=1
        count["takeovers"]+=len(route)
    return count


def frontier_sensitivity():
    # After the three main points, search 10-atom increments without choosing
    # which lane will disappear. Stop at the first failing decomposition.
    result = {}
    for split in SPLITS:
        points = []
        for ins in range(100, 901, 10):
            lanes = capital(split, ins)
            assert sum(c for _,c in lanes)+ins == 2600
            limits = {}
            for departure in DEPART:
                limit = 0
                for n in range(2,11):
                    if not all(path(book,shock,lanes,ins,departure,"reserve")[1]
                               for book in BOOKS if sum(book)==n for shock in SHOCKS):
                        break
                    limit = n
                limits[departure] = limit
            points.append(dict(insurance=ins,**limits))
        result["+".join(map(str,split))] = points
    return result


def first_failure(book,shock,lanes,cover,departure):
    a,_ = book
    sign,gap,_,m,_ = shock
    px = 1000-sign*gap
    remaining = lanes[int(departure=="receiver_away"):]
    # Simultaneous causes count once. A funded lot cannot be split over two receivers.
    if max(0,gap-m)*a > cover:
        return "insurance"
    room = [max(0,min(cap,10*(cash-2)//px)) for cap,cash in remaining]
    if sum(room) < a:
        return "room"
    if max(room) < a:
        return "fragmented"
    return "accepted"


def main():
    failures=defaultdict(Counter)
    totals=defaultdict(Counter)
    frontier=[]
    examples={}
    for split,ins,departure in product(SPLITS,BUDGET,DEPART):
        lanes=capital(split,ins)
        assert sum(c for _,c in lanes)+ins==2600
        limits=defaultdict(set)
        for book in BOOKS:
            counts=Counter()
            for shock in SHOCKS:
                own={r:path(book,shock,lanes,ins,departure,r) for r in RULES}
                possible=any(path(book,shock,lanes,ins,departure,"first",i)[1]
                             for i in range(len(split)))
                assert all(row[1]<=possible for row in own.values())
                a,b=book
                # A one-wave precheck reserves neither B's insurance nor B's receiver.
                first_possible=own["first"][0]>0
                reason=first_failure(book,shock,lanes,ins,departure)
                assert (reason=="accepted")==first_possible
                failures[departure][reason]+=1
                for rule,(n,ok,breach,debt,draw) in own.items():
                    g=totals[rule+"."+departure]
                    g.update(books=1,first_possible=int(first_possible),both=int(n==2),
                             clean=ok,receiver_breach=breach,unresolved_debt=debt,
                             insurance=draw,feasible=int(possible))
                    counts[rule]+=ok
                counts["possible"]+=int(possible)
                for name,flag in (("fit_loses",own["reserve"][1]>own["fit"][1]),
                                  ("reserve_loses",own["fit"][1]>own["reserve"][1]),
                                  ("second_hurts",own["fit"][0]==2 and own["fit"][2]),
                                  ("single_wave_misleads",first_possible and not possible)):
                    if flag and name not in examples:
                        examples[name]=dict(split=split,cover=ins,departure=departure,
                                            book=book,shock=shock,results=own)
            for rule in (*RULES,"possible"):
                if counts[rule]==len(SHOCKS):
                    limits[rule].add(book)
        row=dict(split=split,insurance=ins,departure=departure)
        for rule in (*RULES,"possible"):
            safe=limits[rule]
            # Every decomposition up to the bound, not just an attractive balanced example.
            bound=max(n for n in range(1,11) if all(x in safe for x in BOOKS if sum(x)<=n))
            row[rule]=dict(robust_books=len(safe),max_total=max(map(sum,safe),default=0),
                           guaranteed_total=bound if bound>=2 else 0,
                           single_maker_away=sum(max(x)<=4 for x in safe))
        frontier.append(row)
    sensitivity = frontier_sensitivity()
    for r in frontier:
        point=sensitivity["+".join(map(str,r["split"]))][(r["insurance"]-100)//10]
        assert point[r["departure"]]==r["reserve"]["guaranteed_total"]
    audits = ledger_checks()
    verify_rust()
    print(json.dumps(dict(books=len(BOOKS),shock_paths=len(SHOCKS),checks=len(checks),
                          audits=audits,first_wave=failures,sensitivity=sensitivity,cases=len(BOOKS)*len(SHOCKS)*len(frontier),totals=totals,
                          examples=examples,frontier=frontier),sort_keys=True,indent=2))


if __name__=="__main__":
    main()
