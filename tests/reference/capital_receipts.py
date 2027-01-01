"""Schema-7 capital operations from the initial bank and the address service."""
from copy import deepcopy
from hashlib import sha256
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


def lane_exit(bank):
    """Reconstruct the share of capacity and funded units released by one lane."""
    rows = bank["accounts"]
    keys = [bytes(a["address"]) for a in rows]
    images = [bytearray(a["data"]) for a in rows]
    events = []
    scale, limit = 10**12, 10**15
    slot = int(bank["slot"])
    selector = bytes(bank["ix"][:8])
    keep = selector == tag("global", "release_flat_maker_capital")
    if not keep and selector != tag("global", "retire_maker_lane"):
        raise ValueError("unexpected lane exit")
    canonical = {tuple(bytes(p) for p in w["seeds"][:-1]): bytes(w["address"]) for w in bank["pdas"]}

    def named(i, kind, size, *parts):
        if i != 2:
            require(rows[i]["writable"], 2000)
        require(rows[i]["program"] == bank["program"], "IllegalOwner")
        a = images[i]
        require(len(a) == size and a[:8] == tag("account", kind), "InvalidAccountData")
        seeds = [list(p) for p in parts] + [[a[9]]]
        require(any(w["seeds"] == seeds and bytes(w["address"]) == keys[i] for w in bank["pdas"]),
                "InvalidSeeds")

    used = set()

    def witness(address, kind, size, missing, writable=True):
        require(address in keys[6:], missing)
        i = keys.index(address, 6)
        used.add(i)
        row, a = rows[i], images[i]
        require(not writable or row["writable"], 6028)
        require(row["program"] == bank["program"] and not row["executable"]
                and len(a) == size and a[:8] == tag("account", kind), 6004)
        return a

    try:
        require(len(rows) >= 6, "NotEnoughAccountKeys")
        require(rows[0]["signer"], "MissingRequiredSignature")
        require(len(set(keys[:6])) == 6, 2040)
        b, reg, m, lane, pos = images[1:6]
        market, maker = bytes(lane[42:46]), bytes(reg[10:14])
        domain = bytes(m[10:42])
        named(1, "ExposureBudget", 76, b"exposure_cap", market, bytes(2))
        require(b[8] == 7, 6004)
        named(2, "MakerRegistration", 215, b"maker", maker)
        require(reg[46:78] == keys[0] and reg[78:110] == keys[3], 2001)
        require(reg[8] == 7 and reg[214] == 1, 6014)
        named(3, "Margin", 1698, b"margin", keys[0], maker)
        require(m[42:74] == keys[0], 2001)
        require(m[8] == 7 and m[79] == 1 and not m[82] and reg[14:46] == domain, 6014)
        named(4, "MakerLane", 191, b"maker_cap", maker, market, bytes(2))
        require(lane[10:42] == keys[2] and lane[46:78] == keys[5], 2001)
        require(lane[8] == 7 and lane[190] in (1, 2), 6014)
        named(5, "Isolated", 157, b"iso", keys[3], market, bytes(2))
        require(pos[10:42] == keys[3], 2001)
        require(pos[8] == 7 and not pos[44] and pos[53:57] == market, 6014)
        _, session = portfolio(m)
        require(not (session or word(lane, 150) or any(pos[57:97]) or any(pos[137:149])), 6012)
        claims = [int.from_bytes(pos[i:i+16], "little", signed=True) for i in (97, 113)]
        cash, amount, fraction = word(m, 83), word(pos, 45), word(pos, 149)
        require(min(claims) >= 0 and bool(sum(claims)) == keep, 6012)
        require(not keep or lane[190] == 1 or amount or fraction, 6012)
        require(len(keys[6:]) <= 64, 6011)
        require(len(set(keys[6:])) == len(keys[6:]), 6008)
        if fraction:
            require(not any(m[80:82]), 6012)
            address = canonical.get((b"trader_residual", domain, keys[0], bytes(2)))
            r = witness(address, "TraderResidualBalance", 100, 6002)
            require(r[8] == 7 and r[10:42] == domain and r[42:74] == keys[0] and not any(r[74:76]), 6002)
            prior = int.from_bytes(r[76:92], "little")
            require(prior < scale, 6013)
            atoms, rest = divmod(prior + fraction, scale)
            if atoms:
                d = witness(domain, "Domain", 82, 6002, False)
                did = bytes(d[10:12])
                require(d[8] == 7 and canonical.get((b"domain", did)) == domain, 6002)
                ledger = witness(canonical.get((b"cash", did, bytes(2))), "CashLedger", 76, 6013)
                require(ledger[8] == 7 and ledger[10:42] == domain and not any(ledger[42:44]), 6004)
                active, fees, settlement = struct.unpack_from("<QQQ", ledger, 44)
                require(active + fees + settlement <= limit and atoms <= settlement, 6013)
                struct.pack_into("<QQQ", ledger, 44, active + atoms, fees, settlement - atoms)
                advance(ledger, 68)
                cash += atoms
                require(cash <= limit, 6010)
            seq = advance(r, 92)
            r[76:92] = rest.to_bytes(16, "little")
            pos[149:157] = bytes(8)
            require(len(used) == len(keys) - 6, 6028)
            events.append(list(tag("event", "LaneResidualReleased") + b"\x07" + domain + keys[5] +
                               keys[3] + keys[0] + struct.pack("<Q", fraction) + prior.to_bytes(16, "little")
                               + r[76:92] + struct.pack("<QQ", atoms, seq)))
        require(len(used) == len(keys) - 6, 6028)
        if amount:
            cash += amount
            require(cash <= limit, 6009)
        struct.pack_into("<Q", m, 83, cash)
        struct.pack_into("<Q", pos, 45, 0)
        if lane[190] == 1:
            left = word(b, 60) - word(lane, 142)
            require(left >= 0, 6010)
            advance(b, 68)
            struct.pack_into("<Q", b, 60, left)
        if keep:
            lane[190] = 2
            lane[142:150] = bytes(8)
        else:
            children = int.from_bytes(m[99:101], "little")
            require(children > 0, 6010)
            m[99:101] = (children - 1).to_bytes(2, "little")
            lane[190], pos[44] = 0, 1
            advance(pos, 129)
        sequence = advance(m, 101)
        advance(lane, 158)
        lane_seq = advance(lane, 166)
        if amount:
            events.append(list(struct.pack(
                "<8sB32sQQB32s32s32sQQQ", tag("event", "CustodyMovement"), 7,
                domain, slot, sequence, 2, keys[0], keys[5], keys[3], amount, 0, cash)))
        events.append(list(struct.pack(
            "<8sBQ32s4s32s32sQQBQQQQ", tag("event", "MakerBudgetChanged"), 7, slot,
            domain, market, keys[4], keys[5], lane_seq, word(b, 52), lane[190],
            word(lane, 142), 0, 0, word(b, 60))))
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows, events
    post = deepcopy(rows)
    for row, image in zip(post, images, strict=True):
        row["data"] = list(image)
    return None, post, events


