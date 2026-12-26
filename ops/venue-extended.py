"""Replay the local VQ03+ checkpoints. Run from the repository root with pinned tools."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import runpy
import subprocess

implementation = runpy.run_path(str(Path(__file__).with_name("check-implementation.py")))
get, check = implementation["get"], implementation["check"]


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def originals(path, scenario):
    return json.loads(subprocess.check_output([
        "node", "--import", "tsx", "packages/indexer/test/venue-bank.ts", path, scenario]))


def inventory(path, records):
    return dict(elf=digest(path / "clearing.so"), signed=records["signed"],
                committed=records["committed"], digest=records["digest"],
                committedNames=sorted(k for k, row in records["counts"].items() if row[0]))


def shock(path):
    records = originals(path, "shock")
    book = get(path / "cross-session/summary.json")
    stages = book["shock"]["stages"]
    initial = stages[0]
    cash = 26 - 2
    loss, markets = 100 - 30, [10, 11]
    topup = 2 * loss - cash
    unit = 10**12
    check(len(stages) == 5 and records["counts"]["record_cross_deficit"] == [1, 0, 2, 0],
          "missing deficit checks")
    for i, name in enumerate(["maintenance", "recorded", "overlap", "funded", "cleared"]):
        deposit = topup if i >= 3 else 0
        credit = loss if i == 4 else 0
        held = 1 <= i < 4
        expected = dict(name=name, cash=str(cash + deposit - credit*2),
                        step=str([0, 1, 1, 1, 2][i]), held=markets if held else [],
                        lots=["1", "1"], trading=["0", "0"],
                        holds=[int(held), 1+int(held)], isolated=[i >= 2, False],
                        status=[int(i > 0), 1], epochs=[str(1 + int(i > 0)), "1"],
                        pools=[str(int(p) + credit*unit) for p in initial["pools"]],
                        vault=str(int(initial["vault"]) + deposit),
                        active=str(int(initial["active"]) + deposit - 2*credit),
                        settled=str(int(initial["settled"]) + 2*credit))
        check(stages[i] == expected and len(expected["pools"]) == 2, name)
        check(int(expected["vault"]) - int(expected["active"]) - int(expected["settled"]) == 7,
              "custody")
    events = records["deficit"]
    check(len(events) == 2 and events[0]["id"] == events[1]["id"] != records["cross"][0]["id"],
          "collection signature")
    check(events[0]["id"] == book["stats"][-4]["signature"], "collection original")
    for i, e in enumerate(events):
        check([int(e[k]) for k in ("market", "step", "atoms", "cash", "debt", "credit", "dust")]
              == [markets[i], 2, loss, loss*(1-i), 0, unit*loss, 0], "collection journal")
    check([s["error"] for s in book["stats"][-15:]] ==
          [None if code is None else {"InstructionError": [0, {"Custom": code}]} for code in
           [None, None, None, 6033, None, None, 6043, None, 6042, None, None, None, 6020, 6020, None]],
          "shock outcomes")
    return dict(**inventory(path, records), checkpoints=len(stages), deposit=topup,
                paidToPools=[loss, loss], residualHolds=stages[-1]["holds"],
                isolated=stages[-1]["isolated"], stageDigest=sha256(json.dumps(stages).encode()).hexdigest())


CASES = {"shock": shock}

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case", choices=CASES)
    parser.add_argument("path", type=Path)
    args = parser.parse_args()
    print(json.dumps(CASES[args.case](args.path), indent=2))
