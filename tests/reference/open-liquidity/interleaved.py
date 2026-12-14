"""LP reference versus Rust epoch allocations interleaved with independently audited clearing.
Small books. Exact rational NAV in the Python clearing ledger's native units.
"""
from collections import Counter
from fractions import Fraction as F
import json
import random
import subprocess
import sys
from pathlib import Path
from compare import plan
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/"tests/reference"))
from ledger import Ledger, Leg, Rejected, SCALE

def run(binary):
    seen=Counter();cases=[]
    for seed in range(32):
        rng=random.Random(7351+seed)
        l=Ledger({0:100*SCALE})
        for who,amount in (("pool",100),("trader",1000)):
            l.apply("create_isolated",who,0);l.apply("deposit",who,amount)
        idle=60;shares=[80,80,0,0];requests=[0]*4;deposits=[0]*4;historic=[F(0)]*4
        external=[0]*4
        physical_pool_tokens=idle
        for _ in range(160):
            i=rng.randrange(4);action=rng.choice(["fill","mark","fund","collect","pay","request","deposit","cancel","checkpoint","checkpoint","donate"])
            leg=l.accounts["pool"].legs.get(0,Leg());market=l.markets[0]
            try:
                if action=="fill":
                    l.apply("fill","trader","pool",0,rng.choice([-1,1]),(market.price//SCALE+rng.randint(-2,2))*SCALE,2)
                elif action in ("mark","fund"):
                    l.apply("mark",0,(rng.randrange(87,114)*SCALE if action=="mark" else market.price),
                            market.index+(rng.choice([-1,1])*SCALE if action=="fund" else 0))
                elif action=="collect":
                    l.apply("collect",rng.choice(["pool","trader"]))
                elif action=="pay":
                    who=rng.choice(["pool","trader"])
                    if 0 not in l.accounts[who].legs:raise Rejected("no claim record yet")
                    l.apply("pay",who,0,5,1)
                elif action=="request":
                    if shares[i] and not requests[i]:requests[i]=rng.randint(1,shares[i])
                elif action=="cancel":
                    physical_pool_tokens-=deposits[i]
                    requests[i]=0;deposits[i]=0
                elif action=="deposit":
                    if not deposits[i]:
                        deposits[i]=rng.randrange(1,10)
                        physical_pool_tokens+=deposits[i]
                elif action=="donate":
                    # A direct SPL transfer changes physical balance and unallocated surplus, never tracked idle.
                    received=rng.randrange(1,4)
                    external[i]+=received
                    physical_pool_tokens+=received
                else:
                    legs=[leg.trading,leg.funding,leg.open_pnl(market.price),leg.pending(market.index)]
                    face=F((idle+l.accounts["pool"].cash)*SCALE+sum(legs),SCALE)
                    healthy=l.health("pool")[1]>0
                    clean=leg.lots==0 and not any(legs)
                    allowed=clean or (leg.lots!=0 and max(legs)<=0 and healthy and any(requests))
                    if not allowed or face<=0 or face.denominator!=1 or l.market_restricted(0):
                        seen["valuation held"]+=1
                    else:
                        pending=deposits if clean else [0]*4
                        rows=list(zip(shares,requests,pending,[1]*4))
                        args=int(face),idle,False,rows
                        expected=plan(*args)
                        cases.append((args,expected))
                        if expected:
                            reserve,credit,accepted,shares_next,unminted=expected
                            assert sum(credit)==reserve
                            for idx in range(4):historic[idx]+=credit[idx]
                            idle+=accepted-reserve;shares=shares_next;requests=[0]*4
                            if clean:deposits=unminted.copy()
                            seen["settled checkpoint"]+=1
                        else:seen["unfunded or empty checkpoint"]+=1
                seen[action]+=1
            except Rejected:
                seen[action+" clearing refusal"]+=1
            l.audit()
            assert idle>=0 and all(n>=0 for n in historic)
            assert all(0<=r<=s for r,s in zip(requests,shares))
            # Disjoint SPL beneficial ownership at every step.
            custody=idle+sum(deposits)+sum(historic)+sum(external)
            assert custody==physical_pool_tokens
    inputs=[' '.join(map(str,[n,free,0,*[x for r in rows for x in r]])) for ((n,free,_,rows),_) in cases]
    output=subprocess.run([binary],input='\n'.join(inputs)+'\n',text=True,capture_output=True,check=True).stdout.splitlines()
    assert len(output)==len(cases)
    for (_,exp),line in zip(cases,output):
        if exp is None:assert line=="refuse";continue
        reserve,credit,subs,shares,pending=exp
        values=list(map(int,line.split()));rows=[values[i:i+3] for i in range(3,len(values),3)]
        assert (reserve,subs)==(values[0],values[2])
        assert credit==[F(r[2],values[1]) for r in rows]
        assert list(zip(shares,pending))==[(r[0],r[1]) for r in rows]
    assert seen["settled checkpoint"]>20 and seen["valuation held"]>20 and seen["fill"]>100
    return dict(seedStart=7351,seeds=32,actions=5120,comparedRustCheckpoints=len(cases),independentCustodyChecks=5120,counts=seen,
        limitation="Financial transitions use the independent clearing ledger. Epoch arithmetic is compared with Rust. This is host evidence.")
if __name__=="__main__":print(json.dumps(run(sys.argv[1]),indent=2))
