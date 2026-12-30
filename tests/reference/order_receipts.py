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
