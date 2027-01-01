"""Schema-7 liquidation with a complete interval, marked receiver and backed reserves.

Read the supplied page and the receiver's exact position independently. Use
rational average entries for partial closes. All emissions and attempted inner
calls are observable even when no account updates commit.
"""
from copy import deepcopy
from fractions import Fraction
from math import ceil, floor
from struct import pack, unpack_from

from adl_permit import current, position
from cash_receipts import put, signed, wide
from ledger import Rejected, require
from market_reserves import TOKEN, little
from owner import tag, word
from receipt_final import CAP, MAX, QUANTUM, SCALE, active, integer, wide as unsigned
from release_receipts import update


RECORDS = ((1, "Domain", 82), (2, "Market", 83), (3, "MarketInsurance", 92),
           (7, "CashLedger", 76), (10, "SettlementShard", 88), (11, "InsuranceJournal", 204),
           (13, "MarketState", 51), (14, "MarketRiskEntry", 243), (15, "RiskLayout", 64),
           (16, "Margin", 162), (17, "Isolated", 157), (18, "ExecutionRecord", 124),
           (19, "BackstopCapacity", 127))


def transfer(q, price, index, ip, capacity, rate):
    """The transfer cannot change the receiver's net claim at the snapshot."""
    old = signed(ip, 57, 8)
    count = q+old
    basis, checkpoint, trading, funding = (signed(ip, i) for i in (65, 81, 97, 113))
    cash = word(ip, 45)*SCALE + word(ip, 149)
    require(word(ip, 149) < SCALE and cash <= CAP*SCALE, 6011)
    limits, reserved, stress = unpack_from("<QQQ", capacity, 78)
    require(1 <= limits <= 10**8 and abs(count)+reserved <= limits and stress <= CAP, 6011)
    funding += checkpoint-old*index
    claim = old*price-basis+funding+trading
    gain = 0
    if old*q < 0:
        close = min(abs(q), abs(old)) * (1 if old > 0 else -1)
        gain = floor(close * (price-Fraction(basis, old)) / QUANTUM) * QUANTUM
    basis += q*price+gain
    trading += gain
    require(max(abs(trading), abs(funding)) <= 10**32, 6011)
    assert count*price-basis+funding+trading == claim
    required = ceil(Fraction(abs(count)*price*rate, 10_000*SCALE))
    eligible = cash + min(0, claim) - word(ip, 137)*SCALE
    require(eligible >= (required+stress)*SCALE, 6011)
    return count, basis, count*index, trading, funding, cash


