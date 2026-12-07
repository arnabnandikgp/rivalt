"""Export verified, private-bank v1 observations without publishing key material."""
import argparse
import hashlib
import json
from pathlib import Path
p=argparse.ArgumentParser()
p.add_argument("bank",type=Path);p.add_argument("case",type=int);p.add_argument("result",type=Path);p.add_argument("output",type=Path)
a=p.parse_args()
rows=[]
for receipt in map(json.loads,(a.bank/"finalized.jsonl").read_text().splitlines()):
    r=receipt["row"]
    if r.get("scenario")!=str(a.case):continue
    assert r["version"]==1 and r["err"]==receipt["meta"]["err"] and r["cu"]==receipt["meta"]["computeUnitsConsumed"]
    rows.append({**{k:r[k] for k in ("label","sig","slot","cu","bytes","keys","writable","loaded","depth","err")},
        "rawSha256":hashlib.sha256(json.dumps(receipt,sort_keys=True).encode()).hexdigest()})
confirmed=[r for r in map(json.loads,(a.bank/"observations.jsonl").read_text().splitlines()) if r.get("scenario")==str(a.case)]
assert rows and len(rows)==len(confirmed)
result={"runtime":"native Agave 4.2.2 c9c6f328","transactionVersion":1,"scenario":a.case,"state":json.loads(a.result.read_text()),"rows":rows}
a.output.write_text(json.dumps(result,indent=2)+"\n")
