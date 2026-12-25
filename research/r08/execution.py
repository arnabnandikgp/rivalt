"""Finite offer-level comparison. Use actual Strict Best and explicit financial selection."""
from collections import Counter, defaultdict
import argparse
from hashlib import sha256
from functools import lru_cache
from itertools import product
from pathlib import Path
import json
import os
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


@lru_cache(None)
def vectors(width,n):
    return [v for v in product(range(n+1),repeat=width)
            if sum(v)==n and sum(x>0 for x in v)<=2]


def value(side,v,book):
    total = 0
    for x,(anchor,slope,cap,live) in zip(v,book,strict=True):
        if x and (x>cap or not live):
            return None
        total += anchor*x+side*slope*x*(x-1)//2
    fee = (total+4999)//5000
    return side*total+fee


def scores(side,n,book):
    return sorted((cost,v) for v in vectors(len(book),n)
                  if (cost:=value(side,v,book)) is not None)


def offers(sensitivity=False):
    for seed,side,n,move in product(range(96),(1,-1),(1,4,9,16),
                                    ("unchanged","moving","one_off","correlated")):
        # Quote anchors and limits are fixed across policies. Fourth maker measures
        # discovery opportunity only and cannot be executed under the original signature.
        preview=[(970+(seed*19+i*17)%61,(seed+i*3)%9,1+(seed*7+i*5)%14,1)
                 for i in range(4)]
        if sensitivity:
            # Exploratory wider range and deeper lanes after seeing a tie at eight.
            preview=[(p,s,max(12,c),live) for p,s,c,live in preview]
        landing=[]
        for i,(p,s,c,_) in enumerate(preview):
            change = (seed*(i+3)+11*i)%31-15
            if sensitivity:
                change *= 4
            delta = {"unchanged":0,"moving":change,"one_off":0,
                     "correlated":(seed*17)%31-15}[move]
            live = int(move!="one_off" or i!=seed%3)
            landing.append((p+delta,s,c,live))
        ranked=scores(side,n,preview[:3])
        if not ranked:
            yield (seed,side,n,move),None
            continue
        # Diversify maker support before filling the remaining vector budget by cost.
        distinct={}
        for _,v in ranked:
            distinct.setdefault(tuple(x>0 for x in v),v)
        pool=[v for _,v in ranked]
        spread=list(dict.fromkeys([*distinct.values(),*pool]))[:16]
        policies={"explicit":pool[:1],"rank8":pool[:8],"diverse8":spread[:8],
                  "rank16":pool[:16],"diverse16":spread}
        selected=list(dict.fromkeys(v for group in policies.values() for v in group))
        limit=ranked[0][0]+(20 if sensitivity else 3)*n
        req=[int(side>0),n,side*limit,*[x for maker in landing[:3] for x in maker],
             *[x for v in selected for x in v]]
        yield (seed,side,n,move),(req,landing,ranked[0][0],limit,policies,selected)


def rust(inputs):
    # Pinned production source in a fresh archive, with only one extra host test.
    (ROOT/".local").mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=ROOT/".local") as tmp:
        dest=Path(tmp)
        with subprocess.Popen(["git","archive","64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a"],
                              cwd=ROOT,stdout=subprocess.PIPE) as archive:
            subprocess.run(["tar","-xf","-","-C",tmp],stdin=archive.stdout,check=True)
            assert archive.wait()==0
        shutil.copy(HERE/"route.rs",dest/"programs/clearing/tests/r08.rs")
        src,dst=dest/"input",dest/"output"
        src.write_text("".join(" ".join(map(str,l))+"\n" for l in inputs))
        env=dict(os.environ,R08_IN=str(src),R08_OUT=str(dst),
                 CARGO_TARGET_DIR=str(ROOT/"target/r05-host"))
        with (ROOT/".local/r08-cargo.log").open("w") as log:
            subprocess.run(["cargo","test","--locked","--offline","-p","rivalt-v03-clearing",
                            "--features","local-unified","--test","r08"],cwd=dest,env=env,
                           stdout=log,stderr=subprocess.STDOUT,check=True)
        return [list(map(int,s.split())) for s in dst.read_text().splitlines()]


