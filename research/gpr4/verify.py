"""Check compact public observations without requiring validators or private keys."""
import json
from pathlib import Path
import sys

import markets
import replay

root = Path(__file__).resolve().parent
data = root / "evidence"


def load(name):
    return json.loads((data / f"{name}.json").read_text())


def check(name, bank, base):
    obs = load(name)
    assert obs["validator_sha256"] == base["validator_sha256"]
    assert obs["programs"] == bank["programs"]
    assert all(obs["programs"][key] == base["programs"][key] for key in ("maker-a", "maker-b", "timed-oracle"))
    assert obs["validator"] == base["validator"]
    rows = obs["lifecycle"]
    assert len(set(x["signature"] for x in rows)) == len(rows)
    events = {x["label"]: x for x in rows}
    assert all(0 < x["writes"] <= x["keys"] and x["simulated_loaded_bytes"] > 0 for x in rows)
    assert all(0 < x["bytes"] <= 4096 and x["cu"] > 0 for x in rows)
    for stage, wave in obs["waves"].items():
        assert wave["n"] == sum(w["n"] for w in obs["rounds"] if w["stage"] == stage)
        assert wave["n"] <= wave["stages"]["assigned"] == sum(wave["workers"].values())
        assert wave["n"] <= min(wave["stages"]["admitted"], wave["stages"]["worker"])
        assert 0 < wave["total_cu"] <= wave["n"] * wave["cu"]["max"]
        assert len(wave["common"]) <= wave["writable"]["median"] <= wave["keys"]["median"]
        assert 0 < wave["slots"] <= wave["n"]
        for metric in ("cu", "ms", "bytes", "keys", "writable"):
            v = wave[metric]
            assert v["median"] <= v["p95"] <= v["p99"] <= v["max"]

    def failed(label, code, at=0):
        assert events[label]["err"]["InstructionError"] == [at, {"Custom": code}], label

    def passed(label):
        assert events[label]["err"] is None, label
        return events[label]["slot"]

    assert passed("verified default") <= passed("unrelated BTC remains active")
    failed("eligible claim blocked", 6020)
    if name == "control":
        failed("recheck after keeper interruption", 6040)
        failed("open opposing gain precludes seal", 6040)
        failed("prior award blocked by new hold", 6020)
        assert obs["report"]["second"] == base["report"]["second"]
        return
    assert bank["programs"]["clearing"] != base["programs"]["clearing"]
    if name.startswith("band"):
        failed("require physical page", 6022)
        failed("decline unsupported reserve precision", 6012)
        failed("revert risk rebase and insurance", 6009, 1)
        failed("reject raw old generation", 6023)
        failed("reject repeated projection", 6023)
        assert passed("seal active generation") <= passed("trade before any projection") <= passed("permissionless first projection")
        passed("first closed award")
        return replay.active(obs)
    failed("require fee sweep", 6013)
    failed("require matching generation", 6034)
    failed("no payout on open inventory", 6012)
    failed("no excess release", 6012)
    failed("rollback cut and insurance transfer", 6009, 1)
    failed("reject omitted live maker", 6012)
    failed("reject omitted default record", 6034)
    assert passed("live cutoff and takeover G1") <= passed("close through actual opposite") <= passed("pay unlocked maker")
    if name == "gain":
        assert obs["report"]["makerTick"] == [1, 0]
    else:
        failed("ordinary payments held", 6020)
        failed("wrong generation cannot pay G1", 6034)
        failed("rollback G1 during G2", 6020, 1)
        failed("deny replay during hold", 6020)
        failed("require prior receiver in census", 6012)
        assert passed("G2 pending") <= passed("pay sealed G1 during pending G2") <= passed("live cutoff and takeover G2")
    if name == "controls":
        failed("refuse keeper reordering of shared cash", 6012)
        failed("missing ETH settlement shard rolls back the entire collection", 6027)
        failed("rollback funded BTC collection on late ETH payout refusal", 6020, 1)
        failed("prohibit unpaid ETH payout after attribution", 6020)
        failed("refuse replay of the committed collection step", 6042)
        failed("reject further forced transfer on rebound", 6039)
        failed("withdrawal still needs full funded initial margin", 6012)
        failed("fractional withdrawal refuses missing final shard", 6027)
        for label in ("A", "B"):
            orders = [x for x in rows if x["label"] == "place live order on "+label]
            assert len(orders) == 32 and all(x["err"] is None for x in orders)
            failed("refuse funded order above capacity on "+label, 6011)
        failed("refuse standalone keeper cancellation on the healthy opposite", 6001)
        failed("reject incomplete ADL order witnesses", 6012)
        failed("restore all source and opposing orders on late failure", 6001, 1)
        failed("refuse consumed ADL permit", 6001)
        path = [
            "verified default",
            "unrelated solvent market pays a closed claim",
            "collect BTC debt and release its provisional hold",
            "BTC claimant can draw after committed BTC collection",
            "assign one lot to funded receiver",
            "finish recovered session",
            "one funded atom backs two fractional market credits",
            "consume the receiver's only lot and index its live position",
            "settle exact matched emergency pair 6",
            "live cutoff and takeover G1",
        ]
        slots = [passed(label) for label in path]
        assert slots == sorted(slots)
    return replay.replay(obs)


def main():
    if not __debug__:
        raise RuntimeError("Enable assertions")
    previous = json.loads((root.parent / "gpr3/evidence/second.json").read_text())
    pilot, band = load("gain"), load("band6")
    assert pilot["programs"] != band["programs"]
    check("control", previous, previous)
    out = {
        k: check(k, band if k.startswith("band") else pilot, previous)
        for k in ("gain", "repeat", "band6", "repeat1500", "band1500", "controls")
    }
    assert out["repeat1500"]["holders"] == out["band1500"]["holders"] == 1500
    assert out["controls"] == out["repeat"]
    assert load("markets") == markets.run()
    if sys.argv[1:] == ["--save"]:
        (data / "replay.json").write_text(json.dumps(out, sort_keys=True, indent=2) + "\n")
    assert load("replay") == out
    print("Signed summaries agree with replay. Funding, multi-debtor and interval checks passed.")


if __name__ == "__main__":
    main()
