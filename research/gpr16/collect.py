"""Project non-sensitive financial readings and signed costs into the tracked evidence."""

from pathlib import Path
import hashlib
import json
import sys
from audit import replay, verify


def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def collect(mode, run):
    root = Path(".local") / run
    folder = root / "fills"
    raw = json.loads((folder / "gpr16.json").read_text())
    assert raw["mode"] == mode
    rows = raw["history"]
    for x in rows:
        for key in ("riskState", "revision", "sequence", "tx"):
            x.pop(key, None)
    readings = dict(mode=mode, history=rows)
    model = replay(readings)
    checks = raw["checks"]
    assert all(
        x["version"] == 1
        and x["wsErrorMatchesFinalized"]
        and x["error"] == x["simulationError"]
        for x in checks
    )
    assert len({x["signature"] for x in checks}) == len(checks)
    for i, x in enumerate(checks):
        receipt = json.loads((folder / f"transaction-{i}.json").read_text())
        assert receipt["transaction"]["signatures"][0] == x["signature"]
        assert receipt["meta"]["err"] == x["error"]
        assert (
            receipt["meta"]["computeUnitsConsumed"]
            == x["computeUnits"]
            <= x["computeUnitLimit"]
        )
        assert x["bytes"] <= 4096
        assert (
            json.loads((folder / f"wire-{i}.json").read_text())["signature"]
            == x["signature"]
        )
    selected = {}
    for x in checks:
        label = x["label"].removeprefix("portfolio individual ")
        if label.startswith(
            (
                "refuse activation",
                "receiver capacity",
                "JIT ",
                "commit scoped",
                "permit ",
                "control bankruptcy",
                "common mark",
                "insured takeover",
                "rollback after cut",
                "interrupted census",
                "reserve during",
                "owner cancels",
                "resume JIT",
                "insurance exhausted",
                "healthy survivor",
                "funding epoch",
                "absorb residual",
                "net residual",
                "redeem ",
                "no duplicate",
                "surviving trader",
                "locked winner",
                "payment blocked",
            )
        ):
            if label in selected:
                label += " again"
            selected[label] = [
                x["computeUnits"],
                x["bytes"],
                x["loadedAccounts"],
                x["error"],
            ]
    hashes = {
        f: digest(root / (f + ".so"))
        for f in ["clearing", "maker-a", "maker-b", "timed-oracle"]
    }
    stats = dict(
        artifacts=hashes,
        runtime=(root / "validator-version.txt").read_text().strip(),
        log=digest(folder / "gpr16.json"),
        fillsHarness=len(checks),
        expectedRefusals=sum(x["error"] is not None for x in checks),
        selected=selected,
        model=model,
    )
    pg = json.loads((folder / "risk16.json").read_text())
    assert pg["blocked"] and pg["blocks"] == raw["chain"]["blocks"]
    assert [s["label"] for s in pg["summary"]] == [x["label"] for x in rows]
    stats.update(
        postgres=pg,
        blocksDigest=digest(folder / "blocks.jsonl"),
        genesis=raw["chain"]["genesis"],
    )
    assert sum(v[3] is not None for v in selected.values()) == stats["expectedRefusals"]
    if mode != "control":
        assert pg["stale"] == "safe"
        assert set(raw["svm"]) == {"1", "2"}
        for i, x in raw["svm"].items():
            assert x["cu"] == selected["common mark G" + i][0] and x["refusals"] == 2
        stats["svm"] = raw["svm"]
    return readings, stats


if __name__ == "__main__":
    dest = Path(sys.argv[1])
    dest.mkdir(exist_ok=True, parents=True)
    assert len(sys.argv) == 5
    cases = []
    results = {}
    for mode, name in zip(["control", "eager", "candidate"], sys.argv[2:]):
        case, results[mode] = collect(mode, name)
        cases.append(case)
    assert results["candidate"]["artifacts"] == results["eager"]["artifacts"]
    assert len({s["genesis"] for s in results.values()}) == 3
    assert cases[1]["history"][-1] == cases[2]["history"][-1]
    # One complete snapshot per line for compact, diffable evidence.
    entries = []
    for case in cases:
        snapshots = ",\n".join(
            "    " + json.dumps(row, separators=(",", ":")) for row in case["history"]
        )
        entries.append(
            '  {"mode":'
            + json.dumps(case["mode"])
            + ',"history":[\n'
            + snapshots
            + "\n  ]}"
        )
    (dest / "lifecycle.json").write_text("[\n" + ",\n".join(entries) + "\n]\n")
    (dest / "results.json").write_text(json.dumps(results, indent=2) + "\n")
    verify(dest)
