"""Capture only public records or verify and summarize the tracked records offline."""

import argparse
import csv
import gzip
import hashlib
from collections import Counter, defaultdict
from itertools import combinations
import json
import math
from pathlib import Path
import statistics as st

HERE = Path(__file__).resolve().parent
RAW = HERE / "raw"
RESULTS = HERE / "results"
RUNTIMES = ("litesvm", "surfpool", "native-agave")


def read(name):
    with gzip.open(RAW / (name + ".gz"), "rt") as f:
        return [json.loads(l) for l in f] if name.endswith(".jsonl") else json.load(f)


def capture(local):
    RAW.mkdir(exist_ok=True)

    def pack(name, data):
        (RAW / (name + ".gz")).write_bytes(gzip.compress(data, mtime=0))

    for f in ("dev", "heldout", "matched"):
        pack(
            f + ".jsonl",
            gzip.decompress((local / "r024" / (f + ".jsonl.gz")).read_bytes()),
        )
    for suite, dirname, rts in [
        ("timed", "r024", RUNTIMES),
        ("sdk", "r024-sdk", RUNTIMES),
        ("refine", "r024-refine", RUNTIMES),
        ("density", "r024-density-final", RUNTIMES),
        ("waves", "r024-waves", ["native-agave"]),
        ("failure", "r024-fault", ["litesvm", "native-agave"]),
    ]:
        for rt in rts:
            for f in ["attempts.jsonl", "setup.json"] + (
                [] if rt == "litesvm" else ["finalized.json"]
            ):
                pack(f"{suite}-{rt}-{f}", (local / dirname / rt / f).read_bytes())
    rt = local / "r024/release-native/fills/native"
    summary = json.loads((rt / "fill-scheduler-locks.json").read_text())
    obs = []
    for group in summary:
        rows = json.loads((rt / (group["filename"] + ".json")).read_text())["rows"]
        for r in rows:
            obs.append(dict(case=group["kind"], **r))
    sigs = {r["signature"] for r in obs}
    fees = {}
    for f in rt.glob("transaction-*.json"):
        d = json.loads(f.read_text())
        sig = d["transaction"]["signatures"][0]
        if sig in sigs:
            assert d["meta"]["err"] is None and d["version"] == 1
            fees[sig] = d["meta"]["fee"]
    assert sigs == set(fees) and len(sigs) == 24
    pack(
        "release.json",
        json.dumps(
            dict(groups=summary, observations=obs, fees=fees), separators=(",", ":")
        ).encode(),
    )
    sigs = {r["signature"] for r in read("waves-native-agave-attempts.jsonl")}
    trace = [
        l.split()
        for l in (local / "r024-waves/scheduler.trace").read_text().splitlines()
        if len(l.split()) == 5 and l.split()[3] in sigs
    ]
    pack("wave-trace.json", json.dumps(trace, separators=(",", ":")).encode())


def quant(xs, p):
    a = sorted(x for x in xs if x is not None)
    return (
        None if not a else (st.median(a) if p == 0.5 else a[math.ceil(p * len(a)) - 1])
    )


def summary(xs):
    v = [x for x in xs if x is not None]
    return dict(
        n=len(v),
        median=quant(v, 0.5),
        p95=quant(v, 0.95),
        p99=quant(v, 0.99),
        max=max(v, default=None),
    )


def verify_bank(suite, rt):
    prefix = f"{suite}-{rt}-"
    a = read(prefix + "attempts.jsonl")
    initial = read(prefix + "setup.json")
    assert (
        len(a)
        == {
            "timed": 657,
            "sdk": 372,
            "refine": 62,
            "density": 132,
            "waves": 96,
            "failure": 6,
        }[suite]
    )
    all_rows = a + initial
    sigs = {r["signature"] for r in all_rows}
    assert len(sigs) == len(all_rows)
    assert all(r["version"] == 1 for r in all_rows)
    assert len({r["source"] for r in a}) == 1
    if rt != "litesvm":
        receipts = read(prefix + "finalized.json")
        assert set(receipts["receipts"]) == sigs and receipts["count"] == len(sigs)
    return a, dict(
        actions=len(a),
        setup=len(initial),
        setup_errors=sum(bool(r["err"]) for r in initial),
        source=a[0]["source"],
        finalized=len(sigs) if rt != "litesvm" else None,
    )