def reserves(q, w, lo, hi, price, index, rate, cash, pool, insurance):
    mark = price-index
    require((mark-lo if q > 0 else hi-mark)*10_000 <= price*rate, 6039)
    a, b = integer(lo*q, 6010), integer(hi*q, 6010)
    require(a <= w < b if q > 0 else b < w <= a, 6011)
    eq = integer(q*mark-w, 6010)
    low, high = sorted((integer(q*mark-a, 6010), integer(q*mark-b, 6010)))
    exact = low >= 0 or high <= 0
    loss = max(0, -eq) if exact else -low
    claim = max(0, eq) if exact else min(high, integer(eq+loss, 6010))
    require(max(cash, pool, loss, claim) <= CAP*SCALE and insurance <= CAP, 6011)
    draw = -(-loss//SCALE)
    require(draw <= insurance, 6037)
    total = pool + cash + draw*SCALE
    refund = draw*SCALE - (loss if exact else 0)
    free = total - claim - refund
    require(free >= 0, 6035)
    require(total <= CAP*SCALE, 6011)
    assert free + claim + refund - pool == cash + draw*SCALE
    return draw, claim, refund, eq, loss, free


def cohort_close(bank):
    rows, calls, events = bank["accounts"], [], []
    keys = [bytes(r["address"]) for r in rows]
    data = [bytes(r["data"]) for r in rows]
    funds = [int(r["lamports"]) for r in rows]
    owners = [bytes(r["program"]) for r in rows]
    ix, pid = bytes(bank["ix"]), bytes(bank["program"])
    derived = {tuple(map(bytes, a["seeds"])): bytes(a["address"]) for a in bank["pdas"]}
    table = {s[:-1]: (address, s[-1]) for s, address in derived.items()}
    post = deepcopy(rows)
    updated = list(map(bytearray, data))

    def pda(i, *seeds):
        require(derived.get(seeds) == keys[i], "InvalidSeeds")

    def has(i, off, j):
        require(data[i][off:off+32] == keys[j], 2001)

    def advance(i, off):
        require(word(data[i], off) < MAX, 6010)
        put(updated[i], off, word(data[i], off)+1)

    def find(i, *seeds):
        bump = next((s[-1] for s in derived if s[:-1] == seeds), None)
        require(bump is not None and derived[seeds + (bump,)] == keys[i], "InvalidSeeds")
        return bump

    def cpi(program, payload, *indices):
        calls.append(dict(program=list(program), data=list(payload),
                          accounts=[list(keys[i]) for i in indices]))

    def create(i, length, *seeds):
        bump = find(i, *seeds)
        require(rows[i]["writable"], "PrivilegeEscalation")
        owner = pid
        size = little(length)
        due = max(0, bank["base"] + length * bank["rate"] - funds[i])
        if funds[i]:
            if due:
                cpi(bytes(32), little(2, 4) + little(due), 0, i)
                require(funds[0] >= due, 1)
            cpi(bytes(32), little(8, 4) + size, i)
            require(bytes(rows[i]["program"]) == bytes(32) and not rows[i]["data"], 0)
            cpi(bytes(32), little(1, 4) + owner, i)
        else:
            cpi(bytes(32), bytes(4) + little(due) + size + owner, 0, i)
            require(funds[0] >= due, 1)
        funds[0] -= due
        funds[i] += due
        return bump

    try:
        require(ix[:8] == tag("global", "liquidate_cohort"), "InvalidInstructionData")
        require(len(rows) >= 23, "NotEnoughAccountKeys")
        require(len(ix) >= 68, "InvalidInstructionData")
        require(rows[0]["signer"], "MissingRequiredSignature")
        writers = (0, 3, 6, 7, 9, 10, 11, 16, 17, 18, 20, 21)
        for i in writers:
            require(keys[:23].count(keys[i]) == 1, 2040)
            if i < 20:
                require(rows[i]["writable"], 2000)
        for i, name, size in RECORDS:
            require(funds[i], "UninitializedAccount")
            require(owners[i] == pid, "IllegalOwner")
            require(len(data[i]) >= 8, "AccountDataTooSmall")
            require(len(data[i]) >= size and data[i][:8] == tag("account", name), "InvalidAccountData")
        require(len(data[16]) >= 162 + 96 * int.from_bytes(data[16][150:154], "little")
                and data[14][242] <= 1, "InvalidAccountData")
        require(keys[12] == TOKEN and rows[12]["executable"], 2007)
        require(keys[22] == bytes(32), "IncorrectProgramId" if rows[22]["executable"] else 2007)
        require(owners[4] == TOKEN, "IllegalOwner")
        require(len(data[4]) == 82, "InvalidAccountData")
        for i in (6, 9):
            require(owners[i] == TOKEN, "IllegalOwner")
            require(len(data[i]) >= 165, "AccountDataTooSmall")
            require(len(data[i]) == 165, "InvalidAccountData")
            require(data[i][108] != 0, "UninitializedAccount")

        domain, market, insurance, mint = data[1:5]
        ledger, pool, journal = data[7], data[10], data[11]
        state, risk, layout, ma, ip, rec, capacity = data[13:20]
        did, mid, zero = domain[10:12], market[42:46], bytes(2)
        pda(1, b"domain", did, domain[9:10])
        pda(2, b"market", mid, market[9:10])
        has(2, 10, 1)
        pda(3, b"ins", mid, insurance[9:10])
        has(3, 10, 2)
        require(domain[12:44] == keys[4], 6003)
        pda(5, b"ins_auth", mid, insurance[75:76])
        pda(6, b"ins_vault", mid, keys[4], insurance[74:75])
        require(insurance[42:74] == keys[6], 6013)
        pda(7, b"cash", did, zero, ledger[9:10])
        has(7, 10, 1)
        pda(8, b"vault_auth", did, zero, domain[77:78])
        pda(9, b"vault", did, zero, keys[4], domain[76:77])
        require(domain[44:76] == keys[9], 6003)
        for i in (6, 9):
            require(data[i][:64] == keys[4]+keys[i-1], "InvalidAccountData")
        pda(10, b"settle", mid, zero, pool[9:10])
        has(10, 10, 1)
        pda(11, b"ins_journal", keys[1], mid, zero, journal[9:10])
        has(11, 10, 1)
        has(11, 42, 2)
        has(11, 74, 3)
        require(all(data[i][8] == 7 for i in (1, 2, 3, 7, 10, 11)), 6004)
        require(ledger[42:44] == journal[106:108] == zero and pool[42:48] == mid+zero, 6004)
        rb = create(20, 370, b"receipt", keys[1], ix[8:40], ix[51:52], ix[52:60], ix[60:68])
        gb = create(21, 103, b"receipt_settle", keys[20])
        pda(13, b"mstate", mid, state[9:10])
        require(state[10:42] == keys[2], 2003)
        require(state[8] == 7 and state[50] in (2, 3), 6007)
        pda(14, b"risk_snap", did, mid, risk[9:10])
        require(risk[11:75] == keys[1]+keys[2], 2003)
        require(risk[8] == 7 and risk[75:79] == mid, 6004)
        pda(15, b"risk_layout", mid, layout[9:10])
        require(layout[10:42] == keys[1], 2003)
        require(layout[8] == 7 and layout[42:46] == mid, 6021)
        pda(16, b"margin", ma[42:74], ma[74:78], ma[9:10])
        require(ma[10:42] == keys[1], 2003)
        require(ma[8] == 7 and ma[78:83] == bytes([0, 2, 0, 0, 0]), 6006)
        pda(17, b"iso", keys[16], mid, ip[42:44], ip[9:10])
        require(ip[10:42] == keys[16], 2003)
        require(ip[8] == 7 and not ip[44] and ip[53:57] == mid, 6005)
        pda(18, b"exec", keys[17], rec[9:10])
        require(rec[42:74] == keys[1], 2003)
        require(rec[8] == 7 and rec[10:42] == keys[17], 6023)
        pda(19, b"backstop_cap", keys[16], mid, capacity[9:10])
        require(capacity[8] == 7 and capacity[118] == 1 and capacity[10:78] == keys[16]+keys[17]+mid, 6005)
        require(len(ix) >= 84, "InvalidInstructionData")
        require(all(keys[i] not in keys[23:] for i in writers), 2040)
        require(len(rows) <= 87, 6011)
        require(len(set(keys[23:])) == len(keys)-23, 6008)

        require(not risk[213] and risk[214:222] == ix[68:76], 6020)
        require(rec[108:116] == ix[76:84], 6023)
        shard, side, page_id, off, incarnation, generation = unpack_from("<HBqBQQ", ix, 40)
        width, shards, cap = unpack_from("<QHQ", layout, 46)
        require(incarnation == 1 and off < 64 and side <= 1 and shard < shards, 6021)
        now, slot = int(bank["now"]), int(bank["slot"])
        end = signed(capacity, 110, 8)
        require(now >= 0 and (end == 0 or now < end), 6038)
        price, index = current(state, risk, slot, now)
        initial, maintenance = unpack_from("<HH", risk, 177)
        used = set()

        def page(zone, side, number, origin=None):
            raw_id = pack("<q", number)
            parts = mid, bytes([side]), little(zone, 2), raw_id
            addr, bump = table.get((b"tick", *parts), (None, None))
            require(origin is None or addr == origin, 6021)
            require(addr in keys[23:], 6022)
            i = keys.index(addr, 23)
            require(rows[i]["writable"], 6028)
            used.add(i)
            return i, bump+b"".join(parts)+little(1)

        def read_cell(index, header, offset):
            raw = updated[index]
            require(owners[index] == pid and not rows[index]["executable"], 6022)
            require(len(raw) == 4393 and raw[:33] ==
                    tag("account", "RiskTickPage")+bytes([7])+header, 6021)
            at = 41 + offset*60
            count, gen = unpack_from("<IQ", raw, at)
            require(bool(word(raw, 33) & (1 << offset)) == bool(count), 6021)
            return at, count, gen

        src, header = page(shard, side, page_id, ix[8:40])
        at, members, gen = read_cell(src, header, off)
        require(members and gen == generation, 6023)
        cell = data[src][at:at+60]
        q, w, cash = signed(cell, 12), signed(cell, 28), integer(unsigned(cell, 44), 6010)
        atoms = word(data[src], 3881+8*off)
        require(not (rec[81] == 1 and rec[79:81]+rec[82:108] == ix[40:68]), 6008)
        pool_before = integer(unsigned(pool, 48))
        require(side == (q < 0), 6039)
        require(0 < width <= CAP and gen and members <= abs(q) <= 10**8, 6011)
        lo = integer((page_id*64+off)*width*QUANTUM, 6010)
        hi = integer(lo+width*QUANTUM, 6010)
        insurance_before = word(insurance, 76)
        draw, claims, hold, equity, loss, available = reserves(
            q, w, lo, hi, price, index, maintenance, cash, pool_before, insurance_before)
        before = position(ip)
        after = transfer(q, price, index, ip, capacity, initial)
        zone, = unpack_from("<H", rec, 79)
        orders = any(ip[145:149])
        require((rec[81] == 2) == orders, 6023)
        require(not word(ip, 137) or orders, 6012)
        require(rec[74:79] == bytes(1)+mid and zone < shards, 6023)
        require(rec[81] == (2 if orders else int(before[0] != 0)), 6023)
        require(not orders or not any(rec[92:108]), 6023)

        def locate(position, previous):
            qty, basis, cp, t, f, balance = position
            if not qty or orders:
                return None
            weight = basis-cp-t-f-balance
            tick = weight // (qty * width * QUANTUM)
            page_num, offset = divmod(tick, 64)
            require(-2**63 <= page_num < 2**63, 6021)
            loc = pack("<BqBQ", int(qty < 0), page_num, offset, 1)
            if previous:
                require(rec[82:100] == loc and word(rec, 100), 6023)
            i, prefix = page(zone, int(qty < 0), page_num)
            return i, prefix, offset, loc, (qty, weight, balance)

        old, new = locate(before, True), locate(after, False)
        require(word(rec, 108) < MAX, 6010)
        require(len(used) == len(rows)-23, 6028)
        source, vault = (word(data[i], 64) for i in (6, 9))
        active_atoms, fees, settled = unpack_from("<QQQ", ledger, 44)
        allocated = active_atoms + fees + settled
        require(allocated <= min(vault, CAP), 6013)
        require(atoms <= active_atoms and 0 <= cash-atoms*SCALE <= members*(SCALE-1), 6013)
        net = draw*SCALE
        if draw:
            limit, period, gross = unpack_from("<QQQ", journal, 108)
            epoch = word(risk, 197)
            carry = integer(unsigned(journal, 132))
            charged = gross if epoch == period else 0
            require(period <= epoch and gross <= limit <= CAP and charged+draw <= limit, 6037)
            require(insurance_before <= source and vault+draw <= MAX, 6037)
            require(carry < SCALE and pool_before+carry <= min(vault, CAP)*SCALE and
                    pool_before+carry+net <= min(vault+draw, CAP)*SCALE, 6037)
            cpi(TOKEN, bytes([12])+little(draw)+bytes([6]), 6, 4, 9, 5)
            require(data[6][108] == data[9][108] == 1, 17)
            require(mint[44] == 6, 18)
            advance(3, 84)
            advance(11, 196)
            drawn = unsigned(journal, 148)+draw
            require(drawn < 2**128, 6010)
            put(updated[3], 76, insurance_before-draw)
            put(updated[6], 64, source-draw)
            put(updated[9], 64, vault+draw)
            updated[11][116:132] = little(epoch)+little(charged+draw)
            updated[11][148:164] = wide(drawn)

        require(gen < MAX, 6010)
        put(updated[src], 33, word(data[src], 33) & ~(1 << off))
        updated[src][at:at+60] = bytes(4)+little(gen+1)+bytes(48)
        put(updated[src], 3881+8*off, 0)
        require(allocated+draw <= CAP, 6013)
        advance(7, 68)
        advance(10, 80)
        put(updated[7], 44, active_atoms-atoms)
        put(updated[7], 60, settled+atoms+draw)
        updated[10][48:64] = wide(available)
        assert sum(unpack_from("<QQQ", updated[7], 44)) + word(updated[3], 76) == allocated+insurance_before
        assert word(updated[6], 64)+word(updated[9], 64) == source+vault

        parent = keys[1]+mid
        updated[20] = (tag("account", "LiquidationReceipt") + bytes([7]) + rb + parent + ix[8:68]
                       + keys[17] + wide(width*QUANTUM) + wide(price) + wide(index) + risk[177:181]
                       + risk[197:205] + ix[68:76] + little(slot) + cell + little(atoms)
                       + wide(pool_before) + little(draw) + wide(claims) + wide(hold) + wide(equity) + wide(loss))
        updated[21] = (tag("account", "LiquidationSettlement") + bytes([7]) + gb + keys[20]
                       + little(members, 4) + wide(equity) + bytes(33) + little(1))
        assert active(updated[20], updated[21])[:5] == (draw, claims, hold, equity, loss)
        takeover = (tag("event", "CohortTakenOver") + bytes([7]) + parent + keys[20] + ix[8:68]
                    + little(gen+1) + keys[17] + wide(q) + little(members, 4) + wide(cash)
                    + little(atoms) + wide(price) + wide(index) + wide(equity) + wide(claims)
                    + wide(hold) + little(draw) + wide(available) + wide(cash) + wide(cash+net) + wide(net))
        events.append(list(takeover))

        # Retire the old receiver membership and install its post-fill
        # contribution in one edit if the location did not change.
        change = {}
        for entry in (old, new):
            if entry:
                change[entry[:3]] = entry
        next_gen = 0
        for i, header, offset in change:
            _, _, prior = read_cell(i, header, offset)
            previous = old and old[:3] == (i, header, offset)
            following = new and new[:3] == (i, header, offset)
            if previous:
                require(word(rec, 100) == prior, 6023)
            applied = update(updated[i], offset, old[4] if previous else None,
                             new[4] if following else None, cap)
            if following:
                next_gen = applied

        def emit(part, generation):
            if part is None:
                return bytes(1)
            return bytes([1])+part[3]+little(generation)+b"".join(map(wide, part[4]))

        movement = (tag("event", "TickMembershipChanged") + bytes([7]) + parent + little(zone, 2)
                    + keys[17] + little(word(rec, 108)+1) + emit(old, word(rec, 100)) + emit(new, next_gen))
        events.append(list(movement))
        updated[18][81:108] = (bytes([1])+new[3]+little(next_gen) if new
                                else bytes([2 if orders else 0])+bytes(26))
        updated[17][57:129] = pack("<q", after[0])+b"".join(map(wide, after[1:5]))
        if before[0] and before[0]*after[0] <= 0:
            advance(17, 129)
        advance(16, 101)
        advance(18, 108)
        advance(18, 116)
        assert after[0] == q+before[0] and after[-1] == before[-1]
        for i in (20, 21):
            post[i]["program"] = list(pid)
        for r, new_data, balance in zip(post, updated, funds):
            r.update(data=list(new_data), lamports=str(balance))
        return dict(post=post, error=None, calls=calls, events=events)
    except Rejected as exc:
        code, = exc.args
        error = {"Custom": code} if isinstance(code, int) else code
        return dict(error=error, post=rows, calls=calls, events=events)
