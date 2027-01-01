"""Independent schema-7 local-unified fee counter receipt on a fresh System key."""
from copy import deepcopy

from ledger import Rejected, require
from owner import tag


def initialize_fee_counter(bank):
    """Predict the provisional System transfer and the bank-visible outcome."""
    rows, calls = bank["accounts"], []
    keys = [bytes(r["address"]) for r in rows]
    ix = bytes(bank["ix"])
    try:
        require(ix[:8] == tag("global", "initialize_fee_counter"), "InvalidInstructionData")
        require(len(rows) >= 4, "NotEnoughAccountKeys")
        require(len(ix) >= 9, "InvalidInstructionData")
        payer, market, counter, system = rows[:4]
        require(len(set(keys[:3])) == 3 and keys[3] not in (keys[0], keys[2]), 2040)
        require(payer["signer"] and payer["writable"], "MissingRequiredSignature")
        require(keys[3] == bytes(32) and system["executable"], 2007)
        require(market["program"] == bank["program"], "IllegalOwner")
        data = bytes(market["data"])
        require(len(data) >= 8, "AccountDataTooSmall")
        require(len(data) >= 83 and data[:8] == tag("account", "Market"), "InvalidAccountData")
        require(bytes(counter["program"]) == bytes(32) and not counter["data"]
                and not counter["executable"] and int(counter["lamports"]) == 0,
                "InvalidAccountData")
        addresses = {tuple(map(bytes, a["seeds"])): bytes(a["address"]) for a in bank["pdas"]}
        seeds = (b"fee_counter", keys[1], ix[8:9])
        bump = next((s[-1] for s in addresses if s[:-1] == seeds), None)
        require(bump is not None and addresses[seeds + (bump,)] == keys[2], "InvalidSeeds")
        require(counter["writable"], "PrivilegeEscalation")

        # The initializer allocates before checking market constraints or shard range.
        rent = bank["base"] + 59 * bank["rate"]
        amount = int(payer["lamports"])
        payload = bytes(4) + rent.to_bytes(8, "little") + (59).to_bytes(8, "little")
        calls.append(dict(program=system["address"], accounts=[payer["address"], counter["address"]],
                          data=list(payload) + bank["program"]))
        require(amount >= rent, 1)
        require(addresses.get((b"market", data[42:46], data[9:10])) == keys[1], "InvalidSeeds")
        require(data[8] == 7, 6004)
        require(all(k not in (keys[0], keys[2]) for k in keys[4:]), 2040)
        require(len(rows) == 4, 6000)
        require(ix[8] < 4, 6011)
        require(amount == rent or amount - rent >= bank["base"], "InsufficientFundsForRent")
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows, calls

    post = deepcopy(rows)
    post[0]["lamports"] = str(amount - rent)
    contents = tag("account", "FeeCounter") + bytes([7]) + bump + ix[8:9] + keys[1] + bytes(16)
    post[2].update(program=bank["program"], lamports=str(rent), data=list(contents))
    return None, post, calls