def runtime():
    results = {}
    profiles = {}
    for rt in RUNTIMES:
        actions, header = verify_bank("timed", rt)
        sdk_actions, sdk_header = verify_bank("sdk", rt)
        actions.extend(sdk_actions)
        results[rt] = dict(header, sdk_bank=sdk_header)
        profiles[rt] = {}
        for r in actions:
            if r["negative"]:
                assert r["err"] and r["negative"] in ("alias", "work", "limit")
            if r["err"] and not r["negative"]:
                assert "exceed" in (str(r["err"]) + " ".join(r["diagnostic"])).lower()
            assert len(r["writable"]) == 1
        group = defaultdict(dict)
        for r in actions:
            if 0 <= r["rep"] < 30 and not r["negative"]:
                g = group[r["profile"]["name"]].setdefault(r["rep"], {})
                assert r["stage"] not in g
                g[r["stage"]] = r
        assert len(group) == 11
        for profile, reps in group.items():
            assert len(reps) == 30 and all(set(x) == {0, 1, 2} for x in reps.values())
            vals = list(reps.values())
            for x in vals:
                if all(not v["err"] for v in x.values()):
                    assert (
                        x[1]["words"][:7] == x[2]["words"][:7]
                        and x[0]["words"][:2] == x[2]["words"][:2]
                    )
                    assert x[2]["words"][9:] in x[2]["vectors"]
            successes = [x for x in vals if all(not v["err"] for v in x.values())]
            all_plans = [x[2] for x in vals]
            profiles[rt][profile] = dict(
                matched=len(successes),
                attempts=len(reps),
                quote=summary(x[0]["cu"] for x in vals),
                admission_increment=summary(x[1]["cu"] - x[0]["cu"] for x in successes),
                winner_increment=summary(x[2]["cu"] - x[1]["cu"] for x in successes),
                complete_plan=summary(x[2]["cu"] for x in successes),
                failed_CU=summary(r["cu"] for r in all_plans if r["err"]),
                bytes=summary(r["wireBytes"] for r in all_plans),
                accounts=summary(
                    len(r["writable"]) + len(r["readonly"]) for r in all_plans
                ),
                loaded=summary(r["loaded"] for r in all_plans),
                inner=summary(r["inner"] for r in all_plans),
                latency_ms=summary(r["latencyMs"] for r in all_plans),
                fee=summary(r["fee"] for r in all_plans),
                executed_legs=dict(Counter(x[2]["words"][8] for x in successes)),
                maker_hits=summary(x[2]["words"][3] for x in successes),
            )
        results[rt]["rows_sensitivity"] = {
            r["profile"]["rows"]: r["cu"]
            for r in actions
            if r["profile"]["name"].startswith("rows")
        }
    faults = {}
    for rt in ("litesvm", "native-agave"):
        r, h = verify_bank("failure", rt)
        faults[rt] = dict(
            bank=h,
            rows=[
                dict(
                    family=x["family"],
                    epoch=x["epoch"],
                    cu=x["cu"],
                    failed=bool(x["err"]),
                )
                for x in r
            ],
        )
        assert [bool(x["err"]) for x in r] == [False, False, False, False, True, True]
    return dict(banks=results, profiles=profiles, producer=faults)


def density(rt):
    rows, header = verify_bank("density", rt)
    profiles = {}
    for name in sorted({r["profile"]["name"] for r in rows}):
        measured = [r for r in rows if r["rep"] >= 0 and r["profile"]["name"] == name]
        assert len(measured) == 30 and all(
            not r["err"] and len(r["writable"]) == 1 for r in measured
        )
        reps = {
            i: {r["stage"]: r for r in measured if r["rep"] == i} for i in range(10)
        }
        assert all(
            set(v) == {0, 1, 2} and v[2]["words"][9:] in v[2]["vectors"]
            for v in reps.values()
        )
        profiles[name] = dict(
            quote=summary(v[0]["cu"] for v in reps.values()),
            admission_increment=summary(v[1]["cu"] - v[0]["cu"] for v in reps.values()),
            winner_increment=summary(v[2]["cu"] - v[1]["cu"] for v in reps.values()),
            complete_plan=summary(v[2]["cu"] for v in reps.values()),
            actual_points=summary(v[2]["words"][0] for v in reps.values()),
            vectors=summary(v[2]["words"][1] for v in reps.values()),
            bytes=summary(v[2]["wireBytes"] for v in reps.values()),
        )
    return dict(bank=header, profiles=profiles)


