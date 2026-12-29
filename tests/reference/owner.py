"""Independent schema-7 owner oracle for the local-unified signed fixtures.

Only the original signed bank projection enters here. The fixture supplies
addresses, privileges and the local clock. This is a model of the six
instructions on initialized accounts. The two fixed owner tuples allow
trailing signed bytes, matching the local Rust decoder.
"""
import json
import struct
import sys
from hashlib import sha256

from ledger import Rejected, require

LIMIT = 10**15
MAX_WORD = 2**64 - 1
SLOT = struct.Struct("<I72sQQI")
OPERATIONS = {
    "attach_cross_market": 0,
    "set_delegate": 41,
    "close_empty_margin": 0,
    "close_isolated_position": 0,
    "move_isolated_cash": 9,
    "transfer_internal_cash": 8,
}


def tag(namespace, name):
    return sha256(f"{namespace}:{name}".encode()).digest()[:8]


def word(data, start):
    return struct.unpack_from("<Q", data, start)[0]


def advance(data, start):
    old = word(data, start)
    require(old < MAX_WORD, 6010)
    struct.pack_into("<Q", data, start, old + 1)
    return old + 1


def holding(data, start):
    market, economic, generation, reserved, orders = SLOT.unpack_from(data, start)
    return market, (economic, generation, reserved, orders)


def portfolio(margin):
    count = struct.unpack_from("<I", margin, 150)[0]
    entries = [holding(margin, 154 + i * SLOT.size) for i in range(count)]
    if count > 16 or [mid for mid, _ in entries] != sorted(dict(entries)):
        raise ValueError("expected an ordered, unique portfolio")
    return dict(entries), word(margin, 154 + count * SLOT.size)


def clear(entry):
    economic, _, reserved, orders = entry
    return not (any(economic) or reserved or orders)


def attach(margin, market, entries, session):
    require(margin[78] == 1 and market[46] == 1 and margin[10:42] == market[10:42], 6006)
    require(not session, 6042)
    require(len(entries) < 16, 6011)
    target = struct.unpack_from("<I", market, 42)[0]
    require(target not in entries, 6007)
    entries[target] = (bytes(72), 1, 0, 0)
    body = b"".join(SLOT.pack(k, *v) for k, v in sorted(entries.items()))
    vector = struct.pack("<I", len(entries)) + body + bytes(8)
    margin[150:150 + len(vector)] = vector


def delegate(margin, payload, now):
    key, expiry, flags = struct.unpack("<32sqB", payload)
    if not flags:
        require(not any(key) and expiry == 0, 6001)
    else:
        permissions = {1, 2, 4}
        if margin[79] == 1:
            permissions.add(8)
        requested = {1 << i for i in range(8) if flags & (1 << i)}
        require(requested <= permissions and any(key) and expiry > now, 6001)
    margin[109:150] = payload


def move(images, addresses, payload, slot, isolated):
    amount = word(payload, 0)
    src, dst = (2, 1) if isolated and not payload[8] else (1, 2)
    offsets = {1: 83, 2: 45 if isolated else 83}
    cash = {i: word(images[i], off) for i, off in offsets.items()}
    total = sum(cash.values())
    require(0 < amount <= cash[src] <= LIMIT and cash[dst] + amount <= LIMIT, 6009)
    cash[src] -= amount
    cash[dst] += amount
    if sum(cash.values()) != total:
        raise ArithmeticError("funded cash changed")
    for i, value in cash.items():
        struct.pack_into("<Q", images[i], offsets[i], value)
    seq = advance(images[1], 101)
    if not isolated:
        advance(images[2], 101)
    return struct.pack(
        "<8sB32sQQB32s32s32sQQQ", tag("event", "CustodyMovement"), 7,
        images[1][10:42], slot, seq, 2 if isolated else 3, addresses[0],
        addresses[src], addresses[dst], amount, cash[src], cash[dst],
    )


