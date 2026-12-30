"""Read-only comparisons on packed order pages and original remaining accounts."""
from base64 import b64decode, b64encode
from collections import Counter
from hashlib import sha256
from pathlib import Path
import struct
import subprocess

from packed_selection import select
from placement_position import expected, number, project


def serialized(account):
    data = b64decode(account["data"])
    prefix = struct.pack("<4BI32s32sQQ", 255, account["signer"], account["writable"],
                         account["executable"], len(data), b64decode(account["key"]),
                         b64decode(account["owner"]), int(account["lamports"]), len(data))
    return [len(data), *prefix, *data]


def witness(tx, entries, old=0, sequence=None):
    msg = b64decode(tx["ix"])
    rev, ident = struct.unpack_from("<QQ", msg, len(msg)-16)
    ma = bytearray(b64decode(tx["before"][7]["data"]))
    if sequence is not None:
        struct.pack_into("<Q", ma, 101, sequence)
    sequence = number(ma, 101)
    keys = [account["key"] for account in entries]
    assert len(keys) == len(set(keys)) <= 64
    raw = [v for account in entries for v in serialized(account)]
    rec = b64decode(tx["before"][8]["data"])
    row = [0, len(keys), old, 0, *raw, *b64decode(tx["legacy"]), *b64decode(tx["program"]),
           *ma, *rec, *msg]
    predicted = f"used {old}"
    if not rev:
        predicted = "refuse"
        if sequence and ident//64 == sequence and tx["legacy"] in keys:
            pos = keys.index(tx["legacy"])
            if entries[pos]["owner"] != tx["program"]:
                predicted = f"used {old | (1 << pos)}"
    if predicted != "refuse":
        financial = b64encode(rec[10:42]).decode()
        used = int(predicted.split()[-1])
        result = "missing"
        if financial in keys:
            index = keys.index(financial)
            ip = entries[index]
            data = b64decode(ip["data"])
            if (ip["writable"] and ip["owner"] == tx["program"] and len(data) == 157
                    and data[:8] == sha256(b"account:Isolated").digest()[:8] and data[8] == 7):
                result = str(used | 1 << index)
        predicted += " "+result
    return " ".join(map(str, row)), predicted


def approval(tx, snapshot_error, page=None, orders=None, balance=None, account=None):
    args = project(tx)
    assert args is not None
    packed, slot, now, actor, margin, address, signing, market, ma, rec, risk, ip, msg = args
    if orders is not None:
        ip = ip[:145]+struct.pack("<I", orders)+ip[149:]
        rec = rec[:81]+bytes([2 if orders else 0])+rec[82:]
    if balance is not None:
        ip = ip[:137]+struct.pack("<Q", balance)+ip[145:]
    original = b64decode(tx["before"][9]["data"])
    if page is None:
        page = original
    if account is None:
        account = b64decode(tx["before"][9]["key"])
    derived, bump = b64decode(tx["pageAddress"]), tx["pageBump"]
    assert page[106] == original[106]
    state = b64decode(tx["before"][4]["data"])
    raw = b"".join((actor, margin, address, account, derived, signing, market, ma, rec, risk,
                    state, ip, page))
    assert len(raw) == 8941
    line = " ".join(map(str, [1, slot, now, bump, *raw, *msg]))
    rev, ident = struct.unpack_from("<QQ", msg, len(msg)-16)
    idx = ident % 16
    start = 109+390*idx
    row = page[start:start+390]
    target = select(page[:109], row, idx, ident, not rev)
    route = expected(packed, slot, now, actor, margin, address, signing, market, ma, rec, risk, ip, msg)
    if (page[:8] != sha256(b"account:OrderPage").digest()[:8] or page[8] != 1
            or page[9] != bump or page[10:42] != margin or page[42:74] != address
            or account != derived or snapshot_error(risk, state, slot, now)
            or not route.endswith("accept") or target.startswith("error")):
        return line, "refuse"
    reserved = number(ip, 137)
    if target == "create":
        return line, f"remaining {reserved}" if number(ip, 145, 4) < 32 else "refuse"
    end = int(target.split()[-1])
    gen, before, qty, initial, left, held, fee, status = struct.unpack_from("<7QB", row, end)
    if not (before == rev < 2**64-1 and gen == number(msg, 108) and status == 1
            and 0 < left <= qty and held <= initial and held+fee <= reserved
            and row[148:152] == market[42:46] and row[50:82] == rec[10:42]):
        return line, "refuse"
    return line, f"remaining {reserved-held-fee}"


