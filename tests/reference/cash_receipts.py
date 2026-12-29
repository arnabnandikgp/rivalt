"""Signed schema-7 cash projection for the ordinary classic Token fixtures.

Use the reference leg at the schema-7 tick scale and exact fractions. The bank
supplies clock, keys, initialized token accounts and canonical PDA witnesses.
Retain attempted inner calls and event prefixes separately from committed data.
"""
from fractions import Fraction
import json
from math import ceil
import struct
import sys

from ledger import BPS, Leg, Rejected, require
from owner import LIMIT, MAX_WORD, advance, tag, word

UNIT = 10**12


def signed(data, offset, width=16):
    return int.from_bytes(data[offset:offset + width], "little", signed=True)


def wide(value):
    return value.to_bytes(16, "little", signed=value < 0)


def put(data, start, value):
    struct.pack_into("<Q", data, start, value)


def portfolio(bank, data, amount, attempted):
    margin, ledger = data[2:4]
    domain = bytes(bank["accounts"][1]["address"])
    owner = bytes(bank["accounts"][2]["address"])
    count = int.from_bytes(margin[150:154], "little")
    require(count <= 16, 6006)
    require(not word(margin, 154 + count * 96), 6042)
    held = word(margin, 91)
    rows = [margin[154 + i*96:250 + i*96] for i in range(count)]
    if not held and all(not any(r[4:76] + r[84:]) for r in rows):
        require(len(data) == 9, 6000)
        return
    require(len(data) - 9 <= 64, 6011)
    directory = dict(bank["markets"])
    extras = {bytes(a["address"]): i for i, a in enumerate(bank["accounts"]) if i >= 9}
    require(len(extras) == len(data) - 9, 6008)
    require(margin[78:80] == bytes([1, 0]), 6006)
    now = int(bank["slot"])
    required, loss, due = Fraction(), Fraction(), 0
    plan = []
    previous = -1
    for r in rows:
        market, lots = struct.unpack_from("<Iq", r)
        require(market > previous and market in directory, 6012)
        previous = market
        mkey, state, risk, pool = map(bytes, directory[market])
        require(state in extras and risk in extras, 6027)
        s, a = data[extras.pop(state)], data[extras.pop(risk)]
        require(s[10:42] == mkey and a[11:43] == domain and a[43:75] == mkey, 6027)
        require(a[10] in (1, 2) and word(a, 230) and word(a, 169) == word(s, 42), 6018)
        require(0 <= now - word(a, 119) <= 4000 and 0 <= now - signed(a, 127, 8) <= 600, 6018)
        require(now < signed(a, 205, 8), 6019)
        require(a[213] <= 2 and word(a, 214) and (not a[213] or word(a, 222)), 6020)
        price, index = signed(a, 135) * 10**6, signed(a, 181)
        initial, maintenance = struct.unpack_from("<HH", a, 177)
        require(0 < price <= 10**21 and abs(index) <= 10**21, 6007)
        require(maintenance < BPS and maintenance <= initial <= BPS, 6007)
        basis, checkpoint, trading, funding = (signed(r, i) for i in (12, 28, 44, 60))
        require(abs(lots) <= 10**8 and abs(trading) <= 10**32 and abs(funding) <= 10**32, 6012)
        if lots:
            require(basis % 10**6 == 0 and 10**6 <= Fraction(basis, lots) <= 10**21, 6012)
            require(checkpoint % lots == 0 and abs(checkpoint // lots) <= 10**21, 6012)
        else:
            require(basis == checkpoint == 0, 6012)
        leg = Leg(lots, Fraction(basis, lots or 1), checkpoint // (lots or 1), trading, funding)
        leg.realize_funding(index)
        require(abs(leg.funding) <= 10**32, 6012)
        leg.net_realized()
        credit = max(0, -leg.trading - leg.funding)
        leg.apply_subatoms(-credit)
        due += credit
        loss += max(0, -leg.open_pnl(price) - leg.trading - leg.funding)
        required += Fraction(abs(lots) * price * initial, BPS * UNIT)
        plan.append((r, leg, pool, credit))
    debit = ceil(Fraction(due, UNIT))
    available = word(margin, 83) - debit
    require(0 < amount <= available - held - ceil(required) - ceil(loss / UNIT), 6012)
    prefix = 0
    for i, (r, leg, pool, credit) in enumerate(plan):
        checkpoint = wide(leg.checkpoint * leg.lots)
        start = 154 + 96*i + 28
        margin[start:start+48] = checkpoint + wide(leg.trading) + wide(leg.funding)
        if not credit:
            continue
        require(pool in extras, 6027)
        j = extras.pop(pool)
        require(bank["accounts"][j]["writable"], 6028)
        shard = data[j]
        require(shard[10:42] == domain and shard[42:48] == r[:4] + bytes(2), 6004)
        atoms = ceil(Fraction(prefix + credit, UNIT)) - ceil(Fraction(prefix, UNIT))
        prefix += credit
        dust = debit * UNIT - due if prefix == due else 0
        active, fees, settlement = struct.unpack_from("<QQQ", ledger, 44)
        require(atoms <= active and active + fees + settlement <= LIMIT, 6013)
        put(ledger, 44, active - atoms)
        put(ledger, 60, settlement + atoms)
        for off, delta in ((48, credit), (64, dust)):
            new = int.from_bytes(shard[off:off+16], "little") + delta
            require(new < 2**128, 6010)
            shard[off:off+16] = wide(new)
        seq = advance(shard, 80)
        attempted.append(list(tag("event", "WithdrawalCollection") + bytes([7]) + domain +
                              r[:4] + owner + struct.pack("<QQ", seq, atoms) + r[4:28] +
                              r[44:76] + r[28:44] + checkpoint + wide(credit) + wide(dust) +
                              shard[48:80]))
    require(not extras, 6028)
    put(margin, 83, available)


def receipt(bank):
    ix = bytes(bank["ix"])
    withdrawal = ix[:8] == tag("global", "withdraw")
    assert withdrawal or ix[:8] == tag("global", "deposit")
    accounts = bank["accounts"]
    keys = [a["address"] for a in accounts]
    original = [a["data"] for a in accounts]
    data = list(map(bytearray, original))
    calls, attempted = [], []
    try:
        require(len(accounts) >= 9, "NotEnoughAccountKeys")
        margin, ledger, vault, wallet = data[2], data[3], data[6], data[7]
        require(not margin[82], 6005)
        require(len(ix) >= 16, "InvalidInstructionData")
        amount = word(ix, 8)
        if withdrawal:
            count = int.from_bytes(margin[150:154], "little")
            require(not word(margin, 154 + count * 96), 6042)
        writers = [keys[i] for i in (2, 3, 6, 7)]
        require(not any(key in writers for key in keys[9:]), 2040)
        if withdrawal:
            portfolio(bank, data, amount, attempted)
        else:
            require(len(data) == 9, 6000)
        require(0 < amount <= LIMIT, 6009)
        cash, physical, funds = word(margin, 83), word(vault, 64), word(wallet, 64)
        active, fees, pool = struct.unpack_from("<QQQ", ledger, 44)
        require(active + fees + pool <= min(physical, LIMIT), 6013)
        delta = -amount if withdrawal else amount
        require(0 <= cash + delta <= active + delta <= LIMIT and
                0 <= physical + delta <= MAX_WORD, 6009)
        require(active + fees + pool + delta <= LIMIT, 6013)
        call = [6, 4, 7, 5] if withdrawal else [7, 4, 6, 0]
        calls.append(dict(program=keys[8], accounts=[keys[i] for i in call],
                          data=list(struct.pack("<BQB", 12, amount, 6))))
        require(funds >= delta, 1)
        require(funds - delta <= MAX_WORD, 14)
        put(wallet, 64, funds - delta)
        put(vault, 64, physical + delta)
        put(margin, 83, cash + delta)
        put(ledger, 44, active + delta)
        advance(ledger, 68)
        seq = advance(margin, 101)
        src, dst = (2, 7) if withdrawal else (7, 2)
        after = {2: cash + delta, 7: funds - delta}
        attempted.append(list(struct.pack(
            "<8sB32sQQB32s32s32sQQQ", tag("event", "CustodyMovement"), 7, bytes(keys[1]),
            int(bank["slot"]), seq, withdrawal, bytes(keys[0]), bytes(keys[src]),
            bytes(keys[dst]), amount, after[src], after[dst])))
        return dict(error=None, post=list(map(list, data)), calls=calls, attempted=attempted)
    except Rejected as exc:
        return dict(error=exc.args[0], post=original, calls=calls, attempted=attempted)


if __name__ == "__main__":
    for line in sys.stdin:
        print(json.dumps(receipt(json.loads(line)), separators=(",", ":")))
