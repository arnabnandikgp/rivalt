"""Maker v1 publication reference. Only signed inputs and PDA responses are read."""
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
