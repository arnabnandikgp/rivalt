"""Independent projection for signed cross and isolated placement fixtures.

The fixture authenticates fixed accounts and supplies derived addresses.
Use whole-atom collateral and a single indexed departure at most.
Only the original bank, clock and instruction enter this calculation.
"""
from base64 import b64decode, b64encode
from fractions import Fraction
from hashlib import sha256
from math import ceil
import struct

MAX = (1 << 64) - 1


def tag(name):
    return sha256(name.encode()).digest()[:8]


def read(data, offset, size=8, signed=False):
    field = data[offset:offset+size]
    assert len(field) == size
    return int.from_bytes(field, "little", signed=signed)


def encoded(data):
    return b64encode(data).decode()


def snapshot_error(risk, state, slot, now):
    """First failing condition for an authenticated local-unified entry."""
    if risk[8] != 7:
        return 6004
    if (risk[10] not in (1, 2) or not read(risk, 230) or risk[169:177] != state[42:50]
            or not 0 <= slot-read(risk, 119) <= 4000
            or not max(0, now-600) <= read(risk, 127, signed=True) <= now):
        return 6018
    if now >= read(risk, 205, signed=True):
        return 6019
    if risk[213] > 2 or not read(risk, 214) or (risk[213] and not read(risk, 222)):
        return 6020
    price = read(risk, 135, 16, signed=True) * 10**6
    if not -(2**127) <= price < 2**127:
        return 6010
    initial, maintenance = struct.unpack_from("<HH", risk, 177)
    if not (10**6 <= price <= 10**21 and abs(read(risk, 181, 16, signed=True)) <= 10**21
            and maintenance < 10000 and maintenance <= initial <= 10000):
        return 6007
    return 0


def portfolio(keys, data, extras, ma, market, slot, now):
    """Resolve the sibling rows using the fixture's market and risk
    identities. Independent of account order, assuming derived addresses."""
    unit = 10**12
    count = read(ma, 150, 4)
    rows = [ma[154+96*i:250+96*i] for i in range(count)]
    ids = [read(row, 0, 4) for row in rows]
    assert ids == sorted(set(ids)) and count <= 16
    assert read(ma, 91) == sum(read(row, 84) for row in rows)
    margin = Fraction()
    debt = Fraction()
    restricted = False
    for key, row in zip(ids, rows, strict=True):
        if key == market:
            continue
        matches = [i for i, a in enumerate(keys) if a in extras and len(data[i]) == 243
                   and read(data[i], 75, 4) == key]
        if not matches:
            return 6027, None
        ri, = matches
        risk = data[ri]
        states = [i for i, a in enumerate(keys) if a in extras and len(data[i]) == 51
                  and data[i][10:42] == risk[43:75]]
        if not states:
            return 6027, None
        si, = states
        extras.remove(keys[ri])
        extras.remove(keys[si])
        assert risk[11:43] == keys[1] and data[si][8] == 7
        if code := snapshot_error(risk, data[si], slot, now):
            return code, None
        if risk[213] and (any(row[4:76]) or any(row[84:96])):
            restricted = True
        q = read(row, 4, signed=True)
        mark = read(risk, 135, 16) * 10**6
        basis, checkpoint, trading, funding = (read(row, i, 16, signed=True)
                                                for i in (12, 28, 44, 60))
        net = trading + funding + checkpoint + q*(mark-read(risk, 181, 16, signed=True))-basis
        debt += Fraction(max(0, -net), unit)
        margin += Fraction(abs(q)*mark*read(risk, 177, 2), 10000*unit)
    index = sum(i < market for i in ids)
    if market not in ids:
        if count == 16:
            return 6011, None
        row = bytearray(96)
        struct.pack_into("<I", row, 0, market)
        struct.pack_into("<Q", row, 76, 1)
        rows.insert(index, row)
    return 0, (rows, index, margin, debt, restricted)


