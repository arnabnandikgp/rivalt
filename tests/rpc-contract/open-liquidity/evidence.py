"""Build a compact, shareable index from the private native receipts and terminal observations."""
import argparse
import hashlib
import json
from pathlib import Path

def read(path):
    return json.loads(path.read_text())

def report(run, binaries, funding_case, rotation_case):
    observations = [json.loads(line) for line in (run / "observations.jsonl").open()]
    finalized = {item["row"]["sig"]: item["row"] for item in
                 (json.loads(line) for line in (run / "finalized.jsonl").open())}
    examples = {}
    for row in sorted(finalized.values(), key=lambda r: r["slot"]):
        label = row["label"]
        if (" code " in label or "isolated funding sample" in label or
                "isolated funding finalize" in label or label.endswith(" buffer")):
            continue
        # Keep each distinct operation/outcome. This run includes setup retries and deliberate refusals.
        key = (label, json.dumps(row["err"]), row["scenario"] if label in (
            "managed trader buys from independent liquidity vault",
            "mature keeper closes both vaults after funding") else None)
        examples[key] = {k:row[k] for k in ("label","scenario","sig","slot","version","cu","bytes","depth","err")}
        examples[key].update(accounts=len(row["keys"]),writable=len(row["writable"]))
    return {
        "schema": 7, "signing": 7, "transport": "v1, inline accounts",
        "genesis": read(run/"multipool.json")["genesis"],
        "elfSha256": {file.name:hashlib.sha256(file.read_bytes()).hexdigest() for file in sorted(binaries.glob("*.so"))},
        "genesisSha256": {Path(rest).name:digest for digest,rest in
                          (line.split(maxsplit=1) for line in (run/"genesis-executables.sha256").read_text().splitlines())},
        "observed":len(observations), "archived":len(finalized),
        "withoutFinalizedArchive":[{"label":r["label"],"sig":r["sig"],"slot":r["slot"]} for r in observations if r["sig"] not in finalized],
        "replay":read(run/"replay-summary.json"),"contention":read(run/"multipool.json"),
        "default":read(run/"pool-default.json"),"funding":read(run/f"funding-{funding_case}.json"),
        "rotation":read(run/f"pool-{rotation_case}.json"),"selectedFinalizedReceipts":list(examples.values())
    }

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("run",type=Path);p.add_argument("binaries",type=Path)
    p.add_argument("--funding-case",type=int,default=854);p.add_argument("--rotation-case",type=int,default=817)
    a=p.parse_args()
    print(json.dumps(report(a.run,a.binaries,a.funding_case,a.rotation_case),indent=2))
