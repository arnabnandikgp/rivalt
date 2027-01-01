"""Independent schema-7 local-unified fee counter receipt for both creation branches."""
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
        current = int(counter["lamports"])
        idle = bytes(counter["program"]) == bytes(32) and not counter["data"] and not counter["executable"]
        require(current or idle, "InvalidAccountData")
        addresses = {tuple(map(bytes, a["seeds"])): bytes(a["address"]) for a in bank["pdas"]}
        seeds = (b"fee_counter", keys[1], ix[8:9])
        bump = next((s[-1] for s in addresses if s[:-1] == seeds), None)
        require(bump is not None and addresses[seeds + (bump,)] == keys[2], "InvalidSeeds")
        require(counter["writable"], "PrivilegeEscalation")

        # The initializer allocates before checking market constraints or shard range.
        rent = bank["base"] + 59 * bank["rate"]
        amount = int(payer["lamports"])
        charge = max(0, rent - current)

        def invoke(payload, *accounts):
            calls.append(dict(program=system["address"], accounts=[a["address"] for a in accounts],
                              data=list(payload)))

        if current == 0:
            payload = bytes(4) + rent.to_bytes(8, "little") + (59).to_bytes(8, "little")
            invoke(payload + bytes(bank["program"]), payer, counter)
            require(amount >= rent, 1)
        else:
            if charge:
                invoke((2).to_bytes(4, "little") + charge.to_bytes(8, "little"), payer, counter)
                require(amount >= charge, 1)
            invoke((8).to_bytes(4, "little") + (59).to_bytes(8, "little"), counter)
            require(idle, 0)
            invoke((1).to_bytes(4, "little") + bytes(bank["program"]), counter)
        require(addresses.get((b"market", data[42:46], data[9:10])) == keys[1], "InvalidSeeds")
        require(data[8] == 7, 6004)
        require(all(k not in (keys[0], keys[2]) for k in keys[4:]), 2040)
        require(len(rows) == 4, 6000)
        require(ix[8] < 4, 6011)
        require(charge == 0 or amount == charge or amount - charge >= bank["base"],
                "InsufficientFundsForRent")
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows, calls

    post = deepcopy(rows)
    post[0]["lamports"] = str(amount - charge)
    contents = tag("account", "FeeCounter") + bytes([7]) + bump + ix[8:9] + keys[1] + bytes(16)
    post[2].update(program=bank["program"], lamports=str(current + charge), data=list(contents))
    return None, post, calls