def refinement(rt):
    rows, header = verify_bank("refine", rt)
    changes = []
    counts = {}
    for op in (16, 17):
        data = [r for r in rows if r["opcode"] == op and r["rep"] >= 0]
        assert len(data) == 30 and all(not r["err"] for r in data)
        for r in data:
            assert r["words"][9:] in r["menu"] and r["words"][1] == len(r["menu"])
            assert len(r["writable"]) == 1
        counts[op] = {
            name: summary(r[name] for r in data)
            for name in ("cu", "wireBytes", "loaded", "latencyMs")
        }
    for rep in range(30):
        a, b = sorted([r for r in rows if r["rep"] == rep], key=lambda r: r["opcode"])
        assert a["seed"] == b["seed"] and (a["buy"], a["anchor"]) == (
            b["buy"],
            b["anchor"],
        )
        gain = (a["words"][7] - b["words"][7]) * (1 if a["buy"] else -1)
        assert gain >= 0
        changes.append(gain)
    return dict(
        bank=header,
        by_opcode=counts,
        improved=sum(g > 0 for g in changes),
        gain_atoms=dict(Counter(changes)),
    )


def scheduler():
    rows, head = verify_bank("waves", "native-agave")
    trace = read("wave-trace.json")
    by_sig = defaultdict(list)
    for _, event, _, sig, worker in trace:
        by_sig[sig].append((event, worker))
    out = []
    for rep in range(3):
        for n in (3, 8):
            for shared in (False, True):
                wave = [
                    r
                    for r in rows
                    if (r["rep"], r["n"], r["extraLocks"]) == (rep, n, shared)
                ]
                assert len(wave) == 8 and all(not r["err"] for r in wave)
                collisions = 0
                for a, b in combinations(wave, 2):
                    if set(a["writable"]) & (
                        set(b["readonly"]) | set(b["writable"])
                    ) or set(b["writable"]) & set(a["readonly"]):
                        collisions += 1
                assigned = []
                for r in wave:
                    workers = [
                        w for event, w in by_sig[r["signature"]] if event == "assigned"
                    ]
                    assert workers
                    assigned += workers
                out.append(
                    dict(
                        rep=rep,
                        width=n,
                        proxy=shared,
                        conflicts=collisions,
                        workers=len(set(assigned)),
                        assignments=len(assigned),
                        confirmed_per_s=8000 / wave[0]["elapsedMs"],
                        latency_ms=summary(r["latencyMs"] for r in wave),
                        bytes=wave[0]["wireBytes"],
                        writable=len(wave[0]["writable"]),
                        total=len(wave[0]["readonly"]) + len(wave[0]["writable"]),
                    )
                )
    release = read("release.json")
    for g in release["groups"]:
        r = [v for v in release["observations"] if v["case"] == g["kind"]]
        assert len(r) == g["successful"] == 8
        g["cu_distribution"] = summary(i["cu"] for i in r)
    return dict(release=release["groups"], research_bank=head, waves=out)


def ratio(a, b):
    return round(100 * a / b, 4) if b else None


def economic(r, left, right, den=None):
    if r[left] is None or r[right] is None:
        return None
    diff = (r[left] - r[right]) * (1 if r["buy"] else -1)
    assert diff >= 0
    return 10000 * diff / r[den or right]


def quality(rows):
    offered = len(rows)
    g4 = sum(r["global4"] is not None for r in rows)
    gk = sum(r["globalK"] is not None for r in rows)
    signed = sum(r["signed"] is not None for r in rows)
    land = [r for r in rows if r["got"] is not None]
    regrets = [economic(r, "got", "signed") for r in land]
    overall = [economic(r, "got", "global4") for r in land]
    drifts = [
        (r["got"] - r["preview"]) * (1 if r["buy"] else -1) * 10000 / r["preview"]
        for r in land
        if r["preview"] is not None
    ]
    reasons = Counter()
    for r in rows:
        reasons.update(r["reasons"])
    return dict(
        offered=offered,
        global4=g4,
        globalK=gk,
        signed=signed,
        landed=len(land),
        leg_miss=g4 - gk,
        shortlist_miss=gk - signed,
        allocation_miss=signed - len(land),
        signed_completion_pct=ratio(len(land), signed),
        global_completion_pct=ratio(len(land), g4),
        signed_p95_bps=quant(regrets, 0.95),
        signed_max_bps=max(regrets, default=None),
        signed_joint_5bps_pct=ratio(sum(x <= 5 for x in regrets), signed),
        global_p95_bps=quant(overall, 0.95),
        global_joint_5bps_pct=ratio(sum(x <= 5 for x in overall), g4),
        signed_joint_5bps=sum(x <= 5 for x in regrets),
        global_joint_5bps=sum(x <= 5 for x in overall),
        leg_cost_bps=quant(
            [economic(r, "globalK", "global4", "global4") for r in land], 0.5
        ),
        shortlist_cost_bps=quant(
            [economic(r, "signed", "globalK", "global4") for r in land], 0.5
        ),
        menu_cost_bps=quant(
            [economic(r, "got", "signed", "global4") for r in land], 0.5
        ),
        mean_points=st.mean(r["quoted"] for r in rows),
        mean_maker_checks=st.mean(r["maker_checks"] for r in rows),
        mean_trader_checks=st.mean(r["trader_checks"] for r in rows),
        preview_land_adverse_p95_bps=quant(drifts, 0.95),
        preview_land_improvements=sum(x < 0 for x in drifts),
        preview_land_deteriorations=sum(x > 0 for x in drifts),
    )


