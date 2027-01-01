"""Independent cancellation projection for authenticated schema-7 fixture accounts.

Read only the signed arguments, initial bank and clock. The fixture supplies
the address derivations. Isolated arrivals use an empty cell and whole cash,
with one last live order. Keeper cases use one fresh risk row per slot.
"""
from base64 import b64decode
import struct

from flat_placements import MAX, encoded, read, snapshot_error, tag

UNIT = 10**12


def keeper(data, extras, legs, cash, total, slot, now):
    if total > cash:
        return 6027
    equity, maintenance, exposed = cash * UNIT, 0, False
    for leg in legs:
        market = read(leg, 0, 4)
        hits = [i for i in extras if len(data[i]) == 243 and read(data[i], 75, 4) == market]
        if not hits:
            return 6027
        index, = hits
        risk = data[index]
        states = [i for i in extras if len(data[i]) == 51 and data[i][10:42] == risk[43:75]]
        if not states:
            return 6027
        state, = states
        extras.difference_update((state, index))
        fault = snapshot_error(risk, data[state], slot, now)
        if fault:
            return fault
        price = read(risk, 135, 16, signed=True) * 10**6
        q = read(leg, 4, signed=True)
        basis, checkpoint, trade, funding = [read(leg, i, 16, signed=True) for i in (12, 28, 44, 60)]
        equity += q * (price - read(risk, 181, 16, signed=True)) - basis + trade + funding + checkpoint
        maintenance += abs(q) * price * read(risk, 179, 2)
        exposed |= q != 0
    return 0 if equity * 10000 <= maintenance and (exposed or equity < 0) else 6001