def measure(sensitivity,trace):
    digest=sha256()
    data=list(offers(sensitivity))
    answers=iter(rust(row[0] for _,row in data if row))
    totals=defaultdict(Counter)
    examples={}
    for (seed,side,n,move),case in data:
        labels=("all",move,"size_"+str(n),"first_half" if seed<48 else "second_half")
        for k in labels:
            totals[k]["offered"]+=1
        if case is None:
            for k in labels:
                totals[k]["no_preview"]+=1
            continue
        req,landing,base,limit,policies,selected=case
        strict,*actual=next(answers)
        result={}
        for v,r in zip(selected,actual,strict=True):
            cost=value(side,v,landing[:3])
            ok=cost is not None and cost<=limit
            assert r==(side*cost if ok else 0),(req,v,r,cost)
            if ok:
                result[v]=cost
        local=scores(side,n,landing[:3])
        global_best=scores(side,n,landing)
        best=local[0][0] if local and local[0][0]<=limit else None
        oracle=global_best[0][0] if global_best and global_best[0][0]<=limit else None
        assert strict==-1 or strict==(0 if best is None else side*best), (req,strict,best)
        policies_out={k:min((result[v] for v in vs if v in result),default=None)
                      for k,vs in policies.items()}
        policies_out["strict"]=side*strict if strict>0 else None
        # All-in amounts are positive, including sell proceeds. The internal
        # cost metric reverses sign for sells to make a lower value better.
        def amount(cost):
            return None if cost is None else side*cost
        reasons={}
        for rule,v in policies_out.items():
            if v is not None:
                continue
            if rule=="strict" and strict==-1:
                reasons[rule]="search_limit"
            elif best is not None:
                reasons[rule]="allocation_unavailable"
            else:
                reasons[rule]="economic_limit" if local else "no_live_depth"
        record=dict(seed=seed,buy=side>0,lots=n,move=move,preview=amount(base),
                    limit=amount(limit),landing=landing,nominees=amount(best),four=amount(oracle),
                    menus=policies,reason=reasons,
                    filled={k:amount(v) for k,v in policies_out.items()})
        line=json.dumps(record,sort_keys=True,separators=(",",":"))+"\n"
        digest.update(line.encode())
        if trace:
            trace.write(line)
        for k in labels:
            g=totals[k]
            for rule,vs in policies.items():
                g[rule+"_vectors"]+=len(vs)
                g[rule+"_quote_points"]+=len({(i,q) for v in vs for i,q in enumerate(v) if q})
            for rule,reason in reasons.items():
                g[rule+"_"+reason]+=1
            g.update(signed=1,executable=int(best is not None),explicit_checks=len(actual),
                     limit_exhausted=int(strict==-1),feasible_strict_refusal=int(strict==-1 and best is not None),
                     outside_only=int(best is None and oracle is not None),
                     outside_improves=int(best is not None and oracle<best))
            for rule,cost in policies_out.items():
                if cost is not None:
                    assert best is not None and best<=cost<=limit
                    g[rule+"_fills"]+=1
                    g[rule+"_regret"]+=cost-best
                    g[rule+"_worse"]+=int(cost>best)
                    g[rule+"_max"]=max(g[rule+"_max"],cost-best)
                    g[rule+"_vs_preview"]+=cost-base
                if cost is not None and policies_out["explicit"] is not None:
                    g[rule+"_common"]+=1
                    g[rule+"_common_saving"]+=policies_out["explicit"]-cost
        for key,flag in (("diversity_wins",policies_out["diverse8"] is not None and policies_out["rank8"] is None),
                         ("ranking_wins",policies_out["rank8"] is not None and policies_out["diverse8"] is None),
                         ("strict_only",strict>0 and policies_out["rank16"] is None),
                         ("strict_miss",strict==-1 and best is not None)):
            if flag:
                examples.setdefault(key,dict(seed=seed,side=side,size=n,move=move,limit=limit,
                                             costs=policies_out,best=best,all_four=oracle))
    assert next(answers,None) is None
    assert totals["all"]["offered"]==totals["all"]["signed"]
    return dict(groups=totals,examples=examples,trace_sha256=digest.hexdigest())


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--trace",type=Path,help="New directory for the two JSONL offer traces")
    dest=parser.parse_args().trace
    if dest:
        dest.mkdir(parents=True)
    result={}
    for name in ("primary","sensitivity"):
        if dest:
            with (dest/(name+".jsonl")).open("x") as stream:
                result[name]=measure(name=="sensitivity",stream)
        else:
            result[name]=measure(name=="sensitivity",None)
    print(json.dumps(result,sort_keys=True,indent=2))


if __name__=="__main__":
    main()