# Schema-7 local maker IDs and upgradeable loader in wire order.
PRODUCERS = (
    bytes.fromhex("f390119b4196a80cbfb1886bbf877f1084a794181c510731b3f3e32d026167f9"),
    bytes.fromhex("f96c49612e8129f55d27d87df7f528cdf3655abec9f1102b5b0b320355cdb835"),
)
LOADER = bytes.fromhex("02a8f6914e88a1b0e210153ef763ae2b00c2b93d16c124d2c0537a1004800000")


def producer_digest(producer, code):
    header, data = bytes(producer["data"]), bytes(code["data"])
    require(bytes(producer["address"]) in PRODUCERS and producer["executable"], 6014)
    require(bytes(producer["program"]) == bytes(code["program"]) == LOADER, 6014)
    require(not code["executable"] and header == struct.pack("<I", 2) + bytes(code["address"]), 6014)
    require(45 < len(data) <= 1 << 20 and data[:4] == struct.pack("<I", 3), 6014)
    return sha256(data).digest()


def register_maker(bank):
    """Model the two provisional System instructions and final rent check."""
    ix, rows, calls = bytes(bank["ix"]), bank["accounts"], []
    keys = [bytes(row["address"]) for row in rows]
    program = bytes(bank["program"])
    outputs = deepcopy(rows)
    derivations = {tuple(map(bytes, a["seeds"][:-1])): (bytes(a["address"]), a["seeds"][-1][0])
                   for a in bank["pdas"]}

    def read(i, kind, n):
        data = bytes(rows[i]["data"])
        require(bytes(rows[i]["program"]) == program, "IllegalOwner")
        require(len(data) == n and data[:8] == tag("account", kind), "InvalidAccountData")
        return data

    def verify(i, *seeds):
        result = derivations.get(seeds)
        require(result is not None and result[0] == keys[i], "InvalidSeeds")
        return result[1]

    def create(i, n, *seeds):
        row = rows[i]
        assert not row["data"] and not int(row["lamports"]) and bytes(row["program"]) == bytes(32)
        assert not row["executable"] and keys[8] == bytes(32) and rows[8]["executable"]
        bump = verify(i, *seeds)
        require(row["writable"], "PrivilegeEscalation")
        charge = bank["base"] + bank["rate"] * n
        payload = struct.pack("<IQQ32s", 0, charge, n, program)
        calls.append(dict(program=list(keys[8]), accounts=[rows[1]["address"], row["address"]],
                          data=list(payload)))
        remaining = int(outputs[1]["lamports"]) - charge
        require(remaining >= 0, 1)
        outputs[1]["lamports"] = str(remaining)
        outputs[i].update(program=bank["program"], lamports=str(charge))
        return bump

    try:
        require(len(rows) >= 9, "NotEnoughAccountKeys")
        require(len(ix) >= 12 and ix[:8] == tag("global", "register_maker"), "InvalidInstructionData")
        # The three writable roles must be unique before either allocation.
        require(all(keys.count(keys[i]) == 1 for i in (1, 4, 5)), 2040)
        require(keys[8] == bytes(32) and rows[8]["executable"], 2007)
        require(rows[0]["signer"] and rows[1]["signer"] and rows[1]["writable"], "MissingRequiredSignature")
        cfg = read(2, "Protocol", 42)
        domain = read(3, "Domain", 82)
        maker_id = ix[8:12]
        mb = create(4, 1698, b"margin", keys[1], maker_id)
        rb = create(5, 215, b"maker", maker_id)
        require(verify(2, b"cfg") == cfg[9], "InvalidSeeds")
        require(cfg[10:] == keys[0], 2001)
        require(cfg[8] == 7, 6004)
        require(verify(3, b"domain", domain[10:12]) == domain[9], "InvalidSeeds")
        require(domain[8] == 7, 6004)
        require(len(ix) >= 44, "InvalidInstructionData")
        require(len(rows) == 9, 6000)
        require(producer_digest(rows[6], rows[7]) == ix[12:44], 6015)
        margin = bytearray(1698)
        margin[:80] = tag("account", "Margin") + bytes([7, mb]) + keys[3] + keys[1] + maker_id + bytes([0, 1])
        struct.pack_into("<Q", margin, 101, 1)
        outputs[4]["data"] = list(margin)
        reg = (tag("account", "MakerRegistration") + bytes([7, rb]) + maker_id +
               b"".join(keys[i] for i in (3, 1, 4, 6, 7)) + ix[12:44] + struct.pack("<QB", 1, 1))
        assert len(reg) == 215
        outputs[5]["data"] = list(reg)
        remaining = int(outputs[1]["lamports"])
        require(not remaining or remaining >= bank["base"], "InsufficientFundsForRent")
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows, calls
    return None, outputs, calls


