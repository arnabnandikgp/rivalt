"""Exact independent replay. Each purchased lot joins a weighted average.
Run after building extension/target/debug/trace. No Rust accounting imported."""
from fractions import Fraction as F
from random import Random
from math import floor
from subprocess import check_output
import json

rng = Random(904473)
rows = [
    (20,0,10,20,2,4,3,2,1,0,1),
    (20*10**12,0,10*10**12,20*10**12,-2,-4,-3,-2,-1,1,0),
    (6,1,4,7,3,2,1,0),
    (20,0,10,20,2,*([1,2]*512),0),
    (10**6,0,999999,10**6,1000,*([999,1000]*32),0),
]
for _ in range(5000):
    g = rng.randrange(1, 10**rng.choice([3,10,22,28]))
    face = rng.randint(1,g)
    free = rng.randint(0,g-face)
    r = rng.randint(0,g)
    side = rng.choice([1,-1])
    qs = [rng.randint(1,120) * side for _ in range(26)]
    rows.append((face,free,r,g,*qs,-side*rng.randint(0,5),side))


def trace():
    req = ''.join(' '.join(map(str,line))+'\n' for line in rows)
    out = check_output(['extension/target/debug/trace'], input=req, text=True).splitlines()
    return out


if __name__=='__main__':
    out=trace()
    adds = reductions = refused = stale = closed = 0
    directed = []
    for i,(data,line) in enumerate(zip(rows,out,strict=True)):
        op,free,r,g,q,*steps = data
        remaining = F(op)
        prior = floor(free*F(r,g))
        first,*results = line.split()
        assert int(first)==prior
        end = False
        for j,(after,res) in enumerate(zip(steps,results,strict=True)):
            if end or q==after:
                assert res=='x'
                stale += 1
                continue
            if res=='x':
                assert after*q>0 and abs(after)>abs(q)
                refused += 1
                continue
            if q*after<=0:
                remaining=0
                end=True
                closed+=1
            elif abs(q)>abs(after):
                remaining -= remaining*F(abs(q-after),abs(q))
                reductions += 1
            else:
                adds += 1
            due = floor((free+op-remaining)*F(r,g))
            assert int(res)==due and due>=prior, (data,j,due,res)
            prior,q=due,after
        assert end and prior==floor((free+op)*F(r,g))
        if i<3:
            directed.append(line)
        if i==4:
            first_refused=results.index('x')//2+1
    print(json.dumps(dict(seed=904473,paths=len(rows),adds=adds,reductions=reductions,
        flat_or_reversed=closed,replay_or_no_change=stale,refused_additions=refused,
        first_refused_one_in_1000_readdition=first_refused,directed=directed),indent=2))