def reservation(row, risk, cash, siblings, delta, limit, fee, reduce,
                other_margin=0, other_debt=0, restricted=False):
    """Hold against aggregate margins and negative claims in exact atoms."""
    unit = 10**12
    tick = 10**6
    q = read(row, 4, signed=True)
    basis, checkpoint, trading, funding = (read(row, i, 16, signed=True)
                                            for i in (12, 28, 44, 60))
    mark = read(risk, 135, 16) * tick
    rate = Fraction(read(risk, 177, 2), 10000)
    index = read(risk, 181, 16, signed=True)
    if reduce and (q*delta >= 0 or abs(delta) > abs(q)):
        return None
    if not fee or ((risk[213] or restricted) and not reduce):
        return None
    # Realization changes the distribution between basis and trading.
    # Only a coefficient bound depends on that distribution.
    accrued = funding + checkpoint - q*index
    realized = 0
    if q*delta < 0:
        close = min(abs(q), abs(delta))
        proceeds = limit * close * (1 if q > 0 else -1)
        realized = (proceeds - ceil(Fraction(basis*close, abs(q)*tick))) * tick
    if abs(q+delta) > 10**8 or max(abs(accrued), abs(trading+realized)) > 10**32:
        return None
    before = trading + accrued + q*mark - basis
    after = before + delta*(mark-limit*tick)
    debt = Fraction(max(0, -before), unit)
    projected = Fraction(max(0, -after), unit)
    initial = ceil(other_margin + Fraction(abs(q)*mark, unit) * rate)
    preview = ceil(other_margin + Fraction(abs(q+delta)*mark, unit) * rate)
    charge = max(0, preview-initial) + max(0, ceil(projected-debt))
    total = siblings + fee + charge
    if total > cash or (not reduce and cash-total < initial+debt+other_debt):
        return None
    return charge, total


