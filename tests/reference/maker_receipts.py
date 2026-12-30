"""Maker v1 references use only the signed inputs, account state and runtime services."""
import struct


def publish(bank):
    """Return an exact refusal or the new price image and its single event."""
    accounts = bank["accounts"]
    if len(accounts) < 3:
        return "NotEnoughAccountKeys"
    actor, book, price = accounts[:3]
    raw, old = bytes(book["data"]), bytes(price["data"])
    if not actor["signer"]:
        return "MissingRequiredSignature"

    def address(*seeds):
        return next((p["address"] for p in bank["pdas"]
                     if [bytes(s) for s in p["seeds"]] == list(seeds)), None)

    if book["program"] != bank["program"]:
        return "IllegalOwner"
    if len(raw) < 619 or raw[:8] != bytes.fromhex("792279235b3e55de"):
        return "InvalidAccountData"
    owner, capital = raw[10:42], raw[106:138]
    if address(b"book", owner, capital, raw[9:10]) != book["address"]:
        return "InvalidSeeds"
    if raw[8] != 1:
        return 6001
    if not price["writable"]:
        return 2000
    if price["program"] != bank["program"]:
        return "IllegalOwner"
    if len(old) < 82 or old[:8] != bytes.fromhex("326b7f3d5324274b"):
        return "InvalidAccountData"
    name = bytes(book["address"])
    if address(b"price", name, old[9:10]) != price["address"]:
        return "InvalidSeeds"
    if old[10:42] != name:
        return 2001
    if old[8] != 1:
        return 6001
    ix = bytes(bank["ix"])
    if len(ix) < 32:
        return "InvalidInstructionData"
    if len(accounts) != 3:
        return 6000
    slot, time = int(bank["slot"]), int(bank["time"])
    signer = bytes(actor["address"])
    updater, expiry, epoch = struct.unpack_from("<32sQQ", raw, 142)
    if signer != owner and not (signer == updater and slot < expiry):
        return 6002
    generation, expected, anchor = struct.unpack_from("<QQQ", ix, 8)
    sequence, = struct.unpack_from("<Q", old, 50)
    if epoch != generation or sequence != expected:
        return 6003
    if time < 0 or not 1 <= anchor <= 1_000_000:
        return 6004
    if sequence == (1 << 64) - 1:
        return 6003
    body = struct.pack("<QQQQq", epoch, sequence + 1, anchor, slot, time)
    after = dict(price, data=list(old[:42] + body + old[82:]))
    event = bytes.fromhex("a1b6338519c0b38c01") + name + body
    return [actor, book, after], [list(event)]


def expected(bank):
    result = publish(bank)
    if isinstance(result, tuple):
        post, events = result
        return None, post, events
    err = {"Custom": result} if isinstance(result, int) else result
    return err, bank["accounts"], []


def valid_shape(data):
    """Evaluate each side as an ordered sequence of marginal price ranges."""
    mode, lifetime, target, step, tick, long, short, bids, asks = struct.unpack_from(
        "<BHqQQQQBB", data)
    limit = 100_000_000
    if (mode not in (0, 1, 3) or not 1 <= lifetime <= 800 or abs(target) > limit
            or not 1 <= step <= limit or tick > 1000 or max(long, short) > limit
            or max(bids, asks) > 8 or not (bids or asks)):
        return False
    for count, start in [(bids, 45), (asks, 237)]:
        end = marginal = 0
        regions = struct.iter_unpack("<QQQ", data[start:start + 192])
        for index, (stop, offset, slope) in enumerate(regions):
            if index >= count:
                if stop or offset or slope:
                    return False
                continue
            if not end < stop <= limit or offset < marginal or slope > 1000:
                return False
            marginal = offset + (stop - end - 1) * slope
            if marginal > 1_000_000:
                return False
            end = stop
    return True


