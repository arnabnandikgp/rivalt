"""Schema-7 order storage with supplied program-address service and invocation depth."""
from copy import deepcopy

from ledger import Rejected, require
from owner import tag


def close_page(bank):
    """Only the header participates. No indexed row or margin data is read."""
    rows = bank["accounts"]
    try:
        require(bytes(bank["ix"][:8]) == tag("global", "close_order_page"), "InvalidInstructionData")
        require(len(rows) >= 2, "NotEnoughAccountKeys")
        payer, page = rows[:2]
        require(payer["signer"] and payer["writable"], "MissingRequiredSignature")
        require(page["address"] != payer["address"], 2040)
        require(page["writable"], 2000)
        require(page["program"] == bank["program"], "IllegalOwner")
        raw = bytes(page["data"])
        require(len(raw) >= 8, "AccountDataTooSmall")
        require(len(raw) >= 109 and raw[:8] == tag("account", "OrderPage"), "InvalidAccountData")
        seeds = [b"orders_v1", raw[10:42], raw[42:74], raw[106:107], raw[9:10]]
        require(any(list(map(bytes, p["seeds"])) == seeds and p["address"] == page["address"]
                    for p in bank["pdas"]), "InvalidSeeds")
        require(raw[8] == 1 and raw[74:106] == bytes(payer["address"]), 6001)
        require(all(r["address"] not in (payer["address"], page["address"]) for r in rows[2:]), 2040)
        require(len(rows) == 2, 6028)
        require(bank["height"] == 1, 6025)
        require(int.from_bytes(raw[107:109], "little") == 0, 6012)
        total = int(payer["lamports"]) + int(page["lamports"])
        require(total < 1 << 64, "ArithmeticOverflow")
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows
    post = deepcopy(rows)
    post[0]["lamports"] = str(total)
    post[1].update(data=[], lamports="0", program=[0] * 32, executable=False)
    return None, post

def initialize(bank):
    """Prepare a vacant legacy cross order on a fresh System destination."""
    rows, calls = bank["accounts"], []
    ix = bytes(bank["ix"])
    keys = [bytes(r["address"]) for r in rows]
    try:
        require(len(ix) >= 8 and ix[:8] == tag("global", "initialize_resting_order"),
                "InvalidInstructionData")
        require(len(rows) >= 4, "NotEnoughAccountKeys")
        require(len(ix) >= 16, "InvalidInstructionData")
        payer, margin, dst, system = rows[:4]
        require(payer["signer"] and payer["writable"], "MissingRequiredSignature")
        require(len(set(keys[:3])) == 3 and keys[3] not in (keys[0], keys[2]), 2040)
        require(keys[3] == bytes(32) and system["executable"], 2007)
        require(margin["program"] == bank["program"], "IllegalOwner")
        raw = bytes(margin["data"])
        require(len(raw) == 1698 and raw[:8] == tag("account", "Margin") and
                int.from_bytes(raw[150:154], "little") <= 16, "InvalidAccountData")
        require(bytes(dst["program"]) == bytes(32) and not dst["data"] and
                not dst["executable"] and not int(dst["lamports"]), "InvalidAccountData")
        addresses = {tuple(map(bytes, p["seeds"])): bytes(p["address"]) for p in bank["pdas"]}
        order = (b"resting", keys[1], ix[8:16])
        bump = next((seeds[-1] for seeds in addresses if seeds[:-1] == order), None)
        require(bump is not None and addresses[order + (bump,)] == keys[2], "InvalidSeeds")
        require(dst["writable"], "PrivilegeEscalation")
        rent = bank["base"] + 390 * bank["rate"]
        amount = int(payer["lamports"])
        payload = bytes(4) + rent.to_bytes(8, "little") + (390).to_bytes(8, "little")
        calls.append(dict(program=system["address"], accounts=[payer["address"], dst["address"]],
                          data=list(payload) + bank["program"]))
        require(amount >= rent, 1)
        m = (b"margin", raw[42:74], raw[74:78], raw[9:10])
        require(addresses.get(m) == keys[1], "InvalidSeeds")
        require(raw[8] == 7 and raw[79] == raw[82] == 0, 6006)
        require(all(k not in (keys[0], keys[2]) for k in keys[4:]), 2040)
        require(len(rows) == 4, 6000)
        require(bank["height"] == 1, 6025)
        expiry = int.from_bytes(raw[141:149], "little", signed=True)
        require(keys[0] == raw[42:74] or
                (keys[0] == raw[109:141] and raw[149] & 1 and int(bank["time"]) < expiry), 6001)
        require(raw[78] == 1, 6006)
        require(amount == rent or amount - rent >= bank["base"], "InsufficientFundsForRent")
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows, calls
    post = deepcopy(rows)
    post[0]["lamports"] = str(amount - rent)
    data = tag("account", "RestingOrder") + bytes([7]) + bump + keys[1] + ix[8:16]
    post[2].update(program=bank["program"], lamports=str(rent), data=list(data.ljust(390, b"\0")))
    return None, post, calls


