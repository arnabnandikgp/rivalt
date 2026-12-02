"""Summarize lock overlap and Agave's actual counters for the landing slots."""
import collections
import itertools
import json
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
fills = root / "fills/native"
is_financial = (fills / "results.json").is_file()
if is_financial:
    waves = [fills / (name + ".json") for name in ("explicit-one-lane", "explicit-three-lanes", "jit-three-candidates")]
else:
    waves = sorted(root.glob("wave-*.json"))
    if len(waves) != 11:
        raise ValueError("Expected hot and striped bursts for five layouts plus a same-page race")
counters = {}
pattern = re.compile(r"(\w+)=(\d+)i")
with (root / "ledger/validator.log").open() as log:
    for line in log:
        if "datapoint: banking_stage_scheduler_slot_counts " in line:
            fields = {key: int(value) for key, value in pattern.findall(line)}
            if fields["slot"] in counters:
                raise ValueError(f"Duplicate scheduler record for slot {fields['slot']}")
            counters[fields["slot"]] = fields

results = []
seen_slots = set()
for path in waves:
    data = json.loads(path.read_text())
    rows = data["rows"]
    slots = {row["slot"] for row in rows}
    if slots & seen_slots:
        raise ValueError("Measured waves share a slot")
    seen_slots.update(slots)
    writes = [set(row["writable"]) for row in rows]
    pairs = sum(bool(a & b) for a, b in itertools.combinations(writes, 2))
    workers = collections.Counter(
        event["worker"] for row in rows
        for event in (data["trace"][row["signature"]] if is_financial else row["events"])
        if event["stage"] == "assigned"
    )
    metrics = {key: sum(counters[s][key] for s in slots) for key in (
        "num_scheduled", "num_finished", "num_retryable",
        "num_unschedulable_conflicts", "num_unschedulable_threads",
    )}
    results.append({**data["report"], "slots": sorted(slots), "intersectingWritablePairs": pairs,
                    "possiblePairs": len(rows)*(len(rows)-1)//2, "assignmentsByWorker": workers,
                    "landingSlotCounters": metrics})
if is_financial:
    output = fills / "fill-scheduler-locks.json"
else:
    results.sort(key=lambda row: (row["shards"], row["distribution"]))
    output = root / "page-scheduler-locks.json"
output.write_text(json.dumps(results, indent=2) + "\n")
