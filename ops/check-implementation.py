"""Summarize independent private-bank gates. Never import raw transactions into documentation."""
import argparse
from collections import Counter
from datetime import datetime, timezone
from hashlib import sha256
import json
from pathlib import Path
import subprocess


def get(path):
    return json.loads(path.read_text())


def check(condition, detail):
    if not condition:
        raise ValueError(detail)


def application(path):
    signatures = set()
    success = 0
    for name in ("", "risk-inputs", "reserves", "fills", "durable-orders", "funding"):
        directory = path / name
        stats = get(directory / ("summary.json" if name else "custody.json"))["stats"]
        expected = {f"transaction-{i}.json" for i in range(len(stats))}
        check(expected and {p.name for p in directory.glob("transaction-*.json")} == expected,
              f"{name or 'custody'} receipt manifest")
        if name:
            check(get(directory / "replay.json"), name + " projection")
        for i, entry in enumerate(stats):
            receipt = get(directory / f"transaction-{i}.json")
            sig = receipt["transaction"]["signatures"][0]
            check(sig and sig == entry["signature"] and receipt["meta"]["err"] == entry["error"],
                  f"{name or 'custody'} receipt {i} disagrees with summary")
            check(sig not in signatures and entry["version"] == receipt["version"] == 1,
                  "duplicate or non-v1 receipt")
            signatures.add(sig)
            success += int(receipt["meta"]["err"] is None)
    keeper = get(path / "funding/keeper-restart.json")
    check(keeper["originals"] == keeper["events"] == 1 and int(keeper["to"]) == int(keeper["from"])+1,
          "funding original")
    svm = get(path / "funding/svm.json")
    hourly = get(path / "funding/hourly.json")
    check(len(svm["marketObservations"]) == 10 and len(hourly["outcomes"]) == 2, "funding forks")
    return dict(receipts=len(signatures), successes=success, rejected=len(signatures)-success,
                keeper_events=keeper["events"], svm_checks=len(svm["checks"]),
                hourly_accepts=hourly["accepted"], hourly_refusals=hourly["refused"])


WAVES = (("explicit-one-lane", 1), ("explicit-three-lanes", 1), ("jit-three-candidates", 0),
         ("menu-8", 2), ("menu-16", 2))


def verify_waves(path, series, fills):
    check(len(series) == len(WAVES), "incomplete comparison")
    seen = set()
    for wave, (name, policy) in zip(series, WAVES):
        sigs = wave["signatures"]
        check(wave["workload"] == name and wave["matched"]["offered"] == wave["samples"] == len(sigs) == 8
              and wave["matched"]["missed"] == 0, "incomplete comparison")
        rows = get(path / "fills/native" / (name + ".json"))["rows"]
        check(sigs == [row["signature"] for row in rows if row["action"] == "fill"], "wrong wave originals")
        for sig in sigs:
            check(sig not in seen and fills.get(sig) == policy, "missing, repeated or wrong-policy finalized fill")
            seen.add(sig)


def native(path):
    capture = get(path / "finalized-evidence.json")
    projection = get(path / "postgres-recovery.json")
    check(capture["blocks"] == projection["blocks"] and projection["passes"] == 2, "native replay")
    rows = projection["journal"]
    for kind, key in [("fill", "fills"), ("fold", "folds")]:
        check(sum(r["count"] for r in rows if r["kind"] == kind) == capture[key], key)
    check(sum(r["count"] for r in rows if r["policy"] == "2") == capture["menus"], "menu count")
    series = get(path / "locks.json")
    helper = Path(__file__).resolve().with_name("implementation-journal.ts")
    fills = json.loads(subprocess.check_output(
        ["node", "--import", "tsx", helper, path.resolve()], cwd=helper.parent.parent))
    check(Counter(fills.values()) == Counter({int(r["policy"]): r["count"] for r in rows if r["kind"] == "fill"}),
          "native policy totals")
    verify_waves(path, series, fills)
    return dict(elf=sha256((path / "clearing.so").read_bytes()).hexdigest(),
                fills=capture["fills"], menus=capture["menus"], blocks=capture["blocks"],
                independent=[s["independent"] for s in series])