def check_pages(banks, snapshot_error):
    visits = [witness(tx, tx["before"][10:]) for tx in banks]
    rows = [approval(tx, snapshot_error) for tx in banks if project(tx) is not None]
    initial = len(rows)
    base = next(tx for tx in banks if tx["label"] == "replace" and tx["round"] == 0)
    replaced = next(tx for tx in banks if tx["label"] == "replace" and tx["round"] == 1)
    entries = base["before"][10:]
    legacy = next(a for a in entries if a["key"] == base["legacy"])
    visits.append(witness(base, entries[::-1]))
    position = next(a for a in entries if a["key"] != base["legacy"])
    raw = b64decode(position["data"])
    for change in (dict(writable=False), dict(owner=legacy["owner"]), dict(data=""),
                   dict(data=b64encode(bytes(8)+raw[8:]).decode()),
                   dict(data=b64encode(raw[:8]+bytes(1)+raw[9:]).decode())):
        visits.append(witness(base, [legacy, dict(position, **change)]))
    visits.append(witness(base, [dict(legacy, writable=True)]))
    visits.append(witness(base, [dict(legacy, owner=base["program"])]))
    visits.append(witness(base, []))
    for sequence in (0, 2, 2**64-1):
        visits.append(witness(base, entries, sequence=sequence))
    # Unsorted synthetic records allow every address bit, with nonempty
    # data before the terminal account and some earlier visits preserved.
    padded = [dict(legacy, key=b64encode((i+1).to_bytes(32, "little")).decode(),
                   data=b64encode(bytes(i % 13)).decode()) for i in range(64)]
    for i in (0, 1, 7, 31, 32, 62, 63):
        full = padded.copy()
        full[i] = legacy
        visits.append(witness(base, full, old=5))
        full[(i+1) % 64] = position
        visits.append(witness(base, full, old=5))
        full[i] = dict(legacy, owner=base["program"])
        visits.append(witness(base, full, old=5))
    for tx in (base, replaced):
        page = b64decode(tx["before"][9]["data"])
        for count in (0, 1, 31, 32):
            rows.append(approval(tx, snapshot_error, orders=count, balance=15))
        rows.append(approval(tx, snapshot_error, account=bytes(32)))
        for offset in (0, 7, 8, 9, 10, 41, 42, 73, 107, 109+148, 109+151):
            edited = bytearray(page)
            edited[offset] ^= 1
            rows.append(approval(tx, snapshot_error, page=edited))
    all_cases = visits+rows
    run = subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                          Path(__file__).with_name("CheckPagePlacement.lean")],
                         input="".join(line+"\n" for line, _ in all_cases), text=True, capture_output=True)
    if run.returncode:
        raise ValueError(run.stdout[-500:]+run.stderr[-500:])
    for i, ((_, prediction), result) in enumerate(zip(all_cases, run.stdout.splitlines(), strict=True)):
        if prediction != result:
            raise ValueError(f"packed placement {i} expected {prediction}, obtained {result}")
    print(len(visits), "witness controls,", len(banks), "from signed inputs,",
          sum(v == "refuse" for _, v in visits), "refusals")
    print(len(rows), "packed pre-admission controls,", initial, "from signed inputs",
          dict(Counter(v for _, v in rows)))
    output = run.stdout.splitlines()
    decisions = iter(output[len(visits):len(visits)+initial])
    prior, masks = {}, {}
    for tx, visit in zip(banks, output[:len(banks)], strict=True):
        current = next(decisions) if project(tx) is not None else "refuse"
        loaded = visit != "refuse" and not visit.endswith("missing")
        prior[id(tx)] = current if loaded else "refuse"
        if loaded:
            masks[id(tx)] = int(visit.split()[-1])
    assert next(decisions, None) is None
    return prior, masks
