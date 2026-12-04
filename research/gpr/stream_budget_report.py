"""Compare complete signed budget passes with the authoritative atomic seal."""
import hashlib
import json
import sys
from pathlib import Path


def summarize(path):
    fills = path / "fills"
    def read(name):
        return json.loads((fills / (name + ".json")).read_text())
    result, replay = read("gpr-result"), read("gpr-replay")
    assert result["budgetExperiment"] and result["audited"] == replay["finalized"]
    fractional = result.get("fractionalBudget", False)
    assert replay["checkedBudgets"] == (1 if fractional else 2)
    assert replay["redeemed"] == (0 if fractional else 80)
    assert replay["postgresPostings"] == (0 if fractional else 4)
    successful = {r["action"]: r for r in replay["resources"] if r["error"] is None}
    final = successful["budget 3 bounded final check"]
    assert final["accounts"] == 11 and final["writable"] == 2
    normal = [r for action, r in successful.items() if action.startswith(("budget 3 ", "first page "))]
    if fractional:
        begin, close = "first begin census", "reclaim fractional census rent"
        assert "seal and reopen" not in successful
    else:
        begin, close = "restart first census", "reclaim first census rent"
        assert successful["independent cash movement after census"]
        assert successful["budget 1 bounded final check"]
        rejected = {r["action"] for r in replay["resources"] if r["error"]}
        assert {"budget 2 detects mid-pass mutation", "refuse changed source at seal"} <= rejected
    normal.extend([successful[begin], successful[close]])
    opened_lamports = refunded_lamports = 0
    for wire in fills.glob("wire-*.json"):
        info = json.loads(wire.read_text())
        action = info["label"].removeprefix("portfolio GPR ")
        if action not in successful or not action.startswith("budget 3 "):
            continue
        tx = read("transaction-" + wire.stem.split("-")[1])
        changes = list(zip(tx["meta"]["preBalances"], tx["meta"]["postBalances"]))
        if action.startswith("budget 3 open owner ") or action == "budget 3 begin":
            deposits = [new for old, new in changes if old == 0 and new > 0]
            assert len(deposits) == 1
            opened_lamports += deposits[0]
        elif action.startswith("budget 3 reclaim "):
            closed = [old for old, new in changes if old > 0 and new == 0]
            assert len(closed) == 1
            refunded_lamports += closed[0]
    assert opened_lamports > 0 and refunded_lamports == opened_lamports
    rows = sum(r["action"].startswith("budget 3 row ") for r in normal)
    assert rows == result.get("registrySize", 5)
    def resources(row):
        return {k: row[k] for k in ("cu", "bytes", "accounts", "writable", "simulatedLoadedBytes")}
    scale = int(result["units"])
    faces = [100, 51] if fractional else [50, 50]
    quotients = [divmod(face * result["reserve"] * scale, result["gross"]) for face in faces]
    assigned = sum(q for q, _ in quotients)
    dust, remainder = divmod(sum(r for _, r in quotients), result["gross"])
    assert remainder == 0 and assigned + dust == result["reserve"] * scale
    return {
        "positions": rows,
        "audited_action_boundaries": result["audited"],
        "gross_atoms": result["gross"],
        "exclusive_pool_atoms": result["reserve"],
        "owners_face_atoms": faces,
        "owners_awarded_internal_units": [q for q, _ in quotients],
        "market_dust_internal_units": dust,
        "internal_units_per_atom": scale,
        "final_budget_check": resources(final),
        "successful_census_and_budget_including_cleanup": {
            "transactions": len(normal), "cu": sum(r["cu"] for r in normal),
            "wire_bytes": sum(r["bytes"] for r in normal),
            "max_writable": max(r["writable"] for r in normal),
            "additional_budget_and_owner_rent_lamports_fully_returned": refunded_lamports,
        },
        "actual_atomic_seal": None if fractional else resources(successful["seal and reopen"]),
        "financially_redeemed_atoms": replay["redeemed"],
        "financial_postings": replay["postgresPostings"],
    }


if __name__ == "__main__":
    paths = [Path(p) for p in sys.argv[1:]]
    assert len(paths) == 3
    binaries = {hashlib.sha256((p / "clearing.so").read_bytes()).hexdigest() for p in paths}
    assert len(binaries) == 1
    cases = [summarize(p) for p in paths]
    assert [(c["positions"], c["gross_atoms"]) for c in cases] == [(5, 100), (8, 100), (5, 151)]
    print(json.dumps({"runtime": "signed Surfpool RPC/WS and PostgreSQL", "clearing_sha256": binaries.pop(),
                      "scope": "historical award-budget check, no custody or payment authority",
                      "cases": cases}, indent=2))
