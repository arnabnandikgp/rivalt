"""Verify all published 4096-byte journal digests from normalized rows."""

from hashlib import sha256
import json
from pathlib import Path
import sys
from oracle import U


def pack(values):
    return b"".join(int(v).to_bytes(16, "little", signed=True) for v in values)


def rows(data):
    return b"".join(pack(row) for row in data).ljust(1024, b"\0")


def validate(raw):
    events = raw["common"]["events"]
    for action, e in events.items():
        _, arm, case, phase = action.split()
        start = [
            (1, 100, 10),
            (-1, 100, 30),
            (1, 60, 33 if case == "buffer" else 30),
            (-1, 60, 60),
        ]
        if case == "second":
            start = [(1, 89, 12), (-1, 100, 16), (-1, 89, 10), (1, 89, 30)]
        physical = rows([[q, q * p * U, 0, c * U, 0, 0, 0, 0] for q, p, c in start])
        initial = rows(events[f"journal P {case} commit"]["effective"])
        effective = rows(events[f"journal P {case} {phase}"]["effective"])
        epoch = 1 if phase == "commit" else 2
        head = [
            1 if arm == "P" else 2,
            epoch,
            0 if arm == "P" else epoch,
            2 if case == "second" else 1,
        ]
        assert e["header"] == head
        parts = (
            [effective]
            if arm == "P"
            else [physical, initial] + ([effective] if epoch == 2 else [])
        )
        reconstructed = (bytes(head).ljust(16, b"\0") + pack(e["totals"])).ljust(
            256, b"\0"
        ) + b"".join(parts)
        assert sha256(reconstructed.ljust(4096, b"\0")).hexdigest() == e["digest"]
        assert sha256(parts[0]).hexdigest() == e["physical"]
        assert rows(e["effective"]) == effective
        # Every award and cash allocation including inactive B is in exactly one
        # effective row. Additional deposits are after-fee G2 inputs.
        custody = sum(c for _, _, c in start) * U
        if case == "second":
            custody += 11 * U
            if epoch == 2:
                custody += (18 + 20 + 10 + 20) * U
        observed = sum(sum(map(int, r[3:6])) for r in e["effective"])
        assert custody == observed + int(e["totals"][2])
    assert len(events) == 8


if __name__ == "__main__":
    validate(json.loads(Path(sys.argv[1]).read_text()))
    print("reconstructed 8 complete journal images")
