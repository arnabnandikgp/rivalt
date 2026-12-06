"""Archive public observations and verify the archived numerical and scheduling comparisons offline."""

from collections import defaultdict
from itertools import combinations
from pathlib import Path
import argparse
import gzip
import hashlib
import json
import math
import re
import statistics
import sys

HERE = Path(__file__).resolve().parent
RESULTS = HERE / "results"
sys.path.insert(0, str(HERE.parent / "phase3"))
from oracle import fill, claim, l17_report, survey_report, S


def read(path):
    return json.loads(path.read_bytes())


def pack(path, obj):
    path.write_bytes(
        gzip.compress(json.dumps(obj, separators=(",", ":")).encode(), mtime=0)
    )


def unpack(name):
    return json.loads(gzip.decompress((RESULTS / (name + ".json.gz")).read_bytes()))


def stats(values):
    vals = sorted(values)
    if not vals:
        return {"n": 0}
    return {
        "n": len(vals),
        "median": statistics.median(vals),
        "p95": vals[math.ceil(len(vals) * 0.95) - 1],
        "p99": vals[math.ceil(len(vals) * 0.99) - 1],
        "max": vals[-1],
    }


def capture(bank):
    with (bank / "ledger/validator.log").open() as logs:
        genesis = next(
            match[1]
            for line in logs
            if (match := re.search(r"genesis hash: ([1-9A-HJ-NP-Za-km-z]+)", line))
        )
    provenance = {
        "genesis": genesis,
        "validator_sha256": (bank / "artifacts.sha256").read_text().split()[0],
    }
    exits = bank / "fills/independent-exits.json"
    if exits.exists():
        pack(RESULTS / "exits.json.gz", {**provenance, **read(exits)})
        return
    overlap = bank / "fills/partial/results.json"
    if overlap.exists():
        pack(RESULTS / "overlap.json.gz", {**provenance, **read(overlap)})
        return
    obj = {
        **provenance,
        "audit": read(bank / "research-audit.json"),
        "bursts": read(bank / "fills/native/fill-scheduler-locks.json"),
        "actors": read(bank / "custody.json")["identities"],
        "runtime": (bank / "validator-version.txt").read_text().strip(),
        "hashes": {
            p.name: hashlib.sha256(p.read_bytes()).hexdigest()
            for p in bank.glob("*.so")
        },
        "matched": [],
        "directed": [],
    }
    for field, name in [("matched", "paired-states"), ("directed", "research-states")]:
        p = bank / "fills" / (name + ".json")
        if p.exists():
            obj[field] = read(p)
    sigs = {r["signature"] for r in obj["audit"]}
    obj["schedule"] = [
        l.split()
        for l in (bank / "scheduler.trace").read_text().splitlines()
        if len(l.split()) == 5 and l.split()[3] in sigs
    ]
    name = "research-final" if bank.name == "replay-candidate" else bank.name
    pack(RESULTS / (name + ".json.gz"), obj)


def economic(state):
    return tuple(
        int(state.get(k, 0)) for k in ("q", "basis", "checkpoint", "trading", "funding")
    )


def audit(row, matched):
    before, after = row["before"], row["after"]
    get = lambda s: (
        s["trader"]["core"]
        if matched
        else next((v for v in s["trader"]["slots"] if v["market"] == 0), {})
    )
    src, dst = economic(get(before)), economic(get(after))
    z = dst[0] - src[0]
    gross = int(row["gross"])
    assert fill(src, z, gross, 0) == dst
    lots = row["lots"]
    prices = [98, 99, 104] if matched else row["prices"]
    key = "makers" if matched else "positions"
    change = claim(dst, 100 * S, 0) - claim(src, 100 * S, 0)
    exposure = z
    for i, (pa, pb, qty) in enumerate(zip(before[key], after[key], lots, strict=True)):
        a, b = economic(pa["core"]), economic(pb["core"])
        d = (-1 if z > 0 else 1) * qty
        assert (fill(a, d, qty * prices[i], 0) if d else a) == b
        change += claim(b, 100 * S, 0) - claim(a, 100 * S, 0)
        exposure += d
        side = "consumedAsk" if z > 0 else "consumedBid"
        assert int(after["lanes"][i][side]) - int(before["lanes"][i][side]) == qty
        assert pa["cash"] == pb["cash"]
    fee = (gross + 4999) // 5000
    assert exposure == change == 0 and before["physical"] == after["physical"]
    assert int(before["trader"]["cash"]) - int(after["trader"]["cash"]) == fee
    assert int(after["ledger"]["feeAtoms"]) - int(before["ledger"]["feeAtoms"]) == fee
    assert (
        int(before["ledger"]["activeAtoms"]) - int(after["ledger"]["activeAtoms"])
        == fee
    )
    assert before["ledger"]["settlementAtoms"] == after["ledger"]["settlementAtoms"]


def audit_forks():
    rows = unpack("fork-results")
    expected = {
        (f, z, held) for f in (-7, 0, 11) for z in (1, 2, 3) for held in (True, False)
    }
    assert len(rows) == len(expected)
    for row in rows:
        f, z, held = int(row["index"]), row["z"], row["held"]
        expected.remove((f, z, held))
        if held and z == 3:
            assert row["err"] == {"Custom": 6020} and row["pre"] == row["post"]
            continue
        assert row["err"] is None
        for side, delta in (("maker", z), ("trader", -z)):
            assert fill(economic(row["pre"][side]), delta, 98 * z, f) == economic(
                row["post"][side]
            )
    return len(rows)


