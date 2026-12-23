"""Recompute comparisons and verify every native result against signed LiteSVM."""
import json
from pathlib import Path

def load(name):
    return json.loads(Path(f"evidence/{name}.json").read_text())

svm = load("svm")
sim = {book["name"]:book for book in svm["batches"]}
sigs=set()
summary={}
for name in ["svm", "native", "native-large"]:
    doc=load(name)
    assert doc["sha256"] == svm["sha256"]
    completed = rejected = 0
    for b in doc["batches"]:
        stats=b["stats"]
        ref=sim[b["name"]]
        assert b["dust"]==ref["dust"]
        assert b["checked"]==len(stats)+1
        assert len(stats)==len(ref["stats"])
        for r,control in zip(stats,ref["stats"]):
            assert {k:r[k] for k in control}==control
            if name!="svm":
                assert r["signature"] not in sigs
                sigs.add(r["signature"])
        ok=[r for r in stats if r["error"] is None]
        errors=[r for r in stats if r["error"] is not None]
        ready=[r for r in ok if r["label"] in {"take","process","seal","refresh open risk"}]
        def totals(records):
            return {"tx":len(records),"cu":sum(r["cu"] for r in records)}
        assert totals(ready)==b["recovery"]
        assert totals(ok)==b["lifecycle"]
        seal,=[r for r in ok if r["label"]=="seal"]
        assert (seal["keys"],seal["writable"],seal["bytes"])==(7,2,356)
        print(name, b["name"], totals(ready), totals(ok), totals(errors),
              "slot span" if name!="svm" else "",ready[-1]["slot"]-ready[0]["slot"] if name!="svm" else "")
        completed+=len(ok)
        rejected+=len(errors)
    summary[name]=(completed,rejected)
print("passed / refused",summary)
print("unique finalized signatures",len(sigs))

water = load("waterfall")
native = load("waterfall-native")
for key in ("program","sha256"):
    assert water[key]==native[key]
for expected,actual in zip(water["results"], native["results"], strict=True):
    sig=actual.pop("signature")
    assert actual==expected and sig not in sigs
    sigs.add(sig)
success=sum(x['error'] is None for x in water['results'])
print("insurance and mixed inventory",success,"accepted",len(water["results"])-success,"refused")
print("both programs, unique finalized signatures",len(sigs))
