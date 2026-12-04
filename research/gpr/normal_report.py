"""Compare finalized normal fills on matched books and report the registry marginal cost."""
from hashlib import sha256
import json
from pathlib import Path
from statistics import median
import sys


def profile(root, expected):
    def read(name):
        return json.loads((root / "fills" / name).read_text())
    facts, replay = read("gpr-result.json"), read("gpr-replay.json")
    assert facts["normal"] == expected
    assert (facts["fills"], replay["postgresRoutes"], facts["fundedAfter"]) == (12, 12, "138")
    assert replay["finalized"] == facts["audited"] and replay["postgresPostings"] == 0
    groups = {}
    for r in replay["resources"]:
        action = r["action"]
        if not action.startswith("normal "):
            continue
        label, trial = action.removeprefix("normal ").split(" trial ")
        sample = groups.setdefault(label, [])
        assert len(sample) == int(trial) and r["error"] is None
        sample.append({key: r[key] for key in ("cu", "bytes", "accounts", "writable", "simulatedLoadedBytes")})
    assert len(groups) == 4 and all(len(s) == 3 for s in groups.values())
    enrollment = {r["action"]: {k:r[k] for k in ("cu","bytes","accounts","writable")}
                  for r in replay["resources"] if r["action"].startswith(("register funded maker ", "open funded trader "))}
    return dict(sha256=sha256((root/"clearing.so").read_bytes()).hexdigest(), audited=facts["audited"],
                realized_trader_fees_atoms=12, total_executed_lots=18, trader_ending_cash_atoms=138,
                finalized_postgres_routes=replay["postgresRoutes"], source_enrollment=enrollment, samples=groups)


if __name__=="__main__":
    modes=("release","ordinary","registered")
    profiles={m:profile(Path(d),m) for m,d in zip(modes,sys.argv[1:],strict=True)}
    assert profiles["release"]["sha256"] != profiles["ordinary"]["sha256"] == profiles["registered"]["sha256"]
    comparisons={}
    for label in profiles["release"]["samples"]:
        def values(mode,field):
            return [r[field] for r in profiles[mode]["samples"][label]]
        for key in ("bytes", "accounts", "writable"):
            assert values("release", key) == values("ordinary", key)
        assert values("ordinary","writable") == values("registered","writable")
        assert all(y == x + 1 for x,y in zip(values("ordinary","accounts"),values("registered","accounts")))
        med={m:median(values(m,"cu")) for m in modes}
        comparisons[label] = dict(median_cu=med,
            ordinary_binary_delta_cu=med["ordinary"]-med["release"],
            registered_minus_ordinary_cu=med["registered"]-med["ordinary"],
            registered_minus_ordinary_pct=round(100*(med["registered"]/med["ordinary"]-1),3),
            registered_minus_release_pct=round(100*(med["registered"]/med["release"]-1),3))
    print(json.dumps(dict(runtime="signed Surfpool 1.7.0 RPC/WS and PostgreSQL, sequential fills",
        trials="Three identical trading cycles on each of three independent profile ledgers",
        comparisons=comparisons, profiles=profiles), indent=2))
