"""Compare page-local lifecycle decisions, independent of the authenticated header."""
from base64 import b64decode
from collections import Counter
from hashlib import sha256
from itertools import product
from pathlib import Path
import struct
import subprocess


def select(header, row, idx, desired, create):
    number = header[106]
    if number >= 2 or desired < 64 or desired % 64 != 16*number+idx:
        return "error 6025"
    live = bool(int.from_bytes(header[107:109], "little") & (1 << idx))
    if row[:8] == bytes(8):
        if live or any(row):
            return "error 6012"
        return "create" if create else "error 6025"
    n, = struct.unpack_from("<I", row, 197)
    end = 201+44*n
    if (row[:8] != sha256(b"account:RestingOrder").digest()[:8] or max(row[152:156]) > 1
            or end+57 > len(row)):
        return "error 6004"
    old, = struct.unpack_from("<Q", row, 42)
    status = row[end+56]
    if (row[8] != 7 or row[9:42] != header[9:42] or row[50:82] != header[42:74]
            or not 1 <= status <= 4 or live != (status == 1) or old < 64 or old % 64 != desired % 64):
        return "error 6025"
    if create:
        if live:
            return "error 6011"
        return "create" if old < desired else "error 6025"
    return f"row {end}" if old == desired else "error 6025"


def check_selection(banks):
    cases = {}

    def add(header, row, idx, desired, create):
        args = " ".join(map(str, [idx, desired, int(create), *header, *row]))
        cases[args] = select(header, row, idx, desired, create)

    # Evaluate the subroutine independently, even where another guard refuses first.
    for bank in banks:
        page = b64decode(bank["before"][9]["data"])
        msg = b64decode(bank["ix"])
        revision, desired = struct.unpack_from("<QQ", msg, len(msg)-16)
        idx = desired % 16
        start = 109 + idx*390
        add(page[:109], page[start:start+390], idx, desired, not revision)
    original = len(cases)
    # Synthetic controls over a live prior row. Its identity and candidate
    # count come from the pre-state of the replacement.
    prior = next(b for b in banks if b["round"] == 1)
    page = b64decode(prior["before"][9]["data"])
    row = page[109:499]
    header = bytearray(page[:109])
    end = 201 + 44*int.from_bytes(row[197:201], "little")
    for status, live, create, desired in product((0, 1, 2, 3, 4, 5, 255), (0, 1), (0, 1),
                                                 (0, 64, 65, 128, 192, (1 << 64)-64)):
        header[107] = live
        edited = bytearray(row)
        edited[end+56] = status
        add(header, edited, 0, desired, create)
    header[107] = 1
    for offset in (0, 7, 8, 9, 10, 41, 42, 50, 81, 152, 153, 154, 155, 197, 200):
        edited = bytearray(row)
        edited[offset] ^= 255
        add(header, edited, 0, 64, False)
    header[107] = 0
    for offset in range(390):
        edited = bytearray(390)
        edited[offset] = 1
        add(header, edited, 0, 64, True)
    result = subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                             Path(__file__).with_name("PackedSelection.lean")],
                            input="\n".join(cases)+"\n", text=True, capture_output=True)
    if result.returncode:
        raise ValueError(result.stdout[-500:] + result.stderr[-500:])
    for (args, expected), actual in zip(cases.items(), result.stdout.splitlines(), strict=True):
        if actual != expected:
            raise ValueError(f"packed row {args[:30]}, got {actual}, expected {expected}")
    print(len(cases), "distinct Lean selections", original, "from signed pre-states",
          dict(Counter(cases.values())))
