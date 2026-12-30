"""Independent schema-7 funding receipts for the local unified fixtures.

Use exact fractions for rates and the existing ledger's funding increment.
Address witnesses and the reporter's depth observations are supplied inputs.
"""
import json
import struct
import sys
from fractions import Fraction

from funding import FINE, RATE, fine_increment
from ledger import BPS, Rejected, require
from owner import MAX_WORD, tag, word


def signed(data, start, size=8):
    return int.from_bytes(data[start:start + size], "little", signed=True)


def wide(num):
    return num.to_bytes(16, "little", signed=True)


def receipt(bank):
    accounts = bank["accounts"]
    keys = [bytes(a["address"]) for a in accounts]
    ix = bytes(bank["ix"])
    sample = ix[:8] == tag("global", "sample_premium")
    assert ix[:8] == tag("global", "finalize_funding") or sample
    count, width = (8, 168) if sample else (5, 16)
    raw = [bytearray(a["data"]) for a in accounts]

    def refused(reason):
        return dict(error=reason, post=list(map(list, raw)), events=[], attempts=[],
                    funds=bank["funds"], owners=[a["program"] for a in accounts])

    # Fixtures have valid declared records or missing trailing slots.
    # Remaining accounts are checked after decoding the fixed arguments.
    if len(keys) < count:
        return refused("NotEnoughAccountKeys")
    if len(ix) < width:
        return refused("InvalidInstructionData")
    if len(keys) > count:
        writes = {keys[7]} if sample else set(keys[2:5])
        return refused(2040 if writes.intersection(keys[count:]) else 6000)
    assert len(set(keys)) == count
    ix = ix[:width]
    d, m = (1, 2) if sample else (0, 1)
    domain = raw[d][10:12]
    market, mid = raw[m], raw[m][42:46]
    a, f, x = raw[-3:]
    current_slot = int(bank["slot"])
    now = int(bank["unixTime"])

    def check(i, name, size, *seeds):
        assert accounts[i]["program"] == bank["clearing"] and not accounts[i]["executable"]
        assert len(raw[i]) == size and raw[i][:9] == tag("account", name) + bytes([7])
        assert any(bytes(p["address"]) == keys[i] and p["bump"] == raw[i][9]
                   and list(map(bytes, p["seeds"])) == list(seeds) for p in bank["pdas"])

    check(d, "Domain", 82, b"domain", domain)
    check(m, "Market", 83, b"market", mid)
    check(-3, "MarketRiskEntry", 243, b"risk_snap", domain, mid)
    check(-2, "MarketFunding", 283, b"fund", mid)
    check(-1, "FundingAccumulator", 150, b"fund_acc", mid)
    assert market[10:42] == keys[d] and a[10:79] == bytes([2]) + keys[d] + keys[m] + mid
    assert f[10:42] == x[10:42] == keys[m] and accounts[-1]["writable"]
    period, hold, grace = (60, 10, 10) if f[42] else (3600, 60, 120)
    impact, cap, deviation, universe, count = struct.unpack_from("<QHHQI", f, 43)
    assert count <= 32 and cap <= BPS
    k = 67 + 4 * count
    stop = signed(a, 205)
    start = stop - period
    epoch, seq, accepted = struct.unpack_from("<QQq", x, 42)
    rate, total = signed(x, 66, 16), signed(x, 82, 16)
    coverage, = struct.unpack_from("<I", x, 98)
    index = signed(a, 181, 16)

    def context():
        require(epoch == word(a, 197), 6031)
        require(start >= 0 and abs(index) <= RATE, 6010)

    def through(end, fault):
        if not seq:
            require(total == coverage == 0, fault)
            return 0, 0
        require(start <= accepted <= end and end - accepted < 2**32, fault)
        require(abs(rate) <= RATE and abs(total) <= RATE * coverage, fault)
        dt = min(hold, end - accepted)
        require(coverage + dt <= period, fault)
        return total + dt * rate, coverage + dt

    def take_sample():
        check(3, "MarketState", 51, b"mstate", mid)
        check(4, "Role", 88, b"role", domain, mid, bytes([1]), keys[0])
        assert accounts[0]["signer"] and raw[3][10:42] == keys[m]
        role = raw[4]
        require(role[10:79] == keys[d] + keys[0] + mid + bytes([1]) and role[87] == 1, 6001)
        require(now < signed(role, 79), 6001)
        require(word(a, 169) == word(raw[3], 42) and a[79:111] == market[47:79] and word(a, 111), 6018)
        require(ix[48:80] == a[79:111] and word(ix, 40) == word(a, 111), 6029)
        require(word(ix, 80) == universe and word(ix, 88) == impact and any(ix[136:]), 6029)
        require(now < stop, 6019)
        context()
        seen, time = struct.unpack_from("<Qq", ix, 24)
        published, pub_time = struct.unpack_from("<Qq", a, 119)
        require(0 <= current_slot - seen <= 800 and 0 <= now - time <= 120, 6030)
        require(0 <= current_slot - published <= 4000 and 0 <= now - pub_time <= 600, 6030)
        require(0 <= seen - published <= 800 and 0 <= time - pub_time <= 120 and pub_time >= 0, 6030)
        require(time >= max(start, signed(f, k + 72)) and seen >= word(f, k + 80), 6030)
        require(struct.unpack_from("<QQ", ix, 8) == (epoch, seq), 6031)
        if any(x[118:]):
            require(word(x, 102) < seen and signed(x, 110) < time, 6031)

        price = signed(a, 135, 16)
        lots, bid_depth, ask_depth, bid, ask = struct.unpack_from("<5Q", ix, 96)
        require(0 < price <= 10**15 and 0 < impact <= 10**15, 6029)
        require(lots == -(-impact * FINE // price) and 0 < lots <= 10**8, 6029)
        require(lots <= min(bid_depth, ask_depth) and max(bid_depth, ask_depth) <= 2 * 10**8, 6029)
        sell, buy = Fraction(bid * FINE, lots), Fraction(ask * FINE, lots)
        require(1 <= sell <= buy <= 10**15 and deviation <= BPS, 6029)
        require(max(abs(price - sell), abs(price - buy)) * BPS <= deviation * price, 6029)
        exact = Fraction(max(sell - price, 0) - max(price - buy, 0), price) * RATE
        ticks = int(exact)
        denominator = price * lots
        remainder = (exact - ticks) * denominator
        assert remainder.denominator == 1
        require(seq < MAX_WORD and (not seq or accepted < now), 6031)
        weighted, covered = through(now, 6031)
        x[50:] = (struct.pack("<Qq", seq + 1, now) + wide(ticks) + wide(weighted)
                  + struct.pack("<I", covered) + ix[24:40] + ix[136:])
        return (tag("event", "PremiumSampled") + bytes([7]) + mid + keys[0]
                + struct.pack("<QQQqQq", epoch, seq + 1, current_slot, now, seen, time)
                + struct.pack("<6Q", impact, lots, bid, ask, bid_depth, ask_depth)
                + wide(price) + a[79:119] + struct.pack("<Q", universe) + ix[136:]
                + wide(ticks) + wide(int(remainder)) + wide(denominator)
                + struct.pack("<I", covered) + wide(weighted))

    def finalize():
        assert accounts[-2]["writable"] and accounts[-3]["writable"]
        context()
        require(epoch == word(ix, 8), 6031)
        require(now >= stop, 6032)
        weighted, covered = through(stop, 6032)
        price = signed(f, k, 16)
        published, received = struct.unpack_from("<qq", f, k + 16)
        usable = price > 0 and 0 <= published <= received <= stop and stop - published <= 600
        reason = 1 if Fraction(covered, period) < Fraction(4, 5) else (0 if usable else 2)
        if reason:
            require(stop + grace < 2**63, 6010)
            require(now >= stop + grace, 6032)
            ticks, remainder, denominator = 0, 0, 1
        else:
            require(price <= 10**15, 6032)
            integral = Fraction(weighted, RATE)
            ticks, discarded = fine_increment(integral, covered, price, period, cap)
            clipped = abs(integral / (8 * covered)) > Fraction(cap, BPS)
            denominator = (BPS if clipped else 8 * covered * RATE) * 3600
            exact_rem = discarded * denominator
            assert exact_rem.denominator == 1
            remainder = int(exact_rem)
        next_index = index + ticks
        next_stop = stop + period
        require(abs(next_index) <= RATE, 6032)
        require(epoch < MAX_WORD and next_stop < 2**63 and word(a, 230) < MAX_WORD, 6010)
        next_seq = word(a, 230) + 1
        event = (tag("event", "FundingFinalized") + bytes([7]) + mid
                 + struct.pack("<QqQqB", epoch, stop, current_slot, now, reason) + f[k:k + 72]
                 + struct.pack("<IHI", period, cap, covered) + wide(weighted) + wide(index)
                 + wide(ticks) + wide(remainder) + wide(denominator) + wide(next_index)
                 + struct.pack("<qQ", next_stop, next_seq))
        a[181:213] = wide(next_index) + struct.pack("<Qq", epoch + 1, next_stop)
        struct.pack_into("<Q", a, 230, next_seq)
        x[42:102] = struct.pack("<Q", epoch + 1) + bytes(52)
        if word(a, 111) and signed(f, k + 72) <= next_stop:
            f[k:k + 72] = a[135:151] + a[127:135] + f[k + 72:k + 80] + a[79:119]
        return event

    try:
        events = [list(take_sample() if sample else finalize())]
        error = None
    except Rejected as exc:
        events, error = [], exc.args[0]
    return dict(error=error, post=list(map(list, raw)), events=events, attempts=[],
                funds=bank["funds"], owners=[a["program"] for a in accounts])


if __name__ == "__main__":
    for line in sys.stdin:
        print(json.dumps(receipt(json.loads(line)), separators=(",", ":")))
