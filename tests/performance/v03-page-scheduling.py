"""Summarize lock overlap and Agave's actual counters for the landing slots."""
import collections
import itertools
import json
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
fills = root / "fills/native"
settlement = root / "fills/native-settlement/result.json"
mixed = root / "fills/mixed/summary.json"
is_financial = (fills / "results.json").is_file() or settlement.is_file() or mixed.is_file()
if mixed.is_file():
    waves = []
    mixed_rounds = json.loads(mixed.read_text())
    if len(mixed_rounds) != 6:
        raise ValueError("Incomplete mixed workload")
    trace = collections.defaultdict(list)
    for line in (root / "scheduler.trace").read_text().splitlines():
        _, stage, _, signature, worker, *_ = line.split()
        trace[signature].append({"stage": stage, "worker": worker})
    i = 0
    for sample in mixed_rounds:
        rows = []
        for check in sample["checks"]:
            tx = json.loads((mixed.parent / f"transaction-{i}.json").read_text())
            i += 1
            assert tx["transaction"]["signatures"][0] == check["signature"]
            msg = tx["transaction"]["message"]
            header = msg["header"]
            writes = [key for j, key in enumerate(msg["accountKeys"])
                      if j < header["numRequiredSignatures"] - header["numReadonlySignedAccounts"] or
                      header["numRequiredSignatures"] <= j < len(msg["accountKeys"]) - header["numReadonlyUnsignedAccounts"]]
            writes += tx["meta"].get("loadedAddresses", {}).get("writable", [])
            rows.append({"slot": tx["slot"], "signature": check["signature"], "writable": writes})
        waves.append({"report": {k: v for k, v in sample.items() if k != "checks"}, "rows": rows, "trace": trace})
elif settlement.is_file():
    waves = [settlement]
elif is_financial:
    samples = json.loads((fills / "results.json").read_text())
    waves = [fills / (r.get("filename", r["kind"]) + ".json") for r in samples]
    if len(set(waves)) != len(samples):
        raise ValueError("Duplicate financial burst evidence")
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
    data = path if isinstance(path, dict) else json.loads(path.read_text())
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
    policy_locks = {}
    if settlement.is_file():
        read_write_pairs = sum(bool(set(a["writable"]) & set(b["readonly"]) or
                                    set(b["writable"]) & set(a["readonly"]))
                               for a,b in itertools.combinations(rows,2))
        policy_locks = {"readWritePairs": read_write_pairs,
                        "reassignments": sum(workers.values()) - len(rows)}
    metrics = {key: sum(counters[s][key] for s in slots) for key in (
        "num_scheduled", "num_finished", "num_retryable",
        "num_unschedulable_conflicts", "num_unschedulable_threads",
    )}
    results.append({**data["report"], **policy_locks, "slots": sorted(slots), "intersectingWritablePairs": pairs,
                    "possiblePairs": len(rows)*(len(rows)-1)//2, "assignmentsByWorker": workers,
                    "landingSlotCounters": metrics})
if mixed.is_file():
    output = mixed.parent / "scheduler.json"
elif settlement.is_file():
    output = settlement.parent / "scheduler.json"
elif is_financial:
    output = fills / "fill-scheduler-locks.json"
else:
    results.sort(key=lambda row: (row["shards"], row["distribution"]))
    output = root / "page-scheduler-locks.json"
output.write_text(json.dumps(results, indent=2) + "\n")