def packed_totals(bank, sibling, margin, financial, number, addresses):
    """Only active rows explain outstanding obligations on the isolated position."""
    data = bytes(sibling["data"])
    require(sibling["program"] == bank["program"] and not sibling["executable"] and
            len(data) == 6349 and data[:8] == tag("account", "OrderPage"), 6004)
    page = data[106]
    seeds = (b"orders_v1", margin, financial, bytes([page]), data[9:10])
    require(data[8] == 1 and page < 2 and page != number and data[10:42] == margin and
            data[42:74] == financial and addresses.get(seeds) == bytes(sibling["address"]), 6025)
    mask = int.from_bytes(data[107:109], "little")
    total = 0
    for i in range(16):
        if not mask & (1 << i):
            continue
        start = 109 + i * 390
        row = data[start:start+390]
        require(row[:8] != bytes(8), 6012)
        n = int.from_bytes(row[197:201], "little")
        require(row[:8] == tag("account", "RestingOrder") and max(row[152:156]) <= 1 and n <= 3, 6004)
        order_id = int.from_bytes(row[42:50], "little")
        version, index = divmod(order_id, 64)
        require(version and index == page * 16 + i and row[8] == 7 and row[9] == data[9] and
                row[10:42] == margin and row[50:82] == financial, 6025)
        start = 201 + 44*n
        lots, initial, remaining, risk, fee = (
            int.from_bytes(row[j:j+8], "little") for j in range(start+16, start+56, 8))
        require(row[start+56] == 1 and 0 < remaining <= lots and risk <= initial, 6025)
        total += risk + fee
        require(total < 1 << 64, 6010)
    return mask.bit_count(), total


def initialize_page(bank):
    rows, calls = bank["accounts"], []
    ix = bytes(bank["ix"])
    keys = [bytes(r["address"]) for r in rows]
    try:
        require(len(ix) >= 8 and ix[:8] == tag("global", "initialize_order_page"),
                "InvalidInstructionData")
        require(len(rows) >= 5, "NotEnoughAccountKeys")
        require(len(ix) >= 9, "InvalidInstructionData")
        number = ix[8]
        payer, margin, pos, dst, system = rows[:5]
        require(payer["signer"] and payer["writable"], "MissingRequiredSignature")
        require(keys[0] not in keys[1:5] and keys[3] not in (keys[1], keys[2], keys[4]), 2040)
        require(keys[4] == bytes(32) and system["executable"], 2007)
        require(margin["program"] == pos["program"] == bank["program"], "IllegalOwner")
        ma, p = bytes(margin["data"]), bytes(pos["data"])
        require(len(ma) == 1698 and ma[:8] == tag("account", "Margin") and
                int.from_bytes(ma[150:154], "little") <= 16 and
                len(p) == 157 and p[:8] == tag("account", "Isolated"), "InvalidAccountData")
        require(bytes(dst["program"]) == bytes(32) and not dst["data"] and
                not dst["executable"] and not int(dst["lamports"]), "InvalidAccountData")
        addresses = {tuple(map(bytes, w["seeds"])): bytes(w["address"]) for w in bank["pdas"]}
        desired = (b"orders_v1", keys[1], keys[2], ix[8:9])
        bump = next((k[-1] for k in addresses if k[:-1] == desired), None)
        require(bump is not None and addresses[desired + (bump,)] == keys[3], "InvalidSeeds")
        require(dst["writable"], "PrivilegeEscalation")
        rent = bank["base"] + 6349 * bank["rate"]
        cash = int(payer["lamports"])
        body = bytes(4) + rent.to_bytes(8, "little") + (6349).to_bytes(8, "little")
        calls.append(dict(program=system["address"], accounts=[payer["address"], dst["address"]],
                          data=list(body) + bank["program"]))
        require(cash >= rent, 1)
        require(addresses.get((b"margin", ma[42:74], ma[74:78], ma[9:10])) == keys[1], "InvalidSeeds")
        require(ma[8] == 7 and ma[78] == ma[79] == ma[82] == 0, 6006)
        require(addresses.get((b"iso", keys[1], p[53:57], p[42:44], p[9:10])) == keys[2], "InvalidSeeds")
        require(p[8] == 7 and p[44] == 0 and p[10:42] == keys[1], 6005)
        require(all(k not in (keys[0], keys[3]) for k in keys[5:]), 2040)
        require(bank["height"] == 1, 6025)
        require(len(set(keys[5:])) == len(keys[5:]), 6008)
        require(number < 2, 6011)
        expiry = int.from_bytes(ma[141:149], "little", signed=True)
        require(keys[0] == ma[42:74] or
                (keys[0] == ma[109:141] and ma[149] & 1 and int(bank["time"]) < expiry), 6001)
        require(len(rows) <= 6, 6028)
        totals = (0, 0) if len(rows) == 5 else packed_totals(
            bank, rows[5], keys[1], keys[2], number, addresses)
        require(totals == (int.from_bytes(p[145:149], "little"), int.from_bytes(p[137:145], "little")), 6012)
        require(cash == rent or cash - rent >= bank["base"], "InsufficientFundsForRent")
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows, calls
    post = deepcopy(rows)
    post[0]["lamports"] = str(cash - rent)
    header = tag("account", "OrderPage") + bytes([1]) + bump + keys[1] + keys[2] + keys[0] + ix[8:9]
    post[3].update(program=bank["program"], lamports=str(rent), data=list(header.ljust(6349, b"\0")))
    return None, post, calls
