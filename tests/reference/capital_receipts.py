"""Schema-7 retirement from the initial bank only. The bank supplies the PDA service."""
from copy import deepcopy
import struct

from ledger import Rejected, require
from owner import advance, clear, portfolio, tag, word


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


def publication(bank):
    """Quote replacement is separate. Repricing cannot refill a lane."""
    rows = bank["accounts"]
    ix = bytes(bank["ix"])
    move = ix[:8] == tag("global", "reprice_binding")
    if not move and ix[:8] != tag("global", "revoke_binding"):
        raise ValueError("unexpected publication selector")
    try:
        require(len(rows) >= 2, "NotEnoughAccountKeys")
        actor, record = rows[:2]
        signer = bytes(actor["address"])
        require(actor["signer"], "MissingRequiredSignature")
        require(actor["address"] != record["address"], 2040)
        require(record["writable"], 2000)
        require(record["program"] == bank["program"], "IllegalOwner")
        body = bytearray(record["data"])
        require(len(body) == 1750 and body[:8] == tag("account", "BindingPublication"),
                "InvalidAccountData")
        seeds = [list(b"firm"), list(body[10:42]), [body[9]]]
        require([w["address"] for w in bank["pdas"] if w["seeds"] == seeds] == [record["address"]],
                "InvalidSeeds")
        require(body[8] == 7, 6004)
        require(len(ix) >= (24 if move else 16), "InvalidInstructionData")
        require(len(rows) == 2, 6000)
        require(body[186] == 1 and word(body, 114) == word(ix, 8), 6014)
        if move:
            slot, time = int(bank["slot"]), int(bank["time"])
            anchor = word(ix, 16)
            end, until = struct.unpack_from("<Qq", body, 170)
            require(signer in (body[42:74], body[74:106]) and slot < end and time < until
                    and word(body, 138) <= anchor <= word(body, 146), 6014)
            struct.pack_into("<Q", body, 130, anchor)
            struct.pack_into("<Qq", body, 154, slot, time)
        else:
            require(signer == body[42:74], 6014)
            body[186] = 0
            advance(body, 106)
        advance(body, 114)
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows
    post = deepcopy(rows)
    post[1]["data"] = list(body)
    return None, post
