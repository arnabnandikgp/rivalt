"""Extract public financial outcomes and finalized measurements from a bounded GPR run."""
import hashlib
import json
import sys
from pathlib import Path


def report(root):
    folder = root / "fills"
    result = json.loads((folder / "gpr-result.json").read_text())
    replay = json.loads((folder / "gpr-replay.json").read_text())
    actions = {
        "refuse omitted registration", "verify deficit and collect 80",
        "guardian opens explicit recovery", "reject omitted flat creditor",
        "late rejection rolls back seal and events", "seal and reopen",
        "reject stale signed generation", "old source requires award materialization before new risk",
        "fresh same-market fill with old reserve outstanding", "redeem old award",
        "withdraw historical funds", "new claim cannot spend old reserve",
        "pay fresh gain at face value", "redeem final old award",
    }
    if result.get("second"):
        actions.update({"verify second deficit and collect 140", "seal second cohort with first reserve outstanding",
                        "wrong generation rejects old claimant", "redeem second generation first",
                        "unrelated BTC trade during default", "unrelated BTC close during default",
                        "unrelated BTC withdrawal during default"})
    observed = [row for row in replay["resources"] if row["action"] in actions]
    if len(observed) != len(actions) or result["audited"] != replay["finalized"]:
        raise ValueError("incomplete signed workload")
    output = {
        "runtime": "Surfpool 1.7.0, signed RPC/WS and PostgreSQL 18.6",
        "clearing_sha256": hashlib.sha256((root / "clearing.so").read_bytes()).hexdigest(),
        "participants": {"maker_lanes": 2, "trader_positions": 3},
        "financial_atoms": {key: result[key] for key in (
            "gross", "reserve", "deficit", "redeemed", "remaining", "withdrawn", "newProfit"
        )},
        "audited_actions": result["audited"],
        "replay": {key: value for key, value in replay.items() if key != "resources"},
        "measurements": observed,
    }
    if result.get("second"):
        output["second_cohort_atoms"] = {key: result["second"][key] for key in ("gross", "reserve", "deficit")}
        output["unrelated_withdrawal_atoms"] = result["independentWithdrawal"]
    return output


if __name__ == "__main__":
    print(json.dumps(report(Path(sys.argv[1])), indent=2))
