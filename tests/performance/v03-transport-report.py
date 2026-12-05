"""Audit retained signed Surfpool and Agave receipts and print a shareable JSON report."""

import argparse
import base64
import hashlib
import json
from pathlib import Path


def read(path):
    return json.loads(path.read_text())


def audit(run):
    groups = {}
    for path in sorted(run.rglob("wire-*.json")):
        wire = read(path)
        receipt = read(path.with_name(path.name.replace("wire-", "transaction-", 1)))
        data = base64.b64decode(wire["wireBase64"], validate=True)
        message = receipt["transaction"]["message"]
        loaded = receipt["meta"].get("loadedAddresses") or {}
        if (data[0] != 0x81 or wire["version"] != 1 or receipt["version"] != 1
                or len(data) != wire["wireBytes"] or len(data) > 4096
                or receipt["transaction"]["signatures"][0] != wire["signature"]
                or message.get("addressTableLookups") or loaded.get("readonly") or loaded.get("writable")):
            raise ValueError(f"Invalid v1 receipt for {path}")
        name = str(path.parent.relative_to(run))
        group = groups.setdefault(name, {"landed": 0, "withError": 0, "minBytes": len(data), "maxBytes": len(data)})
        group["landed"] += 1
        group["withError"] += int(receipt["meta"]["err"] is not None)
        group["minBytes"] = min(group["minBytes"], len(data))
        group["maxBytes"] = max(group["maxBytes"], len(data))
    if not groups:
        raise ValueError(f"No signed receipts in {run}")
    return groups


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("surfpool", type=Path)
parser.add_argument("agave", type=Path)
args = parser.parse_args()
fills = read(args.surfpool / "fills/replay.json")
adl = read(args.surfpool / "emergency-pair/summary.json")
native = args.agave / "fills/native"
wide = next(r for r in adl["outcomes"] if r["closed"] and r.get("cancelledPerMargin") == 16)
adl_dir = args.surfpool / "emergency-pair"
receipt = read(adl_dir / f"transaction-{wide['index']}.json")
sample = next(m for m in read(adl_dir / "replay.json")["metrics"] if m["market"] == wide["id"])
report = {
    "clearingElfSha256": hashlib.sha256((args.surfpool / "clearing.so").read_bytes()).hexdigest(),
    "validator": (args.agave / "validator-version.txt").read_text().strip(),
    "surfpoolReceiptAudit": audit(args.surfpool),
    "agaveReceiptAudit": audit(args.agave),
    "surfpoolRoutes": [r for r in fills["resources"] if r["label"] in (
        "route JIT with live reprice", "route explicit close with exact signed legs")],
    "surfpoolWideAdl": {**sample, "ordersPerSide": 16, "signature": receipt["transaction"]["signatures"][0],
                        "feeLamports": receipt["meta"]["fee"]},
    "agaveFills": read(native / "fill-scheduler-locks.json"),
}
print(json.dumps(report, indent=2))