def manage(bank, nested):
    """Local pricing entry. The optional test caller signs for the canonical controller."""
    accounts, ix = bank["accounts"], bytes(bank["ix"])
    owner, ctrl, book = accounts
    calls = ([dict(program=bank["program"], accounts=[a["address"] for a in accounts],
                   data=bank["ix"])] if nested else [])

    def refuse(code):
        return ({"Custom": code} if isinstance(code, int) else code), accounts, [], calls

    def derived(*parts):
        return next((p["address"] for p in bank["pdas"]
                     if list(map(bytes, p["seeds"])) == list(parts)), None)

    assert len(set(bytes(r["address"]) for r in accounts)) == 3
    data = bytes(book["data"])
    if not owner["signer"] or not ctrl["signer"]:
        return refuse("MissingRequiredSignature")
    if derived(b"maker_ctrl", data[106:138]) != ctrl["address"]:
        return refuse("InvalidSeeds")
    if not book["writable"]:
        return refuse(2000)
    if book["program"] != bank["program"]:
        return refuse("IllegalOwner")
    if len(data) < 619 or data[:8] != bytes.fromhex("792279235b3e55de"):
        return refuse("InvalidAccountData")
    if derived(b"book", bytes(owner["address"]), data[106:138], data[9:10]) != book["address"]:
        return refuse("InvalidSeeds")
    if data[10:42] != bytes(owner["address"]):
        return refuse(2001)
    if data[8] != 1:
        return refuse(6001)
    if len(ix) < 485:
        return refuse("InvalidInstructionData")
    epoch, = struct.unpack_from("<Q", data, 182)
    expected, = struct.unpack_from("<Q", ix, 8)
    if epoch != expected:
        return refuse(6003)
    shape = ix[16:445]
    if not valid_shape(shape):
        return refuse(6004)
    key, expiry = struct.unpack_from("<32sQ", ix, 445)
    if (expiry <= int(bank["slot"]) if any(key) else expiry != 0):
        return refuse(6002)
    if epoch == (1 << 64) - 1:
        return refuse(6003)
    post = bytearray(data)
    struct.pack_into("<32sQQ429s", post, 142, key, expiry, epoch + 1, shape)
    event = struct.pack("<9s32s96s32sQ32sQ429s", bytes.fromhex("2da356d1ca94770c01"),
                        bytes(book["address"]), data[42:138], bytes(owner["address"]),
                        epoch + 1, key, expiry, shape)
    return None, [owner, ctrl, dict(book, data=list(post))], [list(event)], calls


def create(bank):
    """Fresh book and price with two provisional System calls and a separate fee payer."""
    accounts, ix, calls = bank["accounts"], bytes(bank["ix"]), []

    def rollback(code):
        return ({"Custom": code} if isinstance(code, int) else code), accounts, [], calls

    if len(accounts) < 4:
        return rollback("NotEnoughAccountKeys")
    if len(ix) < 40:
        return rollback("InvalidInstructionData")
    owner, book, price, system = accounts[:4]
    zero = bytes(32)
    if not owner["signer"]:
        return rollback("MissingRequiredSignature")
    assert owner["writable"] and system["executable"] and bytes(system["address"]) == zero
    assert len({bytes(a["address"]) for a in accounts}) == len(accounts)
    payer = bytes(owner["address"])
    capital, domain, market = ix[8:40], ix[40:72], ix[72:104]
    book_key = bytes(book["address"])
    remaining = int(owner["lamports"])
    bumps, outputs = [], []
    for dst, space, seeds in ((book, 619, [b"book", payer, capital]),
                              (price, 82, [b"price", book_key])):
        assert dst["writable"] and not dst["data"] and not int(dst["lamports"])
        assert bytes(dst["program"]) == zero and not dst["executable"]
        hits = [p for p in bank["pdas"] if list(map(bytes, p["seeds"][:-1])) == seeds]
        assert len(hits) == 1
        if hits[0]["address"] != dst["address"]:
            return rollback("InvalidSeeds")
        bump, = hits[0]["seeds"][-1]
        bumps.append(bump)
        rent = bank["base"] + bank["rate"] * space
        payload = struct.pack("<IQQ32s", 0, rent, space, bytes(bank["program"]))
        calls.append(dict(program=list(zero), accounts=[list(payer), dst["address"]], data=list(payload)))
        if remaining < rent:
            return rollback(1)
        remaining -= rent
        outputs.append(dict(dst, program=bank["program"], lamports=str(rent)))
    if len(ix) < 577:
        return rollback("InvalidInstructionData")
    if len(accounts) != 4:
        return rollback(6000)
    if zero in (capital, domain, market):
        return rollback(6001)
    shape, updater, expiry = ix[108:537], ix[537:569], int.from_bytes(ix[569:577], "little")
    if not valid_shape(shape):
        return rollback(6004)
    if (expiry != 0 if updater == zero else expiry <= int(bank["slot"])):
        return rollback(6002)
    config = domain + market + capital
    epoch = struct.pack("<Q", 1)
    outputs[0]["data"] = list(bytes.fromhex("792279235b3e55de01") + bytes([bumps[0]]) +
                              payer + config + ix[104:108] + ix[537:577] + epoch + shape)
    outputs[1]["data"] = list(bytes.fromhex("326b7f3d5324274b01") + bytes([bumps[1]]) +
                              book_key + bytes(40))
    event = bytes.fromhex("2da356d1ca94770c01") + book_key + config + payer + epoch + ix[537:577] + shape
    # This final check belongs to the bank. The event is already in the trace.
    if 0 < remaining < bank["base"]:
        return "InsufficientFundsForRent", accounts, [list(event)], calls
    return None, [dict(owner, lamports=str(remaining)), *outputs, system], [list(event)], calls


