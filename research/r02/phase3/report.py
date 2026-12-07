"""Verify and summarize the archived R02.3 evidence. --capture imports fresh local runs."""
import argparse
import gzip
import hashlib
import json
import math
from pathlib import Path
import statistics

from oracle import HERE, l17_report, survey_report

RAW = HERE / "raw"
RESULT = HERE / "results" / "checkpoint.json"
RUNTIMES = ("litesvm", "surfpool", "native-agave")
FAMILIES = ("ladder", "spline", "scalar", "batch")
STAGES = ("quote", "prequoted_route", "cached_route", "authoritative_route", "classify")


def capture(local):
    for name in ("l17", "survey"):
        archive(f"{name}.tsv", local/"r023"/f"{name}.tsv")
    for suite in ("final", "meter"):
        for runtime in RUNTIMES:
            base = local/f"r023-{suite}"/runtime
            for name in ["attempts.jsonl", "setup.json"] + ([] if runtime == "litesvm" else ["finalized.json"]):
                archive(f"{suite}-{runtime}-{name}", base/name)


def archive(name, path):
    (RAW/(name+".gz")).write_bytes(gzip.compress(path.read_bytes(), mtime=0))


def read(name):
    with gzip.open(RAW/(name+".gz"), "rt") as f:
        return [json.loads(x) for x in f] if name.endswith(".jsonl") else json.load(f)


def stats(items):
    x = sorted(i for i in items if i is not None)
    if not x:
        return None
    return {"min": x[0], "p50": statistics.median(x), "p95": x[math.ceil(.95*len(x))-1],
            "p99": x[math.ceil(.99*len(x))-1], "max": x[-1]}


def measure(rows):
    result = {"n":len(rows)}
    for k in ("cu","wireBytes","loaded","fee","calls","latencyMs","requestedCu"):
        result[k] = stats(r.get(k) for r in rows)
    for k in ("readonly","writable"):
        result[k] = stats(len(r[k]) for r in rows)
    return result


def winner(words, buy):
    options = []
    for left in range(5):
        lots = (left,4-left)
        invdir = -1 if buy else 1
        if any(abs(2+invdir*z)>cap for z,cap in zip(lots,[4,5])):
            continue
        points = [words[i*4+z-1] for i,z in enumerate(lots) if z]
        if not all(points):
            continue
        gross = sum(points)
        fee = (gross+4999)//5000
        net = gross + (fee if buy else -fee)
        if fee>3 or (net>4100 if buy else net<3800):
            continue
        options.append(((net if buy else -net,len(points),-left), [left,gross,fee,net]))
    return min(options)[1]+[len(options)]


def runtime_report(suite, rt):
    prefix = f"{suite}-{rt}-"
    actions = read(prefix+"attempts.jsonl")
    setup = read(prefix+"setup.json")
    assert (len(actions),len(setup)) == ((450,20) if suite=="final" else (62,0))
    assert all(r["version"]==1 for r in actions+setup)
    assert all(r["runtime"]==rt and not r["err"] and len(r["writable"])==1 for r in actions)
    pins = {r["source"] for r in actions}
    assert len(pins)==1
    refused = {r["label"] for r in setup if r["err"]}
    assert refused == ({"reject unilateral owner approval","reject governance without owner",
                         "first firm cannot consent for third lane"} if suite=="final" else set())
    signatures = {r["signature"] for r in actions+setup}
    assert len(signatures)==len(actions)+len(setup)
    receipt_count = None
    if rt != "litesvm":
        final = read(prefix+"finalized.json")
        receipt_count = final["count"]
        assert receipt_count == len(signatures) and set(final["receipts"]) == signatures
        assert all(len(value)==64 for value in final["receipts"].values())
    groups, row_diagnostics, mixed = {}, {}, []
    by_rep = {}
    for r in actions:
        w = r["words"]
        stage = r["stage"]
        if r.get("mixed"):
            assert w[6]==0 and w[7]>0
        if stage:
            expect = winner(w,r["buy"])
            assert w[8:13] == (expect if stage!=4 else [0,0,0,0,expect[-1]])
            assert w[18] == (0 if stage==4 else (sum(1 for i in range(5)
                if (not i or w[i-1]) and (i==4 or w[4+4-i-1])) if stage==3 else 1))
        if r.get("mixed"):
            mixed.append(r)
            continue
        rep = r["rep"]
        key = (r.get("family"),stage)
        assert key not in by_rep.setdefault(rep,{})
        by_rep[rep][key] = w
        if suite=="final":
            assert r["calls"] == (0 if stage==1 or r["family"]<2 else (8 if r["family"]==2 else 2))
        family = FAMILIES[r["family"]] if "family" in r and stage!=1 else "prequoted"
        name = family+"/"+STAGES[stage]
        if 0<=rep<30:
            groups.setdefault(name,[]).append(r)
        elif rep>=30:
            row_diagnostics.setdefault(str(r["rows"]),{})[name] = r["cu"]
    assert len(mixed)==(8 if suite=="final" else 0)
    assert set(by_rep)==set(range(-1,33 if suite=="final" else 30))
    for group in by_rep.values():
        assert len(group)==(13 if suite=="final" else 2)
        assert len({tuple(w[:8]) for w in group.values()}) == 1
        assert len({tuple(w[8:13]) for (_,s),w in group.items() if s in (1,2,3)}) == 1
    assert all(len(r)==30 for r in groups.values())
    savings = {}
    if suite == "final":
        for family in FAMILIES:
            full = {r["rep"]: r["cu"] for r in groups[family+"/authoritative_route"]}
            cached = groups[family+"/cached_route"]
            savings[family] = stats(full[r["rep"]] - r["cu"] for r in cached)
    return {"paired_cu_savings":savings, "source":pins.pop(),"actions":len(actions),"setup":len(setup),"setup_expected_refusals":len(refused),
            "rpc_finalized":receipt_count,"mixed_dynamic_checks":len(mixed),"n30":{k:measure(v) for k,v in sorted(groups.items())},
            "row_sensitivity_single_observations_cu":row_diagnostics}


def generate():
    runtimes = {rt:{s:runtime_report(s,rt) for s in ("final","meter")} for rt in RUNTIMES}
    for suite in ("final","meter"):
        first = runtimes["native-agave"][suite]
        for rt in RUNTIMES:
            other = runtimes[rt][suite]
            assert other["source"]==first["source"]
    return {"survey":survey_report(RAW/"survey.tsv.gz"),"l17":l17_report(RAW/"l17.tsv.gz"),
            "runtimes":runtimes,
            "raw_sha256":{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(RAW.glob("*.gz"))}}


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capture", type=Path, metavar="LOCAL", help="import the r023, r023-final and r023-meter subdirectories")
    args = parser.parse_args()
    if args.capture:
        capture(args.capture)
    document = json.dumps(generate(),indent=2,sort_keys=True)+"\n"
    if args.capture:
        RESULT.write_text(document)
    else:
        assert RESULT.read_text()==document, "regenerated summary differs"
    print("Verified 12,000 surveyed proposals, 768 complete orders and 532 signed transactions on each of three runtimes.")
