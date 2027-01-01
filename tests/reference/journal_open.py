"""Independent schema-7 reference for the insurance journal initializer.

An address response is supplied for each query. Reconstruct the System
calls and the source-specific record using only the signed bank projection.
"""
from copy import deepcopy

from ledger import Rejected, require
from owner import tag


def initialize(bank):
    rows = bank["accounts"]
    keys = [bytes(r["address"]) for r in rows]
    ix = bytes(bank["ix"])
    program = bank["program"]
    derivations = {tuple(map(bytes, r["seeds"])): bytes(r["address"]) for r in bank["pdas"]}
    calls = []

    def call(indices, data):
        calls.append(dict(program=list(bytes(32)), accounts=[rows[i]["address"] for i in indices],
                          data=list(data)))

    def scalar(x):
        return x.to_bytes(8, "little")

    try:
        require(ix[:8] == tag("global", "initialize_insurance_journal"), "InvalidInstructionData")
        require(len(rows) >= 7, "NotEnoughAccountKeys")
        payer, _, _, _, _, dest, system = rows[:7]
        require(payer["signer"] and payer["writable"], "MissingRequiredSignature")
        require(keys[0] not in keys[1:7] and keys[5] not in keys[1:5] + [keys[6]], 2040)
        require(keys[6] == bytes(32) and system["executable"], 2007)
        for r, size, kind in zip(rows[1:5], [42, 82, 83, 92],
                                 ["Protocol", "Domain", "Market", "MarketInsurance"], strict=True):
            require(r["program"] == program, "IllegalOwner")
            data = bytes(r["data"])
            require(len(data) >= 8, "AccountDataTooSmall")
            require(len(data) >= size and data[:8] == tag("account", kind), "InvalidAccountData")
        cfg, domain, market, ins = (bytes(r["data"]) for r in rows[1:5])
        number = market[42:46]
        query = (b"ins_journal", keys[2], number, bytes(2))
        hit = next((k for k in derivations if k[:-1] == query), None)
        require(hit is not None and derivations[hit] == keys[5], "InvalidSeeds")
        bump = hit[-1]
        require(dest["writable"], "PrivilegeEscalation")
        rent = bank["base"] + 204 * bank["rate"]
        available = int(payer["lamports"])
        prior = int(dest["lamports"])
        charge = max(0, rent - prior)
        if prior == 0:
            call([0, 5], bytes(4) + scalar(charge) + scalar(204) + bytes(program))
            require(available >= charge, 1)
        else:
            if charge:
                call([0, 5], (2).to_bytes(4, "little") + scalar(charge))
                require(available >= charge, 1)
            call([5], (8).to_bytes(4, "little") + scalar(204))
            require(not dest["data"] and bytes(dest["program"]) == bytes(32), 0)
            call([5], (1).to_bytes(4, "little") + bytes(program))

        for j, (record, seeds, related) in enumerate([
                (cfg, (b"cfg",), 0),
                (domain, (b"domain", domain[10:12]), None),
                (market, (b"market", number), 2),
                (ins, (b"ins", number), 3)], start=1):
            require(derivations.get((*seeds, record[9:10])) == keys[j], "InvalidSeeds")
            if related is not None:
                require(record[10:42] == keys[related], 2001)
            require(record[8] == 7, 6004)
        require(len(ix) >= 16, "InvalidInstructionData")
        require(all(k not in (keys[0], keys[5]) for k in keys[7:]), 2040)
        require(len(rows) == 7, 6000)
        limit = int.from_bytes(ix[8:16], "little")
        require(limit <= 10**15, 6009)
        require(charge == 0 or available == charge or available - charge >= bank["base"], "InsufficientFundsForRent")
    except Rejected as exc:
        reason, = exc.args
        return ({"Custom": reason} if isinstance(reason, int) else reason), rows, calls
    post = deepcopy(rows)
    post[0]["lamports"] = str(available - charge)
    encoded = (tag("account", "InsuranceJournal") + bytes([7]) + bump + b"".join(keys[2:5])
               + bytes(2) + scalar(limit) + bytes(8*2 + 16*4 + 8))
    post[5].update(lamports=str(prior + charge), program=program, data=list(encoded))
    return None, post, calls
