"""Capture public fields of finalized transactions and audit both banks offline."""
from collections import Counter
from itertools import combinations
from pathlib import Path
import argparse
import base64
import struct
import gzip
import hashlib
import json
import math
import re
import statistics
import sys

HERE = Path(__file__).resolve().parent
RESULTS = HERE / "results"
sys.path.insert(0, str(HERE.parent / "r02/phase5"))
from evidence import audit as audit_positions, economic
from oracle import fill  # Independent R02 integer equations

def read(path):
    return json.loads(path.read_bytes())

def save(path, obj):
    path.write_bytes(gzip.compress(json.dumps(obj, separators=(",", ":")).encode(),mtime=0))

def route_event(logs, program):
    """Extract the clearing-owned RouteExecuted from the finalized burst receipt."""
    discriminator = hashlib.sha256(b"event:RouteExecuted").digest()[:8]
    stack = []
    routes = []
    for line in logs:
        fields = line.split()
        if len(fields) >= 4 and fields[0] == "Program" and fields[2] == "invoke":
            stack.append(fields[1])
        elif len(fields) >= 3 and fields[0] == "Program" and fields[2] == "success":
            assert stack.pop() == fields[1]
        elif stack and stack[-1] == program and line.startswith("Program data: "):
            data = base64.b64decode(fields[2], validate=True)
            if data[:8] != discriminator:
                continue
            assert data[8] == 6
            count, = struct.unpack_from("<I", data, 143)
            assert len(data) == 147 + count * 76
            legs = []
            for offset in range(147, len(data), 76):
                identity, = struct.unpack_from("<I", data, offset)
                lots, gross = struct.unpack_from("<QQ", data, offset + 36)
                legs.append((identity, lots, gross))
            quantity, gross, fee = struct.unpack_from("<QQQ", data, 95)
            assert sum(l[1] for l in legs) == quantity
            assert sum(l[2] for l in legs) == gross and fee == (gross + 4999) // 5000
            routes.append(legs)
    result, = routes
    return result

def capture(bank, profile):
    actors=read(bank/"fills/r03-keys.json")
    with (bank / "ledger/validator.log").open() as log:
        genesis = next(match[1] for line in log
                       if (match := re.search(r"genesis hash: ([1-9A-HJ-NP-Za-km-z]+)", line)))
    waves={}
    for report in read(bank/"fills/native/results.json"):
        wave=read(bank/"fills/native"/(report["kind"]+".json"))
        waves[report["kind"]] = {
            "elapsedMs": report["elapsedMs"], "work": wave["trace"],
            "reassignments": report["reassignments"],

        }
    rows=[]
    for folder in [bank/"fills",bank/"fills/native",bank/"fills/research-drift",bank/"fills/research-drift/writer",bank/"fills/risk-drift"]:
        for wire in sorted(folder.glob("wire-*.json"),key=lambda p:int(p.stem.split("-")[1])):
            descriptor=read(wire)
            tx=read(folder/wire.name.replace("wire-","transaction-"))
            sim=read(folder/wire.name.replace("wire-","simulation-"))["value"]
            label=descriptor["label"]
            meta=tx["meta"]
            msg=tx["transaction"]["message"]
            assert descriptor["version"]=="v1" or descriptor["version"]==1
            assert tx["version"]==1 and tx["transaction"]["signatures"][0]==descriptor["signature"]
            assert not any(meta["loadedAddresses"].values())
            keys=msg["accountKeys"]
            h=msg["header"]
            write=[k for i,k in enumerate(keys) if i<h["numRequiredSignatures"]-h["numReadonlySignedAccounts"]
                   or h["numRequiredSignatures"]<=i<len(keys)-h["numReadonlyUnsignedAccounts"]]
            rows.append(dict(label=label,sig=descriptor["signature"],slot=tx["slot"],index=tx["transactionIndex"],
                             source=str(folder.relative_to(bank)),err=meta["err"],cu=meta["computeUnitsConsumed"],
                             bytes=descriptor["wireBytes"],loaded=sim.get("loadedAccountsDataSize"),fee=meta["fee"],
                             rentDelta=[b-a for a,b in zip(meta["preBalances"],meta["postBalances"]) ] if label.startswith("R03 initialize") else [],
                             keys=keys,write=write,
                             legs=route_event(meta["logMessages"], msg["accountKeys"][msg["instructions"][0]["programIdIndex"]])
                             if str(folder.relative_to(bank)) == "fills/native" else []))
    assert len(set(r["sig"] for r in rows))==len(rows)
    hashes={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in bank.glob("*.so")}
    obj=dict(genesis=genesis,runtime=(bank/"validator-version.txt").read_text().strip(),hashes=hashes,
             validator=(bank/"artifacts.sha256").read_text().split()[0],actors=actors,waves=waves,rows=rows,
             sweep=read(bank/"fills/r03-sweep.json"),directed=read(bank/"fills/research-states.json"),
             exits=read(bank/"fills/independent-exits.json"),pages=read(bank/"fills/risk-drift/results.json"))
    save(RESULTS/(profile+".json.gz"),obj)

