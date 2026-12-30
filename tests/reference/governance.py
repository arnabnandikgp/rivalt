"""Independent governance receipts on initialized, schema-7 instruction accounts.

The caller supplies the signed message projection and canonical address
witnesses. An unsupported account context is a fixture error. Business-rule
refusals must include their custom error and restore the original records.
"""
import json
import struct
import sys

from ledger import BPS, Rejected, require
from owner import MAX_WORD, tag, word


FORMS = {
    tag("global", "update_role"): ("role", 4, "<q"),
    tag("global", "set_market_status"): ("status", 5, "<QB"),
    tag("global", "configure_market"): ("config", 5, "<Q32sHH"),
    tag("global", "revise_market_maintenance"): ("maintenance", 6, "<QH"),
}


def checked_next(value):
    require(value < MAX_WORD, 6010)
    return value + 1


def context(bank, records, kind):
    accounts = bank["accounts"]
    addresses = [bytes(x["address"]) for x in accounts]
    assert len(set(addresses)) == len(addresses)
    assert accounts[0]["signer"]

    def record(i, name, size, *seeds):
        account, data = accounts[i], records[i]
        assert account["program"] == bank["clearing"] and not account["executable"]
        assert len(data) == size and data[:8] == tag("account", name)
        assert i < 3 or account["writable"]
        witnesses = {(bytes(p["address"]), p["bump"]) for p in bank["pdas"]
                     if list(map(bytes, p["seeds"])) == list(seeds)}
        assert witnesses == {(addresses[i], data[9])}
        # ReviseMaintenance groups state version and live status in Fault::Market.
        state_check = kind == "maintenance" and name == "MarketState"
        require(data[8] == 7, 6007 if state_check else 6004)

    record(1, "Protocol", 42, b"cfg")
    assert records[1][10:] == addresses[0]
    domain = records[2][10:12]
    record(2, "Domain", 82, b"domain", domain)
    assert records[3][10:42] == addresses[2]
    if kind == "role":
        role = records[3]
        record(3, "Role", 88, b"role", domain, role[74:78], role[78:79], role[42:74])
        return
    market = records[3][42:46]
    record(3, "Market", 83, b"market", market)
    record(4, "MarketState", 51, b"mstate", market)
    assert records[4][10:42] == addresses[3]
    if kind == "maintenance":
        require(records[4][50] == 2, 6007)
        record(5, "MarketRiskEntry", 243, b"risk_snap", domain, market)
        snap = records[5]
        assert snap[11:43] == addresses[2] and snap[43:75] == addresses[3]
        assert snap[-1] in (0, 1)
        require(snap[75:79] == market, 6004)


def apply(bank, records):
    request = bytes(bank["ix"])
    kind, count, fmt = FORMS[request[:8]]
    # Account constraints precede argument decoding and the profile guard.
    require(len(records) >= count, "NotEnoughAccountKeys")
    declared = dict(bank, accounts=bank["accounts"][:count])
    context(declared, records[:count], kind)
    require(len(request) >= 8 + struct.calcsize(fmt), "InvalidInstructionData")
    require(len(records) == count, 6000)
    # The signed message can carry a suffix after the selected Borsh tuple.
    args = struct.unpack_from(fmt, request, 8)
    # The signed fixture uses the same value for the slot and Unix time.
    slot = int(bank["slot"])
    if kind == "role":
        expiry, = args
        require(expiry == 0 or expiry > slot, 6001)
        struct.pack_into("<q?", records[3], 79, expiry, bool(expiry))
        return []

    market, state = records[3:5]
    revision, status = struct.unpack_from("<QB", state, 42)
    require(args[0] == revision, 6007)
    if kind == "status":
        target = args[1]
        require((status, target) in {(0, 1), (1, 0), (2, 3)}, 6007)
        struct.pack_into("<QB", state, 42, checked_next(revision), target)
        return []
    if kind == "config":
        _, feed, initial, maintenance = args
        require(status == 0 and any(feed), 6007)
        require(maintenance < BPS and maintenance <= initial <= BPS, 6007)
        struct.pack_into("<Q", state, 42, checked_next(revision))
        struct.pack_into("<32sHH", market, 47, feed, initial, maintenance)
        return []

    snap = records[5]
    initial, previous = struct.unpack_from("<HH", market, 79)
    sequence = word(snap, 230)
    bps = args[1]
    require(sequence and snap[213] == 0, 6007)
    require(struct.unpack_from("<QHH", snap, 169) == (revision, initial, previous), 6007)
    require(bps != previous and bps <= initial and bps < BPS, 6007)
    # Check both increments before preparing any writes.
    new_revision, new_sequence = checked_next(revision), checked_next(sequence)
    struct.pack_into("<H", market, 81, bps)
    struct.pack_into("<Q", state, 42, new_revision)
    struct.pack_into("<QHH", snap, 169, new_revision, initial, bps)
    struct.pack_into("<Q", snap, 230, new_sequence)
    event = struct.pack("<8sBQ32sIQQQHH", tag("event", "MaintenanceRevised"), 7, slot,
                        bytes(bank["accounts"][2]["address"]), int.from_bytes(market[42:46], "little"),
                        revision, new_revision, new_sequence, previous, bps)
    return [list(event)]


def receipt(bank):
    original = [a["data"] for a in bank["accounts"]]
    working = list(map(bytearray, original))
    try:
        events = apply(bank, working)
    except Rejected as exc:
        return dict(error=exc.args[0], post=original, events=[])
    return dict(error=None, post=list(map(list, working)), events=events)


if __name__ == "__main__":
    for line in sys.stdin:
        print(json.dumps(receipt(json.loads(line)), separators=(",", ":")))