def pareto(rows, objectives):
    def dominates(a, b):
        x, y = [tuple(v[k] * d for k, d in objectives) for v in (a, b)]
        return all(i <= j for i, j in zip(x, y)) and x != y

    return [b for b in rows if not any(dominates(a, b) for a in rows)]


def host():
    dev = read("dev.jsonl")
    assert len({r["seed"] for r in dev}) == 16
    obs = read("heldout.jsonl") + read("matched.jsonl")
    assert len({r["seed"] for r in obs}) == 120 and not {r["seed"] for r in obs} & {
        r["seed"] for r in dev
    }
    groups = defaultdict(list)
    for r in obs:
        if r["got"] is not None:
            assert (
                sum(z for i, z in r["route"]) == r["Q"] and len(r["route"]) <= r["legs"]
            )
            loss = economic(r, "got", "global4")
            parts = sum(
                economic(r, a, b, "global4")
                for a, b in (
                    ("got", "signed"),
                    ("signed", "globalK"),
                    ("globalK", "global4"),
                )
            )
            assert math.isclose(loss, parts, abs_tol=1e-9)
        p = r["points"] if r["algorithm"] not in ("exact", "convex") else "all"
        for cohort in ("all", "N>=8") if r["N"] >= 8 else ("all",):
            groups[
                cohort, r["shortlist"], r["width"], r["legs"], r["algorithm"], p
            ].append(r)
    metrics = []
    for key, v in groups.items():
        cohort, source, w, k, algorithm, p = key
        metrics.append(
            dict(
                cohort=cohort,
                shortlist=source,
                width=w,
                legs=k,
                algorithm=algorithm,
                points=p,
                **quality(v),
            )
        )
    subset = [
        r
        for r in metrics
        if r["cohort"] == "N>=8" and r["offered"] == 104 and r["algorithm"] != "convex"
    ]
    front = pareto(
        subset,
        [
            ("global_completion_pct", -1),
            ("global_joint_5bps_pct", -1),
            ("mean_points", 1),
        ],
    )
    return metrics, front


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--capture", type=Path)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    if args.capture:
        capture(args.capture)
    results = runtime()
    results["scheduler"] = scheduler()
    results["density"] = {rt: density(rt) for rt in RUNTIMES}
    results["refinement"] = {rt: refinement(rt) for rt in RUNTIMES}
    metrics, front = host()
    fp = RESULTS / "host.csv"
    import io

    buf = io.StringIO(newline="")
    writer = csv.DictWriter(buf, fieldnames=list(metrics[0]), lineterminator="\n")
    writer.writeheader()
    writer.writerows(metrics)
    results["host_frontier"] = front
    # Compare matched static recipe configurations on the same holdout cohort and native measurement conditions.
    linked = []
    for name, v in results["profiles"]["native-agave"].items():
        w, k = map(int, name.split("-")[0].split("x"))
        algorithm = "sdk" if name.endswith("-sdk") else "rotating"
        r = next(
            x
            for x in metrics
            if x["cohort"] == "N>=8"
            and x["shortlist"] == "discovered"
            and x["algorithm"] == algorithm
            and x["points"] == 8
            and (x["width"], x["legs"]) == (w, k)
        )
        linked.append(
            dict(profile=name, median_planning_cu=v["complete_plan"]["median"], **r)
        )
    results["timed_frontier"] = pareto(
        linked,
        [
            ("global_completion_pct", -1),
            ("global_joint_5bps_pct", -1),
            ("median_planning_cu", 1),
        ],
    )
    results["timed_candidates"] = linked
    results["raw_sha256"] = {
        f.name: hashlib.sha256(f.read_bytes()).hexdigest()
        for f in sorted(RAW.glob("*.gz"))
    }
    output = json.dumps(results, indent=2, sort_keys=True) + "\n"
    if args.write:
        fp.write_bytes(buf.getvalue().encode())
        (RESULTS / "benchmark.json").write_text(output)
    else:
        assert (
            fp.read_bytes() == buf.getvalue().encode()
            and (RESULTS / "benchmark.json").read_text() == output
        )
    print(
        "Verified public bank records, host comparisons, additive regret and both Pareto frontiers."
    )


if __name__ == "__main__":
    main()
