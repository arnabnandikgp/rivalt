"""Schema 7 configure_exposure_budget for a System governor and clearing records.

Reconstruct the budget independently from its input amounts. The address
witnesses are the SDK's canonical PDAs. No post-state, logs or errors enter
the decision. A suffix on any Borsh image remains uninterpreted.
"""
from copy import deepcopy
from hashlib import sha256
from struct import pack, unpack_from


def discriminator(name):
    return sha256(name.encode()).digest()[:8]


def project(program, accounts, ix, pdas):
    wire = bytes(ix)

    def refuse(error):
        return ({"Custom": error} if isinstance(error, int) else error), accounts

    def find(*seeds):
        for row in pdas:
            if tuple(map(bytes, row["seeds"][:-1])) == seeds:
                bump, = row["seeds"][-1]
                return row["address"], bump
        return None, None

    if wire[:8] != discriminator("global:configure_exposure_budget"):
        return refuse("InvalidInstructionData")
    if len(accounts) < 4:
        return refuse("NotEnoughAccountKeys")

    gov, cfg, market, budget = accounts[:4]
    if not gov["signer"]:
        return refuse("MissingRequiredSignature")
    for index, row, name, width in ((1, cfg, "Protocol", 42), (2, market, "Market", 83),
                                    (3, budget, "ExposureBudget", 76)):
        if index == 3 and row["address"] in [a["address"] for a in accounts[:3]]:
            return refuse(2040)
        if row["program"] != program:
            return refuse("IllegalOwner")
        raw = bytes(row["data"])
        if len(raw) < 8:
            return refuse("AccountDataTooSmall")
        if len(raw) < width or raw[:8] != discriminator("account:" + name):
            return refuse("InvalidAccountData")
    if not budget["writable"]:
        return refuse(2000)

    market_id = bytes(market["data"][42:46])
    for row, seeds, bound in ((cfg, [b"cfg"], gov), (market, [b"market", market_id], None),
                              (budget, [b"exposure_cap", market_id, bytes(2)], market)):
        if find(*seeds) != (row["address"], row["data"][9]):
            return refuse("InvalidSeeds")
        if bound is not None and row["data"][10:42] != bound["address"]:
            return refuse(2001)
        if row["data"][8] != 7:
            return refuse(6004)
    if len(wire) < 26:
        return refuse("InvalidInstructionData")
    if any(row["address"] == budget["address"] for row in accounts[4:]):
        return refuse(2040)
    if len(accounts) != 4:
        return refuse(6000)

    raw = bytes(budget["data"])
    revision, assigned, sequence = unpack_from("<QQQ", raw, 52)
    expected, maximum, stress = unpack_from("<QQH", wire, 8)
    if revision != expected or maximum < assigned or stress > 10_000:
        return refuse(6011)
    if max(revision, sequence) == 2**64 - 1:
        return refuse(6010)
    amounts = pack("<QHQQQ", maximum, stress, revision + 1, assigned, sequence + 1)
    result = deepcopy(accounts)
    result[3]["data"][42:76] = amounts
    return None, result
