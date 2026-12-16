"""Extract finalized V1 observations and check the comparison. Never publish local signing inputs."""
import argparse
import base64
import csv
import hashlib
import json
import re
from collections import Counter, defaultdict
from pathlib import Path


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


def extract(root):
    trace = defaultdict(list)
    for line in (root / "scheduler.trace").read_text().splitlines():
        _, event, _, sig, worker = line.split()
        if event == "assigned":
            trace[sig].append(worker)
    directory = root / "fills"
    data = read(directory / "storage.json")
    layout = data["mode"]
    widths = [1, 4, 8, 16] + ([] if layout == "control" else [32, 64])
    by_index = {p["index"]: p["cancelledPerMargin"] for p in data["pairs"]}
    assert sorted(by_index.values()) == widths
    assert int(data["actions"]["lots"]) == 2 * len(widths)
    assert all(p["closed"] and len(p["cancelledMargins"]) == 2 and
               int(p["gross"]) == 99 * 10**12 and int(p["deficit"]) == 1
               for p in data["pairs"])
    footprint = data["actions"]["bytes"]
    # Cross-check the queried exemption against a real create-account balance delta.
    created = False
    assert footprint == {"control": 390, "array": 6360, "sokoban": 6824}[layout]
    asset_hashes = {k: sha(root / f"{k}.so") for k in ("clearing", "maker-a", "maker-b", "timed-oracle")}
    metrics, races, negatives = [], {}, Counter()
    for i, check in enumerate(data["checks"]):
        row, w, r = observation(directory, i, check, trace)
        label = check["label"].removeprefix("portfolio individual ")
        if label == "init/place/1":
            meta = read(directory / f"transaction-{i}.json")["meta"]
            credits = [b - a for a, b in zip(meta["preBalances"], meta["postBalances"]) if b > a]
            assert credits == [int(data["actions"]["rent"])]
            created = True
        if check["error"]:
            negatives[label] += 1
            continue
        match = re.fullmatch(r"(init/place|place|stop|partial|conditional|cancel)/(\d+)", label)
        if i in by_index:
            kind, n = "adl", by_index[i]
            assert label.startswith("settle exact matched emergency pair ")
        elif match:
            kind, n = match[1], int(match[2])
        elif "-race-" in label:
            races[label] = (row, w, r)
            kind, n = label, 3 if label.startswith("disjoint") else 2
        else:
            continue
        assert row["worker"], (label, "no worker assignment")
        metrics.append(dict(layout=layout, action=kind, width=n, **row))
    assert created
    for action in ("place", "cancel", "partial", "conditional", "stop", "adl"):
        assert sorted(m["width"] for m in metrics if m["action"] == action) == widths
    assert negatives["restore all source and opposing orders on late failure"] == (1 if layout == "control" else 2)
    assert negatives["refuse consumed ADL permit"] == len(widths)
    assert negatives["stale revision"] == 1
    if layout != "control":
        assert negatives["stale id after reuse"] == 1
    else:
        assert negatives["capacity refusal"] == 2
    intersections = {}
    for case, a, b in [("independent", "disjoint-race-B", "disjoint-race-C"),
                       ("same_position", "shared2-race-B", "shared3-race-B")]:
        (x, wx, rx), (y, wy, ry) = races[a], races[b]
        ww, rw = wx & wy, wx & ry | wy & rx
        assert len(ww) == (0 if case == "independent" else 4 + (layout != "control"))
        assert not rw
        intersections[case] = dict(ww=sorted(ww), rw=sorted(rw), same_slot=x["slot"] == y["slot"],
                                   assignments=[x["worker"], y["worker"]])
    storage = {}
    for n in widths:
        accounts = n if layout == "control" else (n + 15) // 16
        storage[n] = dict(accounts=accounts, bytes=accounts * footprint,
                          rent_lamports=accounts * int(data["actions"]["rent"]))
    validator_hash = (root / "artifacts.sha256").read_text().split()[0]
    return layout, metrics, dict(validator_sha256=validator_hash, validator=(root / "validator-version.txt").read_text().strip(),
                                 sha256=asset_hashes, checks=len(data["checks"]), refusals=dict(negatives),
                                 dense_storage=storage, cancellations=intersections)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    parser.add_argument("banks", type=Path, nargs="+")
    args = parser.parse_args()
    results, observations = {}, []
    for p in args.banks:
        layout, rows, result = extract(p)
        assert layout not in results
        results[layout] = result
        observations.extend(rows)
    assert len({r["validator"] for r in results.values()}) == 1
    assert len({r["validator_sha256"] for r in results.values()}) == 1
    for key in ("timed-oracle", "maker-a", "maker-b"):
        assert len({r["sha256"][key] for r in results.values()}) == 1
    if set(results) == {"control", "array", "sokoban"}:
        for width in (1, 4, 8, 16, 32, 64):
            for layout in results:
                if layout == "control" and width > 16:
                    continue
                pair, = [m for m in observations if m["action"] == "adl" and
                         m["layout"] == layout and m["width"] == width]
                witnesses = 2 * results[layout]["dense_storage"][width]["accounts"]
                assert (pair["bytes"], pair["accounts"], pair["writable"]) == (
                    1052 + 33 * witnesses, 27 + witnesses, 10 + witnesses)
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / "results.json").write_text(json.dumps(results, indent=2) + "\n")
    with (args.output / "transactions.csv").open("w") as dest:
        writer = csv.DictWriter(dest, observations[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(observations)


if __name__ == "__main__":
    main()
