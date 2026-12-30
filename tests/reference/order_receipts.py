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
