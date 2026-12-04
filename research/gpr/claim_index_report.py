"""Reproducible host workload and signed-ledger discovery comparison."""
import argparse
import hashlib
import json
from collections import Counter
from dataclasses import replace
from math import isqrt
from pathlib import Path
from random import Random
from statistics import median
from time import perf_counter_ns
from claim_index import Leg, Discovery, oracle, compare


def mutations():
    rng = Random(20261205)
    index = Discovery(7)
    checks = 0
    for _ in range(256):
        source = rng.randrange(24)
        prior = index.rows.get(source)
        q = rng.randint(-5,5)
        updated = Leg(q,q*rng.randint(1,250),q*rng.randint(-300,300),
                      rng.randint(-400,400),rng.randint(-99,99),rng.randint(0,600),
                      rng.choice(["isolated","isolated","maker","cross","receipt","encumbered"]))
        index.update(source, prior, updated)
        for p, f in [(100,0),(1,277),(100,100),(87,-210)]:
            compare(index, p, f)
            checks += 1
    prior = Leg(2,200,14,-10,0,18)
    index = Discovery(1)
    index.update(0,None,prior)
    def coords(r):
        return r.z, r.z-r.cash
    rebased = replace(prior, basis=180,trading=-30)
    settled = replace(rebased, checkpoint=20, funding=-6)
    collected = replace(settled,trading=-19,cash=7)
    deposited = replace(collected,cash=10)
    assert coords(prior)==coords(rebased)==coords(settled)
    assert coords(collected)==(settled.z-11,settled.z-settled.cash)
    assert coords(deposited)==(collected.z,collected.z-collected.cash-3)
    for old,new in [(prior,rebased),(rebased,settled),(settled,collected),(collected,deposited)]:
        index.update(0,old,new)
        compare(index,90,10)
    try:
        index.update(0,prior,None)
    except ValueError:
        assert index.rows[0]==deposited
    else:
        raise AssertionError("stale source accepted")
    return checks + 4


