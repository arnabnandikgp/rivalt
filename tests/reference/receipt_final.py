"""Independent local-unified finalization oracle. Prices and claims are in fine-index units."""
from copy import deepcopy
from struct import unpack_from

from ledger import Rejected, require
from market_reserves import TOKEN, little
from owner import tag, word

CAP, MAX, SCALE, QUANTUM = 10**15, 2**64-1, 10**12, 10**6
RECORDS = ((0, "Domain", 82), (1, "Market", 83), (2, "MarketInsurance", 92),
           (6, "CashLedger", 76), (9, "SettlementShard", 88), (10, "InsuranceJournal", 204),
           (12, "LiquidationReceipt", 370), (13, "LiquidationSettlement", 103))


def wide(raw, off, signed=False):
    return int.from_bytes(raw[off:off+16], "little", signed=signed)


def integer(value, code=6013):
    require(-2**127 <= value < 2**127, code)
    return value


def active(r, g):
    """Reconstruct the immutable interval before using its mutable progress."""
    require(not g[94], 6023)
    page, = unpack_from("<q", r, 81)
    width, price, index = (wide(r, i, True) for i in (138, 154, 170))
    lower = integer((64*page+r[89])*width, 6010)
    upper = integer(lower+width, 6010)
    initial, maintenance = unpack_from("<HH", r, 186)
    members, generation = unpack_from("<IQ", r, 214)
    q, w = wide(r, 226, True), wide(r, 242, True)
    require(0 < members <= abs(q) <= 10**8 and generation and lower < upper, 6013)
    require(QUANTUM <= price <= CAP*QUANTUM and not price % QUANTUM and
            abs(index) <= CAP*QUANTUM and maintenance <= initial <= 10_000 and maintenance < 10_000, 6013)
    y = price-index
    require((y-lower)*10_000 <= price*maintenance if q > 0 else
            (upper-y)*10_000 <= price*maintenance, 6013)
    a, b = integer(lower*q), integer(upper*q)
    require(a <= w < b if q > 0 else b < w <= a, 6013)
    equity = integer(q*y-w)
    lo, hi = sorted((integer(q*integer(y-lower)), integer(q*integer(y-upper))))
    exact = lo >= 0 or hi <= 0
    deficit = max(0, -equity) if exact else -lo
    claim = max(0, equity) if exact else min(hi, integer(equity+deficit))
    cash, before = wide(r, 258), wide(r, 282, True)
    draw = (deficit+SCALE-1)//SCALE
    refund = draw*SCALE - (deficit if exact else 0)
    total = before + cash + draw*SCALE
    require(min(cash, before, claim, deficit) >= 0 and claim+refund <= total <= CAP*SCALE, 6013)
    require(word(r, 298) == draw and
            [wide(r, k, True) for k in (306, 322, 338, 354)] == [claim, refund, equity, deficit], 6013)
    remaining, = unpack_from("<I", g, 42)
    signed, paid, debt = (wide(g, k, True) for k in (46, 62, 78))
    require(0 <= paid <= claim and 0 <= debt <= deficit and remaining <= members and
            (remaining != members or not (paid or debt)) and (remaining or not signed) and
            equity-paid+debt == signed, 6013)
    return draw, claim, refund, equity, deficit, remaining, paid, debt, exact


