"""Replay the original desired path even where the exact u128 rail refused an add."""
from fractions import Fraction as F
from subprocess import check_output
from math import floor
import json

from mixed import rows, trace

out=trace()
# Choose a nonterminating boundary *after* the exact rail overflows.
# The 50th sale unlocks exactly 1 unit. Both interval endpoints straddle 1.
path=(3**49,0,3,3**50-1,3,*([1,3]*50),0)
rows += [
    (10,0,3,10,3,2,1,0), # exact integers can straddle a rounded boundary
    (10**28,0,10**28-3,10**28,10**8,*([10**8-1,10**8]*1024),0),
    (13,3,15,23,-7,-5,-8,-6,1),
    path,
]
req=''.join(' '.join(map(str,line))+'\n' for line in rows)
report=check_output(['extension/target/debug/envelope'],input=req,text=True).splitlines()
last=check_output(['extension/target/debug/trace'],input=' '.join(map(str,path))+'\n',text=True).split()
assert 'x' in last and report[-1].split()[-3]=='0:1'
touches=uncertain=after_growth=both=paths=0
for i,(row,raw) in enumerate(zip(rows,report,strict=True)):
    op,free,r,g,q,*steps=row
    residual=F(op)
    overflow=False
    for j,(a,result) in enumerate(zip(steps,raw.split(),strict=True)):
        if q==0 or q==a:
            assert result=='x'
            continue
        if not overflow and i<len(out) and out[i].split()[j+1]=='x':
            assert q*a>0 and abs(a)>abs(q)
            overflow=True
            paths+=1
        if q*a<=0:
            residual=0
            q=0
        else:
            residual*=min(1,F(a,q))
            q=a
        due=floor((free+op-residual)*F(r,g))
        lo,hi=map(int,result.split(':'))
        assert lo<=due<=hi<=lo+1
        assert q or lo==hi
        touches+=1
        uncertain+=lo!=hi
        if overflow:
            after_growth+=1
            both+=lo!=hi
print(json.dumps(dict(paths=len(rows),changes=touches,ambiguous=uncertain,
      original_paths_exceeding_exact_bound=paths,original_changes_from_first_exact_refusal=after_growth,
      original_ambiguous_from_first_exact_refusal=both,integer_boundary=report[-4].strip(),
      constructed_boundary_after_overflow=dict(first_refused_add=last.index("x")//2,
      sale=50,exact=1,interval=report[-1].split()[-3])),indent=2))