def intersections(a,b):
    wa,wb=set(a["write"]),set(b["write"])
    ww=wa&wb
    rw=((set(a["keys"])-wa)&wb)|((set(b["keys"])-wb)&wa)
    return ww,rw

def dist(values):
    visits=sorted(values)
    return [statistics.median(visits),visits[math.ceil(.95*len(visits))-1],visits[math.ceil(.99*len(visits))-1],visits[-1]]

def analyze(bank, local):
    actors=bank["actors"]
    assert actors["makers"][0]["owner"]==actors["makers"][2]["owner"]
    assert len(set(m["position"] for m in actors["makers"]))==3
    global_keys={actors["ledger"],actors["fees"]}
    pages=set(actors["pages"])
    shards=set(actors["shards"])
    waves={}
    for kind,run in bank["waves"].items():
        rows=[r for r in bank["rows"] if r["label"].startswith(kind+" ")]
        assert len(rows)==8 and all(r["err"] is None for r in rows)
        common=set.intersection(*(set(r["write"]) for r in rows))
        for r in rows:
            if local:
                assert not global_keys & set(r["keys"]) and len(shards & set(r["write"]))==1
            else:
                assert global_keys<=set(r["write"])
        count=Counter()
        for a,b in combinations(rows,2):
            ww,rw=intersections(a,b)
            reasons={"global":bool(ww&global_keys),"accrual":bool(ww&shards),"page":bool(ww&pages),
                     "lane":any(m["lane"] in ww for m in actors["makers"])}
            lane_keys = {m["lane"] for m in actors["makers"]}
            la, lb = lane_keys & set(a["write"]), lane_keys & set(b["write"])
            assert la and lb
            count["different_nominees"] += la != lb
            count["disjoint_nominees"] += not (la & lb)
            if la != lb:
                count["different_nominees_sharing_lane"] += bool(ww & lane_keys)
            unused_ids = {maker for row in (a, b) for maker, lots, _ in row["legs"] if not lots}
            unused = {m[field] for m in actors["makers"] if m["id"] in unused_ids
                      for field in ("lane", "position", "record")}
            executed = [{maker for maker, lots, _ in row["legs"] if lots} for row in (a, b)]
            firm_lanes = {m["lane"] for m in actors["makers"] if m["owner"] == actors["makers"][0]["owner"]}
            if len(la) == len(lb) == 1 and la != lb and la | lb == firm_lanes:
                count["same_firm_separate_registrations"] += 1
                count["same_firm_independent"] += not (ww or rw)
            count["disjoint_winners"] += executed[0].isdisjoint(executed[1])
            count["disjoint_winners_with_nominee_conflict"] += executed[0].isdisjoint(executed[1]) and bool(la & lb)
            count["unused_in_ww"] += bool(ww & unused)
            count["fee_only"] += int(bool(ww) and ww <= shards and not rw)
            for k,v in reasons.items():
                count[k]+=int(v)
            count["independent"]+=int(not (ww or rw))
            count["ww"]+=bool(ww)
            count["rw"]+=bool(rw)
            count["page_only"]+=int(bool(ww) and ww<=pages and not rw)
        assigned={e["worker"] for seq in run["work"].values() for e in seq if e["stage"]=="assigned"}
        assert set(run["work"])=={r["sig"] for r in rows}
        assert all({"admitted","assigned","worker"}<={e["stage"] for e in run["work"][r["sig"]]} for r in rows)
        waves[kind]=dict(n=len(rows), common=sorted(common),pairs=dict(count),workers=sorted(assigned),
                         reassignments=run["reassignments"],slots=sorted(set(r["slot"] for r in rows)),
                         cu=dist([r["cu"] for r in rows]),bytes=dist([r["bytes"] for r in rows]),
                         accounts=dist([len(r["keys"]) for r in rows]),writable=dist([len(r["write"]) for r in rows]),
                         loaded=dist([r["loaded"] for r in rows]),elapsedMs=run["elapsedMs"])
    split = waves["explicit-three-lanes"]["pairs"]
    assert split["disjoint_nominees"] == 21
    assert split["independent"] == (19 if local else 0)
    assert split["same_firm_separate_registrations"] == 6
    assert split["same_firm_independent"] == (5 if local else 0)
    assert waves["jit-partial"]["pairs"]["disjoint_winners_with_nominee_conflict"] == 16
    assert all(waves[k]["pairs"]["ww"]==28 for k in ("strict-three-candidates","jit-three-candidates","jit-partial","explicit-one-lane"))
    rows=bank["rows"]
    failures={r["label"]:r["err"] for r in rows if r["err"] is not None}
    assert failures["route R025 rollback after first instruction committed"]["InstructionError"][0]==1
    for row in bank["directed"]:
        if "before" in row:
            audit_positions(row,False)
    def by_label(label):
        found,=[r for r in rows if r["label"]==label]
        return found
    assert by_label("R03 refuse withdrawal of reserved cash")["err"]=={"InstructionError":[0,{"Custom":6012}]}
    assert by_label("winner moved")["err"]=={"InstructionError":[0,{"Custom":6022}]}
    assert by_label("prepared winner union")["err"] is None
    assert all(by_label(k)["err"] is None for k in ["R03 collect debt","R03 pay claim","R025 independent cancel","R025 independent withdraw"])
    sweep_label="R03 fold and sweep all earned insurance" if local else "R03 control sweep all earned insurance"
    sweep=by_label(sweep_label)
    assert sweep["err"] is None
    if local:
        assert failures["R03 refuse rollback second sweep"]=={"InstructionError":[1,{"Custom":6009}]}
        assert failures["route R025 wrong funded accrual shard"]=={"InstructionError":[0,{"Custom":6013}]}
        assert failures["R03 refuse incomplete set"] and failures["R03 refuse duplicate shard"]
        init=by_label("R03 initialize complete fee namespace")
        assert len([n for n in init["rentDelta"] if n>0])==4
    fills = [r for r in rows if r["source"] == "fills/native"]
    comparisons = {}
    for other in (sweep, by_label("R03 fund settlement account 474"), by_label("R03 collect debt"), by_label("R03 pay claim")):
        checks = [intersections(fill, other) for fill in fills]
        comparisons[other["label"]] = dict(
            n=len(fills), ww=sum(bool(w) for w, _ in checks),
            rw=sum(bool(r) for _, r in checks), independent=sum(not (w or r) for w, r in checks),
        )
    assert comparisons[sweep_label]["ww"] == len(fills) == 40
    for label in ("R03 fund settlement account 474", "R03 collect debt", "R03 pay claim"):
        assert comparisons[label]["independent"] == (40 if local else 0)
    s=bank["sweep"]
    transferred=int(s["transferred"])
    assert int(s["before"]["vault"])-int(s["after"]["vault"])==transferred
    assert int(s["after"]["destination"])-int(s["before"]["destination"])==transferred
    return dict(waves=waves,maintenanceAgainstFills=comparisons,signatureCount=len(rows),intentionalFailures=failures,
                sweep={k:sweep[k] for k in ["cu","bytes","loaded","fee"]}|{"keys":len(sweep["keys"]),"writable":len(sweep["write"]),"insuranceAtoms":transferred},
                riskShardOccupancy={n: sum(a["shard"]%n == b["shard"]%n for a,b in combinations(actors["traders"],2)) for n in (8,16,32)},
                rentPerShard=([n for n in init["rentDelta"] if n>0][0] if local else 0),
                repricingIntersections=[sorted(s) for s in intersections(by_label("concurrent price and fill"),by_label("maker reprice 91"))],
                successfulDirectedTransitions=sum("before" in r for r in bank["directed"]))

