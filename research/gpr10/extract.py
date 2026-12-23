"""Keep the original Anchor event from the successful signed commit only."""

from base64 import b64decode
from hashlib import sha256
import json
from pathlib import Path
import runpy
import sys

base = runpy.run_path(str(Path(__file__).resolve().parents[1] / "gpr3/summarize.py"))
root = Path(sys.argv[1])
summary = base["summarize"](root)
(commit,) = [r for r in summary["lifecycle"] if r["label"] == "atomic matched offset"]
assert commit["err"] is None
(wire,) = [p for p, r in base["receipts"](root / "fills") if r["signature"] == commit["signature"]]
raw = json.loads(wire.with_name(wire.name.replace("wire-", "transaction-")).read_text())
assert raw["version"] == 1 and raw["meta"]["err"] is None
assert raw["transaction"]["signatures"][0] == commit["signature"]
disc = sha256(b"event:MatchedAtMark").digest()[:8]
events = [
    log.removeprefix("Program data: ")
    for log in raw["meta"]["logMessages"]
    if log.startswith("Program data: ")
]
(event,) = [v for v in events if b64decode(v).startswith(disc)]
summary["commit_event_base64"] = event
print(json.dumps(summary, sort_keys=True, indent=2))