def departure(keys, data, extras, rec, pos, market):
    """Single old cohort, no destination. Work only on the tentative bank."""
    unit = 10**12
    q = read(pos, 57, signed=True)
    assert q and rec[81] == 1 and not read(pos, 145, 4)
    cash = read(pos, 45)
    funded = cash*unit + read(pos, 149)
    basis, checkpoint, trade, funding = (read(pos, i, 16, signed=True) for i in (65, 81, 97, 113))
    # Isolated core starts at 53. The checkpoint is followed by trading and funding.
    weighted = basis - funded - checkpoint - trade - funding
    width = read(data[6], 46) * 10**6
    page_id, off = divmod(weighted // (q*width), 64)
    shard, side = read(rec, 79, 2), int(q < 0)
    assert rec[82:100] == struct.pack("<BqBQ", side, page_id, off, 1)
    # The fixture supplies the tick PDA. Its saved identity and contribution
    # are recomputed before changing any count or aggregate.
    pages = [i for i, key in enumerate(keys) if key in extras and len(data[i]) == 4393]
    if not pages:
        return 6022, None
    assert len(pages) == 1
    i, = pages
    extras.remove(keys[i])
    page = data[i]
    assert page[:9] == tag("account:RiskTickPage")+bytes([7])
    assert page[10:33] == struct.pack("<IBHqQ", market, side, shard, page_id, 1)
    at = 41 + 60*off
    count, generation = struct.unpack_from("<IQ", page, at)
    if not count or generation != read(rec, 100):
        return 6023, None
    mask = read(page, 33)
    assert mask & (1 << off)
    if count == 1:
        struct.pack_into("<Q", page, 33, mask ^ (1 << off))
    struct.pack_into("<I", page, at, count-1)
    before = bytes(rec[81:108])
    for delta, amount in ((12, q), (28, weighted), (44, funded)):
        left = read(page, at+delta, 16, signed=True)-amount
        assert count > 1 or left == 0
        page[at+delta:at+delta+16] = left.to_bytes(16, "little", signed=True)
        before += amount.to_bytes(16, "little", signed=True)
    whole = 3881+8*off
    left = read(page, whole)-cash
    assert left >= 0 and (count > 1 or left == 0)
    struct.pack_into("<Q", page, whole, left)
    return 0, before


def placement(bank, instruction, slot, now, legacy, height=1):
    events = []
    exit_input = None

    def reject(code):
        return dict(error={"Custom": code}, post=bank, events=events), None, exit_input

    msg = b64decode(instruction)
    packed = msg[:8] == tag("global:place_packed_order")
    assert packed or msg[:8] == tag("global:place_resting_order")
    keys = [b64decode(row["key"]) for row in bank]
    assert bank[0]["signer"] and all(bank[i]["writable"] for i in (7, 8, 9))
    assert len(keys) == len(set(keys))
    data = [bytearray(b64decode(row["data"])) for row in bank]
    _, _, signing, listing, state, risk, _, ma, rec, dst = data[:10]
    assert [len(x) for x in data[1:9]] == [82, 76, 83, 51, 243, 64, 1698, 124]
    assert ma[78] in (0, 1) and rec[74] == ma[78] and ma[79] == 0 and state[50] == 2
    if height != 1:
        return reject(6025)
    if len(bank) > 74:
        return reject(6011)
    if ma[78] != int(not packed):
        return reject(6006)
    assert len(dst) == (6349 if packed else 390)

    actor, margin, financial = keys[0], keys[7], bytes(rec[10:42])
    explicit, partial, reduce, limit, trigger, trigger_price = struct.unpack_from("<???QBQ", msg, 8)
    (genesis, schema, version, market, buy, qty, all_in, fee, expected_ma, expected_record,
     generation, nonce, expires, until, count) = struct.unpack_from("<32sBHI?8QqI", msg, 28)
    end = 144 + 44*count
    assert len(msg) == end + (16 if packed else 8)
    rev = read(msg, end)
    ident = read(msg, end+8) if packed else read(dst, 42)
    seq, current, next_nonce = read(ma, 101), read(rec, 108), read(rec, 116)
    extras = set(keys[10:])
    index, off = 0, 0
    previous_member = bytes(1)
    if packed:
        if not rev:
            if not seq or ident >> 6 != seq or b64decode(legacy) not in extras:
                return reject(6025)
            extras.remove(b64decode(legacy))
        number, index = divmod(ident % 64, 16)
        assert ident >= 64 and number == dst[106] < 2 and dst[42:74] == financial
        off = 109 + 390*index
    prior = dst[off:off+390]
    previous = 201 + 44*read(prior, 197, 4)
    old_rev = read(prior, previous+8)
    if packed and not rev and any(prior):
        # A newer ID reuses the terminal row at the same address.
        assert prior[:8] == tag("account:RestingOrder") and prior[8] == 7 and prior[9:42] == dst[9:42]
        assert prior[50:82] == financial and not read(dst, 107, 2) & (1 << index)
        assert prior[previous+56] in (2, 3, 4) and 64 <= read(prior, 42) < ident
        assert read(prior, 42) % 64 == ident % 64
        old_rev = 0
    slots = read(ma, 150, 4)
    assert slots <= 16
    others = ()
    if read(ma, 154+96*slots) or rev != old_rev:
        return reject(6025)
    assert not rev or (prior[previous+56] == 1 and read(prior, 42) == ident)
    if not ((trigger == 0 and trigger_price == 0)
            or (trigger in (1, 2) and 0 < trigger_price <= 10**15)):
        return reject(6025)
    makers = list(struct.iter_unpack("<I5Q", msg[144:end]))
    ids = [m[0] for m in makers]
    if not 1 <= len(ids) <= 3 or sorted(set(ids)) != ids or any(min(m[1:5]) == 0 for m in makers):
        return reject(6025)
    allocation = [m[-1] for m in makers]
    if sum(allocation) > MAX:
        return reject(6010)
    if sum(allocation) != (qty if explicit else 0) or sum(x > 0 for x in allocation) > 2:
        return reject(6025)
    if fault := snapshot_error(risk, state, slot, now):
        return reject(fault)
    if packed:
        if financial not in extras:
            return reject(6023)
        extras.remove(financial)
        pos = data[keys.index(financial)]
        assert len(pos) == 157 and pos[10:42] == margin and not read(pos, 149)
        row = pos[53:149]
        cash = read(pos, 45)
        held = read(pos, 137)
        orders = read(pos, 145, 4)
        assert read(pos, 129) == 1
        if rec[81] == 1:
            code, previous_member = departure(keys, data, extras, rec, pos, market)
            if code:
                return reject(code)
        else:
            assert rec[81] == (2 if orders else 0)
    else:
        assert financial == margin and (not rev or slots)
        code, book = portfolio(keys, data, extras, ma, market, slot, now)
        if code:
            return reject(code)
        rows, selected, *others = book
        row = rows[selected]
        cash, held = read(ma, 83), read(ma, 91)
        orders = read(row, 92, 4)
    allowed = actor == ma[42:74] or (actor == ma[109:141] and ma[149] & 1
                                   and now < read(ma, 141, signed=True))
    if not (allowed and genesis == signing[42:74] and schema == version == read(signing, 74, 2) == 7
            and market == read(listing, 42, 4) and expected_ma == seq and expected_record == current
            and generation == 1 and nonce == next_nonce and slot < expires and now < until):
        return reject(6025)
    if packed and not rev and orders >= 32:
        return reject(6011)
    assert not rev or orders > 0
    prior_hold = read(prior, previous+40) + read(prior, previous+48) if rev else 0
    assert prior_hold <= held
    siblings = held - prior_hold
    amounts = reservation(row, risk, cash, siblings, qty if buy else -qty, limit, fee, reduce, *others)
    if amounts is None:
        return reject(6012)
    reserved_risk, total = amounts
    exit_input = (packed, not extras, bytes(ma[:109] + rec), reserved_risk, total)
    # An isolated movement calculates the next execution sequence first.
    # Its log remains visible if account completion or a later advance fails.
    if packed:
        if current == MAX:
            return reject(6010)
        events.append(encoded(tag("event:TickMembershipChanged")
                              + struct.pack("<B32sIH32sQ", 7, keys[1], market, read(rec, 79, 2),
                                            financial, current+1) + previous_member + bytes(1)))
    if extras:
        return reject(6028)
    if max(seq, current, next_nonce) == MAX:
        return reject(6010)
    struct.pack_into("<Q", ma, 101, seq+1)
    struct.pack_into("<QQ", rec, 108, current+1, next_nonce+1)
    if packed:
        struct.pack_into("<QI", pos, 137, total, orders + int(not rev))
        rec[81] = 2
        rec[82:108] = bytes(26)
    else:
        struct.pack_into("<Q", ma, 91, total)
        local_hold = read(row, 84) - prior_hold + reserved_risk + fee
        struct.pack_into("<QI", row, 84, local_hold, orders + int(not rev))
        assert sum(read(r, 84) for r in rows) == total
        struct.pack_into("<I", ma, 150, len(rows))
        end_slots = 154+96*len(rows)
        ma[154:end_slots] = b"".join(rows)
        struct.pack_into("<Q", ma, end_slots, 0)
    terms = struct.pack("<4?QBQQQq", buy, explicit, partial, reduce, limit, trigger, trigger_price,
                        all_in, expires, until)
    tail = struct.pack("<7QB", generation, rev+1, qty, reserved_risk, qty, reserved_risk, fee, 1)
    row = (tag("account:RestingOrder") + struct.pack("<BB32sQ32s32s32sHI", 7, dst[9], margin,
           ident, financial, actor, genesis, version, market) + terms
           + struct.pack("<I", count) + b"".join(struct.pack("<I5Q", *m) for m in makers) + tail)
    if packed:
        struct.pack_into("<H", dst, 107, read(dst, 107, 2) | (1 << index))
        row = row.ljust(390, bytes(1))
    dst[off:off+len(row)] = row
    event = (tag("event:RestingOrderChanged") + struct.pack("<B32s32sQI32s", 7, margin, financial,
             ident, market, actor) + terms + struct.pack("<QQB4Q", generation, rev+1, 1, qty,
                                                         reserved_risk, fee, total))
    events.append(encoded(event))
    post = [dict(a, data=encoded(value)) for a, value in zip(bank, data, strict=True)]
    # Leave both placement amounts to the independent reader and pricing stages.
    prefix = margin + financial + actor + b"L"*16
    suffix = b"R"*16 + msg
    before = prefix + b64decode(bank[9]["data"]) + suffix
    args = [int(packed), index, ident, generation, rev+1]
    lean = (args, [dst[9], *before], encoded(prefix + dst + suffix), "Program data: " + events[-1])
    return dict(error=None, post=post, events=events), lean, exit_input
