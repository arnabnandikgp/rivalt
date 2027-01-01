"""Independent schema-7 release receipt from a signed bank and address responses."""
from copy import deepcopy
import struct

from ledger import Rejected, require
from owner import LIMIT, advance, tag, word

SCALE = 10**12


def flat(pos):
    """Well-formed live exposure refuses differently from malformed coefficients."""
    lots, = struct.unpack_from("<q", pos, 57)
    basis, checkpoint, trade, funding = (
        int.from_bytes(pos[i:i+16], "little", signed=True) for i in (65, 81, 97, 113))
    require(abs(lots) <= 10**8 and max(map(abs, (basis, checkpoint, trade, funding))) <= 10**32, 6010)
    if lots:
        require(10**6 * abs(lots) <= abs(basis) <= 10**21 * abs(lots) and lots * basis > 0
                and basis % 10**6 == 0 and checkpoint % lots == 0
                and abs(checkpoint) <= 10**21 * abs(lots), 6010)
    else:
        require(not basis and not checkpoint, 6010)
    return not any((lots, trade, funding))


def release(bank):
    rows = bank["accounts"]
    keys = [bytes(a["address"]) for a in rows]
    images = [bytearray(a["data"]) for a in rows]
    derive = {tuple(map(bytes, w["seeds"])): bytes(w["address"]) for w in bank["pdas"]}
    events = []

    def fixed(i, kind, size):
        a = images[i]
        require(rows[i]["program"] == bank["program"], "IllegalOwner")
        require(len(a) >= 8, "AccountDataTooSmall")
        require(len(a) >= size and a[:8] == tag("account", kind), "InvalidAccountData")
        require(i == 4 or rows[i]["writable"], 2000)
        return a

    def address(i, *parts):
        query = (*parts, bytes(images[i][9:10]))
        require(derive.get(query) == keys[i], "InvalidSeeds")

    used = set()

    def witness(key, kind, size, error, writable=True):
        require(key in keys[6:], error)
        index = keys.index(key, 6)
        used.add(index)
        row, image = rows[index], images[index]
        require(not writable or row["writable"], 6028)
        require(row["program"] == bank["program"] and not row["executable"]
                and len(image) == size and image[:8] == tag("account", kind), 6004)
        return image

    try:
        require(len(rows) >= 6, "NotEnoughAccountKeys")
        require(bytes(bank["ix"][:8]) == tag("global", "release_backstop"), "InvalidInstructionData")
        require(rows[0]["signer"], "MissingRequiredSignature")
        for j in (1, 2, 3, 5):
            require(keys.count(keys[j]) == 1, 2040)
        m = fixed(1, "Margin", 162)
        require(162 + 96 * int.from_bytes(m[150:154], "little") <= len(m), "InvalidAccountData")
        cap = fixed(2, "BackstopCapacity", 127)
        ip = fixed(3, "Isolated", 157)
        rec = fixed(4, "ExecutionRecord", 124)
        budget = fixed(5, "ExposureBudget", 76)
        domain, market = bytes(m[10:42]), bytes(cap[74:78])
        address(1, b"margin", keys[0], bytes(m[74:78]))
        require(m[42:74] == keys[0], 2001)
        require(m[8] == 7 and m[79] == 2 and m[78] == m[82] == 0, 6006)
        address(2, b"backstop_cap", keys[1], market)
        require(cap[10:42] == keys[1] and cap[42:74] == keys[3], 2001)
        require(cap[8] == 7 and cap[118] == 1, 6005)
        address(3, b"iso", keys[1], market, bytes(2))
        require(ip[10:42] == keys[1], 2001)
        require(ip[8] == 7 and not any(ip[42:45]) and ip[53:57] == market, 6005)
        address(4, b"exec", keys[3])
        require(rec[8] == 7 and rec[10:42] == keys[3] and rec[42:74] == domain and not rec[74]
                and rec[75:79] == market and not rec[81], 6023)
        address(5, b"exposure_cap", market, bytes(2))
        require(budget[8] == 7, 6004)
        now = int(bank["now"])
        deadline, = struct.unpack_from("<q", cap, 110)
        require(deadline > 0 and (now < 0 or now >= deadline), 6038)
        clear = flat(ip)
        lots, held = word(cap, 86), word(ip, 137)
        require(lots <= 10**8 and held <= LIMIT, 6010)
        require(now >= deadline and clear and not lots and not held, 6012)
        require(len(keys[6:]) <= 64, 6011)
        require(len(set(keys[6:])) == len(keys[6:]), 6008)
        principal, fraction, cash = word(ip, 45), word(ip, 149), word(m, 83)
        if fraction:
            require(not any(ip[145:149]) and not any(m[80:82]), 6012)
            owner = derive.get((b"trader_residual", domain, keys[0], bytes(2)))
            balance = witness(owner, "TraderResidualBalance", 100, 6002)
            require(balance[8] == 7 and balance[10:42] == domain and balance[42:74] == keys[0]
                    and not any(balance[74:76]), 6002)
            prior = int.from_bytes(balance[76:92], "little")
            require(prior < SCALE, 6013)
            atoms, retained = divmod(prior + fraction, SCALE)
            if atoms:
                profile = witness(domain, "Domain", 82, 6002, False)
                identifier = bytes(profile[10:12])
                require(profile[8] == 7 and derive.get((b"domain", identifier)) == domain, 6002)
                ledger = witness(derive.get((b"cash", identifier, bytes(2))), "CashLedger", 76, 6013)
                require(ledger[8] == 7 and ledger[10:42] == domain and not any(ledger[42:44]), 6004)
                active, fees, pool = struct.unpack_from("<QQQ", ledger, 44)
                require(active + fees + pool <= LIMIT and pool >= atoms, 6013)
                struct.pack_into("<QQQ", ledger, 44, active + atoms, fees, pool - atoms)
                advance(ledger, 68)
                cash += atoms
                require(cash <= LIMIT, 6010)
            seq = advance(balance, 92)
            balance[76:92] = retained.to_bytes(16, "little")
            ip[149:157] = bytes(8)
            require(len(used) == len(rows)-6, 6028)
            events.append(list(tag("event", "LaneResidualReleased") + bytes([7]) + domain
                               + keys[3] + keys[1] + keys[0] + struct.pack("<Q", fraction)
                               + prior.to_bytes(16, "little") + retained.to_bytes(16, "little")
                               + struct.pack("<QQ", atoms, seq)))
        require(len(used) == len(rows)-6, 6028)
        cash += principal
        require(not principal or cash <= LIMIT, 6009)
        struct.pack_into("<Q", m, 83, cash)
        struct.pack_into("<Q", ip, 45, 0)
        assigned = word(budget, 60) - word(cap, 78)
        require(assigned >= 0, 6010)
        struct.pack_into("<Q", budget, 60, assigned)
        advance(budget, 68)
        cap[118] = 0
        cap_seq = advance(cap, 119)
        children, = struct.unpack_from("<H", m, 99)
        require(children > 0, 6010)
        struct.pack_into("<H", m, 99, children - 1)
        seq = advance(m, 101)
        ip[44] = 1
        advance(ip, 129)
        if principal:
            events.append(list(struct.pack(
                "<8sB32sQQB32s32s32sQQQ", tag("event", "CustodyMovement"), 7,
                domain, int(bank["slot"]), seq, 2, keys[0], keys[3], keys[1], principal, 0, cash)))
        events.append(list(tag("event", "BackstopChanged") + bytes([7]) + domain + market
                           + keys[2] + keys[1] + keys[3] + keys[0] + struct.pack("<QB", cap_seq, 0)
                           + cap[78:118]))
    except Rejected as exc:
        code, = exc.args
        return ({"Custom": code} if isinstance(code, int) else code), rows, events
    post = deepcopy(rows)
    for row, image in zip(post, images, strict=True):
        row["data"] = list(image)
    return None, post, events
