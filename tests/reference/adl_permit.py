"""Local schema-7 permit issuance, without executing an ADL pair."""
from copy import deepcopy
from struct import unpack_from

from ledger import Rejected, require
from market_reserves import little
from owner import tag, word


SCALE, QUANTUM, SCALE_PRICE = 10**12, 10**6, 10**21
ZERO = bytes(32)
HEADERS = (("Domain", 82), ("Market", 83), ("MarketState", 51), ("Role", 88),
           ("MarketRiskEntry", 243), ("DefaultCase", 198), ("Margin", 162),
           ("Isolated", 157), ("RiskLayout", 64), ("ExecutionRecord", 124))


def num(data, offset, n=8):
    return int.from_bytes(data[offset:offset+n], "little", signed=True)


def current(st, risk, slot, now):
    require(risk[8] == 7, 6004)
    require(risk[10] in (1, 2) and word(risk, 230) > 0 and risk[169:177] == st[42:50], 6018)
    require(0 <= slot - word(risk, 119) <= 4000 and num(risk, 127) >= 0 and
            0 <= now - num(risk, 127) <= 600, 6018)
    require(num(risk, 205) > now, 6019)
    require(risk[213] <= 2 and word(risk, 214) > 0 and
            (risk[213] == 0 or word(risk, 222) > 0), 6020)
    price, index = num(risk, 135, 16) * QUANTUM, num(risk, 181, 16)
    initial, maintenance = unpack_from("<HH", risk, 177)
    require(-2**127 <= price < 2**127, 6010)
    require(QUANTUM <= price <= SCALE_PRICE and abs(index) <= SCALE_PRICE and
            maintenance < 10000 and maintenance <= initial <= 10000, 6007)
    return price, index


def position(ip):
    q = num(ip, 57)
    basis, checkpoint, trading, funding = (num(ip, i, 16) for i in (65, 81, 97, 113))
    require(abs(q) <= 10**8 and max(abs(trading), abs(funding)) <= 10**32, 6010)
    if q:
        require(q * basis > 0 and abs(q) * QUANTUM <= abs(basis) <= abs(q) * SCALE_PRICE
                and not basis % QUANTUM and not checkpoint % q
                and abs(checkpoint) <= abs(q) * SCALE_PRICE, 6010)
    else:
        require(basis == checkpoint == 0, 6010)
    fraction = word(ip, 149)
    cash = word(ip, 45) * SCALE + fraction
    require(fraction < SCALE and cash <= 10**27, 6013)
    return q, basis, checkpoint, trading, funding, cash


def verify(page, loc, off, generation, member):
    """A read-only generation witness checks hypothetical removal.
    No reclassification of whole-atom allocations is attempted here.
    """
    require(len(page) == 4393 and page[:8] == tag("account", "RiskTickPage")
            and page[8:33] == bytes([7]) + loc + little(1), 6021)
    start = 41 + 60 * off
    count, cohort = unpack_from("<IQ", page, start)
    require(bool(word(page, 33) & (1 << off)) == bool(count), 6021)
    lots, weight = num(page, start+12, 16), num(page, start+28, 16)
    balance = int.from_bytes(page[start+44:start+60], "little")
    q, w, cash = member
    require(count > 0 and cohort == generation and lots * q > 0, 6023)
    lots -= q
    weight -= w
    balance -= cash
    require(-2**127 <= weight < 2**127 and balance >= 0, 6010)
    require((lots == weight == balance == 0) if count == 1 else lots * q > 0, 6023)
    require((abs(lots) * 3 * SCALE_PRICE + abs(weight)) * 10000 < 2**127, 6024)


