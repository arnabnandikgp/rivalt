"""Schema 7 local-unified reference for initialize_exposure_budget.

The input contains the original account slots, the serialized instruction and
kit's canonical address witnesses. No result, log or sampled error is an input.
Classic creation, funded allocation and late rollback use the same projection.
"""
from copy import deepcopy
from hashlib import sha256
from struct import pack, unpack_from


def discriminator(name):
    return sha256(name.encode()).digest()[:8]


def project(program, accounts, ix, pdas, rate, base):
    """Return the projected error, visible slots and attempted System calls."""
    wire = bytes(ix)
    system = [0] * 32
    calls = []

    def refuse(error):
        return ({"Custom": error} if isinstance(error, int) else error), accounts, calls

    def invoke(slots, payload):
        calls.append({
            "program": system,
            "accounts": [accounts[i]["address"] for i in slots],
            "data": list(payload),
        })

    def find(*seeds):
        for row in pdas:
            if tuple(map(bytes, row["seeds"][:-1])) == seeds:
                bump, = row["seeds"][-1]
                return row["address"], bump
        return None, None

    if wire[:8] != discriminator("global:initialize_exposure_budget"):
        return refuse("InvalidInstructionData")
    if len(accounts) < 5:
        return refuse("NotEnoughAccountKeys")

    gov, cfg, market, dst, sys = accounts[:5]
    if not gov["signer"] or not gov["writable"]:
        return refuse("MissingRequiredSignature")
    for parent, name, width in ((cfg, "Protocol", 42), (market, "Market", 83)):
        if parent["address"] == gov["address"]:
            return refuse(2040)
        if parent["program"] != program:
            return refuse("IllegalOwner")
        raw = bytes(parent["data"])
        if len(raw) < 8:
            return refuse("AccountDataTooSmall")
        if len(raw) < width or raw[:8] != discriminator("account:" + name):
            return refuse("InvalidAccountData")
    if dst["address"] in [a["address"] for a in accounts[:3]]:
        return refuse(2040)
    if sys["address"] in (gov["address"], dst["address"]):
        return refuse(2040)
    if sys["address"] != system:
        return refuse(2007)
    if not sys["executable"]:
        return refuse("InvalidAccountData")

    market_id = bytes(market["data"][42:46])
    address, bump = find(b"exposure_cap", market_id, pack("<H", 0))
    if address != dst["address"]:
        return refuse("InvalidSeeds")
    if not dst["writable"]:
        return refuse("PrivilegeEscalation")
    minimum = base + 76 * rate
    start = int(dst["lamports"])
    debit = max(0, minimum - start)
    payer = int(gov["lamports"])
    if start == 0:
        invoke([0, 3], pack("<IQQ", 0, minimum, 76) + bytes(program))
        if payer < minimum:
            return refuse(1)
    else:
        if debit:
            invoke([0, 3], pack("<IQ", 2, debit))
            if payer < debit:
                return refuse(1)
        invoke([3], pack("<IQ", 8, 76))
        if dst["data"] or dst["program"] != system:
            return refuse(0)
        invoke([3], pack("<I", 1) + bytes(program))

    if find(b"cfg") != (cfg["address"], cfg["data"][9]):
        return refuse("InvalidSeeds")
    if cfg["data"][10:42] != gov["address"]:
        return refuse(2001)
    if cfg["data"][8] != 7:
        return refuse(6004)
    if find(b"market", market_id) != (market["address"], market["data"][9]):
        return refuse("InvalidSeeds")
    if market["data"][8] != 7:
        return refuse(6004)
    if len(wire) < 18:
        return refuse("InvalidInstructionData")
    if any(a["address"] in (gov["address"], dst["address"]) for a in accounts[5:]):
        return refuse(2040)
    if len(accounts) != 5:
        return refuse(6000)
    cap, stress = unpack_from("<QH", wire, 8)
    if not cap or stress > 10_000:
        return refuse(6011)
    if debit and 0 < payer - debit < base:
        return refuse("InsufficientFundsForRent")

    data = (discriminator("account:ExposureBudget") + bytes([7, bump])
            + bytes(market["address"]) + pack("<QHQQQ", cap, stress, 1, 0, 1))
    assert len(data) == 76
    result = deepcopy(accounts)
    result[0]["lamports"] = str(payer - debit)
    result[3].update(program=program, data=list(data), lamports=str(start + debit))
    assert sum(int(a["lamports"]) for a in result) == sum(int(a["lamports"]) for a in accounts)
    return None, result, calls
