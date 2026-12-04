"""Summarize measured bursts on three independent native banks of the same audited book."""
from hashlib import sha256
import json
from pathlib import Path
import sys


def trial(path):
    with (path / "redemption-report.json").open() as f:
        result=json.load(f)
    assert (result["successful"],result["expectedRefusals"],result["claimed"],result["remaining"])==(2,1,80,0)
    assert result["clientRetries"]==0 and len(result["rows"])==3
    by_worker=[w for row in result["rows"] for w in row["worker"]]
    assert all(row["worker"] for row in result["rows"])
    result["scheduler_assignments"]=len(by_worker)
    result["distinct_workers"]=len(set(by_worker))
    result["slot_count"]=len({row["slot"] for row in result["rows"]})
    result["observed_successful_actions_per_second"]=round(2000/result["confirmedMs"],3)
    return result


if __name__=="__main__":
    paths=list(map(Path,sys.argv[1:]))
    assert len(paths)==3
    runs=[trial(p) for p in paths]
    assert len({r["sourceDigest"] for r in runs})==1
    hashes=[sha256((p/"clearing.so").read_bytes()).hexdigest() for p in paths]
    assert len(set(hashes))==1
    versions=[(p/"validator-version.txt").read_text().strip() for p in paths]
    assert len(set(versions))==1
    print(json.dumps(dict(runtime=versions[0],clearing_sha256=hashes[0],
        workload="One simultaneous three-transaction burst per fresh bank, two distinct awards and one duplicate authorization",
        timing="Start of broadcast until all three signatures reported confirmed. Small-burst observation only.",
        runs=runs),indent=2))
