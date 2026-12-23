"""Offline consistency checks on the compact evidence. No network or private fixtures."""
import json
from pathlib import Path

from replay import replay
from temporal import movements, progress, overlap
from writers import census, cross

ROOT = Path(__file__).with_name("evidence")


def read(name):
    return json.loads((ROOT / (name + ".json")).read_text())


def main():
    assert __debug__, "run with assertions enabled"
    assert read("replay") == {key: replay(ROOT / (key + ".json")) for key in ["control", "pilot"]}
    for name, expected in [
        ("temporal", dict(movement=movements(), generations=overlap(), dirty_work=progress())),
        ("writers", dict(census=census(), cross_pool_and_claim=cross())),
    ]:
        assert read(name) == json.loads(json.dumps(expected))
    control = read("control")
    pilot = read("pilot")
    assert control["programs"]["clearing"] != pilot["programs"]["clearing"]
    assert control["report"]["count"] == pilot["report"]["count"] == 1500
    assert control["report"]["deficit"] == pilot["report"]["deficit"] == "15500"
    for stage in ("open", "realize"):
        a, b = control["waves"][stage], pilot["waves"][stage]
        assert a["bytes"] == b["bytes"] and a["keys"] == b["keys"]
        assert a["writable"] == b["writable"] and len(a["common"]) == len(b["common"]) == 4
    for name in ("control", "pilot", "joint", "cohort", "second", "mutate"):
        d = read(name)
        assert d["validator_sha256"] == control["validator_sha256"]
        if name != "control":
            assert d["programs"] == pilot["programs"]
        for key in ("maker-a", "maker-b", "timed-oracle"):
            assert d["programs"][key] == control["programs"][key]
        for stage, wave in d["waves"].items():
            assert wave["n"] == sum(r["n"] for r in d["rounds"] if r["stage"] == stage)
            assert wave["n"] <= sum(wave["workers"].values())
            assert all(wave[k]["median"] <= wave[k]["p95"] <= wave[k]["p99"] <= wave[k]["max"]
                       for k in ("cu", "ms", "keys", "writable", "bytes"))
        rows = d["lifecycle"]
        assert len({x["signature"] for x in rows}) == len(rows)
        events = {x["label"]: x for x in rows}
        r = d["report"]
        if name == "cohort":
            assert r["cohort"] and r["count"] == 1500 and r["draw"] == "0"
            n = r["count"]
            unit = 10**12
            assert int(r["transferred"]) == d["waves"]["materialize"]["n"] == n
            assert int(r["price"]) == 104 * unit
            assert int(r["paid"]) == n * 4 * unit and int(r["pool"]) == n * 16 * unit
            assert int(r["after"]["settlementAtoms"])-int(r["before"]["settlementAtoms"]) == 20*n
            continue
        assert events["eligible claim blocked"]["err"]
        assert events["unrelated BTC remains active"]["err"] is None
        assert events["ordinary insurance insufficient"]["err"]
        if name == "control":
            assert "redeem" not in d["waves"]
            continue
        assert events["rollback seal and SPL draw on failed second ix"]["err"]["InstructionError"][0] == 1
        assert events["cannot trade through unconverted credit"]["err"]
        assert events["decline partial reserve release"]["err"]
        assert events["fresh exposure before conversion"]["slot"] >= events["partial insurance transfer and atomic seal"]["slot"]
        if name == "second":
            assert r["second"] == dict(epoch="2", loss=str(9*10**12),
                                       sealed=[str(i*10**12) for i in (180, 120, 120, 180, 60)])
            assert events["prior award blocked by new hold"]["err"]
            assert "redeem" not in d["waves"]
            continue
        assert events["refuse repeated claim"]["err"]
        if name == "mutate":
            assert r["external"] == "60"
            assert events["pay through to external owner wallet"]["err"] is None
            assert events["reject stale lane revision"]["err"] and events["unpaid face cannot leave as cash"]["err"]
        if name == "joint":
            assert events["retired generation cannot witness"]["err"]
            assert events["settle still protected older generation"]["err"] is None
            assert r["proof"]["sealed"] == r["secondary"]["proof"]["sealed"]
            assert len([x for x in rows if x["label"] == "omit shared cross row" and x["err"]]) == 2
            assert d["waves"]["redeem"]["n"] == 6
    print("GPR3 host checks and six compact bank summaries agree")


if __name__ == "__main__":
    main()
