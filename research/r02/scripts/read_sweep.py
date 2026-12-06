"""Parse diagnostic Rust output, independently enumerate the mathematical fixture and emit JSONL."""
import ast
import itertools
import json
import sys
from collections import Counter
from pathlib import Path

def oracle(n, seed, buy, quantity):
    books = [dict(anchor=970 + (seed*19+i*17)%61, slope=(seed+3*i)%9,
                  base_cap=1+(seed*7+i*5)%14, depth=16) for i in range(n)]
    options = []
    for sizes in itertools.product(*(range(min(quantity,b['base_cap'])+1) for b in books)):
        if sum(sizes) != quantity or sum(q>0 for q in sizes)>2:
            continue
        gross = sum(sum(b['anchor']+(1 if buy else -1)*j*b['slope'] for j in range(q))
                    for b,q in zip(books,sizes))
        fee=(2*gross+9999)//10000
        net=gross+(fee if buy else -fee)
        if fee<=8 and (net<=30000 if buy else net>=1):
            options.append((net, sizes,gross,fee))
    if not options:
        return books,None
    best = (min if buy else max)(v[0] for v in options)
    obj,sizes,gross,fee=next(o for o in options if o[0]==best)
    return books,dict(lots=sizes,gross=gross,fee=fee,all_in=obj)

def read(lines):
    row=None
    for line in lines:
        op,_,tail=line.strip().partition(' ')
        if op=='CASE':
            n,s,b,q=tail.split()
            n,s,q=int(n),int(s),int(q)
            books,witness=oracle(n,s,b=='true',q)
            row=dict(width=n,seed=s,buy=b=='true',quantity=q,books=books,witness=witness,
                     priced_pairs=[],considered=[],admissions=[],passed=[])
        elif row is not None:
            if op=='PRICE':
                i,j,k=map(int,tail.split())
                lots=[0]*row['width']
                lots[i],lots[j]=k,row['quantity']-k
                row['priced_pairs'].append(lots)
            if op in ('CONSIDER','PASS'):
                row['considered' if op=='CONSIDER' else 'passed'].append(ast.literal_eval(tail)[:row['width']])
            if op=='ADMIT':
                remaining,lots=tail.split(' ',1)
                row['admissions'].append(dict(remaining=int(remaining),lots=ast.literal_eval(lots)[:row['width']]))
            if op=='OUT':
                row['outcome']=tail
                yield row
                row=None

if __name__=='__main__':
    rows=list(read(Path(sys.argv[1]).read_text().splitlines()))
    counts=Counter((r['outcome'],bool(r['witness'])) for r in rows)
    assert counts=={('fill',True):440,('limit',True):232,('limit',False):96},counts
    assert all(r['admissions'][-1]['remaining']==0 for r in rows if r['outcome']=='limit')
    missed=[r for r in rows if r['outcome']=='limit' and r['witness']]
    for r in rows:
        print(json.dumps(r,separators=(',',':')))
    print('Feasible refusals with an incumbent:',sum(bool(r['passed']) for r in missed),file=sys.stderr)
