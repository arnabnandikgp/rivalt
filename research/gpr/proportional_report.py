"""Summarize independently repeated host apportionment costs and lot incidence."""
from fractions import Fraction
import json
from pathlib import Path
from statistics import median
import sys

from proportional import awards


def load(path):
    rows = {}
    for line in path.read_text().splitlines():
        if not line.startswith("GPR_LOTS "):
            continue
        _,shape,*values = line.split()
        n,total,bad,extras,frac,affected,maximum,absolute,ratio,scan,select,sort = map(int,values)
        key = (n,shape)
        assert key not in rows and 0 <= extras <= frac <= n and affected <= n and maximum < total
        rows[key] = (dict(positions=n,shape=shape,total_lots=total,required_close=bad,extra_lots=extras,
                          fractional_targets=frac,affected_positions=affected,
                          max_abs_deviation_lots=str(Fraction(maximum,total)),
                          mean_abs_deviation_lots=str(Fraction(absolute,total*n))),
                     dict(factor_batch_8192_ns=ratio, floor_and_remainders_ns=scan,
                          choose_and_apply_extras_ns=select, full_sort_and_apply_extras_ns=sort))
    assert len(rows)==16
    return rows


def repeated():
    n=4
    prior=[1]*n
    fresh=[0]*n
    depleting=[0]*n
    for _ in range(n):
        allocation=awards(prior,1)
        depleting=[x+y for x,y in zip(depleting,allocation)]
        prior=[x-y for x,y in zip(prior,allocation)]
        fresh=[x+y for x,y in zip(fresh,awards([1]*n,1))]
    assert depleting==[1]*n and fresh==[4,0,0,0]
    # A keeper splitting the required financial action across transactions must use the frozen plan.
    whole=awards([1,3],2)
    first=awards([1,3],1)
    second=awards([1-first[0],3-first[1]],1)
    split=[i+j for i,j in zip(first,second)]
    assert whole==[1,1] and split==[0,2]
    return dict(equal_one_lot_sources=4, independent_identical_books=fresh,
       successive_events_without_reentry=depleting,
       two_lot_event=dict(source_lots=[1,3],frozen_plan=whole,
           independently_reapportioned_one_lot_chunks=split))


if __name__=="__main__":
    runs=[load(Path(p)) for p in sys.argv[1:]]
    assert len(runs)==3 and all(set(run)==set(runs[0]) for run in runs)
    result=[]
    for key,(outcome,_) in runs[0].items():
        assert all(run[key][0]==outcome for run in runs)
        samples=[run[key][1] for run in runs]
        result.append({**outcome,"per_process_samples_ns":samples,"median_ns":{
            col:median(s[col] for s in samples) for col in samples[0]}})
    print(json.dumps(dict(runtime="Apple M3 release-mode Rust, preloaded ordered eligible positions",
        timing="Three processes. Each scan, partition and sort reports the median of seven executions per process. Factor-only batch uses precomputed totals.",
        incidence=repeated(), observations=result),indent=2))