def open_lane(bank):
    """Opening only consumes root cash and assigned lots. System rent is separate."""
    rows, msg, program = bank["accounts"], bytes(bank["ix"]), bytes(bank["program"])
    keys = [bytes(a["address"]) for a in rows]
    out, calls, events = deepcopy(rows), [], []
    lookup = {(bytes(x["program"]), *map(bytes, x["seeds"][:-1])):
              (bytes(x["address"]), x["seeds"][-1][0]) for x in bank["pdas"]}

    def derive(i, *parts, pid=program, reason="InvalidSeeds"):
        pair = lookup.get((pid, *parts))
        require(pair is not None and pair[0] == keys[i], reason)
        return pair[1]

    def read(i, name, size):
        a = rows[i]
        if i in (4, 6):
            require(a["writable"], 2000)
        require(bytes(a["program"]) == program, "IllegalOwner")
        data = bytearray(a["data"])
        require(len(data) == size and data[:8] == tag("account", name), "InvalidAccountData")
        return data

    def allocate(i, space, *parts):
        a = rows[i]
        assert not a["data"] and not int(a["lamports"]) and not a["executable"]
        assert bytes(a["program"]) == bytes(32)
        bump = derive(i, *parts)
        require(a["writable"], "PrivilegeEscalation")
        rent = bank["base"] + space * bank["rate"]
        calls.append(dict(program=list(keys[13]), accounts=[list(keys[1]), list(keys[i])],
                          data=list(struct.pack("<IQQ32s", 0, rent, space, program))))
        remaining = int(out[1]["lamports"]) - rent
        require(remaining >= 0, 1)
        out[1]["lamports"] = str(remaining)
        out[i].update(lamports=str(rent), program=bank["program"])
        return bump

    def publication_at(i, kind, size, *parts):
        a, raw = rows[i], bytes(rows[i]["data"])
        require(bytes(a["program"]) == keys[9] and not a["writable"] and not a["executable"], 6014)
        bump = derive(i, *parts, pid=keys[9], reason=6014)
        require(len(raw) == size and raw[:10] == tag("account", kind) + bytes([1, bump]), 6014)
        return raw

    try:
        require(len(rows) >= 14, "NotEnoughAccountKeys")
        require(msg[:8] == tag("global", "open_maker_lane"), "InvalidInstructionData")
        require(all(keys.count(keys[i]) == 1 for i in (1, 4, 6, 7, 8)), 2040)
        require(keys[13] == bytes(32) and rows[13]["executable"], 2007)
        require(rows[0]["signer"] and rows[1]["signer"] and rows[1]["writable"],
                "MissingRequiredSignature")
        cfg = read(2, "Protocol", 42)
        reg = read(3, "MakerRegistration", 215)
        m = read(4, "Margin", 1698)
        k = read(5, "Market", 83)
        b = read(6, "ExposureBudget", 76)
        maker_id, market_id = bytes(reg[10:14]), bytes(k[42:46])
        pb = allocate(7, 157, b"iso", keys[4], market_id, bytes(2))
        lb = allocate(8, 191, b"maker_cap", maker_id, market_id, bytes(2))
        require(derive(2, b"cfg") == cfg[9], "InvalidSeeds")
        require(cfg[10:] == keys[0], 2001)
        require(cfg[8] == 7, 6004)
        require(derive(3, b"maker", maker_id) == reg[9], "InvalidSeeds")
        require(reg[46:174] == b"".join(keys[i] for i in (1, 4, 9, 10)), 2001)
        require(reg[8] == 7 and reg[214] == 1, 6014)
        require(derive(4, b"margin", keys[1], maker_id) == m[9], "InvalidSeeds")
        require(m[42:74] == keys[1], 2001)
        domain = bytes(m[10:42])
        require(m[8] == 7 and m[78:80] == bytes([0, 1]) and not m[82] and reg[14:46] == domain, 6014)
        require(int.from_bytes(m[150:154], "little") <= 16, "InvalidAccountData")
        require(derive(5, b"market", market_id) == k[9], "InvalidSeeds")
        require(k[8] == 7 and k[10:42] == domain, 6007)
        require(derive(6, b"exposure_cap", market_id, bytes(2)) == b[9], "InvalidSeeds")
        require(b[10:42] == keys[5], 2001)
        require(b[8] == 7, 6004)
        require(len(msg) >= 24, "InvalidInstructionData")
        require(len(rows) == 14, 6000)
        require(producer_digest(rows[9], rows[10]) == reg[174:206], 6015)
        amount, lots = struct.unpack_from("<QQ", msg, 8)
        require(0 < lots <= 100_000_000, 6009)
        used = word(b, 60) + lots
        require(used <= word(b, 42), 6011)
        advance(b, 68)
        struct.pack_into("<Q", b, 60, used)
        book = publication_at(11, "Book", 619, b"book", keys[1], keys[7])
        price = publication_at(12, "Price", 82, b"price", keys[11])
        require(book[10:142] == keys[1] + domain + keys[5] + keys[7] + maker_id, 6014)
        require(price[10:42] == keys[11] and word(price, 50) and price[42:50] == book[182:190], 6014)
        cash = word(m, 83)
        require(0 < amount <= cash <= 10**15, 6009)
        children = int.from_bytes(m[99:101], "little") + 1
        require(children < 2**16, 6011)
        struct.pack_into("<Q", m, 83, cash - amount)
        struct.pack_into("<H", m, 99, children)
        seq = advance(m, 101)
        pos = bytearray(157)
        pos[:42] = tag("account", "Isolated") + bytes([7, pb]) + keys[4]
        struct.pack_into("<Q4s", pos, 45, amount, market_id)
        struct.pack_into("<Q", pos, 129, 1)
        lane = (tag("account", "MakerLane") + bytes([7, lb]) + keys[3] + market_id +
                keys[7] + keys[11] + keys[12] + struct.pack("<QQQQQQB", lots, 0, 1, 1, 0, 0, 1))
        assert len(lane) == 191
        for i, data in ((4, m), (6, b), (7, pos), (8, lane)):
            out[i]["data"] = list(data)
        slot = int(bank["slot"])
        events.append(list(struct.pack(
            "<8sB32sQQB32s32s32sQQQ", tag("event", "CustodyMovement"), 7,
            domain, slot, seq, 2, keys[1], keys[4], keys[7], amount, cash-amount, amount)))
        events.append(list(struct.pack(
            "<8sBQ32s4s32s32sQQBQQQQ", tag("event", "MakerBudgetChanged"), 7, slot,
            domain, market_id, keys[8], keys[7], 1, word(b, 52), 1, lots, 0, amount, used)))
        remaining = int(out[1]["lamports"])
        require(not remaining or remaining >= bank["base"], "InsufficientFundsForRent")
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows, calls, events
    return None, out, calls, events


