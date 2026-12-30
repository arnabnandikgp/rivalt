"""Schema-7 directory, page and membership receipts for canonical initial banks.

Derive the destination, header, rent debit, System call, event, parent bit
and position shard from inputs. Address derivation uses supplied witnesses.
The declared slots have distinct addresses, fresh destinations and separate fee
payers. Layout fixtures may append aliases of those slots.
"""
import json
import struct
import sys
from hashlib import sha256

from ledger import Rejected, require
from owner import tag, word


FORMS = {
    tag("global", "prepare_" + suffix): (suffix, name, size, count)
    for suffix, name, size, count in [
        ("directory_root", "RiskDirectory", 34, 4),
        ("directory_child", "RiskDirectory", 34, 4),
        ("tick_page", "RiskTickPage", 41 + 64 * (60 + 8), 4),
        ("cross_record", "ExecutionRecord", 124, 4),
        ("position_record", "ExecutionRecord", 124, 6),
        ("trader_residual", "TraderResidualBalance", 100, 5),
    ]
}


def receipt(bank):
    accounts = bank["accounts"]
    ix = bytes(bank["ix"])
    kind, name, size, count = FORMS[ix[:8]]
    width = {"directory_root": 11, "directory_child": 17, "tick_page": 16}.get(kind, 8)

    def refuse(error, attempts=()):
        return dict(error=error, post=[a["data"] for a in accounts], events=[],
                    funds=bank["funds"], owners=[a["program"] for a in accounts],
                    attempts=list(attempts))

    if len(accounts) < count:
        return refuse("NotEnoughAccountKeys")
    if len(ix) < width:
        return refuse("InvalidInstructionData")
    ix = ix[:width]
    keys = [bytes(a["address"]) for a in accounts[:count]]
    assert len(set(keys)) == count and keys[-1] == bytes(32)
    assert accounts[count-1]["executable"] and accounts[0]["signer"] and accounts[0]["writable"]
    data = [bytearray(a["data"]) for a in accounts]
    owners = [a["program"] for a in accounts]
    funds = list(map(int, bank["funds"]))
    dest = count - 2
    assert accounts[dest]["writable"] and not data[dest] and not funds[dest]
    assert bytes(owners[dest]) == bytes(32)
    rent = bank["base"] + bank["rate"] * size
    assert funds[0] >= bank["base"]
    create = dict(program=list(keys[-1]), accounts=[list(keys[0]), list(keys[-2])],
                  data=list(struct.pack("<IQQ32s", 0, rent, size, bytes(bank["clearing"]))))
    if len(accounts) > count:
        if funds[0] < rent:
            return refuse(1, [create])
        writers = {key for key, account in zip(keys, accounts) if account["writable"]}
        repeated = any(bytes(a["address"]) in writers for a in accounts[count:])
        return refuse(2040 if repeated else 6000, [create])
    events = []

    def bump(i, *seeds):
        matches = {p["bump"] for p in bank["pdas"] if bytes(p["address"]) == keys[i]
                   and list(map(bytes, p["seeds"])) == list(seeds)}
        assert len(matches) == 1
        return matches.pop()

    def check(i, label, length, *seeds):
        assert owners[i] == bank["clearing"] and not accounts[i]["executable"]
        assert len(data[i]) == length
        assert data[i][:10] == tag("account", label) + bytes([7, bump(i, *seeds)])

    def init(*seeds):
        data[-2] = bytearray(size)
        data[-2][:10] = tag("account", name) + bytes([7, bump(-2, *seeds)])
        return data[-2]

    def apply():
        require(funds[0] >= rent, 1)
        if kind in ("directory_root", "position_record"):
            layout = data[1]
            market = layout[42:46]
            check(1, "RiskLayout", 64, b"risk_layout", market)
            shards, = struct.unpack_from("<H", layout, 54)
        if kind == "directory_root":
            side, shard = struct.unpack("<BH", ix[8:])
            dst = init(b"rdir", market, ix[8:9], ix[9:], bytes([10]), bytes(8))
            require(side < 2 and shard < shards, 6021)
            dst[10:18] = market + ix[8:] + bytes([10])
            return
        if kind in ("directory_child", "tick_page"):
            parent = data[1]
            assert accounts[1]["writable"]
            fields = parent[10:14], parent[14:15], parent[15:17]
            check(1, "RiskDirectory", 34, b"rdir", *fields, parent[17:18], parent[18:26])
            if kind == "directory_child":
                level, path = struct.unpack("<BQ", ix[8:])
                dst = init(b"rdir", *fields, ix[8:9], ix[9:])
                require(level < 10 and level + 1 == parent[17], 6021)
                require(parent[17] != 10 or path < 16, 6021)
                dst[10:26] = parent[10:17] + ix[8:]
            else:
                page, = struct.unpack("<q", ix[8:])
                path = page + 2**63
                dst = init(b"tick", *fields, ix[8:])
                require(parent[17] == 0, 6021)
                dst[10:33] = parent[10:17] + struct.pack("<qQ", page, 1)
                events.append(list(tag("event", "RiskPagePrepared") + bytes([7]) + dst[10:33] + keys[-2]))
            prefix, bit = divmod(path, 64)
            require(prefix == word(parent, 18), 6021)
            parent[26 + bit // 8] |= 1 << (bit % 8)
            return

        assert len(ix) == 8
        i = 1 if kind == "cross_record" else 2
        m = data[i]
        check(i, "Margin", 1698, b"margin", m[42:74], m[74:78])
        require(not m[82] and m[78] == (kind == "cross_record"),
                6006 if kind == "trader_residual" else 6005)
        if kind == "trader_residual":
            check(1, "Domain", 82, b"domain", data[1][10:12])
            assert keys[1] == m[10:42]
            require(m[80:82] == bytes(2), 6006)
            dst = init(b"trader_residual", keys[1], m[42:74], bytes(2))
            require(m[79] in (0, 1, 2), 6006)
            dst[10:74] = m[10:74]
            return

        dst = init(b"exec", keys[-3])
        dst[10:74] = keys[-3] + m[10:42]
        struct.pack_into("<Q", dst, 108, 1)
        if kind == "cross_record":
            count, = struct.unpack_from("<I", m, 150)
            assert count <= 16
            require(m[79] == 0, 6005)
            for j in range(count):
                require(word(m, 158 + j * 96) == 0, 6023)
            dst[74] = 1
            return
        pos = data[3]
        check(3, "Isolated", 157, b"iso", keys[2], market, pos[42:44])
        assert m[10:42] == layout[10:42] and pos[10:42] == keys[2]
        require(not pos[44] and pos[53:57] == market and word(pos, 57) == 0, 6023)
        require(shards in (1, 2, 4, 8, 16, 32), 6021)
        digest = sha256(keys[3] + market + bytes([7])).digest()
        shard = int.from_bytes(digest[:2], "little") % shards
        dst[75:81] = market + struct.pack("<H", shard)

    try:
        apply()
        require(funds[0] == rent or funds[0] - rent >= bank["base"], "rent")
    except Rejected as exc:
        # A post-instruction rent rejection leaves the attempted event
        # in the trace. Earlier failures occur before the page emission.
        attempted = events if exc.args[0] == "rent" else []
        return dict(error=exc.args[0], post=[a["data"] for a in accounts], events=attempted,
                    funds=bank["funds"], owners=owners, attempts=[create])
    owners[-2] = bank["clearing"]
    funds[0] -= rent
    funds[-2] += rent
    assert len(data[-2]) == size
    return dict(error=None, post=list(map(list, data)), events=events,
                funds=list(map(str, funds)), owners=owners, attempts=[create])


if __name__ == "__main__":
    for line in sys.stdin:
        print(json.dumps(receipt(json.loads(line)), separators=(",", ":")))
