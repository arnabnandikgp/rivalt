"""Isolated release for initialized schema-7 fixtures at the supplied clock.

Reconstruct member deltas from positions, preserving the rest of every cell.
Use byte-encoded PDA witnesses and rational average entry from the Python ledger.
"""
from fractions import Fraction
import json
from math import ceil
import struct
import sys

from cash_receipts import UNIT, put, signed, wide
from ledger import BPS, Leg, Rejected, require
from owner import LIMIT, MAX_WORD, advance, tag, word


def contribution(leg, cash, fraction, width):
    q = leg.lots
    funds = cash * UNIT + fraction
    weight = int(q * leg.entry) - funds - leg.funding - leg.trading - q * leg.checkpoint
    index = (weight if q > 0 else -weight) // (abs(q) * width * 10**6)
    return divmod(index, 64), (q, weight, funds)


def update(page, offset, remove, add, cap):
    start = 41 + offset * 60
    count, generation = struct.unpack_from("<IQ", page, start)
    values = [signed(page, start + i) for i in (12, 28, 44)]
    whole = word(page, 3881 + offset * 8)
    mask = 1 << offset
    occupied = word(page, 33)
    require(bool(occupied & mask) == bool(count), 6021)
    if remove:
        require(count > 0, 6023)
        count -= 1
        values = [x - y for x, y in zip(values, remove)]
        whole -= remove[2] // UNIT
    if add:
        generation += int(not count and not remove)
        count += 1
        values = [x + y for x, y in zip(values, add)]
        whole += add[2] // UNIT
    q, w, funds = values
    require(0 <= whole <= LIMIT and 0 <= funds - whole * UNIT <= count * (UNIT - 1), 6013)
    require((count and q and generation) or (not count and values == [0, 0, 0]), 6023)
    require(abs(q) <= cap and BPS * (3 * 10**21 * abs(q) + abs(w)) < 2**127, 6024)
    require(generation <= MAX_WORD and count < 2**32, 6010)
    put(page, 33, (occupied | mask) if count else (occupied & ~mask))
    struct.pack_into("<IQ", page, start, count, generation)
    page[start+12:start+60] = b"".join(map(wide, values))
    put(page, 3881 + offset * 8, whole)
    return generation