def arrival(data, extras, ip, rec, market):
    """The last isolated order re-enters the risk index for an open position."""
    q = read(ip, 57, signed=True)
    cash = read(ip, 45)
    assert q and not read(ip, 149) and rec[81] == 2
    basis, checkpoint, trade, funding = [read(ip, i, 16, signed=True) for i in (65, 81, 97, 113)]
    funded = cash * UNIT
    weighted = basis - funded - checkpoint - trade - funding
    width = read(data[3], 46) * 10**6
    page_id, offset = divmod(weighted // (q * width), 64)
    side, shard = int(q < 0), read(rec, 79, 2)
    pages = [i for i in extras if len(data[i]) == 4393]
    if not pages:
        return None
    index, = pages
    extras.remove(index)
    page = data[index]
    assert page[:9] == tag("account:RiskTickPage") + bytes([7])
    assert page[10:25] == struct.pack("<IBHq", market, side, shard, page_id)
    incarnation = read(page, 25)
    start = 41 + offset * 60
    generation = read(page, start + 4) + 1
    assert not read(page, start, 4) and not (read(page, 33) >> offset & 1)
    assert not read(page, 3881 + 8 * offset)
    struct.pack_into("<Q", page, 33, read(page, 33) | (1 << offset))
    struct.pack_into("<IQ", page, start, 1, generation)
    contribution = b"".join(v.to_bytes(16, "little", signed=True) for v in (q, weighted, funded))
    page[start+12:start+60] = contribution
    struct.pack_into("<Q", page, 3881 + 8 * offset, cash)
    rec[81:108] = struct.pack("<BBqBQQ", 1, side, page_id, offset, incarnation, generation)
    return bytes(rec[81:108]) + contribution


def cancel(bank, instruction, slot, now, *, corrected=False):
    """The historical ELF reads bit 1. The approved F028 rule uses bit 2."""
    msg = b64decode(instruction)
    packed = msg[:8] == tag("global:cancel_packed_order")
    assert packed or msg[:8] == tag("global:cancel_resting_order")
    keys = [b64decode(a["key"]) for a in bank]
    assert len(set(keys)) == len(bank) and bank[0]["signer"]
    assert all(bank[i]["writable"] for i in (4, 5, 6))
    data = [bytearray(b64decode(a["data"])) for a in bank]
    ma, rec, order = data[4:7]
    assert [len(ma), len(rec), len(order)] == [1698, 124, 6349 if packed else 390]
    market = read(data[2], 42, 4)
    isolated = not ma[78]
    expected, current, seq = read(msg, 8), read(rec, 108), read(ma, 101)
    extras = set(range(7, len(data)))
    events = []

    def reject(code):
        return dict(error={"Custom": code}, post=bank, events=events)

    if packed and not isolated:
        return reject(6006)
    ident = read(msg, 16) if packed else read(order, 42)
    at = 0
    if packed:
        index = ident % 16
        if ident < 64 or ident % 64 != 16 * order[106] + index:
            return reject(6025)
        at = 109 + 390 * index
    row = order[at:at+390]
    if read(row, 42) != ident or row[10:42] != keys[4] or row[50:82] != rec[10:42]:
        return reject(6025)
    if read(row, 148, 4) != market:
        return reject(6025)
    tail = 201 + 44 * read(row, 197, 4)
    generation, rev, lots, initial, left, risk, fee, status = struct.unpack_from("<7QB", row, tail)
    expired = slot >= read(row, 181) or now >= read(row, 189, signed=True)
    if isolated:
        idx = keys.index(rec[10:42])
        extras.remove(idx)
        ip = data[idx]
        assert ip[10:42] == keys[4] and len(ip) == 157 and read(ip, 53, 4) == market
        legs, cash, total = [ip[53:149]], read(ip, 45), read(ip, 137)
        parent, pos = ip, 53
    else:
        if rec[10:42] != keys[4] or rec[81]:
            return reject(6023)
        count = read(ma, 150, 4)
        legs = [ma[154+96*i:250+96*i] for i in range(count)]
        markets = [read(leg, 0, 4) for leg in legs]
        assert markets == sorted(set(markets)) and count <= 16
        if market not in markets:
            return reject(6027)
        cash, total = read(ma, 83), read(ma, 91)
        parent, pos = ma, 154 + 96 * markets.index(market)
    if status != 1 or not 0 < left <= lots or risk > initial:
        return reject(6025)
    direct = keys[0] == ma[42:74] or (keys[0] == ma[109:141] and
             ma[149] & (2 if corrected else 1) and now < read(ma, 141, signed=True))
    if not direct and not expired:
        if not isolated and not read(ma, 154 + 96 * len(legs)):
            return reject(6001)
        error = keeper(data, extras, legs, cash, total, slot, now)
        if error:
            return reject(error)
    held = risk + fee
    if rev != expected or rev == MAX or held > total:
        return reject(6025)
    reserved, orders = struct.unpack_from("<QI", parent, pos+84)
    if reserved < held:
        return reject(6013)
    if not orders:
        return reject(6010)
    after = total - held
    struct.pack_into("<QI", parent, pos+84, reserved-held, orders-1)
    if isolated:
        assert orders == 1 and reserved == total
        member = arrival(data, extras, ip, rec, market)
        if member is None:
            return reject(6022)
        if current == MAX:
            return reject(6010)
        events.append(encoded(tag("event:TickMembershipChanged") +
                      struct.pack("<B32sIH32sQ", 7, keys[1], market, read(rec, 79, 2), keys[idx], current+1)
                      + bytes(1) + member))
    else:
        struct.pack_into("<Q", ma, 91, after)
    if extras:
        return reject(6028)
    if current == MAX or seq == MAX:
        return reject(6010)
    struct.pack_into("<Q", rec, 108, current + 1)
    struct.pack_into("<Q", ma, 101, seq + 1)
    terminal = 4 if expired else 3
    struct.pack_into("<7QB", row, tail, generation, rev+1, lots, initial, 0, 0, 0, terminal)
    if packed:
        struct.pack_into("<H", order, 107, read(order, 107, 2) & ~(1 << index))
        row[tail+57:] = bytes(390-tail-57)
    order[at:at+390] = row
    events.append(encoded(tag("event:RestingOrderChanged") +
                  struct.pack("<B32s32sQI32s", 7, keys[4], rec[10:42], ident, market, row[82:114]) +
                  row[152:197] + struct.pack("<QQB4Q", generation, rev+1, terminal, 0, 0, 0, after)))
    post = [dict(a, data=encoded(value)) for a, value in zip(bank, data, strict=True)]
    return dict(error=None, post=post, events=events)
