"""Offline audit. Recompute quantities, budget, owner rights and quota hashes."""

from collections import Counter
import json
from pathlib import Path
import sys
from eager import HERE, replay
from reference import CASES
from observe import VALIDATOR, ELF


def verify(c, old):
    n, x, mode = c["n"], c["x"], c["mode"]
    p = (n + 39) // 40
    hashes, ledger = replay(n, x, mode)
    assert c["hashes"] == hashes
    if mode != "touch":
        assert c["physical"] == hashes
    if mode in ("normal", "active", "early", "fused") and n <= 10000:
        assert old[n, x] == hashes
    g = c["groups"]
    assert g["register"][0] == p
    assert sum(v[0] for v in g.values()) == c["tx"]
    assert min(c["events"][k] for k in ["admitted", "assigned", "worker"]) >= c["tx"]
    assert all(0 < t[2] <= t[1] and 0 < t[5] <= t[0] for t in g.values())
    assert not any("plan" in name for name in g)
    expected = {}
    if mode not in ("window", "waterfall"):
        assert c["discovered"] == p - 1
        assert [a[0] for a in c["trace"][:9]] == [0, 5, 1, 0, 2, 3, 4, 6, 4]
        expected = {
            "wrong page": 14004,
            "premature": 14008,
            "duplicate review": 14008,
            "authority": 14002,
            "stale": 14007,
            "reserve blocks": 14009,
            "stale plan": 14008,
            "untouched writer": 14016,
            "out of order": 14016,
            "duplicate projection": 14016,
        }
        if n == 500 and x in (0, 500):
            expected["no deficit" if x else "insurance sufficient"] = 14010
            if x:
                expected["peer debit"] = 14014
    if mode == "window":
        expected["history full"] = 14016
    if mode == "waterfall":
        assert c["activity"] == [[187, 186]] and ledger[0]["draw"] == 107 * 10**12
    if mode in ("active", "fused"):
        if mode == "fused":
            assert c["trace"][-1][0] == 0 and g["cancel"][0] == 4
            assert g["seal 1"][3] > 383
        expected.update({"missed seal": 14008, "race reservations": 14009})
        assert c["activity"][1:] == [[p, 0, 1]] * 4
        assert g["competing"][0] == 2 * p and g["late repair"][0] == (p + 1) // 2 + 3
    dust = 0
    for e, (ref, stage) in enumerate(zip(ledger, c["stages"], strict=True), 1):
        assert stage["values"] == ref, (n, x, mode, e)
        expected[f"repeat {e}"] = expected[f"rollback {e}"] = 14006
        atomic = e == 1 and mode != "window" or e == 3 and mode == "triple"
        assert stage["lite"] == dict(
            cu=g[f"seal {e}"][1],
            rollback=14006,
            hash=stage["lite"]["hash"],
            compared=1 + int(atomic),
        )
        # A generation's last normalization can follow later commitments.
        last = (
            ledger[0]
            if mode == "early" and e == 1
            else ledger[3]
            if mode == "window" and e == 1
            else ledger[-1]
        )
        dust += ref["dust"]
        balances = last["balances"].copy()
        balances[2] += balances[6] - dust
        balances[6] = dust
        assert stage["post"] == balances
    assert c["refused"] == {
        k: [v, 4 if k == "missed seal" else 1] for k, v in expected.items()
    }
    assert g["refused"][0] == sum(t[1] for t in c["refused"].values())
    return dict(
        n=n,
        x=x,
        mode=mode,
        transactions=c["tx"],
        total_cu=sum(t[1] for t in g.values()),
        seals=[g[f"seal {j + 1}"][1] for j in range(len(ledger))],
        deferred_cu=sum(
            t[1] for k, t in g.items() if k.startswith("normalize") or k == "touch"
        ),
        peak_cu=max(t[2] for t in g.values()),
        max_keys=max(t[4] for t in g.values()),
        max_bytes=max(t[3] for t in g.values()),
        matched=[m["need_long"] + m["need_short"] for m in ledger],
    )


def run(observations=HERE / "evidence"):
    obs = json.loads((observations / "native.json").read_text())
    assert obs["elf"] == ELF and obs["validator"] == VALIDATOR
    (control,) = obs["controls"]
    assert [o["code"] for o in control["obs"]] == [14011, 14012, 14014, 14010]
    assert control["tx"] == 18 and control["groups"]["refused"][0] == 4
    cases = obs["cases"]
    assert [(a["n"], a["x"]) for a in cases if a["mode"] == "normal"] == CASES + [
        (25000, 25000)
    ]
    assert Counter(a["mode"] for a in cases) == dict(
        normal=29, active=1, fused=1, early=1, window=1, touch=1, triple=1, waterfall=1
    )
    assert len(set(s["signature"] for a in cases for s in a["stages"])) == 75
    old = json.loads((HERE.parent / "gpr13/evidence/native.json").read_text())
    parent = {(c["n"], c["varied"]): c["digests"] for c in old["cases"]}
    base = json.loads((observations / "controls.json").read_text())
    assert base["bank"] == old["elf"] and base["hot"]["digests"] == parent[10000, 10000]
    assert base["hot"]["groups"]["late plan"][:2] == [1000, 164540588]
    results = [verify(c, parent) for c in cases]
    return dict(
        transactions=sum(c["tx"] for c in cases),
        refused=sum(c["groups"]["refused"][0] for c in cases),
        commits=sum(len(c["stages"]) for c in cases),
        rows=sum(c["n"] for c in cases),
        negative_control=control["tx"],
        results=results,
    )


if __name__ == "__main__":
    print(json.dumps(run(*map(Path, sys.argv[1:])), indent=2))