def audit_forks():
    rows = json.loads(gzip.decompress((RESULTS / "fork-results.json.gz").read_bytes()))
    expected = {(f, z, held) for f in (-7, 0, 11) for z in (1, 2, 3) for held in (True, False)}
    for row in rows:
        index, size, held = int(row["index"]), row["z"], row["held"]
        expected.remove((index, size, held))
        if held and size == 3:
            assert row["err"] == {"Custom": 6020} and row["pre"] == row["post"]
        else:
            assert row["err"] is None
            for side, delta in (("trader", -size), ("maker", size)):
                assert fill(economic(row["pre"][side]), delta, 98 * size, index) == economic(row["post"][side])
    assert not expected
    return len(rows)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capture",nargs=2,metavar=("PROFILE","BANK"))
    args=parser.parse_args()
    if args.capture:
        profile, directory=args.capture
        assert profile in ("candidate","control")
        capture(Path(directory),profile)
        return
    banks={p:json.loads(gzip.decompress((RESULTS/(p+".json.gz")).read_bytes())) for p in ("control","candidate")}
    control,local=banks.values()
    assert control["genesis"]!=local["genesis"] and control["validator"]==local["validator"]
    assert control["hashes"]["clearing.so"] == "5df97715e471cf768be15d19c53847276cee945559167aeee8d8311b11571ea1"
    assert local["hashes"]["clearing.so"] == "0bcb41a28476612310dd23100e26dc36939126f7301afee1d9789cdf0a35911d"
    assert control["validator"] == "58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e"
    assert {k:v for k,v in control["hashes"].items() if k != "clearing.so"} == {k:v for k,v in local["hashes"].items() if k != "clearing.so"}
    assert control["actors"]["makers"]==local["actors"]["makers"]
    assert control["actors"]["traders"]==local["actors"]["traders"]
    for field in ["vault","destination","insurance","fee"]:
        a,b=[v["sweep"]["after"][field] for v in banks.values()]
        if isinstance(a,dict): # Posted revisions are version-specific and may differ.
            a={k:v for k,v in a.items() if k!="sequence"}
            b={k:v for k,v in b.items() if k!="sequence"}
        assert a==b,field
    for r,t in zip([r for r in control["directed"] if "before" in r],[r for r in local["directed"] if "before" in r],strict=True):
        for phase in ("before","after"):
            for k in ("trader","positions","lanes","physical"):
                assert r[phase][k]==t[phase][k],(r["label"],k)
    assert audit_forks() == 18
    summary={p:analyze(v,p=="candidate") for p,v in banks.items()}
    for kind in control["waves"]:
        def outcomes(bank):
            return {r["label"]: r["legs"] for r in bank["rows"] if r["label"].startswith(kind + " ")}
        assert outcomes(control) == outcomes(local), kind
    (RESULTS/"native.json").write_text(json.dumps(summary,indent=2)+"\n")
    print("Two funded banks and five eight-trader bursts per bank verified.")

if __name__=="__main__":
    main()
