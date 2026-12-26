"""Local VQ capture and offline reconciliation. No deployment or admission decision."""
import argparse
from collections import Counter
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import runpy
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tests/reference"))
import venue

BANK = runpy.run_path(str(ROOT / "ops/recovery-bank.py"))
STACK = runpy.run_path(str(ROOT / "ops/check-implementation.py"))
PRIVATE = {"orders": venue.orders, "receipt": venue.receipt, "insurance": venue.insurance,
           "reverse": lambda rows: venue.insurance(rows, reverse=True), "resume": venue.resume}
APPLICATION = {"local": "local-durable-intents", "lanes": "local-durable-intents",
               "settlement": "local-durable-intents", "cross": "local-unified",
               "packed": "local-unified", "capital": "local-unified",
               "backstop": "local-durable-intents", "takeover": "local-unified",
               "adl": "local-unified", "insured": "local-unified"}


def inventory():
    source = (ROOT / "programs/clearing/src/lib.rs").read_text()
    names = re.findall(r"^    pub fn (\w+)\(", source, re.MULTILINE)
    doc = (ROOT / "docs/design/recovery.md").read_text().split("## Writer inventory")[1]
    documented = [name for row in doc.splitlines() if row.startswith("|")
                  for name in re.findall(r"`(\w+)`", row.split("|")[2])]
    venue.same(sorted(documented), sorted(names), "writer inventory")
    venue.same(len(set(names)), 88, "review the qualification inventory")
    return sorted(names)


def capture(case):
    os.environ["RIVALT_VENUE"] = "1"
    os.environ["RIVALT_FIRST_A"] = str(int(case == "reverse"))
    path = BANK["run"](ROOT / ".local/recovery.so", shadow=True,
                       cash=case == "orders", receipt=case == "receipt",
                       payments=case == "resume", resume=case == "resume",
                       insurance=case in ("insurance", "reverse"))
    print("Captured", path)


def inspect(case, directory, names):
    private = case in PRIVATE
    profile = "local-recovery" if private else APPLICATION[case]
    binary = (directory.parent if private else directory) / "clearing.so"
    if private:
        BANK["compare"](directory)
    data = json.loads(subprocess.check_output(
        ["node", "--import", "tsx", "packages/indexer/test/venue-bank.ts", str(directory),
         *([] if private else [case])], cwd=ROOT))
    venue.same(sorted(data["names"]), names, "IDL inventory")
    result = dict(profile=profile, clearing=sha256(binary.read_bytes()).hexdigest(),
                  receipts=data["signed"], committed=data["committed"], refused=data["signed"]-data["committed"],
                  receiptDigest=data["digest"], instructions=dict(sorted(data["counts"].items())))
    if private:
        trial = data["result"]
        venue.same(trial["arm"], "insurance" if case == "reverse" else case, "bank scenario")
        states = trial["states"]
        PRIVATE[case](states)
        if case in ("insurance", "reverse"):
            # Identical selected financial fields after both cash-outs. Exclude
            # block, signature and slot metadata, which must differ across banks.
            last = states[-1]
            result["terminal"] = {key: last[key] for key in
                                  ("positions", "balances", "status", "epoch", "pending")}
            result["terminal"]["pool"] = last["shard"]["poolSubatoms"]
            result["terminal"]["paid"] = last["incident"]["paidUnits"]
            result["terminal"]["draw"] = last["journal"]["drawnTotal"]
        measured = states[1:]
        result.update(frameDigest=trial["frameDigest"], frames=len(states), checkpoints=sum("check" in r for r in measured),
                      unchangedRefusals=sum(r["error"] is not None for r in measured),
                      measured=dict(sorted(Counter(op for r in measured if not r["error"] for op in r["ops"]).items())))
    elif case == "cross":
        venue.cross(data["cross"])
        result["cross"] = [{"market": e["market"], "paid": int(e["atoms"]), "cashLeft": int(e["cash"]),
                            "remainingDebtUnits": int(e["debt"])} for e in data["cross"]]
    elif case == "local":
        app = STACK["application"](directory)
        venue.same((app["receipts"] + 1, app["successes"] + 1), (data["signed"], data["committed"]), "application")
        result["funding"] = {k: v for k, v in app.items() if k not in ("receipts", "successes", "rejected")}
    return result


def aggregate(runs, names):
    venue.same(set(runs), set(PRIVATE) | set(APPLICATION), "required scenarios")
    venue.same(runs["insurance"]["terminal"], runs["reverse"]["terminal"], "payout order dependence")
    profiles = {r["profile"] for r in runs.values()}
    venue.same(len({r["clearing"] for r in runs.values()}), len(profiles), "separate profile binaries")
    for profile in profiles:
        venue.same(len({r["clearing"] for r in runs.values() if r["profile"] == profile}), 1, profile)
    venue.same(len({r["receiptDigest"] for r in runs.values()}), len(runs), "distinct banks")
    successful = {n for r in runs.values() for n, counts in r["instructions"].items() if counts[0]}
    measured = {n for r in runs.values() for n in r.get("measured", {})}
    return dict(scope="limited", columns=["committed", "rolledBack", "refused", "skipped"],
                inventory=len(names), committedNames=len(successful), measuredNames=sorted(measured),
                noCommit=sorted(set(names)-successful), runs=runs)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_subparsers(dest="mode", required=True)
    mode.add_parser("capture").add_argument("case", choices=PRIVATE)
    replay = mode.add_parser("replay")
    for name in [*PRIVATE, *APPLICATION]:
        replay.add_argument("--" + name, required=True, type=Path)
    replay.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.mode == "capture":
        capture(args.case)
    else:
        names = inventory()
        runs = {k: inspect(k, getattr(args, k).resolve(), names) for k in [*PRIVATE, *APPLICATION]}
        report = aggregate(runs, names)
        with args.out.open("x") as output:
            # Four counts per instruction on one line for readable diffs.
            body = re.sub(r"\[\s*(\d+),\s*(\d+),\s*(\d+),\s*(\d+)\s*\]",
                          r"[\1, \2, \3, \4]", json.dumps(report, indent=2))
            output.write(body + "\n")
        print("Limited coverage:", report["committedNames"], "/", report["inventory"], "committed")
        print("No successful top-level call:", ", ".join(report["noCommit"]))
