"""Schema-7 capital operations from the initial bank and the address service."""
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


def shape(raw, start):
    """Decode both vectors before validation. Trailing instruction bytes are unused."""
    require(len(raw) >= start+27, "InvalidInstructionData")
    family, ttl, long, short = struct.unpack_from("<BHQQ", raw, start)
    cursor, sides = start+19, []
    for _ in range(2):
        require(cursor+4 <= len(raw), "InvalidInstructionData")
        count, = struct.unpack_from("<I", raw, cursor)
        cursor += 4
        end = cursor + 12*count
        require(end <= len(raw), "InvalidInstructionData")
        sides.append(list(struct.iter_unpack("<III", raw[cursor:end])))
        cursor = end
    return cursor, (family, ttl, long, short), sides


def interval(header, sides):
    """Intersect the anchor constraints from each occupied marginal range."""
    family, ttl, long, short = header
    require(family in (1, 2) and 1 <= ttl <= 800 and max(long, short) <= 100_000_000, 6014)
    require(any(sides), 6014)
    lo, hi = 1, 1_000_000_000
    for ask, regions in enumerate(sides):
        require(len(regions) <= 64, 6014)
        start = prev = 0
        for end, offset, slope in regions:
            require(start < end <= 100_000_000 and prev <= offset, 6014)
            require(family == 2 or not slope, 6014)
            prev = offset + (end-start-1)*slope
            if ask:
                hi = min(hi, 1_000_000_000-prev)
            else:
                lo = max(lo, prev+1)
            start = end
    require(lo <= hi, 6014)
    return lo, hi


def install(bank):
    """Fresh enrollment or owner replacement. Keep provisional calls on rollback."""
    rows, ix, calls = bank["accounts"], bytes(bank["ix"]), []
    enroll = ix[:8] == tag("global", "enroll_binding")
    if not enroll and ix[:8] != tag("global", "publish_binding"):
        raise ValueError("unexpected structural selector")
    count, who, offset = (7, 1, 8) if enroll else (4, 0, 16)
    keys = [bytes(a["address"]) for a in rows]
    post = deepcopy(rows)

    def account(i, kind, width):
        row = rows[i]
        require(row["program"] == bank["program"], "IllegalOwner")
        raw = bytes(row["data"])
        require(len(raw) == width and raw[:8] == tag("account", kind), "InvalidAccountData")
        return raw

    def address(i, *parts):
        hits = [p for p in bank["pdas"] if list(map(bytes, p["seeds"][:-1])) == list(parts)]
        require(len(hits) == 1 and hits[0]["address"] == rows[i]["address"], "InvalidSeeds")
        bump, = hits[0]["seeds"][-1]
        if rows[i]["data"]:
            require(bump == rows[i]["data"][9], "InvalidSeeds")
        return bump

    try:
        require(len(rows) >= count, "NotEnoughAccountKeys")
        require(rows[0]["signer"] and rows[who]["signer"], "MissingRequiredSignature")
        assert len(set(keys)) == len(keys)
        if enroll:
            require(rows[who]["writable"], "MissingRequiredSignature")
            cfg = account(2, "Protocol", 42)
        r = 3 if enroll else 1
        target = r+2
        reg = account(r, "MakerRegistration", 215)
        lane = account(r+1, "MakerLane", 191)
        seeds = (b"firm", keys[r+1])
        if enroll:
            dst = rows[target]
            assert not dst["data"] and not int(dst["lamports"]) and bytes(dst["program"]) == bytes(32)
            assert not dst["executable"] and keys[6] == bytes(32) and rows[6]["executable"]
            bump = address(target, *seeds)
            require(dst["writable"], "PrivilegeEscalation")
            rent = bank["base"] + bank["rate"] * 1750
            payload = struct.pack("<IQQ32s", 0, rent, 1750, bytes(bank["program"]))
            calls.append(dict(program=list(keys[6]), accounts=[rows[who]["address"], dst["address"]],
                              data=list(payload)))
            remaining = int(rows[who]["lamports"]) - rent
            require(remaining >= 0, 1)
            post[who]["lamports"] = str(remaining)
            post[target].update(program=bank["program"], lamports=str(rent))
            body = bytearray(1750)
            body[:74] = tag("account", "BindingPublication") + bytes([7, bump]) + keys[r+1] + keys[who]
            address(2, b"cfg")
            require(cfg[10:42] == keys[0], 2001)
            require(cfg[8] == 7, 6004)
        else:
            require(rows[target]["writable"], 2000)
            body = bytearray(account(target, "BindingPublication", 1750))
        address(r, b"maker", reg[10:14])
        require(reg[46:78] == keys[who], 2001)
        require(reg[8] == 7 and reg[214] == 1, 6014)
        address(r+1, b"maker_cap", reg[10:14], lane[42:46], bytes(2))
        require(lane[10:42] == keys[r], 2001)
        require(lane[8] == 7 and lane[190] == 1, 6014)
        if not enroll:
            address(target, *seeds)
            require(body[10:42] == keys[r+1] and body[42:74] == keys[who], 2001)
            require(body[8] == 7, 6004)
        end, header, sides = shape(ix, offset+56)
        require(len(rows) == count, 6000)
        lo, hi = interval(header, sides)
        slot, time = int(bank["slot"]), int(bank["time"])
        updater, anchor, expiry, until = struct.unpack_from("<32sQQq", ix, offset)
        require(word(body, 114) == (0 if enroll else word(ix, 8)), 6014)
        require(lo <= anchor <= hi and slot < expiry and time < until, 6014)
        advance(body, 106)
        advance(body, 114)
        body[74:106] = updater
        struct.pack_into("<QQQQQqQq?", body, 122, word(lane, 158), anchor, lo, hi,
                         slot, time, expiry, until, True)
        previous, _, _ = shape(body, 187)
        payload = ix[offset+56:end]
        body[187:previous] = bytes(previous-187)
        body[187:187+len(payload)] = payload
        post[target]["data"] = list(body)
        if enroll:
            require(not remaining or remaining >= bank["base"], "InsufficientFundsForRent")
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows, calls
    return None, post, calls