def host(n, shape):
    pairs = n//2
    lots = 100_000//pairs
    index = Discovery(1 if shape in {"homogeneous", "sparse"} else 1024)
    spreads = [5] * pairs
    if shape == "sparse":
        # Spread a fixed sum of losses among increasingly distant keys.
        extra = 4 * pairs
        distinct = (isqrt(1 + 8 * extra) - 1) // 2
        spreads = [1] * pairs
        for i in range(distinct):
            spreads[i] += i + 1
        spreads[-1] += extra - distinct * (distinct + 1) // 2
        assert sum(spreads) == 5 * pairs
    # Choose Y inside the coarse cell for the boundary workload.
    price, funding = 103, 0
    for pair in range(pairs):
        spread = spreads[pair]
        entry = price + (spread if pair%2 else -spread)
        for i,sign in enumerate((1,-1)):
            q = sign*lots
            row = Leg(q,q*entry,0,0,0,lots)
            if shape=="mostly_flat" and pair+1 < pairs:
                row=replace(row,q=0,basis=0,trading=q*(price-entry))
            index.update(2*pair+i,None,row)
    expected = compare(index,price,funding)
    assert (expected["gross"],expected["losses"],expected["deficit"])==(500_000,500_000,400_000)
    measurements = []
    for _ in range(3):
        start = perf_counter_ns()
        oracle(index.rows.values(),price,funding)
        center = perf_counter_ns()
        assert index.measure(price,funding)==expected
        end = perf_counter_ns()
        measurements.append([(center-start)//1000,(end-center)//1000])
    return {"sources":n,"layout":shape,"claim_cells":len(index.claim.cells),
            "risk_cells":len(index.equity.cells),"net_signed_lots":sum(x.q for x in index.rows.values()),
            **expected,"scan_and_index_us":measurements,
            "median_scan_and_index_us":[median(x) for x in zip(*measurements)]}


def signed(path, control):
    fills = path/"fills"
    read=lambda p: json.loads(p.read_text())
    def digest(folder): return hashlib.sha256((folder/"clearing.so").read_bytes()).hexdigest()
    assert digest(path)==digest(control)
    replay=read(fills/"gpr-replay.json")
    baseline=read(control/"fills/gpr-replay.json")
    # Require an identical final wire/account workload and results; report measured CU independently.
    shape=lambda r:(r["action"],r["bytes"],r["accounts"],r["writable"],r["error"])
    assert [shape(r) for r in baseline["resources"]]==[shape(r) for r in replay["resources"]]
    assert baseline["postgresPostings"]==replay["postgresPostings"]==4
    scale=int(read(fills/"gpr-result.json")["units"])
    index=Discovery(5*scale)
    snapshot_count = writes = 0
    cutoff=None
    changes=Counter()
    for line in (fills/"gpr-index-rows.jsonl").read_text().splitlines():
        state=json.loads(line)
        canonical=[]
        old_owner_count=len(index.rows)
        for raw in state["sources"]:
            source=raw.pop("source")
            canonical.append(source)
            row=Leg(**{k:(v if k=="kind" else int(v)) for k,v in raw.items()})
            prior=index.rows.get(source)
            if prior!=row:
                index.update(source,prior,row)
                writes+=1
                changes[(bool(prior and prior.q),bool(row.q))]+=1
        assert len(canonical)>=old_owner_count and index.verify_manifest(canonical)
        if canonical:
            assert not index.verify_manifest(canonical[:-1])
            assert not index.verify_manifest([*canonical,canonical[-1]])
        amounts=compare(index,int(state["price"]),int(state["index"]))
        snapshot_count+=1
        if state["label"]=="guardian opens explicit recovery":
            cutoff=amounts
            assert (amounts["gross"],amounts["losses"],amounts["deficit"],amounts["collectible"])==(100*scale,20*scale,20*scale,0)
    assert cutoff and writes and changes[(False,True)] and changes[(True,False)]
    assert snapshot_count <= replay["finalized"] and snapshot_count>70
    def resources(rows):
        selection=[r for r in rows if r["action"].startswith("first page ") or r["action"]=="seal and reopen"]
        assert selection and all(not x["error"] for x in selection)
        return {"transactions":len(selection),"cu":sum(r["cu"] for r in selection),
                "seal_writable":selection[-1]["writable"]}
    return {"sources":len(index.rows),"snapshots":snapshot_count,"projected_row_changes":writes,
            "flat_to_open":changes[(False,True)],"closing_to_flat":changes[(True,False)],
            "cutoff_units":cutoff,"control_pages_and_seal":resources(baseline["resources"]),
            "captured_pages_and_seal":resources(replay["resources"]),"clearing_sha256":digest(path)}



def debt_first_boundary():
    # Alice's current signed claim and her recovery face refer to different stages.
    # This comparison deliberately derives the latter from the funding-first rule.
    account = Leg(1, 100, 0, 0, -20, 20)
    index = Discovery(1)
    index.update("alice", None, account)
    before = compare(index, 200, 0)
    debit = min(account.cash, -account.funding)
    prepared = replace(account, cash=account.cash-debit, funding=account.funding+debit)
    index.update("alice", account, prepared)
    after = compare(index, 200, 0)
    assert (before["gross"], debit, after["gross"]) == (80, 20, 100)
    return {"raw_signed_gain":80,"funded_collection":20,"prepared_positive_face":100}

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--signed",nargs=4,type=Path)
    parser.add_argument("--sweep",action="store_true")
    args=parser.parse_args()
    output={"differential_market_states":mutations(),"funding_first_boundary":debt_first_boundary()}
    if args.sweep:
        output["host"]=[host(n,shape) for n in [100,1000,10_000,100_000]
                        for shape in ["homogeneous","mixed","mostly_flat","sparse"]]
    if args.signed:
        a,b,c,d=args.signed
        output["signed_state_replay"]=[signed(a,b),signed(c,d)]
    print(json.dumps(output, indent=2))
