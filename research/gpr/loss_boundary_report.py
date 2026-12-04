"""Read outcomes and costs of the signed negative-PnL boundary from two finalized ledgers."""
import json
import sys
from hashlib import sha256
from pathlib import Path


def result(root, case):
    def read(name):
        return json.loads((root / "fills" / name).read_text())
    facts, replay = read("gpr-result.json"), read("gpr-replay.json")
    assert facts["lossCase"] == case and facts["audited"] == replay["finalized"]
    assert facts["losingHedge"] == dict(cash=149, lots=1, openAtCutoff=-1, realized=0, generation=1)
    resources = {r["action"]: r for r in replay["resources"]}
    if case == "none":
        assert facts["unresolvedPair"] and facts["settlementStatus"] == 2
        assert (facts["debtorFunded"], facts["debtorLots"], facts["deficitAtMark"]) == (80, -1, 20)
        assert replay["markCloses"] == replay["postgresPostings"] == replay["redeemed"] == 0
        selected = ["refuse sole losing opposite", "unresolved exposure prevents sealing"]
        assert all(resources[action]["error"] for action in selected)
        outcome = dict(distressed_lots_outstanding=-1, verified_deficit_atoms=20, status="recovery")
    else:
        pair = facts["markPair"]
        assert (pair["byProfit"], pair["ordinal"], pair["realizedGain"]) == (False, 4, 100)
        assert (replay["markCloses"], replay["redeemed"], replay["withdrawn"], replay["postgresPostings"]) == (1, 80, 80, 2)
        selected = ["refuse substituted counterparty", "selected common-mark closure",
                    "remaining owner voluntarily closes hedge", "seal and reopen"]
        assert resources[selected[0]]["error"] and all(resources[action]["error"] is None for action in selected[1:])
        outcome = dict(selected_ordinal=4, selected_open_gain_atoms=100, distressed_lots_outstanding=0,
                       status="reopened")
    return dict(clearing_sha256=sha256((root / "clearing.so").read_bytes()).hexdigest(),
                earlier_losing_position=facts["losingHedge"], outcome=outcome,
                replay={k:v for k,v in replay.items() if k != "resources"},
                measurements=[resources[a] for a in selected])


if __name__ == "__main__":
    skip,none = (result(Path(root),case) for root,case in zip(sys.argv[1:], ("skip","none"), strict=True))
    assert skip["clearing_sha256"] == none["clearing_sha256"]
    print(json.dumps(dict(runtime="signed Surfpool RPC/WS with finalized PostgreSQL replay",
                          later_eligible=skip, no_eligible=none), indent=2))
