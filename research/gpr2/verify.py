"""Reproducible independent cross-checks. Host evidence only."""
from collections import Counter
from fractions import Fraction as F
from itertools import permutations
from math import floor
from random import Random
import json
import subprocess
from reference import Row, UNIT as U, classify, census, receiver

seed = 12231207
rng = Random(seed)
queries, expected = [], []
counts = Counter()


def compare(name, args, *answers):
    counts[name] += 1
    queries.append(" ".join(map(str, args)))
    expected.append(" ".join(map(str, answers)))


def compare_rust():
    actual = subprocess.run(["target/debug/check"], input="\n".join(queries)+"\n",
                            capture_output=True, check=True, text=True)
    got = actual.stdout.splitlines()
    assert len(got) == len(expected)
    for a, b, args in zip(got, expected, queries):
        assert a == b, (args, a, b)


def scopes():
    # 7/10 of one internal unit for three separate scopes of the same owner.
    # Incremental materialization only recognizes cleared contributors.
    for seq in permutations(range(3)):
        cleared = set()
        issued = 0
        for i, scope in enumerate(seq):
            cleared.add(scope)
            extra = floor(F(7, 10)*len(cleared))-issued
            issued += extra
            assert issued == [0, 1, 2][i]
    # Same owner is a debtor on the first source. No transfer across scopes.
    isolated = [Row(10, 0, funding=-2), Row(10, 0, realized=2), Row(11, 0, realized=2)]
    g, s, d, awards, *_ = census(isolated, 100, 0, 2)
    assert (g, s, d, awards) == (4, 2, 2, {10: 1, 11: 1})
    # Compare paid and unpaid funding before fixing the ratio.
    for cash, goal in [(20, (55,55)), (0,(40,50))]:
        rows=[Row(0,cash,1,10,funding=-20),Row(1,0,realized=100),
              Row(2,120,-1,-110),Row(3,0,realized=-90)]
        _,_,_,pay,_,_,locked=census(rows,110,0,90)
        assert (pay[0],pay[1])==goal and locked[0]==80+cash
    # New gain and a closed portion are disjoint. The remaining face follows
    # the old lots. Opening equal-sized fresh lots cannot increase the old award.
    for closed in range(11):
        earned = floor(F(5,6)*600*closed/10)
        assert earned == 50*closed
        assert earned+50*(10-closed)+10*(3010-3000)==600
    # No-opposite and insufficient backstop cases must retain exposure.
    for sign in [-1,1]:
        book=[Row(1,1,sign,100*sign+2),Row(2,10),Row(3,50,-sign,-100*sign-2)]
        for cap in [0,1]:
            try:
                receiver(book,0,1,100,0,cap,1,F(1,10))
            except AssertionError:
                continue
            raise AssertionError("receiver cannot cover 10 IM plus stress")
    return {"cleared_scope_totals":[0,1,2],"split_liability":[1,1],
            "funding_cash_first":[55,55],"funding_local_offset":[40,50]}


