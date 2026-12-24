"""Replay the actual parent image and compare the fresh measurements to GPR13."""

from pathlib import Path
import sys
from collections import Counter, defaultdict
import json

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "gpr13"))
from repeat import compare
from extract import extract, ELF, VALIDATOR, hx
from audit import check


def baseline(quiet, hot):
    repeats = compare(quiet)
    assert [line.split()[0] for line in (hot / "pins").read_text().splitlines()] == [
        VALIDATOR,
        ELF,
    ]
    assert hx((hot / "loaded.so").read_bytes()) == ELF
    schedule = defaultdict(Counter)
    for line in (hot / "scheduler.trace").read_text().splitlines():
        _, event, _, sig, _ = line.split()
        schedule[sig][event] += 1
    obs = extract(hot / "10000-10000-native.json", schedule)
    assert obs["digests"] == repeats[-1]["digests"]
    assert obs["groups"]["late plan"][:2] == [1000, 164540588]
    return dict(quiet=repeats, hot=obs, computed=check(obs), bank=ELF)


if __name__ == "__main__":
    print(json.dumps(baseline(*map(Path, sys.argv[1:])), indent=2))