def endurance(path, rehearsal):
    root = path / "endurance"
    check((root / "result.json").is_file(), "incomplete endurance run, use --inspect-interrupted for diagnostics")
    result = get(root / "result.json")
    n = result["minutes"]
    check(1 <= n <= 1440 and (n == 1440 or rehearsal), "24 hours required")
    check(result["completed24h"] == (n == 1440) and result["elapsed"] >= n*60_000
          and result["wallEnd"]-result["wallStart"] >= n*60_000, "elapsed time")
    check(result["cycles"] == n+1 and result["finalizedMovements"] == 2*(n+1), "cycle totals")
    progress = verify_movements(path, result)
    check(len(progress) == n + 1, "missing interval")
    return {k: result[k] for k in ("completed24h", "elf", "minutes", "cycles", "finalizedMovements", "p95", "maximum")}


def verify_timing(progress, result):
    # 'at' is written after database verification. Compare cycle starts to the
    # original schedule so slow cycles and cumulative drift cannot hide a gap.
    origin = result["wallStart"] if result else None
    previous_start = previous_end = None
    for i, point in enumerate(progress):
        stamp = datetime.strptime(point["at"], "%Y-%m-%dT%H:%M:%S.%fZ").replace(tzinfo=timezone.utc)
        end = round(stamp.timestamp() * 1000)
        duration = point["ms"]
        check(point["free"] >= 2**31 and 0 <= point["skew"] < 30_000 and 0 <= duration < 60_000, "cadence")
        start = end - duration
        if origin is None:
            origin = start  # Interrupted runs lack a result and can only establish relative cadence.
        if result:
            check(origin - 1 <= start <= end <= result["wallEnd"], "checkpoint outside run")
        if previous_end is not None:
            check(end > previous_end and start >= previous_end - 1, "overlapping checkpoints")
            check(abs(start - previous_start - 60_000) < 30_000, "checkpoint spacing")
        check(abs(start - origin - i*60_000) < 30_000, "checkpoint off schedule")
        previous_start, previous_end = start, end


def verify_movements(path, result=None):
    root = path / "endurance"
    progress = [json.loads(s) for s in (root / "progress.jsonl").read_text().splitlines()]
    check(1 <= len(progress) <= 1441 and [x["tick"] for x in progress] == list(range(len(progress))),
          "missing interval")
    verify_timing(progress, result)
    ids = get(path / "custody.json")["identities"]
    seen = set()
    last = -1
    for i, point in enumerate(progress):
        for side in (0, 1):
            batch = root / f"minute-{i}"
            index = side + int(i == 0)
            receipt = get(batch / f"transaction-{index}.json")
            meta, tx = receipt["meta"], receipt["transaction"]
            sig = tx["signatures"][0]
            check(sig == get(batch / f"wire-{index}.json")["signature"], "signed original")
            check(meta["err"] is None and sig not in seen and receipt["slot"] >= last, "original")
            last = receipt["slot"]
            seen.add(sig)
            balances = []
            for key in ("preTokenBalances", "postTokenBalances"):
                balances.append({tx["message"]["accountKeys"][r["accountIndex"]]:
                                 int(r["uiTokenAmount"]["amount"]) for r in meta[key]})
            delta = (1 + i % 7) * (1 - 2*side)
            for account, change in [("wallet", -delta), ("vault", delta)]:
                addr = ids[account]
                check(balances[1][addr]-balances[0][addr] == change, "unexpected SPL movement")
        check(last == point["lastSlot"], "slot checkpoint")
    return progress


def interrupted(path):
    """Read completed pairs only. Never infer finality for an in-flight transaction."""
    check(not (path / "endurance/result.json").exists(), "use the full verifier for completed runs")
    progress = verify_movements(path)
    times = sorted(x["ms"] for x in progress)
    return dict(qualified=False, cycles=len(times), lastTick=progress[-1]["tick"],
                finalizedMovements=2*len(times), p95Ms=times[(95*len(times)-1)//100],
                maximumMs=times[-1], elf=sha256((path / "clearing.so").read_bytes()).hexdigest())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inspect-interrupted", type=Path, help="report completed custody pairs only, no qualification")
    for name in ("application", "native", "endurance"):
        parser.add_argument("--"+name, type=Path)
    parser.add_argument("--rehearsal", action="store_true", help="allow a shorter duration, always label it")
    args = parser.parse_args()
    paths = (args.application, args.native, args.endurance)
    if args.inspect_interrupted:
        if any(paths) or args.rehearsal:
            parser.error("--inspect-interrupted must be used alone")
        print(json.dumps(interrupted(args.inspect_interrupted), indent=2))
    else:
        if not all(paths):
            parser.error("--application, --native and --endurance are required for verification")
        print(json.dumps(dict(application=application(args.application), native=native(args.native),
                              endurance=endurance(args.endurance, args.rehearsal)), indent=2))
