"""Summarize matched normal fills from instrumented local Agave banks."""

import argparse
from hashlib import sha256
import json
from math import ceil
from pathlib import Path
from statistics import median


def trial(path):
    workload = json.loads((path / "fills/gpr-native/result.json").read_text())
    registered = workload["registry"] is not None
    results = []
    for wave in workload["waves"]:
        group = [r for r in workload["rows"] if r["wave"] == wave["wave"]]
        assert len(group) == 2 and {r["trader"] for r in group} == {0, 1}
        assert all(r["assigned"] and r["loaded"] > 0 and r["cu"] > 0 for r in group)
        common = set(group[0]["writable"]) & set(group[1]["writable"])
        assert common and workload["registry"] not in common
        results.append(
            dict(
                wave=wave["wave"],
                route="jit" if wave["buy"] else "explicit",
                successful=len(group),
                confirmed_ms=round(wave["confirmedMs"], 2),
                successful_per_second=round(2000 / wave["confirmedMs"], 2),
                slots=len({r["slot"] for r in group}),
                shared_writable=len(common),
                scheduler_workers=len(set(w for r in group for w in r["assigned"])),
                reassignments=sum(len(r["assigned"]) - 1 for r in group),
                tx=[
                    dict(
                        trader=r["trader"],
                        bytes=r["bytes"],
                        cu=r["cu"],
                        accounts=r["accounts"],
                        writable=len(r["writable"]),
                        loaded_bytes=r["loaded"],
                        signed_to_confirmed_ms=round(r["signedToConfirmedMs"], 2),
                    )
                    for r in sorted(group, key=lambda r: r["trader"])
                ],
            )
        )
    assert len(results) == 8
    latency = sorted(
        r["signed_to_confirmed_ms"] for wave in results for r in wave["tx"]
    )
    return dict(
        registered=registered,
        elf=sha256((path / "clearing.so").read_bytes()).hexdigest(),
        validator=(path / "validator-version.txt").read_text().strip(),
        waves=results,
        successful=16,
        reassignments=sum(r["reassignments"] for r in results),
        median_burst_actions_per_sec=median(
            r["successful_per_second"] for r in results
        ),
        p95_signed_to_confirmed_ms=latency[ceil(len(latency) * 0.95) - 1],
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("release", type=Path)
    parser.add_argument("ordinary", type=Path)
    parser.add_argument("registered", type=Path)
    args = parser.parse_args()
    profiles = {name: trial(path) for name, path in vars(args).items()}
    a, b, c = profiles.values()
    assert (
        a["elf"] != b["elf"] == c["elf"]
        and not a["registered"]
        and not b["registered"]
        and c["registered"]
    )
    assert a["validator"] == b["validator"] == c["validator"]
    for triples in zip(*(p["waves"] for p in profiles.values())):
        for i in range(2):
            rows = [r["tx"][i] for r in triples]
            assert rows[0]["writable"] == rows[1]["writable"] == rows[2]["writable"]
            assert rows[2]["accounts"] == rows[1]["accounts"] + 1
    print(
        json.dumps(
            {
                "scope": "Eight two-trader bursts on each fresh bank, separate fee payers and maker lanes. Timed from barrier broadcast to both confirmations; signed latency includes simulation and barrier. No client retries. Small bursts only.",
                "profiles": profiles,
            },
            indent=2,
        )
    )
