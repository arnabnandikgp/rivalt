"""Reference journal for schema-7 joint backstop enrollment on local-unified.

Only the signed slots, wire, clock, rent and canonical address service are inputs.
The three allocation calls debit the owner's SOL. The USDC commitment is separate.
"""
from copy import deepcopy
from struct import pack, pack_into, unpack_from

from ledger import Rejected, require
from owner import tag


def project(program, accounts, ix, pdas, rate, base, slot):
    raw = bytes(ix)
    zero = bytes(32)
    keys = [bytes(a["address"]) for a in accounts]
    data = [bytes(a["data"]) for a in accounts]
    find = {tuple(map(bytes, p["seeds"][:-1])): (bytes(p["address"]), p["seeds"][-1][0])
            for p in pdas}
    post, calls, events = deepcopy(accounts), [], []

    def invoke(slots, payload):
        calls.append(dict(program=list(zero), accounts=[list(keys[i]) for i in slots],
                          data=list(payload)))

    def allocate(i, width, *seeds):
        address, bump = find.get(seeds, (None, None))
        require(address == keys[i], "InvalidSeeds")
        require(accounts[i]["writable"], "PrivilegeEscalation")
        previous = int(accounts[i]["lamports"])
        cost = max(0, base + rate * width - previous)
        payer = int(post[1]["lamports"])
        if not previous:
            invoke([1, i], pack("<IQQ", 0, cost, width) + bytes(program))
            require(cost <= payer, 1)
        else:
            if cost:
                invoke([1, i], pack("<IQ", 2, cost))
                require(cost <= payer, 1)
            invoke([i], pack("<IQ", 8, width))
            require(not data[i] and bytes(accounts[i]["program"]) == zero, 0)
            invoke([i], pack("<I", 1) + bytes(program))
        post[1]["lamports"] = str(payer - cost)
        post[i].update(lamports=str(previous + cost), program=program)
        return bump

    def linked(i, *seeds):
        require(find.get(seeds) == (keys[i], data[i][9]), "InvalidSeeds")

    try:
        require(len(raw) >= 12 and raw[:8] == tag("global", "register_backstop"),
                "InvalidInstructionData")
        require(len(accounts) >= 11, "NotEnoughAccountKeys")
        require(accounts[0]["signer"], "MissingRequiredSignature")
        require(keys[1] != keys[0], 2040)
        require(accounts[1]["signer"] and accounts[1]["writable"], "MissingRequiredSignature")
        for i, (name, width) in enumerate([("Protocol", 42), ("Domain", 82), ("Market", 83),
                                           ("ExposureBudget", 76), ("Margin", 162)], start=2):
            require(keys[i] != keys[1] and (i < 5 or keys[i] not in keys[:i]), 2040)
            require(accounts[i]["program"] == program, "IllegalOwner")
            require(len(data[i]) >= 8, "AccountDataTooSmall")
            require(len(data[i]) >= width and data[i][:8] == tag("account", name), "InvalidAccountData")
            if i == 6:
                n, = unpack_from("<I", data[i], 150)
                require(162 + 96 * n <= len(data[i]), "InvalidAccountData")
            if i >= 5:
                require(accounts[i]["writable"], 2000)
        require(all(keys[i] not in keys[:i] for i in range(7, 10)), 2040)
        writable = {keys[1], *keys[5:10]}
        require(keys[10] not in writable, 2040)
        require(keys[10] == zero, 2007)
        require(accounts[10]["executable"], "InvalidAccountData")
        cfg, domain, market, budget, source = data[2:7]
        mid = market[42:46]
        rb = allocate(7, 1698, b"margin", keys[1], raw[8:12])
        pb = allocate(8, 157, b"iso", keys[7], mid, bytes(2))
        cb = allocate(9, 127, b"backstop_cap", keys[7], mid)
        linked(2, b"cfg")
        require(cfg[10:42] == keys[0], 2001)
        require(cfg[8] == 7, 6004)
        linked(3, b"domain", domain[10:12])
        require(domain[8] == 7, 6004)
        linked(4, b"market", mid)
        require(market[10:42] == keys[3], 2001)
        require(market[8] == 7, 6007)
        linked(5, b"exposure_cap", mid, bytes(2))
        require(budget[10:42] == keys[4], 2001)
        require(budget[8] == 7, 6004)
        linked(6, b"margin", keys[1], source[74:78])
        require(source[42:74] == keys[1] and source[10:42] == keys[3], 2001)
        # The market and generation are identity metadata, not financial exposure.
        require(source[8] == 7 and not any(source[78:83] + source[91:99]), 6006)
        for i in range(n):
            leg = source[154+96*i:250+96*i]
            require(not any(leg[4:76] + leg[84:96]), 6006)
        require(not any(source[154+96*n:162+96*n]), 6006)
        require(len(raw) >= 44, "InvalidInstructionData")
        require(writable.isdisjoint(keys[11:]), 2040)
        require(len(accounts) == 11, 6000)
        amount, lots, stress, cooldown = unpack_from("<QQQq", raw, 12)
        require(amount > 0 and stress <= amount and cooldown > 0, 6009)
        require(0 < lots <= 10**8, 6011)
        maximum, = unpack_from("<Q", budget, 42)
        assigned, bseq = unpack_from("<QQ", budget, 60)
        require(assigned + lots <= maximum, 6011)
        require(bseq + 1 < 2**64, 6010)
        cash, = unpack_from("<Q", source, 83)
        require(amount <= cash <= 10**15, 6009)
        seq, = unpack_from("<Q", source, 101)
        require(seq + 1 < 2**64, 6010)
    except Rejected as error:
        code, = error.args
        return ({"Custom": code} if isinstance(code, int) else code), accounts, calls, events

    post[5]["data"][60:76] = pack("<QQ", assigned + lots, bseq + 1)
    post[6]["data"][83:91] = pack("<Q", cash - amount)
    post[6]["data"][101:109] = pack("<Q", seq + 1)
    root = bytearray(1698)
    root[:78] = tag("account", "Margin") + bytes([7, rb]) + keys[3] + keys[1] + raw[8:12]
    root[79] = 2
    pack_into("<HQ", root, 99, 1, 1)
    pos = bytearray(157)
    pos[:42] = tag("account", "Isolated") + bytes([7, pb]) + keys[7]
    pack_into("<Q4s", pos, 45, amount, mid)
    pack_into("<Q", pos, 129, 1)
    cap = (tag("account", "BackstopCapacity") + bytes([7, cb]) + keys[7] + keys[8] + mid
           + pack("<QQQqqBQ", lots, 0, stress, cooldown, 0, 1, 1))
    for row, output in zip(post[7:10], (root, pos, cap), strict=True):
        row["data"] = list(output)
    events = [
        list(tag("event", "CustodyMovement") + bytes([7]) + keys[3] + pack("<QQB", int(slot), seq+1, 2)
             + keys[1] + keys[6] + keys[8] + pack("<QQQ", amount, cash-amount, amount)),
        list(tag("event", "BackstopChanged") + bytes([7]) + keys[3] + mid + keys[9] + keys[7] + keys[8]
             + keys[1] + pack("<QBQQQqq", 1, 1, lots, 0, stress, cooldown, 0)),
    ]
    assert sum(int(a["lamports"]) for a in accounts) == sum(int(a["lamports"]) for a in post)
    if accounts[1]["lamports"] != post[1]["lamports"] and 0 < int(post[1]["lamports"]) < base:
        return "InsufficientFundsForRent", accounts, calls, events
    return None, post, calls, events
