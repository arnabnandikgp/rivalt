"""Generate auditable stop reports and a sparse scorecard. Never score skipped work."""

import hashlib
import json
from collections import Counter
from itertools import product
from pathlib import Path
import sys
from copy import deepcopy
from unittest.mock import patch
from decision import evaluate, template, RULES, G_RULES, PREMIUM
from matrix import bundles
from receipts import verify_control
from oracle import HERE, digest, write
from review import review
from reconstruct import validate


def packed(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":")).encode() + b"\n"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(file):
    return json.loads(file.read_text())


def sensitivity_choice(card, scale, benefit, delay):
    # Re-evaluate with the price of overhead and the required benefit varied.
    # Missing evidence takes priority under every threshold set.
    factor = {"1/2": 1, "1": 2, "2": 4}[scale]
    allowed = 10000 - 100 * benefit
    revised = dict(
        peak_rate_ratio_bp=(0, allowed),
        reopen_slots=(1, delay),
        resume_slots=(1, delay),
    )
    for key in (
        "fill_order_cu_bp",
        "cash_cu_bp",
        "goodput_bp",
        "latency_bp",
        "extra_retries_bp",
    ):
        low, high = RULES[key]
        if high is None:
            low = 10000 - (10000 - low) * factor // 2
        elif key == "extra_retries_bp":
            high = high * factor // 2
        else:
            high = 10000 + (high - 10000) * factor // 2
        revised[key] = (low, high)
    premium = dict(
        worst_large_median_reopen_bp=(1, allowed),
        worst_large_lifecycle_cu_bp=(1, 10000 + 500 * factor),
        worst_large_lifecycle_tx_bp=(1, 10000 + 500 * factor),
        additional_goodput_penalty_bp=(0, 100 * factor),
    )
    with (
        patch.dict(RULES, revised),
        patch.dict(G_RULES, revised),
        patch.dict(PREMIUM, premium),
    ):
        return evaluate(card, close=True)["decision"]


def close(src, out):
    out.mkdir(exist_ok=True, parents=True)
    native = read(src / "native.json")
    verify_control(native["common"]["control"])
    validate(native)
    assert len(native["actions"]) == 131 and len(native["banks"]) == 2
    assert len(set(x["genesis"] for x in native["banks"])) == 2
    assert all(len(x["slots"]) == len(native["actions"]) for x in native["banks"])
    assert native["common"]["artifacts"]["journal"] == next(
        line.split()[0]
        for line in (HERE / "witness.sha256").read_text().splitlines()
        if line.endswith("gpr17_bank.so")
    )
    original = read(HERE.parent / "gpr16/evidence/results.json")
    baseline = read(src / "baseline.json")
    for tag in ["control", "eager", "candidate"]:
        for field in [
            "artifacts",
            "model",
            "selected",
            "expectedRefusals",
            "fillsHarness",
            "runtime",
        ]:
            assert baseline[tag][field] == original[tag][field], (tag, field)
    assert sum(x["model"]["checks"] for x in baseline.values()) == 54
    assert (
        len(
            set(x["genesis"] for x in baseline.values())
            | set(x["genesis"] for x in native["banks"])
        )
        == 5
    )
    assert (
        native["common"]["artifacts"]["clearing"]
        == baseline["control"]["artifacts"]["clearing"]
    )
    assert sum(x["fillsHarness"] for x in baseline.values()) == 348
    assert sum(x["expectedRefusals"] for x in baseline.values()) == 28
    assert read(src / "grid.json")["neighborhood"]["71"]["revised"] == "move"
    assert read(src / "census.json")["summary"]["old"]["weak survivor"] == 70
    card = template()
    # The complete confirmatory edition and independent package review did not
    # happen. Leave both digest fields and the unmeasured common fields null.
    files = {
        f: digest(src / (f + ".json"))
        for f in ["baseline", "native", "grid", "vectors", "census", "proofs"]
    }
    files["development_freeze"] = digest(HERE / "witness.sha256")
    for arm in "PG":
        certificate = review(native, arm)
        assert certificate["minimum_forced"] == len(certificate["candidate_forced"])
        assert certificate["minimum_forced"] > len(certificate["A_forced"])
        cert = out / (arm + ".json")
        write(cert, dict(evidence=files, **certificate))
        card["stopped_sha256"][arm] = digest(cert)
        card[arm][certificate["gate"]] = certificate["minimum_forced"] - len(
            certificate["A_forced"]
        )
    ledger = out / "reports.jsonl"
    totals = Counter()
    with ledger.open("wb") as f:
        for row in bundles():
            for arm in row.order:
                if row.phase == "baseline":
                    key = {"control": "control", "early": "eager", "late": "candidate"}[
                        row.case
                    ]
                    record = dict(state="replayed", source=files["baseline"], key=key)
                elif arm in "PG":
                    record = dict(state="blocked", failure=card["stopped_sha256"][arm])
                else:
                    totals["unscored_" + arm] += 1
                    continue
                report = packed(dict(task=row.id, arm=arm, **record))
                f.write(report)
                totals[record["state"] + "_" + arm] += 1
                card["reports"][row.id][arm] = sha(report)
    assert totals["blocked_P"] == totals["blocked_G"] == 1835
    preliminary = evaluate(card)
    verdict = evaluate(card, close=True)
    assert preliminary["decision"] == "INCOMPLETE" and verdict["decision"] == "RETAIN"
    write(out / "scorecard.json", card)
    sensitivity = [
        dict(
            overhead_factor=scale,
            benefit_pct=benefit,
            slots=delay,
            decision=sensitivity_choice(card, scale, benefit, delay),
        )
        for scale, benefit, delay in product(
            ["1/2", "1", "2"], [10, 25, 40], [150, 300, 600]
        )
    ]
    alternate = deepcopy(card)
    for arm in "PG":
        alternate[arm]["extra_healthy_lots_on_matched_cuts"] = 0
        alternate["stopped_sha256"][arm] = None
        for report in alternate["reports"].values():
            if arm in report:
                report[arm] = None
    assert all(row["decision"] == verdict["decision"] for row in sensitivity)
    result = dict(
        selector=verdict,
        before_close=preliminary,
        development_only=True,
        basis="paired input health, hard stop reproduced, missing common evidence independently prevents promotion",
        counts=totals,
        sha256={
            k: digest(out / k)
            for k in ["scorecard.json", "reports.jsonl", "P.json", "G.json"]
        },
        alternative_health_timing=dict(
            extra_healthy_lots=0,
            decision_without_other_evidence=evaluate(alternate, close=True)["decision"],
            reason="incomplete",
        ),
        sensitivity=sensitivity,
    )
    write(out / "close.json", result)
    print(verdict, totals)


if __name__ == "__main__":
    close(Path(sys.argv[1]), Path(sys.argv[2]))
