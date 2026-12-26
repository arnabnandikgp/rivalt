"""Replay the local VQ03+ checkpoints. Run from the repository root with pinned tools."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import runpy
import subprocess

implementation = runpy.run_path(str(Path(__file__).with_name("check-implementation.py")))
get, check = implementation["get"], implementation["check"]


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def originals(path, scenario):
    return json.loads(subprocess.check_output([
        "node", "--import", "tsx", "packages/indexer/test/venue-bank.ts", path, scenario]))


def inventory(path, records):
    return dict(elf=digest(path / "clearing.so"), signed=records["signed"],
                committed=records["committed"], digest=records["digest"],
                committedNames=sorted(k for k, row in records["counts"].items() if row[0]))


def shock(path):
    records = originals(path, "shock")
    book = get(path / "cross-session/summary.json")
    stages = book["shock"]["stages"]
    initial = stages[0]
    cash = 26 - 2
    loss, markets = 100 - 30, [10, 11]
    topup = 2 * loss - cash
    unit = 10**12
    check(len(stages) == 5 and records["counts"]["record_cross_deficit"] == [1, 0, 2, 0],
          "missing deficit checks")
    for i, name in enumerate(["maintenance", "recorded", "overlap", "funded", "cleared"]):
        deposit = topup if i >= 3 else 0
        credit = loss if i == 4 else 0
        held = 1 <= i < 4
        expected = dict(name=name, cash=str(cash + deposit - credit*2),
                        step=str([0, 1, 1, 1, 2][i]), held=markets if held else [],
                        lots=["1", "1"], trading=["0", "0"],
                        holds=[int(held), 1+int(held)], isolated=[i >= 2, False],
                        status=[int(i > 0), 1], epochs=[str(1 + int(i > 0)), "1"],
                        pools=[str(int(p) + credit*unit) for p in initial["pools"]],
                        vault=str(int(initial["vault"]) + deposit),
                        active=str(int(initial["active"]) + deposit - 2*credit),
                        settled=str(int(initial["settled"]) + 2*credit))
        check(stages[i] == expected and len(expected["pools"]) == 2, name)
        check(int(expected["vault"]) - int(expected["active"]) - int(expected["settled"]) == 7,
              "custody")
    events = records["deficit"]
    check(len(events) == 2 and events[0]["id"] == events[1]["id"] != records["cross"][0]["id"],
          "collection signature")
    check(events[0]["id"] == book["stats"][-4]["signature"], "collection original")
    for i, e in enumerate(events):
        check([int(e[k]) for k in ("market", "step", "atoms", "cash", "debt", "credit", "dust")]
              == [markets[i], 2, loss, loss*(1-i), 0, unit*loss, 0], "collection journal")
    check([s["error"] for s in book["stats"][-15:]] ==
          [None if code is None else {"InstructionError": [0, {"Custom": code}]} for code in
           [None, None, None, 6033, None, None, 6043, None, 6042, None, None, None, 6020, 6020, None]],
          "shock outcomes")
    return dict(**inventory(path, records), checkpoints=len(stages), deposit=topup,
                paidToPools=[loss, loss], residualHolds=stages[-1]["holds"],
                isolated=stages[-1]["isolated"], stageDigest=sha256(json.dumps(stages).encode()).hexdigest())


def firm(path):
    records = originals(path, "firm")
    book = records["firm"]
    check(len(book["moves"]) in (0, 5), "incomplete update schedule")
    shifted = bool(book["moves"])
    counts = records["counts"]
    for name, n in (("enroll", 2), ("reprice", 1), ("revoke", 1), ("publish", 1)):
        check(counts[name + "_binding"][0] == n, name)
    check(counts["execute_best_of_menu"] == [18, 1, 3, 0], "menu outcomes")
    chain = implementation["native"](path)
    check(chain["fills"] == 42 and chain["menus"] == 18, "native journal")
    fills = {r["signature"]: r for r in book["routes"]}
    check(len(fills) == 42, "distinct originals")
    ordered = []
    for line in (path / "finalized-blocks.jsonl").read_text().splitlines():
        block = json.loads(line)
        for row in block["transactions"]:
            if row["signature"] in fills:
                route = fills.pop(row["signature"])
                check(int(route["after"]["slot"]) == block["slot"], "landing slot")
                ordered.append(route)
    check(not fills, "orphaned route")
    return dict(**inventory(path, records), shifted=shifted, blocks=chain["blocks"],
                **positions(ordered, book, shifted, get(path / "finalized-evidence.json")["custody"]))


def positions(ordered, book, shifted, custody):
    # Independent, opening-only book. One fee atom per trader fill. The two
    # one-lot firm legs follow the five waves, in separate transactions.
    waves = ["explicit-one-lane", "explicit-three-lanes", "jit-three-candidates", "menu-8", "menu-16"]
    prices = [103 if shifted else 98, 99, 104]
    accounts, owners, makers = {}, {}, {}
    totals = [0] * 5
    schedule, comparisons = [], [[None] * 8 for _ in waves]
    unit = 10**12
    for index, original in enumerate(ordered):
        r = original["after"]
        trader = r["trader"]
        wave = index // 8
        if index < 40:
            name, number = original["label"].split()
            i = int(number)
            check(0 <= i < 8 and name == waves[wave], "wave")
            check(owners.setdefault(i, trader) == trader, "trader changed")
            chosen = (i % 3 if wave == 1 else 0) if wave < 2 else prices.index(min(prices))
            legs = [(chosen, 6, prices[chosen])]
            preview = 6 * [98, 99, 104][i % 3 if wave == 1 else 0] + 1
            if shifted:
                check(original["previewSlot"] < book["moves"][wave] <= int(r["slot"]), "late update")
            check(int(r["nonce"]) == wave, "missing participant or duplicate nonce")
        else:
            check(trader == owners[0] and int(r["nonce"]) == index-35, "firm participant")
            legs = [(0, 1, 99 if index == 40 else 100), (1, 1, 101)]
            preview = 202
            if index == 40:
                check(original["previewSlot"] < book["anchorSlot"] <= int(r["slot"]), "firm timing")
        gross = sum(n*p for _, n, p in legs)
        lots = sum(n for _, n, _ in legs)
        check(int(original["simulated"]) == preview, "signed preview")
        check(r["buy"] and r["market"] == 0 and r["schema"] == 7 and
              [int(r[k]) for k in ("lots", "gross", "fee", "net")] == [lots, gross, 1, gross+1],
              "landed economics")
        if 16 <= index < 40:
            check([x["maker"] for x in r["legs"]] == [100, 200, 300], "nominee set")
        else:
            check(len(r["legs"]) == len(legs), "leg count")
        used = [leg for leg in r["legs"] if int(leg["lots"])]
        check(len(used) == len(legs) and all(int(leg["lots"]) or int(leg["gross"]) == 0
                                            for leg in r["legs"]), "maker count")
        if index < 40:
            nominees = [c["id"] for c in original["terms"]["intent"]["candidates"]]
            check(nominees == ([100*(chosen+1)] if wave < 2 else [100, 200, 300]), "signed makers")
            best = min(prices) * lots + 1
            eligible = min(prices[n//100-1] for n in nominees) * lots + 1
            check(gross+1 == eligible and comparisons[wave][i] is None, "best eligible price")
            comparisons[wave][i] = [preview, eligible, gross + 1, best]
            totals[wave] += gross + 1
            schedule.append([wave, i, trader, preview, original["terms"]])
        deltas = {trader: (lots, gross, 1)}
        for (maker, n, price), leg in zip(legs, used):
            check([leg["maker"], int(leg["lots"]), int(leg["gross"])] ==
                  [(maker+1)*100, n, n*price], "maker allocation")
            key = leg["position"]
            check(makers.setdefault(maker, key) == key and key not in deltas, "maker identity")
            deltas[key] = (-n, -n*price, 0)
        check(len(original["fills"]) == len(deltas), "fill events")
        for event in original["fills"]:
            key = event["position"]
            q, basis, fee = deltas.pop(key)
            old = accounts.get(key, (0, 0, 6006 if fee else 100000))
            new = (old[0]+q, old[1]+basis*unit, old[2]-fee)
            check(tuple(int(event[k]) for k in ("q", "basis", "cash", "trading", "funding"))
                  == (*new, 0, 0), "position mismatch")
            accounts[key] = new
        check(not deltas and sum(a[0] for a in accounts.values()) == 0
              and sum(a[1] for a in accounts.values()) == 0, "unbalanced book")
    check(len(accounts) == 11 and len(owners) == 8 and len(makers) == 3, "book size")
    check(sum(a[2] for a in accounts.values()) + 42 == 8*6006 + 3*100000, "cash and fee sum")
    market = next(m for m in custody["markets"] if m["id"] == 0)
    check([int(market[k]) for k in ("protocolAtoms", "insuranceCarry", "pending")] == [32, 2, 0]
          and int(custody["physical"]) == int(custody["active"]) + 32 + 7
          and [int(custody[k]) for k in ("fees", "settlement", "pending", "surplus")] == [32, 0, 0, 7],
          "fee fold and custody")
    return dict(reconciled=len(ordered), allInTotals=totals, fees=42,
                orders=dict(zip(waves, comparisons)),
                betterOutside=sum(row[2] > row[3] for wave in comparisons for row in wave),
                demand=sha256(json.dumps(sorted(schedule)).encode()).hexdigest(),
                makerLots=[-accounts[makers[i]][0] for i in range(3)])


def scheduling(path):
    from statistics import median
    native = path / "fills/native"
    tools = runpy.run_path("tests/performance/unified-locks.py")
    series = tools["classify"](native)
    check(series == get(path / "locks.json"), "lock analysis differs")
    implementation["native"](path)
    receipts = {}
    for f in native.glob("transaction-*.json"):
        tx = get(f)
        receipts[tx["transaction"]["signatures"][0]] = tx
    check(len(receipts) == 40, "incomplete matched waves")
    stages = {s: [] for s in receipts}
    for line in (path / "scheduler.trace").read_text().splitlines():
        t, stage, _, signature, worker = line.split()
        if signature in stages:
            stages[signature].append((int(t), stage, worker))
    report, batches = [], []
    for wave in series:
        delays, assignments, batch = [], set(), []
        compute = [receipts[s]["meta"]["computeUnitsConsumed"] for s in wave["signatures"]]
        check([median(compute), max(compute)] == [wave["cu"]["median"], wave["cu"]["maximum"]],
              "compute summary")
        for sig in wave["signatures"]:
            trace = sorted(stages.pop(sig))
            check([x[1] for x in trace] == ["admitted", "assigned", "worker"], "scheduler events")
            delays.append(trace[2][0]-trace[0][0])
            assignments.add(trace[1][2])
            writes, reads = tools["access"](receipts[sig])
            batch.append(dict(id=sig, held=False, due=True, status="pending",
                              writes=sorted(writes), reads=sorted(reads)))
        check(sorted(assignments) == wave["workers"] and "-" not in assignments, "assigned workers")
        widths = [len(x["writes"]) for x in batch]
        check(wave["writable"] == [min(widths), max(widths)], "write counts")
        batches.append(batch)
        report.append(dict(policy=wave["workload"], pairs=wave["pairs"], independent=wave["independent"],
                           workers=len(assignments), commonWriters=len(wave["common_writers"]),
                           medianQueueMicros=median(delays), maxQueueMicros=max(delays),
                           medianCU=wave["cu"]["median"], maxCU=wave["cu"]["maximum"],
                           writable=wave["writable"], bytes=wave["bytes"]))
    check(not stages, "missing trace")
    planned = json.loads(subprocess.check_output(["node", "--import", "tsx", "ops/venue-ready.ts"],
                                                 input=json.dumps(batches).encode()))
    for wave, result, out in zip(series, planned, report, strict=True):
        expected = [[x["a"], x["b"]] for x in wave["intersections"] if not x["ww"] and not x["wr"]]
        check(result["independent"] == expected and sum(result["widths"]) == 8, "host plan mismatch")
        out["hostRounds"] = len(result["widths"])
    return dict(trace=digest(path / "scheduler.trace"), waves=report)


def restart(path):
    capture = get(path / "finalized-evidence.json")
    report = get(path / "restart-result.json")
    boundary = max(row["slot"] for row in get(path / "fills/native/jit-three-candidates.json")["rows"])
    blocks = [json.loads(x) for x in (path / "finalized-blocks.jsonl").read_text().splitlines()]
    prefix = [b for b in blocks if b["slot"] <= boundary]
    check(prefix and prefix[-1]["slot"] == boundary and len(prefix) < len(blocks), "restart boundary")
    first, complete = report["first"], report["complete"]
    check(first == get(path / "restart-prefix.json") and first["blocks"] == len(prefix)
          and first["entries"] == 24, "restart prefix")
    check(complete["blocks"] == len(blocks) == capture["blocks"]
          and complete["entries"] == 43 == capture["fills"] + capture["folds"], "restart completion")
    check(first["digest"] != complete["digest"], "unchanged restart journal")
    return report


def rehearsal(path):
    result = implementation["endurance"](path, True)
    check(result["elf"] == digest(path / "clearing.so"), "endurance binary")
    return result


CASES = {"firm": firm, "scheduling": scheduling, "rehearsal": rehearsal, "restart": restart, "shock": shock}

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case", choices=CASES)
    parser.add_argument("path", type=Path)
    args = parser.parse_args()
    print(json.dumps(CASES[args.case](args.path), indent=2))