def execute(bank, images):
    accounts = bank["accounts"]
    addresses = [bytes(a["address"]) for a in accounts]
    ix = bytes(bank["ix"])
    name = next(n for n in OPERATIONS if tag("global", n) == ix[:8])
    payload = ix[8:]
    transfer = name == "transfer_internal_cash"
    if transfer or name in ("close_empty_margin", "set_delegate", "close_isolated_position", "move_isolated_cash"):
        payload = payload[:OPERATIONS[name]]
    if not transfer and name not in ("set_delegate", "move_isolated_cash") and len(payload) != OPERATIONS[name]:
        raise ValueError("unexpected instruction length")
    isolated = name in ("move_isolated_cash", "close_isolated_position")
    simple = name in ("set_delegate", "close_empty_margin")
    if simple or isolated or transfer:
        require(len(images) >= (2 if simple else 3), "NotEnoughAccountKeys")
        require(accounts[0]["signer"], "MissingRequiredSignature")
        require(addresses[0] != addresses[1], 2040)
        require(accounts[1]["writable"], 2000)
        require(accounts[1]["program"] == bank["clearing"], "IllegalOwner")
        require(len(images[1]) == 1698 and images[1][:8] == tag("account", "Margin"),
                "InvalidAccountData")
        require(images[1][42:74] == addresses[0], "InvalidSeeds")
        require(images[1][8] == 7 and not images[1][82], 6006 if isolated else 6005)
        if simple:
            require(len(payload) == OPERATIONS[name], "InvalidInstructionData")
    elif len(images) != 3 or len(set(addresses)) != 3:
        raise ValueError("expected canonical accounts")
    if not accounts[0]["signer"] or accounts[0]["address"] != bank["owner"]:
        raise ValueError("missing fixture owner")

    def check_record(i, kind, size, pda):
        a, data = accounts[i], images[i]
        if (len(data) != size or data[:8] != tag("account", kind)
                or a["program"] != bank["clearing"] or a["executable"]
                or [data[9], a["address"]] != bank["pdas"][pda]
                or (kind != "Market" and not a["writable"]) or data[8] != 7):
            raise ValueError(f"expected initialized {kind}")
        if kind == "Margin" and data[42:74] != addresses[0]:
            raise ValueError("margin owner mismatch")

    check_record(1, "Margin", 1698, 1)
    m = images[1]
    entries, session = portfolio(m)
    free = not session and not word(m, 91) and all(map(clear, entries.values()))
    children = struct.unpack_from("<H", m, 99)[0]
    require(not m[82], 6006 if isolated or name == "attach_cross_market" else 6005)
    if simple:
        require(len(images) == 2, 6000)
    if isolated:
        require(m[78] == m[79] == 0, 6006)
        child = images[2]
        require(addresses[2] not in addresses[:2], 2040)
        require(accounts[2]["writable"], 2000)
        require(accounts[2]["program"] == bank["clearing"], "IllegalOwner")
        require(len(child) == 157 and child[:8] == tag("account", "Isolated"), "InvalidAccountData")
        require(child[10:42] == addresses[1], "InvalidSeeds")
        require(child[8] == 7 and not child[44], 6005)
        check_record(2, "Isolated", 157, 6)
        if name == "move_isolated_cash":
            require(len(payload) == 9 and payload[8] in (0, 1), "InvalidInstructionData")
        require(len(images) == 3, 6000)
        flat = clear(holding(child, 53)[1])

    now = int(bank["slot"])  # Fixtures set slot and Unix timestamp to the same integer.
    if name == "attach_cross_market":
        check_record(2, "Market", 83, 7)
        attach(m, images[2], entries, session)
    elif name == "set_delegate":
        delegate(m, payload, now)
    elif name == "close_empty_margin":
        require(free and not (m[79] or word(m, 83) or children), 6012)
        m[82] = 1
    elif name == "close_isolated_position":
        require(flat and not word(child, 45), 6012)
        require(children > 0, 6010)
        struct.pack_into("<H", m, 99, children - 1)
        child[44] = 1
        advance(child, 129)
    else:
        if transfer:
            dst = images[2]
            require(addresses[2] not in addresses[:2], 2040)
            require(accounts[2]["writable"], 2000)
            require(accounts[2]["program"] == bank["clearing"], "IllegalOwner")
            require(len(dst) == 1698 and dst[:8] == tag("account", "Margin"), "InvalidAccountData")
            require(dst[42:74] == addresses[0], "InvalidSeeds")
            require(dst[8] == 7 and not dst[82] and dst[10:42] == m[10:42], 6008)
            check_record(2, "Margin", 1698, 5)
            require(len(payload) == 8, "InvalidInstructionData")
            require(len(images) == 3, 6000)
        require(free and (not isolated or flat), 6012)
        return [list(move(images, addresses, payload, now, isolated))]
    advance(m, 101)
    return []


def receipt(bank):
    original = [a["data"] for a in bank["accounts"]]
    working = list(map(bytearray, original))
    try:
        events = execute(bank, working)
    except Rejected as exc:
        return dict(error=exc.args[0], post=original, events=[])
    return dict(error=None, post=list(map(list, working)), events=events)


if __name__ == "__main__":
    for line in sys.stdin:
        print(json.dumps(receipt(json.loads(line)), separators=(",", ":")))
