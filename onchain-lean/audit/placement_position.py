"""Read-only position and route projections. Inputs use the original bank only."""
from base64 import b64decode
from itertools import product
from pathlib import Path
import struct
import subprocess


def number(data, offset, width=8, signed=False):
    field = data[offset:offset+width]
    assert len(field) == width
    return int.from_bytes(field, "little", signed=signed)


def project(tx):
    bank = tx["before"]
    keys = [b64decode(row["key"]) for row in bank]
    data = [b64decode(row["data"]) for row in bank]
    signing, market, _, risk, _, ma, rec = data[2:9]
    position, ip = bytes(32), bytes(157)
    if tx["packed"]:
        if rec[10:42] not in keys[10:]:
            return None
        pos = keys.index(rec[10:42])
        position, ip = keys[pos], data[pos]
    return (int(tx["packed"]), tx["slot"], tx["time"], keys[0], keys[7], position,
            signing, market, ma, rec, risk, ip, b64decode(tx["ix"]))


def position(packed, margin, address, market, ma, rec, ip):
    if packed:
        if (rec[10:42] == address and ip[10:42] == margin and ip[8] == 7 and not ip[44]
                and ip[53:57] == market[42:46] and (rec[81] == 2) == bool(number(ip, 145, 4))):
            return number(ip, 129)
        return None
    count = number(ma, 150, 4)
    if rec[10:42] != margin or rec[81] or market[46] != 1 or count > 16:
        return None
    slots = {ma[i:i+4]: number(ma, i+76) for i in range(154, 154+96*count, 96)}
    return slots.get(market[42:46], 1 if count < 16 else None)


def expected(packed, slot, now, actor, margin, address, signing, market, ma, rec, risk, ip, msg):
    found = position(packed, margin, address, market, ma, rec, ip)
    if found is None:
        return "- refuse"
    count = number(ma, 150, 4)
    available = ma[78] == 1-packed and count <= 16 and not number(ma, 154+96*count)
    trigger, threshold = struct.unpack_from("<BQ", msg, 19)
    entries = list(struct.iter_unpack("<I5Q", msg[144:144+44*number(msg, 140, 4)]))
    ids = [e[0] for e in entries]
    splits = [e[-1] for e in entries]
    terms = (((not trigger and not threshold) or (trigger in (1, 2) and 1 <= threshold <= 10**15))
             and 1 <= len(entries) <= 3 and sorted(set(ids)) == ids
             and all(min(e[1:5]) for e in entries) and sum(bool(x) for x in splits) <= 2
             and sum(splits) == (number(msg, 68) if msg[8] else 0))
    domain = (msg[28:60] == signing[42:74] and msg[60] == number(signing, 74, 2)
              == number(msg, 61, 2) == 7 and msg[63:67] == market[42:46])
    mandate = (actor == ma[42:74] or (actor == ma[109:141] and ma[149] & (8 if ma[79] == 1 else 1)
                                     and now < number(ma, 141, signed=True)))
    live = (msg[92:108] == ma[101:109]+rec[108:116] and number(msg, 108) == found != 0
            and msg[116:124] == rec[116:124])
    published = number(risk, 127, signed=True)
    fresh = (slot < number(msg, 124) and now < min(number(msg, 132, signed=True),
                                                   number(risk, 205, signed=True))
             and 0 <= slot-number(risk, 119) <= 4000 and 0 <= published <= now <= published+600)
    accept = available and terms and domain and mandate and live and fresh
    return f"{found} " + ("accept" if accept else "refuse")


