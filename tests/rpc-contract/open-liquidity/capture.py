"""Archive finalized V1 wire and execution metadata before a short-retention bank prunes it."""
import argparse
import base64
import json
from pathlib import Path
import signal
import time
from urllib.error import URLError
from urllib.request import Request, urlopen

def rpc(method, params):
    payload = json.dumps(dict(jsonrpc="2.0", id=1, method=method, params=params)).encode()
    for attempt in range(3):
        try:
            with urlopen(Request("http://127.0.0.1:18121", payload, {"Content-Type": "application/json"}), timeout=10) as stream:
                reply = json.load(stream)
            break
        except (URLError, TimeoutError):
            if attempt == 2:
                raise
            time.sleep(1)
    if "error" in reply:
        raise ValueError(reply["error"])
    return reply["result"]

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    parser.add_argument("--follow", action="store_true")
    parser.add_argument("--allow-pruned", action="store_true")
    args = parser.parse_args()
    path = args.directory / "finalized.jsonl"
    observed = args.directory / "observations.jsonl"
    seen = {json.loads(line)["row"]["sig"] for line in path.read_text().splitlines()} if path.exists() else set()
    pruned = set()
    stopping = False
    def stop(_signal, _frame):
        nonlocal stopping
        stopping = True
    if args.follow:
        signal.signal(signal.SIGTERM, stop)
        signal.signal(signal.SIGINT, stop)
    deadline = time.monotonic() + 120
    with path.open("a") as out:
        while True:
            first = rpc("getFirstAvailableBlock", [])
            tip = rpc("getSlot", [{"commitment":"finalized"}])
            rows = [json.loads(s) for s in observed.read_text().splitlines()] if observed.exists() else []
            pending = 0
            for row in rows:
                sig = row["sig"]
                if sig in seen or sig in pruned:
                    continue
                if row["slot"] > tip:
                    pending += 1
                    continue
                result = rpc("getTransaction", [sig, dict(encoding="base64",commitment="finalized",maxSupportedTransactionVersion=1)])
                if not result and args.allow_pruned and row["slot"] < first:
                    pruned.add(sig)
                    continue
                assert result and result["slot"] == row["slot"] and result["meta"]["err"] == row["err"] and result["version"] == 1, (row["label"],sig,first)
                wire = base64.b64decode(result["transaction"][0])
                assert wire[0] == 0x81 and len(wire) == row["bytes"]
                out.write(json.dumps(dict(row=row,wire=result["transaction"][0],meta=result["meta"],slot=result["slot"]))+"\n")
                out.flush()
                seen.add(sig)
            if stopping or (not args.follow and not pending):
                break
            if not args.follow and time.monotonic() >= deadline:
                raise TimeoutError(f"{pending} observed transactions still awaiting finalization")
            time.sleep(2)
    print(f"{len(seen)} finalized, {len(pruned)} pruned, genesis {rpc('getGenesisHash',[])}")

if __name__ == "__main__":
    main()