def membership(rows, program, book, mid, ip, layout, record, leg):
    shard = record[79:81]
    require(int.from_bytes(shard, "little") < int.from_bytes(layout[54:56], "little"), 6023)
    orders = any(ip[145:149])
    if record[81] == 2:
        require(record[92:108] == bytes(16) and orders, 6023)
        require(not rows, 6028)
        return
    q, basis, checkpoint, trading, funding, cash = leg
    width = word(layout, 46)
    require(1 <= width <= 10**15, 6021)
    w = basis - cash - trading - funding - checkpoint
    page, off = divmod(w // (q * width * QUANTUM), 64)
    require(-2**63 <= page < 2**63, 6021)
    side, page_id = bytes([int(q < 0)]), page.to_bytes(8, "little", signed=True)
    generation = word(record, 100)
    require(not orders and record[81] == 1 and record[82:91] == side + page_id and
            record[91] == off and word(record, 92) == 1 and generation, 6023)
    key, bump = book.get((b"tick", mid, side, shard, page_id), (None, None))
    account = next((a for a in rows if bytes(a["address"]) == key), None)
    require(account and bytes(account["program"]) == program and not account["executable"], 6022)
    verify(bytes(account["data"]), bump + mid + side + shard + page_id, off, generation, (q, w, cash))
    require(len(rows) == 1, 6028)


def authorize_emergency_adl(bank):
    rows, calls, events = bank["accounts"], [], []
    keys = [bytes(r["address"]) for r in rows]
    funds = [int(r["lamports"]) for r in rows]
    data = [bytes(r["data"]) for r in rows]
    ix, pid = bytes(bank["ix"]), bytes(bank["program"])
    now = int(bank["now"])
    derived = {tuple(map(bytes, a["seeds"])): bytes(a["address"]) for a in bank["pdas"]}
    book = {s[:-1]: (key, s[-1]) for s, key in derived.items()}

    def pda(i, *seeds):
        require(derived.get((*seeds, data[i][9:10])) == keys[i], "InvalidSeeds")

    def has(i, at, j):
        require(data[i][at:at+32] == keys[j], 2001)

    def system(payload, *indices):
        calls.append(dict(program=list(ZERO), data=list(payload), accounts=[list(keys[i]) for i in indices]))

    try:
        require(ix[:8] == tag("global", "authorize_emergency_adl"), "InvalidInstructionData")
        require(len(rows) >= 13, "NotEnoughAccountKeys")
        require(len(ix) >= 16, "InvalidInstructionData")
        require(rows[0]["signer"] and rows[0]["writable"], "MissingRequiredSignature")
        require(keys[0] not in keys[1:13] and keys[:13].count(keys[11]) == 1, 2040)
        for i, (name, length) in enumerate(HEADERS, 1):
            require(funds[i], "UninitializedAccount")
            require(bytes(rows[i]["program"]) == pid, "IllegalOwner")
            require(len(data[i]) >= 8, "AccountDataTooSmall")
            require(data[i][:8] == tag("account", name) and len(data[i]) >= length, "InvalidAccountData")
        require(len(data[7]) >= 162 + 96 * int.from_bytes(data[7][150:154], "little")
                and data[5][242] <= 1, "InvalidAccountData")
        require(keys[12] == ZERO and rows[12]["executable"], 2007)

        domain, market, state, role, risk, case, margin, ip, layout, rec = data[1:11]
        did, mid = domain[10:12], market[42:46]
        address, bump = book.get((b"adl_auth", keys[6], keys[4], ix[8:16]), (None, None))
        require(address == keys[11], "InvalidSeeds")
        require(rows[11]["writable"], "PrivilegeEscalation")
        due = max(0, bank["base"] + 208 * bank["rate"] - funds[11])
        if funds[11]:
            if due:
                system(little(2, 4) + little(due), 0, 11)
                require(funds[0] >= due, 1)
            system(little(8, 4) + little(208), 11)
            require(bytes(rows[11]["program"]) == ZERO and not data[11], 0)
            system(little(1, 4) + pid, 11)
        else:
            system(bytes(4) + little(due) + little(208) + pid, 0, 11)
            require(funds[0] >= due, 1)

        pda(1, b"domain", did)
        pda(2, b"market", mid)
        has(2, 10, 1)
        require(domain[8] == market[8] == 7, 6004)
        pda(3, b"mstate", mid)
        has(3, 10, 2)
        require(state[8] == 7 and state[50] in (2, 3), 6007)
        pda(4, b"role", did, mid, bytes([2]), keys[0])
        has(4, 10, 1)
        require(role[8] == 7 and role[78] == 2 and role[87] == 1 and
                role[42:78] == keys[0]+mid, 6001)
        pda(5, b"risk_snap", did, mid)
        has(5, 11, 1)
        has(5, 43, 2)
        require(risk[8] == 7 and risk[75:79] == mid and risk[213] == 1, 6020)
        pda(6, b"default_case", keys[1], mid, risk[222:230])
        has(6, 10, 1)
        require(case[8] == 7 and case[42:62] == mid+risk[222:230]+risk[214:222], 6034)
        pda(7, b"margin", margin[42:74], margin[74:78])
        has(7, 10, 1)
        require(margin[8] == 7 and not margin[78] and not any(margin[80:83]), 6006)
        pda(8, b"iso", keys[7], mid, ip[42:44])
        has(8, 10, 7)
        require(case[62:94] == keys[8], 6034)
        require(ip[8] == 7 and ip[44] == 0 and ip[53:57] == mid, 6005)
        pda(9, b"risk_layout", mid)
        has(9, 10, 1)
        require(layout[8] == 7 and layout[42:46] == mid, 6021)
        pda(10, b"exec", keys[8])
        has(10, 42, 1)
        require(rec[8] == 7 and rec[10:42] == keys[8] and rec[74] == 0 and rec[75:79] == mid, 6023)
        require(len(ix) >= 89 and ix[88] <= 1 and len(ix) >= 89 + 32 * ix[88], "InvalidInstructionData")
        require(not any(k in (keys[0], keys[11]) for k in keys[13:]), 2040)
        require(len(rows) <= 77, 6011)
        require(len(set(keys[13:])) == len(keys[13:]), 6008)
        require(any(ix[16:48]) and any(ix[56:88]) and now < num(ix, 48) <= num(role, 79), 6001)
        require(num(case, 166) and num(case, 182, 16) > 0 and case[94:102] == ip[129:137] and num(ip, 57), 6034)

        price, index = current(state, risk, int(bank["slot"]), now)
        leg = position(ip)
        membership(rows[13:], pid, book, mid, ip, layout, rec, leg)
        q, basis, checkpoint, trading, funding, cash = leg
        equity = cash + q * price - basis + trading + funding + checkpoint - q * index
        require(equity < 0, 6033)
        nominee = ix[88:89 + ix[88]*32]
        event = (tag("event", "AdlAuthorized") + bytes([7]) + keys[1] + mid + case[46:54]
                 + keys[6] + keys[11] + keys[0] + ix[16:88] + nominee + little(-equity, 16))
        events.append(list(event))
        require(funds[0] - due >= bank["base"] or funds[0] == due or due == 0, "InsufficientFundsForRent")
    except Rejected as exc:
        code, = exc.args
        error = {"Custom": code} if isinstance(code, int) else code
        return dict(error=error, post=rows, calls=calls, events=events)

    permit = (tag("account", "AdlAuthorization") + bytes([7]) + bump + keys[1] + mid + keys[6]
              + keys[4] + nominee + ix[16:48] + ix[8:16] + ix[48:56] + ip[129:137]
              + risk[214:222] + bytes(1))
    post = deepcopy(rows)
    post[0]["lamports"] = str(funds[0]-due)
    post[11].update(data=list(permit.ljust(208, b"\0")), program=list(pid), lamports=str(funds[11]+due))
    return dict(error=None, post=post, calls=calls, events=events)
