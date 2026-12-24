"""Check deterministic financial outputs and cost against independent fresh local ledgers."""

from collections import Counter, defaultdict
from pathlib import Path
import json
import sys
from extract import extract, VALIDATOR, ELF, hx
from audit import check
from reference import HERE


def compare(base):
    assert [line.split()[0] for line in (base / "pins").read_text().splitlines()] == [
        VALIDATOR,
        ELF,
    ]
    assert hx((base / "loaded.so").read_bytes()) == ELF
    schedule = defaultdict(Counter)
    for line in (base / "scheduler.trace").read_text().splitlines():
        _, event, _, sig, _ = line.split()
        schedule[sig][event] += 1
    observations = json.loads((HERE / "evidence/native.json").read_text())["cases"]
    out = []
    for n in (500, 10000):
        original = next(
            a for a in observations if a["n"] == a["varied"] == n and not a["activity"]
        )
        fresh = extract(base / f"{n}-{n}-native.json", schedule)
        assert original["message_hash"] != fresh["message_hash"]
        assert check(original) == check(fresh)
        # Page order can affect which operation executes the last-page branch.
        # Match stage totals and report every change in a stage maximum.
        peaks = {}
        for name, a in original["groups"].items():
            b = fresh["groups"][name]
            assert a[:2] == b[:2] and a[3:5] == b[3:5]
            if a[2] != b[2]:
                peaks[name] = [a[2], b[2]]
        assert original["digests"] == fresh["digests"]
        assert [s["values"] for s in original["stages"]] == [
            s["values"] for s in fresh["stages"]
        ]
        out.append(
            dict(
                size=n,
                changed_stage_peaks=peaks,
                transactions=fresh["tx"],
                digests=fresh["digests"],
                seals=[s["signature"] for s in fresh["stages"]],
                message_hash=fresh["message_hash"],
                cu=sum(g[1] for g in fresh["groups"].values()),
            )
        )
    return out


if __name__ == "__main__":
    print(json.dumps(compare(Path(sys.argv[1])), indent=2))
