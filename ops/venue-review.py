"""Join the VQ01–02 replay, new signed banks and separate rehearsal evidence."""
import argparse
import json
from pathlib import Path
import re
import runpy

here = Path(__file__).resolve().parent
extended = runpy.run_path(str(here / "venue-extended.py"))
get, digest, check = (extended[k] for k in ("get", "digest", "check"))


def funding(path, local):
    book = get(path / "funding/hourly.json")
    for file in ["pending.json", "summary.json"]:
        check(digest(path / "funding" / file) == digest(local / "funding" / file), "funding fork source")
    coverage = [2910, 3480, 0, 0, 3480, 2879, 2880]
    expected = [dict(epoch=i, coverage=c, increment=str(int(c >= 2880 and i != 1)*10**12),
                     reason=2 if i == 1 else int(c < 2880)) for i, c in enumerate(coverage, 1)]
    check(book["outcomes"] == expected and (book["accepted"], book["refused"], book["unchanged"]) ==
          (2101, 7, 9), "hourly recovery")
    return dict(elf=digest(local / "clearing.so"), source=digest(path / "funding/pending.json"), **book)


def review(baseline, names, extra):
    runs = baseline["runs"]
    old = {name for run in runs.values() for name, row in run["instructions"].items() if row[0]}
    check(len(runs) == 15 and len(old) == 82 and sorted(set(names)-old) == baseline["noCommit"],
          "baseline inventory")
    banks = [extra[k] for k in ("shock", "steady", "moving")]
    steady, moving = banks[1:]
    check(steady["demand"] == moving["demand"] and steady["shifted"] is False
          and moving["shifted"] is True, "incomparable demand")
    check(len({r["receiptDigest"] for r in runs.values()} | {b["digest"] for b in banks}) == 18,
          "duplicate receipts")
    check(all(b["elf"] == runs["cross"]["clearing"] for b in banks) and
          extra["funding"]["elf"] == extra["rehearsal"]["elf"] == runs["local"]["clearing"],
          "mixed artifacts")
    for book in (steady, moving):
        rows = [row for wave in book["orders"].values() for row in wave]
        check(len(rows) == 40 and all(0 < best <= eligible == actual <= 625 and 0 < preview <= 625
                                     for preview, eligible, actual, best in rows), "price comparison")
        check([sum(r[2] for r in wave) for wave in book["orders"].values()] == book["allInTotals"]
              and sum(r[2] > r[3] for r in rows) == book["betterOutside"], "price totals")
        check(book["reconciled"] == 42 and book["fees"] == 42 and sum(book["makerLots"]) == 244,
              "incomplete fill book")
        check(book["restart"]["complete"]["blocks"] == book["blocks"] and
              book["restart"]["complete"]["entries"] == 43, "incomplete projection")
        waves = book["scheduling"]["waves"]
        check([w["policy"] for w in waves] == list(book["orders"]) and all(w["pairs"] == 28 for w in waves),
              "unmatched scheduling")
    successful = old.union(*(b["committedNames"] for b in banks))
    check(successful == set(names), "incomplete inventory")
    signed = sum(r["receipts"] for r in runs.values()) + sum(b["signed"] for b in banks)
    committed = sum(r["committed"] for r in runs.values()) + sum(b["committed"] for b in banks)
    return dict(banks=len(runs)+len(banks), signed=signed, committed=committed, refused=signed-committed,
                committedNames=len(successful), inventory=len(names), added=sorted(successful-old))


def collect(args):
    previous = runpy.run_path(str(here / "qualify-venue.py"))
    baseline = get(args.baseline)
    check(baseline == get(here.parent / "docs/verification/venue-qualification.json"), "baseline changed")
    names = previous["inventory"]()
    extra = dict(shock=extended["shock"](args.shock), funding=funding(args.outage, args.local),
                 rehearsal=extended["rehearsal"](args.soak))
    for key, path in (("steady", args.firm), ("moving", args.shift)):
        extra[key] = dict(**extended["firm"](path), scheduling=extended["scheduling"](path),
                          restart=extended["restart"](path))
    totals = review(baseline, names, extra)
    return dict(scope="limited", releaseQualified=False, baseline=digest(args.baseline),
                numberedInventory=totals,
                orderColumns=["simulated", "bestSigned", "actual", "bestOfThree"], **extra)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for field in ("baseline", "local", "shock", "outage", "firm", "shift", "soak"):
        parser.add_argument("--" + field, required=True, type=Path)
    report = collect(parser.parse_args())
    print(re.sub(r"\[\s*(\d+),\s*(\d+),\s*(\d+),\s*(\d+)\s*\]",
                 r"[\1, \2, \3, \4]", json.dumps(report, indent=2)))
