"""Schema-7 retirement from the initial bank only. The bank supplies the PDA service."""
from copy import deepcopy
import struct

from ledger import Rejected, require
from owner import advance, clear, portfolio, tag


def retire(bank):
    """Project both account writes, discarding them together on either overflow."""
    initial = bank["accounts"]
    keys = [bytes(a["address"]) for a in initial]
    data = [bytearray(a["data"]) for a in initial]

    def account(i, kind, size):
        row = initial[i]
        require(row["writable"], 2000)
        require(row["program"] == bank["program"], "IllegalOwner")
        require(len(data[i]) == size and data[i][:8] == tag("account", kind), "InvalidAccountData")

    def address(i, *seeds):
        parts = list(map(list, (*seeds, data[i][9:10])))
        matched = [bytes(p["address"]) for p in bank["pdas"] if p["seeds"] == parts]
        require(matched == [keys[i]], "InvalidSeeds")

    if bytes(bank["ix"][:8]) != tag("global", "retire_maker"):
        raise ValueError("unexpected capital selector")
    try:
        require(len(keys) >= 3, "NotEnoughAccountKeys")
        require(initial[0]["signer"], "MissingRequiredSignature")
        require(len(set(keys[:3])) == 3, 2040)
        account(1, "MakerRegistration", 215)
        reg, margin = data[1:3]
        identity = reg[10:14]
        address(1, b"maker", identity)
        require(reg[78:110] == keys[2] and reg[46:78] == keys[0], 2001)
        require(reg[8] == 7 and reg[214] == 1, 6014)
        account(2, "Margin", 1698)
        address(2, b"margin", keys[0], identity)
        require(margin[42:74] == keys[0], 2001)
        require(margin[8] == 7 and margin[79] == 1 and margin[82] == 0
                and reg[14:46] == margin[10:42], 6014)
        require(len(keys) == 3, 6000)
        slots, session = portfolio(margin)
        cash, reserved, children = struct.unpack_from("<QQH", margin, 83)
        require(not any((session, cash, reserved, children)) and all(map(clear, slots.values())), 6012)
        advance(margin, 101)
        advance(reg, 206)
        margin[82], reg[214] = 1, 0
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), initial
    post = deepcopy(initial)
    post[1]["data"] = list(reg)
    post[2]["data"] = list(margin)
    return None, post
