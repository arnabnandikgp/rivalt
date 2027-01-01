"""Schema-7 maker adjustments from initialized positions, serialized inputs and PDA responses."""
from copy import deepcopy
from fractions import Fraction
from math import ceil
import struct

from cash_receipts import UNIT, put, signed, wide
from ledger import BPS, Leg, Rejected, require
from owner import LIMIT, MAX_WORD, advance, clear, portfolio, tag, word
from release_receipts import contribution, update


def collection(debt, remainder):
    """Pay full atoms first. The outstanding part of a tail costs one atom."""
    whole, tail = divmod(debt, UNIT)
    after = max(0, remainder - tail)
    extra = max(0, tail - remainder)
    atoms = whole + int(extra > 0)
    dust = UNIT - extra if extra else 0
    assert atoms * UNIT + remainder == debt + dust + after
    return atoms, after, dust


def adjust(bank):
    ix = bytes(bank["ix"])
    assert ix[:8] == tag("global", "adjust_maker_capital")
    rows = bank["accounts"]
    keys = [bytes(a["address"]) for a in rows]
    data = [bytearray(a["data"]) for a in rows]
    addresses = {tuple(map(bytes, p["seeds"])): bytes(p["address"]) for p in bank["pdas"]}
    extra = set(range(9, len(keys)))
    slot, now = int(bank["slot"]), int(bank["time"])
    events = []

    def address(i, *parts):
        require(addresses.get((*parts, bytes(data[i][9:10]))) == keys[i], "InvalidSeeds")

    def fetch(fault, writable, name, *parts):
        target = next((v for k, v in addresses.items() if k[:-1] == parts), None)
        require(target in keys[9:], fault)
        i = keys.index(target, 9)
        extra.discard(i)
        require(not writable or rows[i]["writable"], 6028)
        assert rows[i]["program"] == bank["program"]
        assert data[i][:8] == tag("account", name) and data[i][8] == 7
        return data[i]

    def page(coord):
        pid, _ = coord
        return fetch(6022, True, "RiskTickPage", b"tick", mid, bytes([int(q < 0)]),
                     bytes(rec[79:81]), struct.pack("<q", pid))

    def location(coord, generation):
        return struct.pack("<BBqBQQ", 1, int(q < 0), *coord, 1, generation)

    def emit(name, payload):
        events.append(list(tag("event", name) + b"\x07" + payload))

    try:
        require(len(keys) >= 9, "NotEnoughAccountKeys")
        require(rows[0]["signer"], "MissingRequiredSignature")
        require(len(set(keys[:9])) == 9, 2040)
        _, d, reg, m, lane, ip, budget, layout, rec = data[:9]
        fixed = (("Domain", 82), ("MakerRegistration", 215), ("Margin", 1698),
                 ("MakerLane", 191), ("Isolated", 157), ("ExposureBudget", 76),
                 ("RiskLayout", 64), ("ExecutionRecord", 124))
        for i, (name, size) in enumerate(fixed, 1):
            if i in (3, 4, 5, 8):
                require(rows[i]["writable"], 2000)
            require(rows[i]["program"] == bank["program"], "IllegalOwner")
            require(data[i][:8] == tag("account", name) and len(data[i]) == size, "InvalidAccountData")
            assert data[i][8] == 7
        mid, did, rid = bytes(lane[42:46]), bytes(d[10:12]), bytes(reg[10:14])
        address(1, b"domain", did)
        address(2, b"maker", rid)
        address(3, b"margin", keys[0], rid)
        address(4, b"maker_cap", rid, mid, bytes(2))
        address(5, b"iso", keys[3], mid, bytes(2))
        address(6, b"exposure_cap", mid, bytes(2))
        address(7, b"risk_layout", mid)
        address(8, b"exec", keys[5])
        require(reg[14:110] == keys[1] + keys[0] + keys[3] and m[10:74] == keys[1] + keys[0], 2001)
        require(lane[10:42] == keys[2] and lane[46:78] == keys[5] and ip[10:42] == keys[3], 2001)
        require(layout[10:42] == rec[42:74] == keys[1], 2001)
        entries, session = portfolio(m)
        require(reg[214] == lane[190] == 1 and m[78:83] == bytes([0, 1, 0, 0, 0]) and
                not session and not word(m, 91) and all(map(clear, entries.values())), 6014)
        require(ip[42:45] == bytes(3) and ip[53:57] == mid, 6014)
        require(layout[42:46] == mid, 6021)
        require(rec[10:42] == keys[5] and not rec[74] and rec[75:79] == mid, 6023)
        require(len(ix) >= 33 and ix[16] <= 1, "InvalidInstructionData")
        amount, into, root_seq, record_seq = struct.unpack_from("<QBQQ", ix, 8)
        require(set(keys[9:]).isdisjoint(keys[i] for i in (3, 4, 5, 8)), 2040)
        require(len(extra) <= 64, 6011)
        require(len(set(keys[9:])) == len(extra), 6008)
        require(root_seq == word(m, 101) and record_seq == word(rec, 108), 6023)
        cash, free, fraction, held = word(ip, 45), word(m, 83), word(ip, 149), word(ip, 137)
        before_cash = (cash + free) * UNIT + fraction
        require(fraction < UNIT and cash * UNIT + fraction <= LIMIT * UNIT, 6013)
        orders = int.from_bytes(ip[145:149], "little")
        q = signed(ip, 57, 8)
        leg = Leg(q, Fraction(signed(ip, 65), q or 1), signed(ip, 81) // (q or 1),
                  signed(ip, 97), signed(ip, 113))
        indexed = 2 if orders else int(q != 0)
        require(rec[81] == indexed, 6023)
        width = word(layout, 46)
        if indexed == 1:
            src, old = contribution(leg, cash, fraction, width)
            source = page(src)
            gen = word(source, 45 + 60 * src[1])
            require(gen and rec[81:108] == location(src, gen), 6023)
        elif indexed == 2:
            require(not any(rec[92:108]), 6023)
        due = dust = 0
        remainder = fraction
        if into:
            require(0 < amount <= free <= LIMIT, 6009)
            cash, free = cash + amount, free - amount
            require(cash * UNIT + fraction <= LIMIT * UNIT, 6009)
        else:
            state = fetch(6027, False, "MarketState", b"mstate", mid)
            risk = fetch(6027, False, "MarketRiskEntry", b"risk_snap", did, mid)
            require(state[10:42] == risk[43:75] and risk[11:43] == keys[1] and risk[75:79] == mid, 6027)
            require(word(state, 42) == word(risk, 169) and word(risk, 230), 6018)
            require(0 <= slot - word(risk, 119) <= 4000 and 0 <= now - signed(risk, 127, 8) <= 600, 6018)
            require(now < signed(risk, 205, 8), 6019)
            require(risk[213] <= 2 and word(risk, 214) and (not risk[213] or word(risk, 222)), 6020)
            price, index = signed(risk, 135) * 10**6, signed(risk, 181)
            im = int.from_bytes(risk[177:179], "little")
            stress = int.from_bytes(budget[50:52], "little")
            require(amount and stress <= BPS and abs(q) + word(lane, 150) <= word(lane, 142), 6012)
            leg.realize_funding(index)
            leg.net_realized()
            due = max(0, -leg.trading - leg.funding)
            debit, remainder, dust = collection(due, fraction)
            leg.apply_subatoms(-due)
            cash, free = cash - debit - amount, free + amount
            gross = Fraction(abs(q) * price, BPS * UNIT)
            loss = max(0, -leg.open_pnl(price) - leg.trading - leg.funding)
            required = held + ceil(gross * im) + ceil(gross * stress)
            require((cash - required) * UNIT + remainder >= loss, 6012)
            require(free <= LIMIT, 6009)
            shard_seq = b"\x00"
            if due:
                ledger = fetch(6013, True, "CashLedger", b"cash", did, bytes(2))
                pool = fetch(6027, True, "SettlementShard", b"settle", mid, bytes(2))
                require(ledger[10:42] == pool[10:42] == keys[1] and pool[42:46] == mid, 6013)
                active, fees, settled = struct.unpack_from("<QQQ", ledger, 44)
                require(active >= debit and active + fees + settled <= LIMIT, 6013)
                put(ledger, 44, active - debit)
                put(ledger, 60, settled + debit)
                for start, delta in [(48, due), (64, dust)]:
                    value = int.from_bytes(pool[start:start+16], "little") + delta
                    require(value < 2**128, 6010)
                    pool[start:start+16] = wide(value)
                shard_seq = b"\x01" + struct.pack("<Q", advance(pool, 80))
                advance(ledger, 68)
            fields = wide(leg.checkpoint * q) + wide(leg.trading) + wide(leg.funding)
            if ip[81:129] != fields or due:
                require(record_seq < MAX_WORD, 6010)
                emit("ClaimChanged", keys[1] + mid + keys[5] + keys[0] + struct.pack("<Q", record_seq + 1)
                     + ip[129:137] + ip[57:65] + wide(price) + wide(index) + ip[65:81] + fields
                     + struct.pack("<Q", cash) + wide(due) + wide(dust) + shard_seq)
            ip[81:129] = fields
        assert (cash + free) * UNIT + remainder + due + dust == before_cash
        require(not held or orders, 6012)
        if indexed == 1:
            dst, new = contribution(leg, cash, remainder, width)
            target = page(dst)
        seq = advance(rec, 108)
        require(not extra, 6028)
        if indexed == 1:
            cap = word(layout, 56)
            if dst != src:
                update(source, src[1], old, None, cap)
            generation = update(target, dst[1], old if dst == src else None, new, cap)
            after = location(dst, generation)
            members = rec[81:108] + b"".join(map(wide, old)) + after + b"".join(map(wide, new))
        else:
            after, members = bytes([indexed]) + bytes(26), bytes(2)
        emit("TickMembershipChanged", keys[1] + rec[75:81] + keys[5] + struct.pack("<Q", seq) + members)
        rec[81:108] = after
        put(ip, 45, cash)
        put(ip, 149, remainder)
        put(m, 83, free)
        lane_seq = advance(lane, 166)
        margin_seq = advance(m, 101)
        if remainder != fraction:
            emit("LaneFractionChanged", keys[1] + keys[5] + mid + ip[129:137] +
                 struct.pack("<QQQ", fraction, remainder, seq))
        movement = (keys[3], keys[5], free, cash) if into else (keys[5], keys[3], cash, free)
        src, dst, left, right = movement
        emit("CustodyMovement", keys[1] + struct.pack("<QQB", slot, margin_seq, 2) + keys[0] +
             src + dst + struct.pack("<QQQ", amount, left, right))
        emit("MakerBudgetChanged", struct.pack("<Q", slot) + keys[1] + mid + keys[4] + keys[5] +
             struct.pack("<QQB", lane_seq, word(budget, 52), lane[190]) + lane[142:158] +
             struct.pack("<QQ", cash, word(budget, 60)))
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows, events
    post = deepcopy(rows)
    for account, image in zip(post, data, strict=True):
        account["data"] = list(image)
    return None, post, events
