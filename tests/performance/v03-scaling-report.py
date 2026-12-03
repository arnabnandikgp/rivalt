"""Collect bounded v0.3 metrics from completed local runs, or render the checked-in summary."""
import argparse
import csv
import json
from hashlib import sha256
import re
from pathlib import Path


def read(path):
    return json.loads(path.read_text())


def envelope(directory, index, check):
    tx = read(directory / f"transaction-{index}.json")
    assert tx["transaction"]["signatures"][0] == check["signature"]
    assert tx["meta"]["err"] == check["error"]
    sim = read(directory / f"simulation-{index}.json")["value"]
    msg = tx["transaction"]["message"]
    header = msg["header"]
    writes = (len(msg["accountKeys"]) - header["numReadonlySignedAccounts"]
              - header["numReadonlyUnsignedAccounts"]
              + len(tx["meta"].get("loadedAddresses", {}).get("writable", [])))
    return dict(label=check["label"], cu=check["computeUnits"], bytes=check["bytes"],
                accounts=check["loadedAccounts"], writable=writes,
                loaded=sim["loadedAccountsDataSize"], error=check["error"])


def table(records):
    columns = list(records[0])
    if any(set(record) != set(columns) for record in records):
        raise ValueError("Inconsistent fields in measurement series")
    return {"columns": columns, "rows": [[record[key] for key in columns] for record in records]}


def records(series):
    if isinstance(series, list):
        return series
    return [dict(zip(series["columns"], row, strict=True)) for row in series["rows"]]


def compact(data):
    for key in ("mixed", "packedCopies", "pages", "fills"):
        data[key] = table(data[key])
    data["orders"]["samples"] = table(data["orders"]["samples"])
    return data


def collect(args):
    root, orders = args.raw, args.orders
    if not re.fullmatch("[0-9a-f]{40}", args.clearing_revision) or not args.host.strip():
        raise ValueError("Supply the measured host and full source revision")
    hashes = set()
    for run in (args.financial, args.funding, args.packing, args.orders, args.drift, args.mixed):
        digest = sha256((run / "clearing.so").read_bytes()).hexdigest()
        hashes.add(digest)
        manifest = run / "artifacts.sha256"
        if manifest.exists() and not any(line.split()[0] == digest for line in manifest.read_text().splitlines()):
            raise ValueError(f"{run}: dumped clearing program differs from artifact manifest")
    if len(hashes) != 1:
        raise ValueError("Schema-6 runs do not share the same clearing binary")
    def source(name):
        return read(root / name)
    fills = read(args.financial / "fills/native/fill-scheduler-locks.json")
    assert len(fills) == 12 and sum(w["concurrentListings"] for w in fills) == 1
    for wave in fills:
        wave["sharedWritableCount"] = len(wave.pop("shared"))
    order_dir = orders / "durable-orders"
    order_data = read(order_dir / "summary.json")
    fanout = [envelope(order_dir, i, c) for i, c in enumerate(order_data["stats"])
              if any(s in c["label"] for s in ("fan-out placement", "fan-out direct cancel", "seventeenth"))]
    assert len(fanout) == 33 and sum(r["error"] is not None for r in fanout) == 1
    reversals = [envelope(orders / "fills", i, c) for i, c in enumerate(read(orders / "fills/summary.json")["stats"])
                 if "two-maker reversal" in c["label"] and not c["error"]]
    assert len(reversals) == 1
    raw_population = source("p11-funding-bound-20261202/funding/population-10000.json")
    queue = list(csv.reader((root / "p12-measurements/cohort-scaling.csv").read_text().splitlines()))
    assert len(queue) == 24
    drift_dir = args.drift / "fills"
    drift = read(drift_dir / "summary.json")
    drift_rows = {name: next(envelope(drift_dir, i, c) for i, c in enumerate(drift["stats"])
                             if c["signature"] == drift[name]) for name in ("missing", "filled", "reversal", "closed")}
    quality = [dict((key, int(value)) for key, value in re.findall(r"(\w+)=(\d+)", line))
               for line in (root / "p12-measurements/route-quality.log").read_text().splitlines()
               if line.startswith("L17 width=")]
    assert [r["width"] for r in quality] == [2, 3] and sum(r["cases"] for r in quality) == 768
    mixed = read(args.mixed / "fills/mixed/scheduler.json")
    assert len(mixed) == 6
    for i, row in enumerate(mixed):
        assert row["round"] == i and row["success"] == 13 and row["refused"] == int(i > 0)
        assert row["remainingQueue"] == 0 and len(row["healthSurpluses"]) == 8
        assert all(int(surplus) > 0 for surplus in row["healthSurpluses"])
    return {
        "mixed": mixed,
        "routeQuality": quality,
        "pageDrift": {"transactions": drift_rows, "stale": drift["stale"], "simulationPage": drift["simulatedPage"],
                      "landingPage": drift["actualPage"], "maintenance": read(drift_dir / "active-maintenance.json"),
                      "replay": read(drift_dir / "tick-replay.json")},
        "settlementContention": {"schema": 2, "payments": source("p06-agave-payments-20261202T090400Z/fills/native-settlement/scheduler.json"),
                                 "defaultGate": source("p06-agave-gate-20261202T090030Z/fills/native-settlement/scheduler.json")},
        "clearingRevision": args.clearing_revision,
        "clearingSha256": hashes.pop(),
        "validator": (args.financial / "validator-version.txt").read_text().strip(),
        "host": args.host,
        "traders": source("p12-cluster-bank-20261202/fills/cluster-results.json")["resources"],
        "fundingPopulation": raw_population["measured"],
        "markets": source("p11-funding-bound-20261202/funding/market-count.json"),
        "cross": source("p12-measurements/cross-width.json"),
        "discovery": source("p12-measurements/cross-candidates.json"),
        "pages": source("p11-schema6-native-pages/page-scheduler-locks.json"),
        "fills": fills,
        "packedCopies": read(args.packing / "packing.json"),
        "nativeFunding": read(args.funding / "funding-native.json")["report"],
        "logicalFunding": source("p11-qualifications-20261202/funding-schedule.json"),
        "orders": {"bytes": order_data["orderBytes"], "rent": order_data["orderRent"], "samples": fanout},
        "reversal": reversals[0],
        "cohorts": source("p11-cumulative-20261202/cohort-population/summary.json")["results"],
        "cohortHost": [[row[0], *map(int, row[1:])] for row in queue],
    }


