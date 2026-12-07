"""Collect every available finalized v1 transaction before stopping a private bank."""
import argparse
import base64
import json
from pathlib import Path
import urllib.request

parser=argparse.ArgumentParser()
parser.add_argument("directory", type=Path)
parser.add_argument("--allow-pruned", action="store_true")
args=parser.parse_args()
def rpc(method, params):
    payload=json.dumps(dict(jsonrpc="2.0",id=1,method=method,params=params)).encode()
    with urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:18121",payload,{"Content-Type":"application/json"})) as stream:
        result=json.load(stream)
    if "error" in result: raise ValueError(result["error"])
    return result["result"]

path=args.directory/"finalized.jsonl"
cached={x["row"]["sig"]:x for x in map(json.loads,path.read_text().splitlines())} if path.exists() else {}
rows=[json.loads(s) for s in (args.directory/"observations.jsonl").read_text().splitlines()]
pruned=[]
first=rpc("getFirstAvailableBlock",[])
for row in rows:
    sig=row["sig"]
    if sig in cached: continue
    result=rpc("getTransaction",[sig,dict(encoding="base64",commitment="finalized",maxSupportedTransactionVersion=1)])
    if not result and args.allow_pruned and row["slot"]<first:
        pruned.append(sig)
        continue
    assert result and result["meta"]["err"]==row["err"] and result["version"]==1,(row["label"],row["slot"],first)
    wire=base64.b64decode(result["transaction"][0])
    assert wire[0]==0x81 and len(wire)==row["bytes"]
    cached[sig]=dict(row=row,wire=result["transaction"][0],meta=result["meta"],slot=result["slot"])
tmp=path.with_suffix(".tmp")
with tmp.open("w") as out:
    for row in rows:
        x=cached.pop(row["sig"],None)
        if x:out.write(json.dumps(x)+"\n")
tmp.replace(path)
print(len(set(r["sig"] for r in rows))-len(set(pruned)),"finalized;",len(pruned),"pruned; first available",first,"on",rpc("getGenesisHash",[]))
