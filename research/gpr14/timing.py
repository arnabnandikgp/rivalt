"""Confirmed RPC waiting by burst, slot distance and compute through native milestones."""

from pathlib import Path
import json
import sys


def trial(base, tag, suffix="native"):
    records = json.loads((base / f"{tag}-{suffix}.json").read_text())["records"]
    waits = slots = cost = 0
    origin = None
    result = {}
    for line in (base / f"{tag}.log").read_text().splitlines():
        if line.startswith("finalized"):
            break
        name, total, ms = line.rsplit(" ", 2)
        take = int(total)
        rows = records[:take]
        records = records[take:]
        assert len(rows) == take and all(
            r["label"] == name and r["ms"] == int(ms) for r in rows
        )
        if name == "snapshot" and origin is None:
            origin = rows[0]["slot"]
        if origin is None:
            continue
        waits += int(ms)
        cost += sum(r["cu"] for r in rows)
        slots = max(slots, max(r["slot"] for r in rows) - origin)
        if name in ("seal 1", "seal 2", "normalize 1", "normalize 2", "touch buy"):
            result[name] = dict(slot_distance=slots, confirmed_wait_ms=waits, cu=cost)
    assert not records
    return result


def run(paths):
    quiet, active, overlap, hot, early, fused, route = paths
    tag = "10000-10000"
    return {
        **{
            k: trial(v, tag)
            for k, v in zip(
                ["prior", "prior_active", "overlap", "active", "early", "fused"],
                paths[:6],
            )
        },
        "25000": trial(overlap, "25000-25000"),
        "core": trial(route, "500-500", "bridge"),
    }


if __name__ == "__main__":
    print(json.dumps(run([Path(s) for s in sys.argv[1:]]), indent=2))