def audit_overlap():
    obs = unpack("overlap")
    rows = obs["rows"]
    assert len(rows) == 8
    signatures = {row["signature"] for row in rows}
    assigned = [event[3] for event in obs["trace"] if event[1] == "assigned"]
    assert len(signatures) == 8 and set(assigned) == signatures
    shared = 0
    cross_group = 0
    for first, second in combinations(rows, 2):
        common = set(first["writable"]) & set(second["writable"])
        assert {first["fee"], first["ledger"]} <= common
        shared += 1
        if first["candidates"] != second["candidates"]:
            low = min((first, second), key=lambda r: r["candidates"])
            assert set(low["unused"]) <= common
            cross_group += 1
    assert shared == obs["pairsChecked"] == 28
    assert cross_group == obs["different"] == 16
    return dict(shared_pairs=shared, distinct_nominee_pairs=cross_group)


def audit_exits():
    obs = unpack("exits")
    assert obs["withdrawn"] == 40 and int(obs["reserved"]) > 0
    assert len(obs["rows"]) == 4
    error, *successes = obs["rows"]
    assert error["invoked"] and error["err"] == {
        "InstructionError": [0, {"Custom": 46}]
    }
    assert [r["label"] for r in successes] == [
        "R025 independent " + s for s in ("place", "cancel", "withdraw")
    ]
    for row in successes:
        assert (
            row["err"] is None
            and not row["invoked"]
            and obs["producer"] not in row["keys"]
        )
    return dict(reserved=int(obs["reserved"]), withdrawn=obs["withdrawn"])


def discovery():
    d = defaultdict(list)
    with gzip.open(RESULTS / "discovery.jsonl.gz", "rt") as f:
        for l in f:
            r = json.loads(l)
            d[(r["mode"], r["drift"], r["n"])].append(r)
            d[(r["mode"], r["drift"], "all")].append(r)
    out = []
    for (mode, drift, n), rows in d.items():
        full = [r for r in rows if r["full"] is not None]
        signed = [r for r in full if r["signed"] is not None]
        landed = [r for r in signed if r["landed"] is not None]

        def cost(a, b):
            return stats(10000 * abs(r[a] - r[b]) / r[b] for r in landed)

        out.append(
            dict(
                mode=mode,
                drift=drift,
                n=n,
                offered=len(rows),
                full=len(full),
                signed=len(signed),
                landed=len(landed),
                candidate_refusals=len(full) - len(signed),
                allocation_refusals=len(signed) - len(landed),
                full_regret_bps=cost("landed", "full"),
                signed_regret_bps=cost("landed", "signed"),
                candidate_regret_bps=cost("signed", "full"),
                ms=stats(r["ms"] for r in rows),
                quotes=stats(r["quotes"] for r in rows),
                checks=stats(r["financePoints"] for r in rows),
                finance_ms=stats(r["financeMs"] for r in rows),
                oracle_ms=stats(r["reference_ms"] for r in rows),
            )
        )
    return out


def native(obj):
    records = obj["audit"]
    groups = defaultdict(list)
    for r in records:
        if r["err"] is not None:
            continue
        label = r["label"]
        group = label.rsplit(" ", 1)[0] if "native/" in r["source"] else label
        if label.startswith("route paired "):
            group = (
                "matched strict" if int(label.split()[2]) >= 6 else "matched two legs"
            )
        if "two points " in label:
            group = label.split(" two points ")[0]
        groups[group].append(r)
    sums = {}
    for group, rows in groups.items():
        metrics = {
            k: stats(r[k] for r in rows)
            for k in ("cu", "bytes", "total", "loaded", "fee")
        }
        metrics["writable"] = stats(len(r["writable"]) for r in rows)
        stages = [
            "start",
            "loaded",
            "prepared",
            "quoted",
            "ranked",
            "planned",
            "risk-planned",
            "membership-written",
            "committed",
        ]
        metrics["stages"] = {
            a + " to " + b: stats(
                r["meters"][a] - r["meters"][b]
                for r in rows
                if a in r["meters"] and b in r["meters"]
            )
            for a, b in zip(stages, stages[1:])
            if any(a in r["meters"] and b in r["meters"] for r in rows)
        }
        sums[group] = metrics
    for b in obj["bursts"]:
        rows = groups[b["kind"]]
        assert b["intersectingWritablePairs"] == sum(
            bool(set(a["writable"]) & set(c["writable"]))
            for a, c in combinations(rows, 2)
        )
    for row in obj["matched"]:
        audit(row, True)
    for row in obj["directed"]:
        if "before" in row:
            audit(row, False)
    return {
        "attempts": len(records),
        "refusals": [(r["label"], r["err"]) for r in records if r["err"] is not None],
        "groups": sums,
        "bursts": obj["bursts"],
    }


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--capture", type=Path, nargs="+")
    p.add_argument("--discovery-only", action="store_true")
    args = p.parse_args()
    if args.capture:
        for bank in args.capture:
            capture(bank)
    summary = {"discovery": discovery()}
    if not args.discovery_only:
        raw = HERE.parent / "phase3/raw"
        financial = dict(
            survey=survey_report(raw / "survey.tsv.gz"),
            l17=l17_report(raw / "l17.tsv.gz"),
        )
        assert financial == read(RESULTS / "financial-reference.json")
        banks = {
            n: unpack(n)
            for n in ("release", "stateful", "control-final", "research-final")
        }
        for label, b in banks.items():
            summary[label] = native(b)
        a, b = banks["control-final"]["matched"], banks["research-final"]["matched"]
        assert len(a) == len(b) == 16
        for l, r in zip(a, b):
            # Compare every decoded financial, lane and custody field on independent banks.
            assert l == r, (l["cycle"], l["buy"])
        summary["matched_equal"] = len(a)
        summary["fork_pairs"] = audit_forks()
        summary["partial_overlap"] = audit_overlap()
        summary["independent_exits"] = audit_exits()
    (RESULTS / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")


if __name__ == "__main__":
    main()
