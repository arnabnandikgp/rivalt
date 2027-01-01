"""Pre-admission controls for a single authenticated individual order."""
from base64 import b64decode
from collections import Counter
from hashlib import sha256
from itertools import product
from pathlib import Path
import struct
import subprocess

from placement_position import expected, number, project


def check_cross(banks, snapshot_error):
    records = []
    discriminator = sha256(b"account:RestingOrder").digest()[:8]

    def add(bank, edited=None, balance=None, account=None, signed=None):
        args = project(bank)
        kind, slot, now, actor, margin, _, signing, market, ma, rec, risk, ip, msg = args
        assert not kind
        before = bank["before"]
        row = b64decode(before[9]["data"]) if edited is None else edited
        if account is None:
            account = b64decode(before[9]["key"])
        state = b64decode(before[4]["data"])
        derived, bump = b64decode(bank["legacy"]), bank["legacyBump"]
        # Synthetic mutations leave the address seeds unchanged.
        assert row[42:50] == b64decode(before[9]["data"])[42:50]
        if balance is not None:
            ma = ma[:91]+struct.pack("<Q", balance)+ma[99:]
        if signed is not None:
            msg = signed
        raw = b"".join((actor, margin, account, derived, signing, market, ma, rec, risk, state, row))
        assert len(raw) == 2793
        payload = " ".join(map(str, [slot, now, bump, *raw, *msg]))
        count = number(row, 197, 4)
        tail = 201+44*count
        ok = (row[:8] == discriminator and max(row[152:156]) <= 1 and tail+57 <= len(row)
              and account == derived and row[8] == 7 and row[9] == bump and row[10:42] == margin)
        if not ok:
            records.append((payload, "refuse"))
            return
        index = 144+44*number(msg, 140, 4)
        if len(msg) < index+8:
            records.append((payload, "refuse"))
            return
        revision = number(msg, index)
        generation, prev, lots, budget, left, risk_left, fees, status = struct.unpack_from("<7QB", row, tail)
        old = risk_left+fees if status else 0
        reserved = number(ma, 91)
        # An unplaced individual row has no assigned financial account or market.
        ok = (prev == revision and reserved >= old and
              (not status or (status == 1 and 0 < left <= lots and risk_left <= budget
                               and revision < 2**64-1 and generation == number(msg, 108)
                               and row[50:82] == rec[10:42] and row[148:152] == market[42:46])))
        route = expected(kind, slot, now, actor, margin, bytes(32), signing, market, ma, rec, risk, ip, msg)
        if not ok or snapshot_error(risk, state, slot, now) or not route.endswith("accept"):
            records.append((payload, "refuse"))
        else:
            records.append((payload, f"remaining {reserved-old}"))

    for tx in banks:
        add(tx)
    original = len(records)
    for i in (0, 1):
        base = next(b for b in banks if b["label"] == "replace" and b["round"] == i)
        row = b64decode(base["before"][9]["data"])
        msg = b64decode(base["ix"])
        add(base, account=bytes(32))
        for offset in (0, 7, 8, 9, 10, 41, 50, 81, 148, 151, 152, 153, 154, 155, 197, 200):
            edited = bytearray(row)
            edited[offset] ^= 255
            add(base, edited)
        for missing in range(1, 9):
            add(base, signed=msg[:-missing])
    # Replace a partially consumed three-candidate row. Its original risk
    # was ten. Only three risk and two fee atoms remain in the example.
    tail = 201+44*number(row, 197, 4)
    for generation, status, balance in product((0, 1, 2), (1, 2, 3, 4), (0, 4, 5, 9, 2**64-1)):
        edited = bytearray(row)
        struct.pack_into("<7QB", edited, tail, generation, 1, 4, 10, 1, 3, 2, status)
        add(base, edited, balance)
    for rev, n, budget, remain, held, fee in ((2**64-1, 3, 3, 1, 2, 1), (1, 1, 1, 0, 0, 0),
                                                (1, 1, 1, 2, 1, 1), (1, 1, 1, 1, 2, 0),
                                                (1, 1, 2**64-1, 1, 2**64-1, 1), (1, 4, 1, 1, 0, 0)):
        edited = bytearray(row)
        struct.pack_into("<7QB", edited, tail, 1, rev, n, budget, remain, held, fee, 1)
        add(base, edited, 2**64-1, signed=msg[:-8]+struct.pack("<Q", rev))
    result = subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                             Path(__file__).with_name("CrossRequestCheck.lean")],
                            input="".join(line+"\n" for line, _ in records), text=True, capture_output=True)
    if result.returncode:
        raise ValueError(result.stdout[-500:]+result.stderr[-500:])
    counts = Counter()
    for i, ((_, prediction), output) in enumerate(zip(records, result.stdout.splitlines(), strict=True)):
        if prediction != output:
            raise ValueError(f"individual order {i} expected {prediction}, obtained {output}")
        counts[prediction] += 1
    print(len(records), "individual pre-admission controls,", original, "from signed inputs", dict(counts))
    return {id(tx): line for tx, line in zip(banks, result.stdout.splitlines()[:original], strict=True)}
