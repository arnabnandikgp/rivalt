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