def render(data, destination):
    import matplotlib.pyplot as plt
    fig, axes = plt.subplots(2, 2, figsize=(10.8, 7.2), layout="constrained")
    blue, red = "#165897", "#a74222"
    def curve(ax, xs, ys, **kw):
        ax.plot(xs, ys, marker="o", linewidth=2, **kw)
    ax = axes[0, 0]
    curve(ax, [r["openTraders"] for r in data["traders"]],
          [r["open"]["cu"]/1000 for r in data["traders"]], color=blue, label="Open one lot")
    curve(ax, [1 + r["additionalMarkets"] for r in data["markets"]],
          [r["withdrawal"]["cu"]/1000 for r in data["markets"]], color=red, label="Withdraw one atom")
    ax.set(xscale="log", ylim=(0, 165), title="Fixed instructions as the bank grows",
           xlabel="Open traders or 1 + additional listings", ylabel="Compute units (thousands)")
    ax.legend(frameon=False)
    ax = axes[0,1]
    xs = [r["legs"] for r in data["cross"]["measures"]]
    curve(ax, xs, [r["cu"]/1000 for r in data["cross"]["measures"]], color=blue)
    ax.set(xticks=xs, ylim=(0,400), title="Starting a cross liquidation session",
           xlabel="Active portfolio legs", ylabel="Compute units (thousands)")
    ax = axes[1,0]
    waves = [w for w in records(data["pages"]) if w["distribution"] == "striped"]
    curve(ax,[w["shards"] for w in waves],[w["intersectingWritablePairs"] for w in waves],color=blue)
    ax.set(xticks=[1,4,8,16,32],title="32 concurrent page preparations",
           xlabel="Risk-directory shards", ylabel="Pairs sharing a writable account")
    ax = axes[1,1]
    kinds = ["explicit-one-lane","explicit-three-lanes","jit-three-candidates"]
    for i, kind in enumerate(kinds):
        values=[w["confirmedPerSecond"] for w in records(data["fills"]) if w["kind"]==kind and not w["warmup"]]
        assert len(values)==3
        ax.vlines(i,min(values),max(values),color=blue,linewidth=2)
        ax.scatter([i]*3,values,color=blue,s=27)
    ax.set(xticks=range(3),xticklabels=["Explicit\n1 lane","Explicit\n3 lanes","JIT\n3 candidates"],
           title="Eight concurrent signed fills",ylabel="Confirmed fills per second",xlim=(-0.5,2.5),ylim=(0,None))
    for ax in axes.flat:
        ax.grid(axis="y",alpha=.22)
        ax.spines[["top","right"]].set_visible(False)
    fig.savefig(destination,dpi=160)
    plt.close(fig)


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    cmd=parser.add_subparsers(dest="mode",required=True)
    take=cmd.add_parser("collect")
    for arg in ("raw","financial","funding","packing","orders","drift","mixed","out"):
        take.add_argument("--"+arg,type=Path,required=True)
    take.add_argument("--host", required=True)
    take.add_argument("--clearing-revision", required=True)
    chart=cmd.add_parser("render")
    chart.add_argument("summary",type=Path)
    chart.add_argument("out",type=Path)
    args=parser.parse_args()
    if args.mode=="collect":
        args.out.write_text(json.dumps(compact(collect(args)),separators=(",",":"))+"\n")
    else:
        render(read(args.summary),args.out)
