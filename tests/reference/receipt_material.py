"""Signed isolated member materialization with exact lane cash and trader dust."""
from copy import deepcopy
from struct import unpack_from

from adl_permit import position
from ledger import Rejected, require
from market_reserves import little
from owner import tag, word
from receipt_final import CAP, MAX, SCALE, active, wide


RECORDS = (("Domain", 82), ("Market", 83), ("Margin", 162), ("Isolated", 157),
           ("ExecutionRecord", 124), ("CashLedger", 76),
           ("LiquidationReceipt", 370), ("LiquidationSettlement", 103))


def signed(value):
    return value.to_bytes(16, "little", signed=True)


def receipt_material(bank):
    rows, calls = bank["accounts"], []
    keys = [bytes(r["address"]) for r in rows]
    data = [bytes(r["data"]) for r in rows]
    owners = [bytes(r["program"]) for r in rows]
    ix, pid = bytes(bank["ix"]), bytes(bank["program"])
    derived = {tuple(map(bytes, a["seeds"])): bytes(a["address"]) for a in bank["pdas"]}

    def pda(i, *seeds):
        require(derived.get(seeds) == keys[i], "InvalidSeeds")

    def has(i, off, j):
        require(data[i][off:off+32] == keys[j], 2001)

    try:
        require(ix[:8] == tag("global", "materialize_receipt"), "InvalidInstructionData")
        require(len(rows) >= 8, "NotEnoughAccountKeys")
        for i in (2, 3, 4, 5, 7):
            require(keys.count(keys[i]) == 1, 2040)
            require(rows[i]["writable"], 2000)
        for i, (name, width) in enumerate(RECORDS):
            require(int(rows[i]["lamports"]), "UninitializedAccount")
            require(owners[i] == pid, "IllegalOwner")
            require(len(data[i]) >= 8, "AccountDataTooSmall")
            require(len(data[i]) >= width and data[i][:8] == tag("account", name), "InvalidAccountData")
        d, m, ma, ip, rec, ledger, r, g = data[:8]
        require(len(ma) >= 162 + int.from_bytes(ma[150:154], "little")*96 and g[94] <= 1, "InvalidAccountData")
        did, mid, zero = d[10:12], m[42:46], bytes(2)
        pda(0, b"domain", did, d[9:10])
        pda(1, b"market", mid, m[9:10])
        has(1, 10, 0)
        require(d[8] == m[8] == 7, 6004)
        pda(2, b"margin", ma[42:74], ma[74:78], ma[9:10])
        has(2, 10, 0)
        require(ma[8] == 7 and not ma[78] and not any(ma[80:83]), 6006)
        pda(3, b"iso", keys[2], mid, ip[42:44], ip[9:10])
        has(3, 10, 2)
        require(ip[8] == 7 and not ip[44] and ip[53:57] == mid, 6005)
        pda(4, b"exec", keys[3], rec[9:10])
        has(4, 42, 0)
        require(rec[8] == 7 and rec[10:42] == keys[3], 6023)
        pda(5, b"cash", did, zero, ledger[9:10])
        has(5, 10, 0)
        require(ledger[8] == 7 and ledger[42:44] == zero, 6004)
        pda(6, b"receipt", r[10:42], r[46:78], r[89:90], r[90:98], r[98:106], r[9:10])
        pda(7, b"receipt_settle", keys[6], g[9:10])
        has(7, 10, 6)
        require(r[8] == g[8] == 7, 6004)
        require(r[10:46] == keys[0]+mid and ma[79] <= 2, 6002)
        require(not rec[74] and rec[75:81] == mid + r[78:80] and rec[81] == 1 and rec[82:108] == r[80:106], 6023)
        q, basis, checkpoint, trading, funding, funded = position(ip)
        weight = basis - funded - trading - funding - checkpoint
        _, claims, _, equity, deficit, left, paid, debt, _ = active(r, g)
        width, mark = wide(r, 138, True), wide(r, 154, True)-wide(r, 170, True)
        require(q and not word(ip, 137) and (q < 0) == (r[80] == 1) and 1 <= width <= 10**21, 6023)
        page, offset = divmod(weight // (q*width), 64)
        require(page == unpack_from("<q", r, 81)[0] and offset == r[89], 6023)
        value = q*mark-weight
        credit, cancelled = max(value, 0), max(-value, 0)
        after = wide(g, 46, True) - value
        require(left and paid+credit <= claims and debt+cancelled <= deficit and (left > 1 or not after), 6023)
        seq = [(2, 101), (3, 129), (4, 108), (4, 116), (5, 68), (7, 95)]
        trader = not ma[79]
        prior = 0
        if trader:
            require(not word(ip, 149), 6006)
            seeds = (b"trader_residual", keys[0], ma[42:74], zero)
            expected = next((a for s, a in derived.items() if s[:-1] == seeds), None)
            require(expected in keys[8:], 6002)
            k = keys.index(expected, 8)
            require(rows[k]["writable"], 6028)
            balance = data[k]
            require(owners[k] == pid and not rows[k]["executable"] and len(balance) == 100 and
                    balance[:8] == tag("account", "TraderResidualBalance"), 6004)
            require(balance[8] == 7 and balance[10:76] == keys[0]+ma[42:74]+zero, 6002)
            prior = wide(balance, 76)
            require(prior < SCALE and credit <= CAP*SCALE, 6013)
            seq.append((k, 92))
        whole, dust = divmod(prior+credit, SCALE)
        if trader:
            require(word(ma, 83)+whole <= CAP, 6010)
        require(len(rows) == 8+int(trader), 6028)
        active_cash, fees, settled = unpack_from("<QQQ", ledger, 44)
        require(active_cash+fees+settled <= CAP and whole <= settled, 6013)
        require(all(word(data[i], off) < MAX for i, off in seq), 6010)
    except Rejected as exc:
        code, = exc.args
        error = {"Custom": code} if isinstance(code, int) else code
        return dict(error=error, post=rows, calls=calls, events=[])

    # Only whole reclassified atoms enter active cash. The rest stays in settlement custody.
    journal = (cancelled-credit, -credit, -cancelled)
    assert journal[0]-journal[1]+journal[2] == 0
    assert after == equity - (paid+credit) + (debt+cancelled)
    assert whole*SCALE+dust == credit+prior and 0 <= dust < SCALE
    assert (active_cash+whole) + fees + (settled-whole) == active_cash+fees+settled
    post = deepcopy(rows)
    for i, off in seq:
        post[i]["data"][off:off+8] = little(word(data[i], off)+1)
    if trader:
        post[2]["data"][83:91] = little(word(ma, 83)+whole)
        post[8]["data"][76:92] = little(dust, 16)
    else:
        post[3]["data"][149:157] = little(dust)
    post[3]["data"][45:53] = little(0 if trader else whole)
    post[3]["data"][57:129] = bytes(72)
    post[4]["data"][81:108] = bytes(27)
    post[5]["data"][44:52] = little(active_cash+whole)
    post[5]["data"][60:68] = little(settled-whole)
    post[7]["data"][42:94] = little(left-1, 4) + signed(after) + signed(paid+credit) + signed(debt+cancelled)
    header = bytes([7])+keys[0]+mid
    removed = (tag("event", "TickMembershipChanged")+header+r[78:80]+keys[3]+little(word(rec, 108)+1)
               + bytes([1])+r[80:90]+little(1)+r[98:106]+signed(q)+signed(weight)+signed(funded)+bytes([0]))
    event = (tag("event", "ReceiptMemberSettled")+header+keys[6]+keys[3]+ip[57:65]+signed(credit)
             + signed(cancelled)+signed(after)+little(left-1, 4)+little(word(g, 95)+1)
             + b"".join(map(signed, journal)))
    return dict(error=None, post=post, calls=calls, events=[list(removed), list(event)])
