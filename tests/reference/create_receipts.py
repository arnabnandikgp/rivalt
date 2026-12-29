"""Independent rent and creation receipts for schema-7 local-unified banks.

The creation payer is separate from the transaction fee payer. All destinations
are fresh and the input bank supplies the validated address derivations.
"""
import json
import struct
import sys

from ledger import Rejected, require
from owner import advance, tag

# LOCAL_GOV from programs/clearing/src/state.rs, decoded from base58.
GOV = bytes.fromhex("993bb2862e14fb97a96f56e80fcf132469fbc6cd2830f69d3bf660e483eccdcd")
SYSTEM = bytes(32)
# Declared slots, account-context argument boundary and full handler boundary.
# The discriminator is included in both widths. See the #[instruction] fields.
OPERATIONS = {tag("global", op): (op, count, context, width) for op, count, context, width in (
    ("initialize_protocol", 3, 8, 8),
    ("initialize_domain", 9, 10, 10),
    ("list_market", 6, 12, 13),
    ("initialize_signing_domain", 5, 8, 40),
    ("create_margin", 4, 13, 13),
    ("create_isolated_position", 5, 10, 10),
    ("grant_role", 6, 41, 49),
    ("configure_risk_layout", 5, 8, 26),
)}


def receipt(bank):
    accounts = bank["accounts"]
    ix = bytes(bank["ix"])
    op, count, context, width = OPERATIONS[ix[:8]]
    attempts = []

    def rollback(error):
        return dict(error=error, post=[a["data"] for a in accounts], events=[],
                    funds=bank["funds"], owners=[a["program"] for a in accounts], attempts=attempts)

    if len(accounts) < count:
        return rollback("NotEnoughAccountKeys")
    if len(ix) < context:
        return rollback("InvalidInstructionData")
    ix = ix[:width]
    keys = [bytes(a["address"]) for a in accounts[:count]]
    assert len(set(keys)) == count and keys[-1] == SYSTEM
    assert accounts[count-1]["executable"] and accounts[0]["signer"] and accounts[0]["writable"]
    data = [bytearray(a["data"]) for a in accounts]
    funds = list(map(int, bank["funds"]))
    owners = [a["program"] for a in accounts]
    clearing = bytes(bank["clearing"])
    token = bytes(bank["token"])
    base = bank["base"]
    assert funds[0] >= base

    def bump(i, *seeds):
        found = {w["bump"] for w in bank["pdas"] if bytes(w["address"]) == keys[i]
                 and list(map(bytes, w["seeds"])) == list(seeds)}
        assert len(found) == 1
        return found.pop()

    def allocate(i, size, program):
        assert accounts[i]["writable"] and not funds[i] and not data[i]
        assert bytes(owners[i]) == SYSTEM
        rent = base + bank["rate"] * size
        payload = struct.pack("<IQQ32s", 0, rent, size, program)
        attempts.append(dict(program=list(SYSTEM), accounts=[list(keys[0]), list(keys[i])],
                             data=list(payload)))
        require(funds[0] >= rent, 1)
        funds[0] -= rent
        funds[i] = rent
        owners[i] = list(program)
        data[i] = bytearray(size)

    def init(i, size, name, *seeds):
        b = bump(i, *seeds)
        allocate(i, size, clearing)
        data[i][:10] = tag("account", name) + bytes([7, b])
        return data[i]

    def handler():
        require(len(ix) == width, "InvalidInstructionData")
        writers = {k for k, a in zip(keys, accounts) if a["writable"]}
        require(not any(bytes(a["address"]) in writers for a in accounts[count:]), 2040)
        require(len(accounts) == count, 6000)

    def apply():
        if op == "initialize_protocol":
            dst = init(1, 42, "Protocol", b"cfg")
            handler()
            require(keys[0] == GOV, 6001)
            dst[10:] = keys[0]
            return
        if op == "create_margin":
            dst = init(2, 1698, "Margin", b"margin", keys[0], ix[8:12])
            handler()
            require(ix[12] in (0, 1), 6006)
            dst[10:79] = keys[1] + keys[0] + ix[8:]
            struct.pack_into("<Q", dst, 101, 1)
            return
        if op == "create_isolated_position":
            m, market = data[1], data[2]
            mid = market[42:46]
            dst = init(3, 157, "Isolated", b"iso", keys[1], mid, ix[8:])
            handler()
            assert keys[0] == m[42:74] and m[10:42] == market[10:42]
            require(m[78:80] == bytes(2) and not m[82], 6006)
            children, = struct.unpack_from("<H", m, 99)
            require(children < 65535, 6011)
            struct.pack_into("<H", m, 99, children + 1)
            advance(m, 101)
            dst[10:44] = keys[1] + ix[8:]
            dst[53:57] = mid
            struct.pack_into("<Q", dst, 129, 1)
            return
        assert data[1][10:42] == keys[0] and bytes(owners[1]) == clearing
        if op == "initialize_domain":
            domain_id, zero = ix[8:], bytes(2)
            dst = init(3, 82, "Domain", b"domain", domain_id)
            signer = bump(4, b"vault_auth", domain_id, zero)
            vault = bump(5, b"vault", domain_id, zero, keys[2])
            allocate(5, 165, token)
            assert keys[7] == token and bytes(owners[2]) == token
            attempts.append(dict(program=list(token), accounts=[list(keys[5]), list(keys[2])],
                                 data=[18, *keys[4]]))
            data[5][:64] = keys[2] + keys[4]
            data[5][108] = 1
            ledger = init(6, 76, "CashLedger", b"cash", domain_id, zero)
            handler()
            require(data[2][44:50] == bytes([6, 1, 0, 0, 0, 0]), 6003)
            require(domain_id == zero, 6002)
            dst[10:78] = domain_id + keys[2] + keys[5] + bytes([vault, signer])
            ledger[10:42] = keys[3]
            return
        if op == "configure_risk_layout":
            market = data[2]
            dst = init(3, 64, "RiskLayout", b"risk_layout", market[42:46])
            handler()
            width, shards, cap = struct.unpack("<QHQ", ix[8:])
            require(1 <= width <= 10**15 and shards in (1, 2, 4, 8, 16, 32) and cap, 6021)
            dst[10:] = market[10:46] + ix[8:]
            return
        if op == "initialize_signing_domain":
            dst = init(3, 76, "OrderSigningDomain", b"sign", keys[2])
            handler()
            require(any(ix[8:]), 6002)
            dst[10:] = keys[2] + ix[8:] + struct.pack("<H", 7)
            return
        if op == "list_market":
            market = init(3, 83, "Market", b"market", ix[8:12])
            state = init(4, 51, "MarketState", b"mstate", ix[8:12])
            handler()
            mid, cross = struct.unpack("<IB", ix[8:])
            require(ix[8:12] == data[2][78:82] and cross in (0, 1), 6007)
            require(mid < 2**32 - 1, 6010)
            struct.pack_into("<I", data[2], 78, mid + 1)
            market[10:47] = keys[2] + ix[8:]
            state[10:50] = keys[3] + struct.pack("<Q", 1)
            return
        assert op == "grant_role"
        mid = data[3][42:46]
        key = ix[9:41]
        dst = init(4, 88, "Role", b"role", data[2][10:12], mid, ix[8:9], key)
        handler()
        require(ix[8] in (1, 2, 3) and any(key) and
                int.from_bytes(ix[41:], "little", signed=True) > int(bank["unixTime"]), 6001)
        dst[10:] = keys[2] + key + mid + ix[8:9] + ix[41:] + bytes([1])

    try:
        apply()
        require(funds[0] == 0 or funds[0] >= base, "rent")
        assert sum(funds) == sum(map(int, bank["funds"]))
        return dict(error=None, post=list(map(list, data)), events=[], funds=list(map(str, funds)),
                    owners=owners, attempts=attempts)
    except Rejected as exc:
        return rollback(exc.args[0])


if __name__ == "__main__":
    for line in sys.stdin:
        print(json.dumps(receipt(json.loads(line)), separators=(",", ":")))
