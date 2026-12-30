"""Independent local market activation on canonical schema-7 witness accounts.

Use the provided address derivations and common local time and slot.
All arithmetic is checked in Python integers before either record changes.
"""
import json
import struct
import sys

from ledger import BPS, Rejected, require
from owner import MAX_WORD, tag, word


def receipt(bank):
    ix = bytes(bank["ix"])
    assert ix[:8] == tag("global", "activate_local_market")
    accounts = bank["accounts"]
    keys = [bytes(a["address"]) for a in accounts]
    raw = [bytearray(a["data"]) for a in accounts]

    def check(i, name, size, *seeds):
        a = accounts[i]
        assert a["program"] == bank["clearing"] and not a["executable"]
        assert len(raw[i]) == size and raw[i][:9] == tag("account", name) + bytes([7])
        assert any(bytes(w["address"]) == keys[i] and w["bump"] == raw[i][9]
                   and list(map(bytes, w["seeds"])) == list(seeds) for w in bank["pdas"])

    def apply():
        require(len(accounts) >= 10, "NotEnoughAccountKeys")
        market, state, risk, insurance, fees, budget, layout = raw[3:10]
        mid = market[42:46]
        assert accounts[0]["signer"] and accounts[4]["writable"] and accounts[5]["writable"]
        check(1, "Protocol", 42, b"cfg")
        assert raw[1][10:] == keys[0]
        check(2, "Domain", 82, b"domain", raw[2][10:12])
        check(3, "Market", 83, b"market", mid)
        check(4, "MarketState", 51, b"mstate", mid)
        check(5, "MarketRiskEntry", 243, b"risk_snap", raw[2][10:12], mid)
        assert market[10:42] == keys[2] and state[10:42] == keys[3]
        assert risk[11:79] == keys[2] + keys[3] + mid
        check(6, "MarketInsurance", 92, b"ins", mid)
        check(7, "FeeLane", 69, b"fee", mid, bytes(2))
        check(8, "ExposureBudget", 76, b"exposure_cap", mid, bytes(2))
        check(9, "RiskLayout", 64, b"risk_layout", mid)
        assert all(a[10:42] == keys[3] for a in (insurance, fees, budget))
        assert fees[42:44] == bytes(2) and layout[10:46] == keys[2] + mid
        require(word(insurance, 76) > 0, 6013)
        require(0 < word(budget, 60) <= word(budget, 42), 6011)
        require(len(ix) >= 16, "InvalidInstructionData")
        revision, = struct.unpack_from("<Q", ix, 8)
        require(len(set(keys[10:])) == len(keys[10:]), 6008)
        expected = {}
        for slot in range(4):
            seeds = [b"fee_counter", keys[3], bytes([slot])]
            matches = [bytes(w["address"]) for w in bank["pdas"] if list(map(bytes, w["seeds"])) == seeds]
            require(len(matches) == 1 and matches[0] in keys[10:], 6013)
            i = keys.index(matches[0])
            check(i, "FeeCounter", 59, *seeds)
            atoms, fills = struct.unpack_from("<QQ", raw[i], 43)
            require(raw[i][10:43] == bytes([slot]) + keys[3], 6013)
            require((atoms == fills == 0) or 0 < fills <= atoms, 6013)
            expected[slot] = i
        require(set(expected.values()) == set(range(10, len(raw))), 6028)
        require(state[50] in (0, 3) and word(state, 42) == revision, 6007)
        require(risk[213] == 0, 6020)
        seq = word(risk, 230)
        require(risk[10] in (1, 2) and seq > 0 and word(risk, 169) == revision, 6018)
        slot, time = struct.unpack_from("<Qq", risk, 119)
        now = int(bank["slot"])
        require(time >= 0 and 0 <= now - slot <= 4000 and 0 <= now - time <= 600, 6018)
        require(now < struct.unpack_from("<q", risk, 205)[0], 6019)
        require(word(risk, 214) > 0, 6020)
        price = int.from_bytes(risk[135:151], "little", signed=True) * 10**6
        index = int.from_bytes(risk[181:197], "little", signed=True)
        initial, maintenance = struct.unpack_from("<HH", risk, 177)
        require(-(2**127) <= price < 2**127, 6010)
        require(0 < price <= 10**21 and abs(index) <= 10**21, 6007)
        require(maintenance < BPS and maintenance <= initial <= BPS, 6007)
        require(max(revision, seq) < MAX_WORD, 6010)
        struct.pack_into("<QB", state, 42, revision + 1, 2)
        struct.pack_into("<Q", risk, 169, revision + 1)
        struct.pack_into("<Q", risk, 230, seq + 1)

    try:
        apply()
        error = None
    except Rejected as exc:
        error = exc.args[0]
    return dict(error=error, post=list(map(list, raw)), events=[], attempts=[],
                funds=bank["funds"], owners=[a["program"] for a in accounts])


if __name__ == "__main__":
    for line in sys.stdin:
        print(json.dumps(receipt(json.loads(line)), separators=(",", ":")))