def controls(base):
    # Keep the signed bytes fixed or restate the expected generation. These
    # are projected byte controls only, with no signature or PDA claim.
    packed, *_, market, ma, rec, risk, ip, msg = base
    head = base[:7]
    for offset, i in ((78, 1), (154, 1), (150, 17)):
        edited = bytearray(ma)
        edited[offset] = i if offset != 78 else packed
        yield (*head, market, bytes(edited), rec, risk, ip, msg)
    for offset in (10, 41, 81):
        edited = bytearray(rec)
        edited[offset] ^= 1 if offset != 81 else 2
        yield (*head, market, ma, bytes(edited), risk, ip, msg)
    if packed:
        for offset in (8, 10, 41, 44, 53, 56):
            edited = bytearray(ip)
            edited[offset] ^= 1
            yield (*head, market, ma, rec, risk, bytes(edited), msg)
        for generation, indexed, orders in product((0, 1, 2, 2**64-1), (0, 1, 2), (0, 1, 32)):
            edited = bytearray(ip)
            struct.pack_into("<Q", edited, 129, generation)
            struct.pack_into("<I", edited, 145, orders)
            record = rec[:81] + bytes([indexed]) + rec[82:]
            yield (*head, market, ma, record, risk, bytes(edited), msg)
            signed = msg[:108] + struct.pack("<Q", generation) + msg[116:]
            yield (*head, market, ma, record, risk, bytes(edited), signed)
    else:
        yield (*head, market[:46]+bytes(1)+market[47:], ma, rec, risk, ip, msg)
        for n in range(17):
            for target in range(n+1):
                edited = bytearray(ma)
                struct.pack_into("<I", edited, 150, n)
                for i in range(n):
                    struct.pack_into("<I", edited, 154+96*i, 100+i)
                    struct.pack_into("<Q", edited, 230+96*i, 50+i)
                listed = market[:42]+struct.pack("<I", 100+target)+market[46:]
                order = msg[:63]+listed[42:46]+msg[67:]
                yield (*head, listed, bytes(edited), rec, risk, ip, order)
                order = order[:108]+struct.pack("<Q", 50+target)+order[116:]
                yield (*head, listed, bytes(edited), rec, risk, ip, order)
            # A live session alone must refuse, even with a matching generation.
            edited[154+96*n] = 1
            chosen = 100 if n else 101
            listed = market[:42]+struct.pack("<I", chosen)+market[46:]
            order = msg[:63]+listed[42:46]+msg[67:108]+struct.pack("<Q", 50 if n else 1)+msg[116:]
            yield (*head, listed, bytes(edited), rec, risk, ip, order)


def check_positions(banks, snapshot_error):
    # Compare the snapshot in isolation even when an earlier guard would stop.
    # These rows require only the clock, the current market state and risk entry.
    rows, results = [], []
    for bank in banks:
        state, risk = [b64decode(bank["before"][i]["data"]) for i in (4, 5)]
        slot, now = bank["slot"], bank["time"]
        rows.append(" ".join(map(str, [2, slot, now, *state, *risk])))
        results.append(str(snapshot_error(risk, state, slot, now)))
    faults = {int(code) for code in results}
    if faults != {0, 6004, 6007, 6010, 6018, 6019, 6020}:
        raise ValueError(f"missing snapshot coverage {faults}")
    inputs = [(p, b64decode(b["before"][4]["data"])) for b in banks if (p := project(b)) is not None]
    original = len(inputs)
    for packed in (0, 1):
        tx = next(b for b in banks if b["packed"] == packed and
                  b["label"] == "replace" and b["round"] == 0)
        base = project(tx)
        state = b64decode(tx["before"][4]["data"])
        assert expected(*base) == "1 accept"
        inputs.extend((sample, state) for sample in controls(base))
    for args, state in inputs:
        packed, slot, now, *data = args
        assert [len(x) for x in data[:-1]] == [32, 32, 32, 76, 83, 1698, 124, 243, 157]
        raw = b"".join([*data[:-1], state, data[-1]])
        rows.append(" ".join(map(str, [packed, slot, now, *raw])))
        route = expected(*args)
        complete = "refuse" if snapshot_error(data[7], state, slot, now) else route.split()[-1]
        results.append(f"{route} {complete}")
    run = subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                          Path(__file__).with_name("PlacementPosition.lean")],
                         input="\n".join(rows)+"\n", text=True, capture_output=True)
    if run.returncode:
        raise ValueError(run.stdout[-500:]+run.stderr[-500:])
    for i, (predicted, actual) in enumerate(zip(results, run.stdout.splitlines(), strict=True)):
        if predicted != actual:
            raise ValueError(f"position {i} expected {predicted}, obtained {actual}")
    print(len(banks), "snapshot controls", {k: results.count(str(k)) for k in sorted(faults)})
    routes = [x.split() for x in results[len(banks):]]
    print(len(routes), "position projections,", original, "from signed inputs,",
          sum(x[1] == "accept" for x in routes), "route approvals,",
          sum(x[2] == "accept" for x in routes), "with snapshot approval")
