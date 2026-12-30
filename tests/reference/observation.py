"""Independent local mark and funding setup receipts on canonical schema-7 inputs.

Use the fixture's address witnesses and separate slot and time. Compute all
integer comparisons at full precision and emit the expected bank projection.
"""
import json
import struct
import sys

from ledger import BPS, Rejected, require
from owner import MAX_WORD, tag, word


FORMS = {
    tag("global", "initialize_local_risk"): ("risk", 7),
    tag("global", "initialize_funding"): ("fund", 9),
    tag("global", "refresh_risk_snapshot"): ("refresh", 5),
    tag("global", "refresh_funding_mark"): ("retain", 6),
}


def signed(data, offset):
    return struct.unpack_from("<q", data, offset)[0]


def receipt(bank):
    accounts = bank["accounts"]
    keys = [bytes(a["address"]) for a in accounts]
    raw = [bytearray(a["data"]) for a in accounts]
    owners = [a["program"] for a in accounts]
    funds = list(map(int, bank["funds"]))
    ix = bytes(bank["ix"])
    kind, count = FORMS[ix[:8]]
    init = kind in ("risk", "fund")
    if not init and len(keys) != count:
        if len(keys) < count:
            error = "NotEnoughAccountKeys"
        else:
            # The layout suite supplies valid declared records. Verify the
            # profile and configured feed before rejecting surplus accounts.
            assert count == len(set(keys[:count]))
            assert accounts[3]["writable"]
            if kind == "retain":
                assert accounts[4]["writable"]
            error = (6004 if raw[3][10] != (2 if kind == "retain" else 1)
                     else 6016 if keys[count-1] != raw[1][47:79] else 6000)
        return dict(error=error, post=[a["data"] for a in accounts], events=[],
                    funds=bank["funds"], owners=owners, attempts=[])
    if init and len(keys) < count:
        return dict(error="NotEnoughAccountKeys", post=[a["data"] for a in accounts],
                    events=[], funds=bank["funds"], owners=owners, attempts=[])
    assert count == len(set(keys[:count]))
    d = 2 if init else 0
    m, st, r = d + 1, d + 2, d + 3
    market, state, risk = raw[m], raw[st], raw[r]
    domain, mid = raw[d][10:12], market[42:46]
    current_slot = int(bank["slot"])
    now = int(bank["unixTime"])
    revision = word(state, 42)
    attempts, events = [], []

    def header(i, name, *seeds):
        matches = {p["bump"] for p in bank["pdas"] if bytes(p["address"]) == keys[i]
                   and list(map(bytes, p["seeds"])) == list(seeds)}
        assert len(matches) == 1
        return tag("account", name) + bytes([7, matches.pop()])

    def check(i, name, size, *seeds):
        assert owners[i] == bank["clearing"] and not accounts[i]["executable"]
        assert len(raw[i]) == size and raw[i][:10] == header(i, name, *seeds)

    def create(i, name, size, *seeds):
        assert accounts[i]["writable"] and not funds[i] and not raw[i] and bytes(owners[i]) == bytes(32)
        rent = bank["base"] + bank["rate"] * size
        attempts.append(dict(program=list(keys[count - 1]), accounts=[list(keys[0]), list(keys[i])],
                             data=list(struct.pack("<IQQ32s", 0, rent, size, bytes(bank["clearing"])))))
        require(funds[0] >= rent, 1)
        funds[0] -= rent
        funds[i] += rent
        owners[i] = bank["clearing"]
        raw[i].extend(header(i, name, *seeds).ljust(size, b"\0"))

    if init:
        assert accounts[0]["signer"] and accounts[0]["writable"] and keys[count - 1] == bytes(32)
        check(1, "Protocol", 42, b"cfg")
        assert raw[1][10:] == keys[0]
    check(d, "Domain", 82, b"domain", domain)
    check(m, "Market", 83, b"market", mid)
    check(st, "MarketState", 51, b"mstate", mid)
    assert market[10:42] == keys[d] and state[10:42] == keys[m]
    if kind != "risk":
        check(r, "MarketRiskEntry", 243, b"risk_snap", domain, mid)
        assert accounts[r]["writable"] and risk[11:79] == keys[d] + keys[m] + mid

    def remaining():
        # A repeated writable declared key is diagnosed before the
        # handler's rejection of unconsumed accounts.
        writable = {keys[i] for i in range(count) if accounts[i]["writable"]}
        require(writable.isdisjoint(keys[count:]), 2040)
        require(len(keys) == count, 6000)

    def setup():
        if kind == "risk":
            create(r, "MarketRiskEntry", 243, b"risk_snap", domain, mid)
            require(len(ix) >= 10, "InvalidInstructionData")
            confidence, = struct.unpack_from("<H", ix, 8)
            remaining()
            require(not state[50] and any(market[47:79]) and confidence < BPS, 6007)
            require(now >= 0, 6018)
            risk[10:79] = bytes([1]) + keys[d] + keys[m] + mid
            struct.pack_into("<HQ", risk, 167, confidence, revision)
            struct.pack_into("<Q", risk, 214, 1)
            period = 3600
        else:
            create(6, "MarketFunding", 283, b"fund", mid)
            create(7, "FundingAccumulator", 150, b"fund_acc", mid)
            require(len(ix) >= 33, "InvalidInstructionData")
            fast, impact, cap, deviation, universe, n = struct.unpack_from("<BQHHQI", ix, 8)
            require(fast in (0, 1) and len(ix) >= 33 + 4*n, "InvalidInstructionData")
            remaining()
            require(not state[50], 6007)
            require(risk[10] == 1 and not word(risk, 230), 6004)
            makers = struct.unpack_from(f"<{n}I", ix, 33)
            require(0 < impact <= 10**15 and max(cap, deviation) <= BPS and universe > 0, 6029)
            require(1 <= n <= 32 and list(makers) == sorted(set(makers)), 6029)
            require(now >= 0 and not any(risk[181:205]), 6031)
            raw[6][10:42] = raw[7][10:42] = keys[m]
            raw[6][42:67 + 4*n] = ix[8:33 + 4*n]
            risk[10] = 2
            period = 60 if fast else 3600
        deadline = (now // period + 1) * period
        require(deadline < 2**63, 6010)
        struct.pack_into("<q", risk, 205, deadline)

    def refresh():
        f, src = raw[-1], keys[-1]
        assert len(ix) >= 8 and risk[10] == (2 if kind == "retain" else 1)
        assert not accounts[-1]["executable"] and not accounts[-1]["writable"]
        assert owners[-1] == bank["oracle"] and len(f) == 102 and f[:8] == tag("account", "LocalMark")
        witness = bank["mark"]
        assert list(map(bytes, witness["seeds"])) == [b"mark", f[10:42], mid]
        assert f[9] == witness["bump"] and bytes(witness["address"]) == market[47:79] == src
        price = int.from_bytes(f[54:70], "little", signed=True)
        confidence = int.from_bytes(f[70:86], "little")
        cap, = struct.unpack_from("<H", risk, 167)
        seq, slot, time = word(f, 46), word(f, 86), signed(f, 94)
        require(f[8] == 1 and f[42:46] == mid and seq > 0 and 0 < price <= 10**15, 6016)
        require(BPS * confidence <= price * cap, 6017)
        require(0 <= current_slot - slot <= 4000 and 0 <= now - time <= 600 and time >= 0, 6018)
        require(slot >= word(risk, 119) and time >= signed(risk, 127), 6018)
        prior = word(risk, 111)
        if prior:
            require(seq > prior if src == risk[79:111] else revision > word(risk, 169), 6018)
        counter = word(risk, 230)
        require(counter < MAX_WORD, 6010)
        risk[79:167] = src + struct.pack("<QQq", seq, slot, time) + f[54:86]
        risk[169:181] = struct.pack("<Q", revision) + market[79:83]
        struct.pack_into("<Q", risk, 230, counter + 1)
        event = tag("event", "RiskSnapshotUpdated") + bytes([7]) + keys[d] + mid + src
        event += struct.pack("<QQqQ", seq, slot, time, current_slot) + f[54:86]
        events.append(list(event + struct.pack("<QQQ", revision, counter + 1, word(risk, 214))))
        if kind == "retain":
            check(4, "MarketFunding", 283, b"fund", mid)
            fund = raw[4]
            assert accounts[4]["writable"] and fund[10:42] == keys[m]
            n, = struct.unpack_from("<I", fund, 63)
            assert n <= 32
            off = 67 + 4*n
            if now <= signed(risk, 205):
                struct.pack_into("<16sqq32sQ", fund, off, f[54:70], time, now, src, seq)
            struct.pack_into("<qQ", fund, off + 72, now, current_slot)

    try:
        if init:
            setup()
            require(funds[0] == 0 or funds[0] >= bank["base"], "rent")
            assert sum(funds) == sum(map(int, bank["funds"]))
        else:
            refresh()
    except Rejected as exc:
        return dict(error=exc.args[0], post=[a["data"] for a in accounts], events=[],
                    funds=bank["funds"], owners=[a["program"] for a in accounts], attempts=attempts)
    return dict(error=None, post=list(map(list, raw)), events=events, funds=list(map(str, funds)),
                owners=owners, attempts=attempts)


if __name__ == "__main__":
    for line in sys.stdin:
        print(json.dumps(receipt(json.loads(line)), separators=(",", ":")))
