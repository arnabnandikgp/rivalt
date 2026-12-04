"""Compare read-only signed whole-lot planning on three finalized research markets."""
from hashlib import sha256
import json
from pathlib import Path
import sys


def result(path,case):
    def read(name):
        return json.loads((path/"fills"/name).read_text())
    terms,replay=read("gpr-result.json"),read("gpr-replay.json")
    plan=terms["expectedPreview"]
    expected={"tie":(1,2,False,[0,0,0,1,0]), "skip":(1,1,False,[0,0,0,0,1]),
              "shortfall":(2,1,True,[0]*5)}
    assert (plan["required"],plan["eligible"],plan["fallback"],plan["closed"])==expected[case]
    assert replay["finalized"]==terms["audited"]
    if case=="shortfall":
        assert terms["unresolvedPair"] and terms["deficitAtMark"]==120 and terms["debtorLots"]==-2
        assert replay["markCloses"]==replay["redeemed"]==replay["postgresPostings"]==0
    else:
        assert replay["markCloses"]==1 and replay["redeemed"]==replay["withdrawn"]==80
    labels=("refuse incomplete proportional cohort","refuse stale proportional cutoff","inspect whole-lot proportional cohort")
    resources={r["action"]:r for r in replay["resources"]}
    assert all(resources[k]["error"] for k in labels[:2])
    assert resources[labels[2]]["error"] is None and resources[labels[2]]["writable"]==1
    return dict(physical_opposing_lots=2,required_lots=plan["required"],eligible_lots=plan["eligible"],
        fallback=plan["fallback"],planned_lots_by_registry_ordinal=plan["closed"],audited=terms["audited"],
        subsequently_completed_common_mark_pairs=replay["markCloses"],redeemed_atoms=replay["redeemed"],
        postgres_financial_postings=replay["postgresPostings"],
        resources=[resources[k] for k in labels])


if __name__=="__main__":
    paths=list(map(Path,sys.argv[1:]))
    names=("tie","skip","shortfall")
    cases={k:result(p,k) for p,k in zip(paths,names,strict=True)}
    hashes={sha256((p/"clearing.so").read_bytes()).hexdigest() for p in paths}
    assert len(hashes)==1
    print(json.dumps(dict(runtime="signed Surfpool RPC/WS and finalized PostgreSQL replay",
        instruction="read-only proportional preview",clearing_sha256=hashes.pop(),cases=cases),indent=2))
