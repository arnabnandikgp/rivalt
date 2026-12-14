"""Fraction reference versus the exact batch arithmetic used by the deployed SBF.
Includes successive batches with new deposits, cost changes and retained escrow rights.
"""
import argparse
from fractions import Fraction as F
from math import ceil, floor
import json
from pathlib import Path
import random
import subprocess

LIMIT = 1 << 40
def plan(nav, idle, retiring, rows):
    shares, exits, deposits, mins = zip(*rows)
    S, R = sum(shares), sum(exits)
    if max(nav, S, R, sum(deposits)) > LIMIT or idle > nav or any(r>s for s,r in zip(shares,exits)):
        return
    if ((S == 0) != (nav == 0)) or (retiring and (S != R or any(deposits))) or not (R or any(deposits)):
        return
    initial = F(nav,S) if S else F(1)
    wants = [n*initial for n in exits]
    escrow = ceil(sum(wants))
    if escrow > idle:
        return
    retained = [s-r for s,r in zip(shares,exits)]
    # Independent individual valuation. Allocate the remaining marked capital
    # to outstanding shares, then escrow the exact difference for each old LP.
    post_value=nav-escrow
    post_share=F(post_value,sum(retained)) if sum(retained) else F(0)
    credit=[s*initial-n*post_share for s,n in zip(shares,retained)]
    assert all(c>=0 for c in credit) and sum(credit)==escrow
    active=list(retained) if post_value else [0]*4
    old_price=post_share or F(1)
    pending=list(deposits)
    for i,(deposit,limit) in enumerate(zip(deposits,mins)):
        issued=floor(deposit/old_price)
        if issued>0 and issued>=limit:
            active[i]+=issued
            pending[i]=0
    new=sum(deposits)-sum(pending)
    if max(sum(active),post_value+new)>LIMIT or not (R or new):
        return
    return escrow, credit, new, active, pending

def drive(binary):
    rng=random.Random(20261207)
    groups={"directed":[], "independent_books":[], "chained_epochs":[]}
    def row(shares,red,dep,minimum=None):
        return list(zip(shares,red,dep,minimum if minimum else [1]*4))
    Z=[0]*4
    for args in [
        (0,0,False,row(Z,Z,[50,50,0,0])),(96,96,False,row([1,1,0,0],[1,0,0,0],[0,0,48,0])),
        (99,99,True,row([50,50,0,0],[50,50,0,0],Z)),(1,1,True,row([1,1,0,0],[1,1,0,0],Z)),
        (2,1,False,row([1,1,1,0],[1,0,0,0],Z)),(1,0,False,row([1,1,0,0],[1,0,0,0],Z)),
        (1,1,False,row([1,1,0,0],[1,0,0,0],[0,0,10,0])),(0,0,False,row([1,1,0,0],Z,[10,0,0,0])),
        (LIMIT,LIMIT,True,row([LIMIT-1,1,0,0],[LIMIT-1,1,0,0],Z)),
        (LIMIT,1,False,row([LIMIT-1,1,0,0],[1,0,0,0],Z)),(9,9,False,row([1,0,0,0],Z,[0,1,0,0])),
        (100,100,False,row([100,0,0,0],[0,0,0,0],[1,0,0,0],[2,0,0,0])),
    ]: groups["directed"].append(args)
    for i in range(12000):
        shares=[rng.randrange(0,160) for _ in range(4)]
        exits=[rng.randrange(s+1) for s in shares]
        nav=rng.randrange(1,1200)
        groups["independent_books"].append((nav,rng.randrange(nav+1),False,row(shares,exits,[rng.randrange(80) for _ in shares])))
    for i in range(128):
        nav=0;shares=Z[:];liabilities=[F(0)]*4
        for j in range(48):
            if nav:
                # Fully recognized fees, trading and funding change common NAV before admission.
                nav=max(1,nav+rng.randrange(-min(nav,15),16))
            red=[rng.randrange(s+1) for s in shares]
            ops=(nav,nav,False,row(shares,red,[rng.randrange(15) for _ in range(4)]))
            groups["chained_epochs"].append(ops)
            v=plan(*ops)
            if v:
                escrow,credit,sub,shares,_=v
                nav=nav-escrow+sub
                liabilities=[a+b for a,b in zip(liabilities,credit)]
                assert sum(liabilities).denominator==1
    items=sum(groups.values(),[])
    lines=[' '.join(map(str,(nav,idle,int(retire),*(v for rec in rows for v in rec)))) for nav,idle,retire,rows in items]
    got=subprocess.run([binary],input='\n'.join(lines)+'\n',text=True,capture_output=True,check=True).stdout.splitlines()
    assert len(got)==len(items)
    accepted=refused=0
    for case,line in zip(items,got):
        ref=plan(*case)
        if ref is None:
            assert line=="refuse",(case,line);refused+=1;continue
        assert line!="refuse",case
        esc,credit,sub,shares,pending=ref
        vals=list(map(int,line.split()));remaining,den,n=vals[:3]
        assert remaining==esc and n==sub
        actual=[vals[i:i+3] for i in range(3,len(vals),3)]
        assert shares==[v[0] for v in actual] and pending==[v[1] for v in actual]
        assert credit==[F(v[2],den) for v in actual],(case,ref,actual)
        accepted+=1
    return dict(seed=20261207,groups={k:len(v) for k,v in groups.items()},accepted=accepted,refused=refused,
                assertions="exact individual escrow, active shares, pending subscriptions, aggregate custody and matched refusals")
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("binary");args=p.parse_args()
    print(json.dumps(drive(args.binary),indent=2))