def books():
    for i in range(2500):
        # Generate historical positive claims, collectible losses, one insolvent
        # account, and nonnegative pre-existing pool, all at exact internal units.
        size=rng.randint(3,35)
        winners=[Row(rng.randrange(9),0,realized=rng.randint(1,10**19)) for _ in range(size)]
        gross=sum(w.realized for w in winners)
        bad=rng.randint(1,gross)
        cash=rng.randint(0,gross-bad)
        book=winners+[Row(100, cash, realized=-(bad+cash))]
        draw=rng.randint(0,bad)
        pool=gross-bad-cash
        g,s,d,awards,dust,_,_=census(book,100,0,pool,draw)
        compare('denominator',(1,s,d,draw),g)
        rng.shuffle(winners)
        accrued=Counter()
        total=0
        for row in winners:
            start=accrued[row.owner]
            accrued[row.owner]+=row.realized
            end=accrued[row.owner]
            delta=end*s//g-start*s//g
            total+=delta
            compare('owner_carry',(0,end,s,g),floor(F(s,g)*end))
            assert total<=s
        assert total+dust==s and all(k*s//g==awards[j] for j,k in accrued.items())
    for i in range(10000):
        g=rng.randrange(1,2**127)
        s=rng.randint(0,g)
        f=rng.randint(0,g)
        compare('wide_product',(0,f,s,g),floor(F(s,g)*f))
    for g in [2**64,10**27,2**127-1]:
        for s in [0,1,g//2,g-1,g]:
            for x in [0,1,g//2,g-1,g]:
                compare('wide_edges',(0,x,s,g),x*s//g)
    for _ in range(10000):
        q=rng.randint(-20,20)
        p=rng.randint(20,200)*U
        f=rng.randint(-3*U,3*U)
        a=Row(1,10000*U,q,q*rng.randint(20,200)*U,
              q*rng.randint(-3*U,3*U),rng.randint(-100*U,100*U),rng.randint(-10*U,10*U))
        compare('position_cutoff',(4,a.cash,q,a.basis,a.checkpoint,a.realized,a.funding,p,f),
                *classify(a,p,f))


def cross():
    # Use production portfolio and collection as subjects, Python as oracle.
    for c,x,y in [(1,4*U//10,5*U//10),(60,50*U,50*U)]+[
            (rng.randrange(130), rng.randrange(80*U),rng.randrange(80*U)) for _ in range(3000)]:
        debit=min(c,(x+y+U-1)//U)
        first=min(x,c*U)
        second=min(y,c*U-first)
        compare('cross_cash',(2,c,x,y),c-debit,first,second,debit*U-first-second,first-x,second-y)
    for claim in [60,50]:
        # BTC 1 from 1580, mark 1500. Flat ETH claim changes BTC portfolio health.
        compare('cross_exact',(3,100,1580*U,1500*U,claim*U),
                (20+claim)*U,(claim-55)*U*10000,20*U)
    return {"before_and_after_surplus":[5,-5],"shared_cash":[50,10],
            "aggregate_rounding_tenths":[4,5,1]}


def risk():
    # X and K in internal value units per lot. t is the original key interval.
    totals = Counter()
    for _ in range(125000):
        q=rng.choice([-1,1])*rng.randrange(1,100)
        c=rng.randrange(0,500)
        face=rng.randrange(0,5000)
        G=face+rng.randrange(1,5000)
        S=rng.randrange(G+1)
        y=rng.randint(-100,200)
        x=rng.randint(-150,260)
        w=q*y-c-face
        width=rng.choice([1,2,5,20,50])
        a=(w//q//width)*width
        b=a+width
        award=S*face//G
        actual=q*(x-y)+c+award
        # Use only tick endpoints, market coordinates and ratio. Allow one
        # internal unit per member for floor rounding. Never authorize a close.
        edge=b if q>0 else a
        lower=q*(G*x-(G-S)*y-S*edge)-G
        assert lower<=G*actual
        if actual<=0:
            assert lower<=0
            totals['actual']+=1
            if q*x>w: totals['missed_by_old_key']+=1
        elif lower<=0: totals['extra_candidates']+=1
        if lower>0: totals['safe_pruned']+=1
    assert sum(totals[x] for x in ['actual','extra_candidates','safe_pruned'])==125000
    return dict(totals,false_negatives=0,cases=125000)


def certificate():
    # All cutoff sources passed here have no realized credits, debts, reservations
    # or pending funding. Check an interval, both sides and both endpoints.
    accepted=0
    for q in [*range(-16,0),*range(1,17)]:
        for entry in range(90,111):
            for cash in [11,12,13]:
                for p in range(96,105):
                    fast=99<=p<=101 and cash>=12 and q*entry<=100*q-abs(q)
                    if fast:
                        assert q*(p-entry)>=0 and 100*cash>5*p
                        accepted+=1
    # An unchanged historical digest can hide an intervening debt cure.
    # For a flat +100 / -20 book S=80. Cure turns the deficit into cash.
    before=[Row(0,0,realized=100),Row(1,0,realized=-20)]
    after=[before[0], Row(1,20,realized=-20)]
    assert census(before,100,0,80)[1]==80 and census(after,100,0,80)[1]==100
    # Net face can never prove absence of a missing obligation.
    assert 100-20==120-40
    return {"corridor_accepted":accepted,"late_cure_reserves":[80,100],
            "same_net_different_gross":[[100,-20],[120,-40]]}


def movements():
    # Random writes to fee stripes. On recovery the immutable count equals
    # the number of distinct liabilities, not the sum of local unsigned maxima.
    states=[0]*128
    stripes=[0]*4
    negative=0
    for i in range(50000):
        stripe=rng.randrange(4)
        for j in rng.sample(range(128),rng.randint(1,3)):
            before=states[j]
            states[j]=rng.randrange(2)
            stripes[stripe]+=states[j]-before
        assert sum(stripes)==sum(states)
        negative+=min(stripes)<0
    assert negative
    return {"mutations":50000,"some_negative_stripe":negative}


def population():
    """Timed independently from signed runs. Counts are visits, never CU."""
    rows=[]
    for pct in [0,10,50,90,100]:
        for fraction in [0,50,100]:
            active=100000*pct//100
            # Flat rows have accumulated positive funded claims still in the pool.
            # All pairs carry equal and opposite q. Mixed pairs add a losing leg.
            clean=active*fraction//100
            data=[Row(i,20,realized=1) for i in range(100000-active)]
            for i in range(active//2):
                rich=2*i<clean
                data.extend([Row(len(data),20,1,99),Row(len(data)+1,20,-1,-101 if rich else -99)])
            data.append(Row(len(data),1,realized=-2))
            pool=sum(sum(a.legs(100,0)) for a in data)
            # If no existing winners contributed to the pool, realize two more units.
            if pool<0:
                a=data[0]
                data[0]=Row(a.owner,a.cash,a.q,a.basis,realized=2)
                pool+=2
            g,s,bad,*_=census(data,100,0,pool)
            charges=debt=band=0
            for a in data:
                if not a.q and a.realized>=0: continue
                if a.q and not a.realized and a.basis<=100*a.q-abs(a.q) and a.cash>=12: continue
                band+=1
                paid,d,_,_=classify(a,100,0)
                charges+=paid
                debt+=d
            assert g==pool+charges+debt and s==pool+charges and bad==debt
            rows.append([pct,fraction,active+1,band,g,s])
    return rows


if __name__=='__main__':
    books()
    results=dict(seed=seed,scopes=scopes(),cross=cross(),risk=risk(),certificate=certificate(),
                 counts=movements(),population=population())
    compare_rust()
    results.update(rust_comparisons=dict(counts),total=len(expected))
    print(json.dumps(results, indent=2))
