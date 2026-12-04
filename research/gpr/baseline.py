"""Extract public GPR-0 control measurements from two completed signed local runs."""
import argparse
import hashlib
import json
from pathlib import Path


def read(path):
    return json.loads(path.read_text())


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def summarize(run, case, labels):
    folder = run / case
    replay = read(folder / "replay.json")
    rows = read(folder / "summary.json")["stats"]
    observations = []
    for name, expected in labels.items():
        matches = [(i, x) for i, x in enumerate(rows) if x["label"] == name]
        if len(matches) != 1:
            raise ValueError(f"Expected one {name!r} in {folder}")
        index, row = matches[0]
        tx = read(folder / f"transaction-{index}.json")
        meta = tx["meta"]
        if tx["transaction"]["signatures"][0] != row["signature"] or meta["err"] != row["error"]:
            raise ValueError(f"Finalized receipt does not match {name}")
        error = meta["err"]
        actual = None if error is None else error["InstructionError"][1]["Custom"]
        if actual != expected:
            raise ValueError(f"{name}: got error {actual}, expected {expected}")
        message = tx["transaction"]["message"]
        header = message["header"]
        looked_up = meta["loadedAddresses"]
        writable = (len(message["accountKeys"]) - header["numReadonlySignedAccounts"]
                    - header["numReadonlyUnsignedAccounts"] + len(looked_up["writable"]))
        simulated = read(folder / f"simulation-{index}.json")["value"]
        observations.append(dict(action=name, instruction_error=actual, cu=meta["computeUnitsConsumed"],
                                 wire_bytes=row["bytes"], loaded_accounts=row["loadedAccounts"],
                                 writable_accounts=writable, simulated_loaded_bytes=simulated["loadedAccountsDataSize"]))
    return dict(
        scenario=case, transactions=len(rows), refused=sum(x["error"] is not None for x in rows),
        finalized_replay={k: v for k, v in replay.items() if type(v) is int},
        observations=observations, clearing_sha256=sha256(run / "clearing.so"),
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("takeover", type=Path)
    parser.add_argument("containment", type=Path)
    args = parser.parse_args()
    takeover = summarize(args.takeover, "individual-insurance", {
        "portfolio individual A04 insurance one atom short preserves exposure and custody": 6037,
        "portfolio individual A04 late release reverts insured closure and SPL transfer": 6023,
        "portfolio individual A01 A04 physically cover the verified 200 dollar gap": None,
    })
    containment = summarize(args.containment, "settlement", {
        "portfolio settlement late error reverts restriction and evidence": 6020,
        "portfolio settlement verify ETH default": None,
        "portfolio settlement funded ETH cannot pay ordinary claim": 6020,
        "portfolio settlement healthy independent BTC close": None,
        "portfolio settlement healthy independent BTC withdrawal": None,
    })
    if takeover["clearing_sha256"] != containment["clearing_sha256"]:
        raise ValueError("The controls used different releases")
    print(json.dumps(dict(variant="A", environment="signed local Surfpool + PostgreSQL",
                          workloads=[takeover, containment]), indent=2))
