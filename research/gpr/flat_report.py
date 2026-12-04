"""Extract public financial outcomes and finalized measurements from a bounded GPR run."""
import hashlib
import json
import sys
from pathlib import Path


def cursor_rent(folder):
    labels = {"portfolio GPR restart first census": "open", "portfolio GPR reclaim first census rent": "close"}
    movements = {}
    for path in folder.glob("wire-*.json"):
        wire = json.loads(path.read_text())
        action = labels.get(wire["label"])
        if not action:
            continue
        tx = json.loads(path.with_name(path.name.replace("wire-", "transaction-")).read_text())
        meta = tx["meta"]
        assert meta["err"] is None and tx["transaction"]["signatures"][0] == wire["signature"]
        balances = list(zip(meta["preBalances"], meta["postBalances"]))
        if action == "open":
            [(account, value)] = [(i, b) for i, (a, b) in enumerate(balances) if a == 0 and b > 0]
        else:
            [(account, value)] = [(i, a) for i, (a, b) in enumerate(balances) if a > 0 and b == 0]
        message = tx["transaction"]["message"]
        additional = meta.get("loadedAddresses") or {"writable": [], "readonly": []}
        addresses = message["accountKeys"] + additional["writable"] + additional["readonly"]
        assert balances[0][1] - balances[0][0] == (value if action == "close" else -value) - meta["fee"]
        movements[action] = addresses[account], value
    assert movements["open"] == movements["close"]
    return movements["open"][1]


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
    rows = result.get("registrySize", 5)
    page_offsets = list(range(0, rows, 2))
    if rows == 8:
        actions.add("ninth registration rejected atomically")
    if result.get("paged"):
        trials = ["first"]
        if result.get("second"):
            trials.append("second")
        for trial in trials:
            prefix = "refreshed second" if trial == "second" else trial
            actions.update({f"restart {trial} census", f"reclaim {trial} census rent"})
            actions.update(f"{prefix} page {i}" for i in page_offsets)
        actions.update({"reject out-of-order page", "reject substituted source", "reject duplicate on page",
                        "reject premature seal", "reject replayed page", "refuse changed source at seal",
                        "foreign sponsor cannot close census"})
        if result.get("second"):
            actions.add("refuse changed cutoff price")
    observed = [row for row in replay["resources"] if row["action"] in actions]
    if len(observed) != len(actions) or result["audited"] != replay["finalized"]:
        raise ValueError("incomplete signed workload")
    output = {
        "runtime": "Surfpool 1.7.0, signed RPC/WS and PostgreSQL 18.6",
        "clearing_sha256": hashlib.sha256((root / "clearing.so").read_bytes()).hexdigest(),
        "participants": {"maker_lanes": 2, "trader_positions": rows - 2},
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
    if result.get("paged"):
        resources = {r["action"]: r for r in observed}
        clean_path = ["restart first census", *(f"first page {i}" for i in page_offsets),
                      "seal and reopen", "reclaim first census rent"]
        path = [resources[action] for action in clean_path]
        assert all(r["error"] is None for r in path)
        output["census"] = {
            "rows": rows, "pages": len(page_offsets), "cursor_data_bytes": 194,
            "cursor_rent_lamports_funded_and_returned": cursor_rent(folder),
            "successful_path_including_rent_reclaim": clean_path,
            "successful_path_transactions": len(path),
            "successful_path_cu": sum(r["cu"] for r in path),
            "successful_path_wire_bytes": sum(r["bytes"] for r in path),
            "final_seal_writable": resources["seal and reopen"]["writable"],
        }
    return output


if __name__ == "__main__":
    output = report(Path(sys.argv[1]))
    if len(sys.argv) == 3:
        control = report(Path(sys.argv[2]))
        assert control["clearing_sha256"] == output["clearing_sha256"]
        assert control["financial_atoms"] == output["financial_atoms"]
        assert control["second_cohort_atoms"] == output["second_cohort_atoms"]
        assert control["census"]["rows"] == 5 and output["census"]["rows"] == 8
        output["same_binary_five_source_control"] = {
            "census": control["census"],
            "seal": next(r for r in control["measurements"] if r["action"] == "seal and reopen"),
        }
    print(json.dumps(output, indent=2))
