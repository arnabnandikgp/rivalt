"""Offline consistency checks. Raw V1 wires and ledger files stay on the local machine."""

import json
from extract import ELF, VALIDATOR
from reference import HERE, CASES, replay


def check(case):
    n, x = case["n"], case["varied"]
    p = (n + 39) // 40
    active = case["activity"]
    extra = int(n == 500 and x in (0, 500))
    peer = int(n == x == 500)
    expected = {
        "wrong page": 13004,
        "authority": 13002,
        "duplicate review": 13008,
        "premature": 13008,
        "stale": 13007,
        "reserve blocks": 13009,
        "stale plan": 13008,
        **{f"{name} {i}": 13006 for name in ("rollback", "repeat") for i in (1, 2)},
    }
    if extra:
        expected["no deficit" if x else "insurance sufficient"] = 13010
    if peer:
        expected["peer debit"] = 13014
    if active:
        assert (n, x) == (10000, 10000)
        assert (
            0 <= active[0][0] <= p
            and active[0][1] == p
            and active[1:] == [[p, 0, 1]] * 4
        )
        expected.update({"race reservations": 13009, "missed seal": 13008})
    assert case["refusals"] == {
        k: [v, 4 if k == "missed seal" else 1] for k, v in expected.items()
    }
    groups = case["groups"]
    assert case["tx"] == sum(t[0] for t in groups.values())
    assert all(0 < t[2] <= t[1] and t[5] <= t[0] for t in groups.values())
    assert groups["refused"][0] == sum(t[1] for t in case["refusals"].values())
    assert groups["register"][0] == p
    assert groups["writes"][0] == len(case["trace"]) == 9 + 8 * bool(active)
    assert groups["review while reserved"][0] == p // 2
    assert groups["scan 2"][0] == (p + 1) // 2
    assert groups["snapshot"][0] == 3 + extra + peer + bool(active)
    if active:
        assert (
            groups["late plan"][0] == 4 * p
            and groups["competing"][0] == 2 * p
            and groups["clear active"][0] == p
        )
        assert groups.get("race repair", [0])[0] == (active[0][0] + 1) // 2
    assert case["discovered"] == p - 1
    assert case["trace"][:9] == [
        [kind, row, p - 1 if j == 8 else 0, j if j < 8 else 0, p - 1 if not j else 1, 0]
        for j, (kind, row) in enumerate(
            zip([0, 5, 1, 0, 2, 3, 4, 6, 4], [1, 1, 1, 1, 1, 1, 0, 0, 2])
        )
    ]
    if active:
        assert case["trace"][9:] == [[j % 2, 3, 0, j + 10, 1, 0] for j in range(8)]
    assert (
        min(case["events"][name] for name in ("admitted", "assigned", "worker"))
        >= case["tx"]
    )
    hashes, ref = replay(n, x)
    assert hashes == case["digests"], (n, x)
    for i, stage in enumerate(case["stages"], 1):
        assert stage["revision"] == 1 + i + extra + peer + bool(active)
        assert groups[f"plan {i}"][0] == p and groups[f"project {i}"][0] == (p + 3) // 4
        assert (
            groups[f"seal {i}"][1] == stage["lite"]["cu"]
            and stage["lite"]["rollback"] == 13006
        )
        expected = ref[i - 1]
        assert stage["values"] == {
            k: v
            for k, v in expected.items()
            if k
            not in (
                "owners",
                "locked",
                "old_unlocked",
                "forced",
                "partial",
                "distressed",
            )
        }
    assert len(case["stages"]) == 2

    def cost(*names):
        return sum(groups[k][1] for k in names)

    return dict(
        n=n,
        varied=x,
        churn=bool(active),
        tx=case["tx"],
        refused=groups["refused"][0],
        registered=cost("register", "init"),
        plan1=cost("plan 1"),
        plan2=cost("plan 2"),
        projection=cost("project 1", "project 2"),
        all_cu=sum(t[1] for t in groups.values()),
        max_cu=max(t[2] for t in groups.values()),
        max_bytes=max(t[3] for t in groups.values()),
        max_keys=max(t[4] for t in groups.values()),
        details=[
            {
                k: row[k]
                for k in (
                    "owners",
                    "forced",
                    "partial",
                    "distressed",
                    "locked",
                    "old_unlocked",
                )
            }
            for row in ref
        ],
    )


def run():
    artifact = json.loads((HERE / "evidence/native.json").read_text())
    assert artifact["elf"] == ELF and artifact["validator"] == VALIDATOR
    control = artifact["controls"]
    expected = [
        [102100, 13011, 126, 66, 60, [0, 60, 59, 0]],
        [70000, 13012, 1800, 1062, 738, [59, 0, 0, 60]],
        [65000, 13014, 0, 0, 0, [0, 0, 0, 0]],
        [100000, 13010, 0, 0, 0, [0, 0, 59, 0]],
    ]
    assert [
        [o[k] for k in ("price", "code", "gross", "gap", "collected", "quantities")]
        for o in control["observations"]
    ] == expected
    assert [r["err"] for r in control["records"] if r["err"]] == [
        e[1] for e in expected
    ]
    assert len(control["records"]) == 18
    cases = artifact["cases"]
    assert [(c["n"], c["varied"]) for c in cases if not c["activity"]] == CASES
    assert len(cases) == len(CASES) + 1
    assert len({s["signature"] for c in cases for s in c["stages"]}) == 2 * len(cases)
    assert cases[-1]["digests"] == cases[-2]["digests"]
    results = [check(c) for c in cases]
    repeats = json.loads((HERE / "evidence/repeat.json").read_text())
    assert [item["size"] for item in repeats] == [500, 10000]
    for repeat in repeats:
        n = repeat["size"]
        idx = CASES.index((n, n))
        trial = cases[idx]
        assert repeat["digests"] == trial["digests"]
        assert repeat["transactions"] == trial["tx"]
        assert repeat["cu"] == results[idx]["all_cu"]
        assert repeat["message_hash"] != trial["message_hash"]
        assert len(set(repeat["seals"])) == 2
        for name, (old, new) in repeat["changed_stage_peaks"].items():
            assert old == trial["groups"][name][2] and old != new
    return dict(
        control_transactions=18,
        control_refusals=4,
        positions=sum(c["n"] for c in cases),
        commits=len(cases) * 2,
        transactions=sum(c["tx"] for c in cases),
        refusals=sum(c["refused"] for c in results),
        cases=results,
    )


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
