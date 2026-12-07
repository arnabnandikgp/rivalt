"""Archive signed local receipts before shutting down a private bank."""
import argparse, base64, collections, hashlib, json, pathlib, urllib.request
parser = argparse.ArgumentParser()
parser.add_argument("directory", type=pathlib.Path)
args = parser.parse_args()
def rpc(method, params):
    payload = json.dumps(dict(jsonrpc="2.0", id=1, method=method, params=params)).encode()
    with urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:18121",payload,{"Content-Type":"application/json"})) as stream:
        result=json.load(stream)
    if "error" in result: raise ValueError(result["error"])
    return result["result"]
rows=[json.loads(line) for line in (args.directory/"observations.jsonl").read_text().splitlines()]
seen=set()
with (args.directory/"finalized.jsonl").open("w") as out:
    for row in rows:
        sig=row["sig"]
        if sig in seen: continue
        seen.add(sig)
        result=rpc("getTransaction",[sig,dict(encoding="base64",commitment="finalized",maxSupportedTransactionVersion=1)])
        assert result and result["meta"]["err"]==row["err"] and result["version"]==1, row["label"]
        wire=base64.b64decode(result["transaction"][0])
        assert wire[0]==0x81 and len(wire)==row["bytes"]
        out.write(json.dumps(dict(row=row, wire=result["transaction"][0], meta=result["meta"],slot=result["slot"]))+"\n")
print(len(seen),"distinct finalized v1 receipts on",rpc("getGenesisHash",[]))