def quote(bank):
    """Reprice a read-only request from book bytes. No observed reply enters this calculation."""
    accounts = bank["accounts"]
    data = bytes(bank["ix"])

    def fail(code):
        return ({"Custom": code} if isinstance(code, int) else code), []

    if len(accounts) < 2:
        return fail("NotEnoughAccountKeys")
    book, price = accounts[:2]
    raw, old = bytes(book["data"]), bytes(price["data"])

    def address(*seeds):
        return next((p["address"] for p in bank["pdas"]
                     if [bytes(s) for s in p["seeds"]] == list(seeds)), None)

    if book["program"] != bank["program"]:
        return fail("IllegalOwner")
    if len(raw) < 619 or raw[:8] != bytes.fromhex("792279235b3e55de"):
        return fail("InvalidAccountData")
    if address(b"book", raw[10:42], raw[106:138], raw[9:10]) != book["address"]:
        return fail("InvalidSeeds")
    if raw[8] != 1:
        return fail(6001)
    if price["program"] != bank["program"]:
        return fail("IllegalOwner")
    if len(old) < 82 or old[:8] != bytes.fromhex("326b7f3d5324274b"):
        return fail("InvalidAccountData")
    name = bytes(book["address"])
    if address(b"price", name, old[9:10]) != price["address"]:
        return fail("InvalidSeeds")
    if old[10:42] != name:
        return fail(2001)
    if old[8] != 1:
        return fail(6001)
    if len(data) < 142:
        return fail("InvalidInstructionData")
    if len(accounts) != 2:
        return fail(6000)
    if data[8] != 1 or data[9:109] != raw[42:142]:
        return fail(6001)
    epoch, side, lots, inventory, consumed = struct.unpack_from("<QBQqQ", data, 109)
    generation, sequence, anchor, slot, time = struct.unpack_from("<QQQQq", old, 42)
    shape = raw[190:619]
    mode, ttl, target, step, tick, long, short, bids, asks = struct.unpack_from("<BHqQQQQBB", shape)
    if (not sequence or epoch != generation or epoch != int.from_bytes(raw[182:190], "little")
            or not 0 <= int(bank["slot"])-slot <= ttl or not 0 <= int(bank["time"])-time <= 120):
        return fail(6003)
    if (not valid_shape(shape) or not mode or side > 1 or not 1 <= anchor <= 1_000_000
            or abs(inventory) > 100_000_000 or consumed > 100_000_000):
        return fail(6004)
    count, start, direction = (bids, 45, 1) if side else (asks, 237, -1)
    levels = list(struct.iter_unpack("<QQQ", shape[start:start + count*24]))
    capacity = min((levels[-1][0] if levels else 0) - consumed,
                   long - inventory if side else short + inventory)
    if mode == 3:
        capacity = min(capacity, -direction * inventory)
    if not 1 <= lots <= capacity:
        return fail(6004)

    def price_at(j):
        left = 0
        for stop, offset, slope in levels:
            if consumed + j < stop:
                spread = offset + (consumed + j - left) * slope
                current = inventory + direction * j - target
                before, after = abs(current), abs(current + direction)
                change = tick * (min(before, after) // step)
                return anchor - direction * (spread + (change if after > before else -change))
            left = stop
        raise AssertionError("missing active region")

    if lots <= 4096:
        prices = [price_at(j) for j in range(lots)]
        if min(prices) < 1 or max(prices) > 1_000_000:
            return fail(6004)
        gross = sum(prices)
    else:
        # Integrate only the part of each region touched by the order.
        if any(not 1 <= price_at(j) <= 1_000_000 for j in (0, lots-1)):
            return fail(6004)
        spread = left = 0
        for stop, offset, slope in levels:
            begin, end = max(left, consumed), min(stop, consumed+lots)
            if end > begin:
                spread += (end-begin) * (2*offset + slope*(begin+end-1-2*left)) // 2
            left = stop

        def potential(q):
            distance = abs(q-target)
            n = distance // step
            return tick * (n*distance - step*n*(n+1)//2)
        skew = potential(inventory + direction*lots) - potential(inventory)
        gross = anchor*lots - direction*(spread+skew)
    assert lots <= gross <= lots*1_000_000
    return None, list(data[8:142] + struct.pack("<QQQQ", sequence, gross, capacity-lots, anchor))