def manage_lane(bank):
    """Signed clearing request, a provisional maker update and clearing readback."""
    from maker_receipts import manage

    rows, msg, program = bank["accounts"], bytes(bank["ix"]), bytes(bank["program"])
    keys = [bytes(a["address"]) for a in rows]
    calls, events = [], []
    addresses = {(bytes(p["program"]), *map(bytes, p["seeds"][:-1])):
                 (bytes(p["address"]), p["seeds"][-1][0]) for p in bank["pdas"]}

    def record(i, name, size):
        require(bytes(rows[i]["program"]) == program, "IllegalOwner")
        data = bytearray(rows[i]["data"])
        require(len(data) == size and data[:8] == tag("account", name), "InvalidAccountData")
        return data

    try:
        require(len(rows) >= 7, "NotEnoughAccountKeys")
        require(msg[:8] == tag("global", "manage_maker_lane"), "InvalidInstructionData")
        require(rows[0]["signer"], "MissingRequiredSignature")
        require(keys.count(keys[2]) == keys.count(keys[6]) == 1, 2040)
        require(rows[2]["writable"] and rows[6]["writable"], 2000)
        reg, lane = record(1, "MakerRegistration", 215), record(2, "MakerLane", 191)
        id_bytes, position = bytes(reg[10:14]), bytes(lane[46:78])
        require(addresses.get((program, b"maker", id_bytes)) == (keys[1], reg[9]), "InvalidSeeds")
        require(reg[46:78] == keys[0] and reg[110:174] == keys[4] + keys[5], 2001)
        require(reg[8] == 7 and reg[214] == 1, 6014)
        lane_seeds = program, b"maker_cap", id_bytes, bytes(lane[42:46]), bytes(2)
        require(addresses.get(lane_seeds) == (keys[2], lane[9]), "InvalidSeeds")
        require(lane[10:42] == keys[1] and lane[78:110] == keys[6], 2001)
        require(lane[8] == 7 and lane[190] == 1, 6014)
        controller = addresses.get((program, b"maker_ctrl", position))
        require(controller and controller[0] == keys[3], "InvalidSeeds")
        require(len(msg) >= 493, "InvalidInstructionData")
        require(len(rows) == 7, 6000)
        require(producer_digest(rows[4], rows[5]) == reg[174:206], 6015)
        require(word(lane, 158) == word(msg, 16) and word(lane, 150) == 0, 6014)
        owner, signer = (dict(rows[i], signer=True, writable=False) for i in (0, 3))
        book = dict(rows[6], signer=False)
        inner = list(tag("global", "manage") + msg[8:16] + msg[24:493])
        pdas = [dict(p, seeds=p["seeds"][:-1]) for p in bank["pdas"]
                if p["program"] == bank["program"] and bytes(p["seeds"][0]) == b"maker_ctrl"]
        pdas.extend(p for p in bank["pdas"] if bytes(p["program"]) == keys[4])
        failure, provisional, events, calls = manage(dict(
            bank, accounts=[owner, signer, book], program=list(keys[4]), ix=inner, pdas=pdas), True)
        if failure is not None:
            return failure, rows, calls, events
        raw = bytes(provisional[2]["data"])
        require(not book["executable"] and book["writable"] and bytes(book["program"]) == keys[4], 6014)
        require(len(raw) == 619 and raw[:9] == tag("account", "Book") + bytes([1]), 6014)
        require(raw[10:74] == keys[0] + reg[14:46] and raw[106:142] == position + id_bytes, 6014)
        require(raw[190:] == msg[24:453] and word(raw, 182) == word(msg, 8) + 1, 6014)
        require(raw[142:182] == msg[453:493], 6014)
        advance(lane, 158)
        advance(lane, 166)
        post = list(rows)
        post[2], post[6] = dict(rows[2], data=list(lane)), dict(rows[6], data=list(raw))
        return None, post, calls, events
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows, calls, events