def receipt(bank):
    ix = bytes(bank["ix"])
    assert ix[:8] == tag("global", "release_position_cash")
    accounts = bank["accounts"]
    keys = [bytes(a["address"]) for a in accounts]
    original = [a["data"] for a in accounts]
    data = list(map(bytearray, original))
    try:
        require(len(accounts) >= 7, "NotEnoughAccountKeys")
        require(len(ix) >= 16, "InvalidInstructionData")
        writers = {keys[i] for i in (2, 3, 5, 6)}
        require(writers.isdisjoint(keys[7:]), 2040)
        require(len(keys) - 7 <= 64, 6011)
        require(len(set(keys[7:])) == len(keys) - 7, 6008)
    except Rejected as exc:
        return dict(error=exc.args[0], post=original, events=[], funds=bank["funds"],
                    owners=[a["program"] for a in accounts], attempts=[])
    amount = word(ix, 8)
    _, d, m, p, layout, rec, ledger = data[:7]
    market = bytes(p[53:57])
    now = int(bank["slot"])
    extras = set(range(7, len(data)))
    assert len(set(keys[:7])) == 7
    assert accounts[0]["signer"] and m[42:74] == keys[0] and m[10:42] == keys[1]
    assert p[10:42] == keys[2] and rec[10:42] == keys[3] and layout[42:46] == market
    assert all(accounts[i]["writable"] for i in (2, 3, 5, 6))
    events = []

    def fetch(fault, *seeds):
        address = next((bytes(a["address"]) for a in bank["pdas"]
                        if list(map(bytes, a["seeds"])) == list(seeds)), None)
        require(address in keys[7:], fault)
        i = keys.index(address, 7)
        extras.discard(i)
        assert accounts[i]["program"] == bank["clearing"]
        return data[i]

    def page(location):
        page_id, _ = location
        raw = fetch(6022, b"tick", market, bytes([int(q < 0)]), bytes(rec[79:81]),
                    page_id.to_bytes(8, "little", signed=True))
        assert len(raw) == 4393 and word(raw, 25) == 1
        return raw

    def place(location, generation):
        page_id, offset = location
        return struct.pack("<BBqBQQ", 1, int(q < 0), page_id, offset, 1, generation)

    try:
        state = fetch(6027, b"mstate", market)
        risk = fetch(6027, b"risk_snap", bytes(d[10:12]), market)
        require(word(state, 42) == word(risk, 169) and word(risk, 230), 6018)
        require(0 <= now - word(risk, 119) <= 4000 and 0 <= now - signed(risk, 127, 8) <= 600, 6018)
        require(now < signed(risk, 205, 8), 6019)
        price, index = signed(risk, 135) * 10**6, signed(risk, 181)
        rate = int.from_bytes(risk[177:179], "little")
        cash, fraction, held = word(p, 45), word(p, 149), word(p, 137)
        orders = int.from_bytes(p[145:149], "little")
        q = signed(p, 57, 8)
        leg = Leg(q, Fraction(signed(p, 65), q or 1), signed(p, 81) // (q or 1),
                  signed(p, 97), signed(p, 113))
        indexed = 2 if orders else int(q != 0)
        require(rec[81] == indexed, 6023)
        width = word(layout, 46)
        if indexed == 1:
            src, old = contribution(leg, cash, fraction, width)
            source = page(src)
            generation = word(source, 45 + 60 * src[1])
            require(rec[81:108] == place(src, generation) and generation, 6023)
        leg.realize_funding(index)
        leg.net_realized()
        due = max(0, -leg.trading - leg.funding)
        debit = ceil(Fraction(due, UNIT))
        leg.apply_subatoms(-due)
        loss = max(0, -leg.open_pnl(price) - leg.trading - leg.funding)
        initial = ceil(Fraction(abs(q) * price * rate, BPS * UNIT))
        left, right = cash - amount - debit, word(m, 83) + amount
        require(amount and left >= held + initial + ceil(loss / UNIT), 6012)
        require(right <= LIMIT, 6009)
        require(not held or orders, 6012)
        if indexed == 1:
            dst, new = contribution(leg, left, fraction, width)
            target = page(dst)
        seq = advance(rec, 108)
        checkpoint = wide(leg.checkpoint * q)
        if due:
            shard = fetch(6027, b"settle", market, bytes(2))
            active, fees, pool = struct.unpack_from("<QQQ", ledger, 44)
            require(active >= debit and active + fees + pool <= LIMIT, 6013)
            put(ledger, 44, active - debit)
            put(ledger, 60, pool + debit)
            dust = debit * UNIT - due
            for i, credit in [(48, due), (64, dust)]:
                shard[i:i+16] = wide(int.from_bytes(shard[i:i+16], "little") + credit)
            revision = advance(shard, 80)
            events.append(list(tag("event", "WithdrawalCollection") + bytes([7]) +
                               keys[1] + market + keys[3] + struct.pack("<QQ", revision, debit) +
                               p[57:81] + p[97:129] + p[81:97] + checkpoint + wide(due) +
                               wide(dust) + shard[48:80]))
        require(not extras, 6028)
        if indexed == 1:
            cap = word(layout, 56)
            if dst != src:
                update(source, src[1], old, None, cap)
            generation = update(target, dst[1], old if dst == src else None, new, cap)
            after = place(dst, generation)
            members = rec[81:108] + b"".join(map(wide, old)) + after + b"".join(map(wide, new))
        else:
            after, members = bytes([indexed]) + bytes(26), bytes(2)
        events.append(list(tag("event", "TickMembershipChanged") + bytes([7]) + keys[1] +
                           rec[75:81] + keys[3] + struct.pack("<Q", seq) + members))
        rec[81:108] = after
        p[81:129] = checkpoint + wide(leg.trading) + wide(leg.funding)
        put(p, 45, left)
        put(m, 83, right)
        revision = advance(m, 101)
        if debit:
            advance(ledger, 68)
        events.append(list(struct.pack(
            "<8sB32sQQB32s32s32sQQQ", tag("event", "CustodyMovement"), 7, keys[1],
            now, revision, 2, keys[0], keys[3], keys[2], amount, left, right)))
        error, post = None, list(map(list, data))
    except Rejected as exc:
        error, post = exc.args[0], original
    return dict(error=error, post=post, events=events, funds=bank["funds"],
                owners=[a["program"] for a in accounts], attempts=[])


if __name__ == "__main__":
    for line in sys.stdin:
        print(json.dumps(receipt(json.loads(line)), separators=(",", ":")))
