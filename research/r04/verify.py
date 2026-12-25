"""Recompute finite experiments, compare signed bank summaries to the reference ledger."""
import argparse
import json
import subprocess
import sys
from hashlib import sha256
from pathlib import Path

from reference import HERE, native_replay

EVIDENCE = HERE / "evidence"
RUNS = ("control", "split", "atomic", "short")
HOST = ("scenarios", "differential", "economics", "timing", "compare")
EXPECTED = [
    ("first takeover", None),
    ("no room for second takeover", 6011),
    ("ordinary trade unavailable", 6005),
    ("owner required", 6001),
    ("direction", 6020),
    ("no flip", 6020),
    ("minimum proceeds", 6026),
]


def read(path):
    return json.loads(path.read_text())


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def ints(x):
    if isinstance(x, list):
        return [ints(i) for i in x]
    assert isinstance(x, str)
    return int(x)


def check_bank(arm, bank, reference):
    candidate = arm != "control"
    joint = arm in ("atomic", "short")
    assert bank["arm"] == ("candidate" if candidate else "control")
    assert bank.get("atomic", False) == joint
    assert bank["actions"] == dict(control=75, split=81, atomic=81, short=77)[arm]
    labels = ["first relay", "second relay", "gap", "first takeover", "second held"]
    tx = EXPECTED[:3]
    if candidate:
        labels.extend(["intact after refusals", "rollback" if joint else "reduced", "restored"])
        tx = EXPECTED + ([("stale joint plan", 6023), ("atomic pair", None)] if joint
                         else [("sell four", None), ("second takeover", None)])
    if arm == "short":
        tx[6] = ("maximum spend", 6026)
    for label, native in zip(labels, bank["rows"], strict=True):
        assert native["label"] == label
        actual = {k: ints(v) for k, v in native.items() if k != "label"}
        assert actual == reference[label], (arm, label, actual, reference[label])
    for (label, code), record in zip(tx, bank["tx"], strict=True):
        assert record["label"] == label
        idx = int(label == "stale joint plan")
        assert record["error"] == (None if code is None else {"InstructionError": [idx, {"Custom": code}]})
        assert 0 < record["writable"] <= record["keys"] <= 64
        assert 0 < record["cu"] <= 1400000 and 0 < record["bytes"] <= 4096
        assert int(record["feeLamports"]) > 0
    print(f"{arm}: {len(labels)} reference states, {len(tx)} signed outcomes matched")


def verify(banks=None):
    reference = native_replay()
    hashes = []
    for i, arm in enumerate(RUNS):
        if banks:
            base = banks[i]
            bank = read(base / "fills/r04.json")
            elfs = {p.name: digest(p) for p in base.glob("*.so")}
            assert set(elfs) == {"maker-a.so", "maker-b.so", "timed-oracle.so", "clearing.so"}
            validator, clearing = (s.split()[0] for s in (base/"artifacts.sha256").read_text().splitlines())
            assert elfs["clearing.so"] == clearing
            hashes.append(dict(arm=arm, validator=validator, **elfs))
        else:
            bank = read(EVIDENCE / (arm + ".json"))
        check_bank(arm, bank, native_replay(-1) if arm == "short" else reference)
    if banks:
        print(json.dumps(hashes, indent=2))
    else:
        manifest = read(EVIDENCE / "native.json")
        for name, value in manifest["sha256"].items():
            assert digest(HERE / name) == value, name


def main():
    if not __debug__:
        raise RuntimeError("Run with assertions enabled")
    parser = argparse.ArgumentParser()
    parser.add_argument("--banks", nargs=4, type=Path, metavar=("CONTROL", "SPLIT", "ATOMIC", "SHORT"))
    parser.add_argument("--native-only", action="store_true")
    args = parser.parse_args()
    verify(args.banks)
    if not args.native_only:
        for name in HOST:
            out = subprocess.check_output([sys.executable, "-B", str(HERE/(name + ".py"))])
            assert json.loads(out) == read(EVIDENCE/(name + ".json")), name
            print(f"{name}: identical")


if __name__ == "__main__":
    main()
