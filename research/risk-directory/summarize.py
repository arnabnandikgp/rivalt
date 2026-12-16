"""Extract finalized V1 observations and check the comparison. Never publish local signing inputs."""
import argparse
import base64
import csv
import hashlib
import json
from collections import defaultdict
from itertools import combinations
from math import ceil
from pathlib import Path
from statistics import median

from readback import decode, verify


def read(path):
    return json.loads(path.read_text())


def sha(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def observation(directory, index, check, trace):
    tx = read(directory / f"transaction-{index}.json")
    sim = read(directory / f"simulation-{index}.json")["value"]
    wire = read(directory / f"wire-{index}.json")
    signed = base64.b64decode(wire["wireBase64"])
    sig = wire["signature"]
    message = tx["transaction"]["message"]
    assert tx["version"] == wire["version"] == 1 and signed[0] == 0x81
    assert len(signed) == wire["wireBytes"] == check["bytes"]
    assert tx["transaction"]["signatures"][0] == sig == check["signature"]
    assert check["label"] == wire["label"]
    assert tx["meta"]["err"] == sim["err"] == check["error"]
    assert tx["meta"]["computeUnitsConsumed"] == check["computeUnits"]
    assert not any(tx["meta"]["loadedAddresses"].values())
    keys = message["accountKeys"]
    h = message["header"]
    s = h["numRequiredSignatures"]
    writes = set(keys[: s - h["numReadonlySignedAccounts"]])
    writes.update(keys[s : len(keys) - h["numReadonlyUnsignedAccounts"]])
    assert len(keys) == len(set(keys)) == check["loadedAccounts"]
    return dict(index=index, signature=sig, slot=tx["slot"], cu=check["computeUnits"],
                bytes=len(signed), accounts=len(keys), writable=len(writes),
                loaded_sim=sim["loadedAccountsDataSize"], fee=tx["meta"]["fee"],
                worker="/".join(trace[sig])), writes, set(keys) - writes


def distribution(values):
    seq = sorted(values)
    return dict(n=len(seq), low=seq[0], median=median(seq), p95=seq[ceil(.95 * len(seq)) - 1], high=seq[-1])


def extract(root):
    data = read(root / "result.json")
    mode = data["mode"]
    packed = mode in ("sorted", "tree")
    validator, elf = [line.split()[0] for line in (root / "artifacts.sha256").read_text().splitlines()]
    assert elf == sha(root / "clearing.so")
    trace = defaultdict(list)
    for line in (root / "scheduler.trace").read_text().splitlines():
        _, event, _, sig, worker = line.split()
        if event == "assigned":
            trace[sig].append(worker)

    snapshots = {s["tag"]: verify(mode, s) for s in data["snapshots"]}
    assert len(snapshots) == 6 and snapshots["words64"]["pages"] == 67
    namespaces, expected = defaultdict(list), defaultdict(list)
    for e in data["all"]:
        namespaces[e["side"], e["shard"]].append(e)
    by_tag = {p["tag"]: p for p in data["allocations"]}
    assert len(by_tag) == len(data["allocations"]) == (107 if packed else 108)
    assert len({p["page"] for p in by_tag.values()}) == len(by_tag)
    for p in by_tag.values():
        expected[p["side"], p["shard"]].append(int(p["index"]))
    assert len(namespaces) == 9 and namespaces.keys() == expected.keys()
    for (side, shard), entries in namespaces.items():
        assert decode(mode, entries, side, shard)[1] == sorted(expected[side, shard])

    rows, failures = [], {}
    stages, waves = defaultdict(list), defaultdict(list)
    created = {}
    for i, check in enumerate(data["checks"]):
        label = check["label"]
        row, w, r = observation(root / "setup", i, check, trace)
        assert row["worker"] and check["wsErrorMatchesFinalized"]
        error = check["error"]
        rows.append(dict(mode=mode, label=label, error=json.dumps(error) if error else "", **row))
        if error:
            failures[label] = error["InstructionError"]
            continue
        if label.startswith("prepare/"):
            tag = label.split("/")[1]
        elif label.startswith("wave/"):
            tag = label
            waves[label.split("/")[1]].append((row, w, r, by_tag[tag]))
        else:
            assert i < 4
            continue
        stages[tag].append((row, w, r))
        tx = read(root / "setup" / f"transaction-{i}.json")
        meta = tx["meta"]
        for key, pre, post in zip(tx["transaction"]["message"]["accountKeys"],
                                  meta["preBalances"], meta["postBalances"], strict=True):
            if pre == 0 and post > 0:
                assert key in w and key not in created
                created[key] = post
    assert len(set(row["signature"] for row in rows)) == len(rows)
    assert failures.pop("late rollback") == [1, {"Custom": 1}]
    if packed:
        assert failures.pop("word 65 refused") == [0, {"Custom": 6011}]
    assert not failures and stages.keys() == by_tag.keys()
    assert set(created) == {p["page"] for p in by_tag.values()} | {p["address"] for p in data["all"]}
    page_rent, = {created[p["page"]] for p in by_tag.values()}
    for snap in data["snapshots"]:
        assert all(created[e["address"]] == e["lamports"] for e in snap["entries"])

    operations = {}
    for tag, txs in stages.items():
        p = by_tag[tag]
        assert {p["leaf"], p["page"]} <= txs[-1][1]
        writes = set.union(*(w for _, w, _ in txs))
        keys = writes.union(*(r for _, _, r in txs))
        totals = {k: sum(t[k] for t, _, _ in txs) for k in ("cu", "bytes", "fee")}
        operations[tag] = dict(**totals, txs=len(txs), unique_accounts=len(keys),
                               unique_writes=len(writes), new_nodes=p["dirs"],
                               peak_loaded_sim=max(t["loaded_sim"] for t, _, _ in txs))
    bursts = {}
    for group, txs in waves.items():
        assert len(txs) == 8
        ww, wr = 0, 0
        for (_, w, r, a), (_, u, v, b) in combinations(txs, 2):
            assert w & u == {a["leaf"]} & {b["leaf"]}
            ww += bool(w & u)
            wr += bool((w & v) | (u & r))
        bursts[group] = dict(write_write_pairs=ww, read_write_pairs=wr,
                             distinct_slots=len({t["slot"] for t, *_ in txs}),
                             worker_assignments=sorted(t["worker"] for t, *_ in txs),
                             cu=distribution(t["cu"] for t, *_ in txs))
    assert len(bursts) == 3
    sparse = [v for k, v in operations.items() if k.startswith("sparse-")]
    assert len(sparse) == 58
    result = dict(validator=validator, clearing=elf, version=(root / "validator-version.txt").read_text().strip(),
                  finalized=len(rows), expected_errors=sum(bool(r["error"]) for r in rows),
                  page_lamports=page_rent, snapshots=snapshots, waves=bursts,
                  sparse={k: distribution(v[k] for v in sparse) for k in sparse[0]},
                  examples={k: v for k, v in operations.items() if not k.startswith(("sparse-", "wave/", "stripe-", "leaf-"))})
    return mode, result, rows, operations, by_tag


def main():
    if not __debug__:
        raise SystemExit("Assertions must be enabled")
    cli = argparse.ArgumentParser()
    cli.add_argument("runs", type=Path, nargs=4)
    cli.add_argument("--out", type=Path, required=True)
    args = cli.parse_args()
    stats, rows, ops, alloc = {}, [], {}, {}
    for directory in args.runs:
        mode, stats[mode], txs, ops[mode], alloc[mode] = extract(directory)
        rows.extend(txs)
    assert set(stats) == {"sdk", "radix", "sorted", "tree"}
    assert len({s["validator"] for s in stats.values()}) == 1
    assert len({s["page_lamports"] for s in stats.values()}) == 1
    assert stats["radix"]["clearing"] == stats["sdk"]["clearing"]
    assert stats["radix"]["snapshots"] == stats["sdk"]["snapshots"]
    assert alloc["radix"] == alloc["sdk"]
    for tag, op in ops["radix"].items():
        assert op["cu"] == ops["sdk"][tag]["cu"]
        if tag != "word65":
            assert len({a[tag]["page"] for a in alloc.values()}) == 1
    args.out.mkdir(exist_ok=True, parents=True)
    (args.out / "results.json").write_text(json.dumps(stats, indent=2) + "\n")
    with (args.out / "transactions.csv").open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0].keys(), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    print(len(rows), "V1 receipts,", sum(s["expected_errors"] for s in stats.values()), "expected errors,",
          sum(t["probes"] for s in stats.values() for t in s["snapshots"].values()), "host probes")


if __name__ == "__main__":
    main()