def receipt_final(bank):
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
        require(ix[:8] == tag("global", "finalize_receipt"), "InvalidInstructionData")
        require(len(rows) >= 14, "NotEnoughAccountKeys")
        for i in (2, 5, 6, 8, 9, 10, 13):
            require(keys.count(keys[i]) == 1, 2040)
            require(rows[i]["writable"], 2000)
        for i, name, width in RECORDS:
            require(int(rows[i]["lamports"]), "UninitializedAccount")
            require(owners[i] == pid, "IllegalOwner")
            require(len(data[i]) >= 8, "AccountDataTooSmall")
            require(len(data[i]) >= width and data[i][:8] == tag("account", name), "InvalidAccountData")
        require(data[13][94] <= 1, "InvalidAccountData")
        require(keys[11] == TOKEN and rows[11]["executable"], 2007)
        require(owners[3] == TOKEN, "IllegalOwner")
        require(len(data[3]) == 82, "InvalidAccountData")
        for i in (5, 8):
            require(owners[i] == TOKEN, "IllegalOwner")
            require(len(data[i]) >= 165, "AccountDataTooSmall")
            require(len(data[i]) == 165, "InvalidAccountData")
            require(data[i][108] != 0, "UninitializedAccount")
        domain, market, insurance, mint = data[:4]
        ledger, pool, journal, r, g = data[6], data[9], data[10], data[12], data[13]
        did, mid, zero = domain[10:12], market[42:46], bytes(2)
        pda(0, b"domain", did, domain[9:10])
        pda(1, b"market", mid, market[9:10])
        has(1, 10, 0)
        pda(2, b"ins", mid, insurance[9:10])
        has(2, 10, 1)
        require(domain[12:44] == keys[3], 6003)
        pda(4, b"ins_auth", mid, insurance[75:76])
        pda(5, b"ins_vault", mid, keys[3], insurance[74:75])
        require(insurance[42:74] == keys[5], 6013)
        pda(6, b"cash", did, zero, ledger[9:10])
        has(6, 10, 0)
        pda(7, b"vault_auth", did, zero, domain[77:78])
        pda(8, b"vault", did, zero, keys[3], domain[76:77])
        require(domain[44:76] == keys[8], 6003)
        for i in (5, 8):
            require(data[i][:64] == keys[3]+keys[i-1], "InvalidAccountData")
        pda(9, b"settle", mid, zero, pool[9:10])
        has(9, 10, 0)
        pda(10, b"ins_journal", keys[0], mid, zero, journal[9:10])
        has(10, 10, 0)
        has(10, 42, 1)
        has(10, 74, 2)
        pda(12, b"receipt", r[10:42], r[46:78], r[89:90], r[90:98], r[98:106], r[9:10])
        pda(13, b"receipt_settle", keys[12], g[9:10])
        has(13, 10, 12)
        require(all(data[i][8] == 7 for i, _, _ in RECORDS), 6004)
        require(ledger[42:44] == journal[106:108] == zero and pool[42:48] == mid+zero, 6004)
        require(len(rows) == 14, 6028)
        require(r[10:46] == keys[0]+mid, 6002)
        draw, claim, reserve, equity, deficit, remaining, paid, debt, exact = active(r, g)
        prior = integer(wide(journal, 132))
        require(not remaining and prior < SCALE and (not exact or debt == deficit), 6012)
        due = draw*SCALE-debt
        require(0 <= due <= reserve, 6012)
        refund, carry = divmod(prior+due, SCALE)
        released = claim-paid + reserve-due
        active_cash, fees, settled = unpack_from("<QQQ", ledger, 44)
        source, vault, funded = word(data[5], 64), word(data[8], 64), word(insurance, 76)
        allocated = active_cash + fees + settled
        require(allocated <= min(vault, CAP), 6013)
        seq = [(6, 68), (9, 80), (13, 95)]
        available = wide(pool, 48)
        if draw:
            require(available < 2**127 and funded+refund <= CAP and vault >= refund, 6013)
            if refund:
                calls.append(dict(program=list(TOKEN), accounts=[list(keys[i]) for i in (8, 3, 5, 7)],
                                  data=[12, *little(refund), 6]))
                require(data[5][108] == data[8][108] == 1, 17)
                require(mint[44] == 6, 18)
                require(source+refund <= MAX, 6013)
            seq += [(2, 84), (10, 196)]
            refunded, written = wide(journal, 164)+refund, wide(journal, 180)+debt
            require(max(refunded, written) < 2**128, 6010)
        else:
            require(not refund and carry == prior and not debt, 6013)
        require(settled >= refund, 6013)
        require(available+released <= CAP*SCALE, 6010)
        require(all(word(data[i], off) < MAX for i, off in seq), 6010)
    except Rejected as exc:
        code, = exc.args
        error = {"Custom": code} if isinstance(code, int) else code
        return dict(error=error, post=rows, calls=calls, events=[])

    # Removing outstanding allocations changes resources only by the returned whole atoms.
    assert paid-debt == equity and debt <= deficit and 0 <= carry < SCALE
    change = released + carry - (claim-paid + reserve + prior)
    assert change == -refund*SCALE
    assert (funded+refund) + (allocated-refund) == funded+allocated
    assert (source+refund) + (vault-refund) == source+vault
    assert vault-refund >= allocated-refund and source+refund-(funded+refund) == source-funded
    post = deepcopy(rows)
    for i, off in seq:
        post[i]["data"][off:off+8] = little(word(data[i], off)+1)
    if draw:
        post[2]["data"][76:84] = little(funded+refund)
        post[5]["data"][64:72] = little(source+refund)
        post[8]["data"][64:72] = little(vault-refund)
        post[10]["data"][132:148] = little(carry, 16)
        post[10]["data"][164:196] = little(refunded, 16)+little(written, 16)
    post[6]["data"][60:68] = little(settled-refund)
    post[9]["data"][48:64] = little(available+released, 16)
    post[13]["data"][94] = 1
    event = (tag("event", "ReceiptFinalized") + bytes([7]) + keys[0] + mid + keys[12] + keys[5]
             + g[62:94] + little(released, 16) + little(refund) + little(carry, 16)
             + little(word(g, 95)+1) + bytes(16) + change.to_bytes(16, "little", signed=True)*2)
    return dict(error=None, post=post, calls=calls, events=[list(event)])
