"""Independent schema-7 exit-notice reference for the local backstop profile.

This operation never releases a commitment, even after a notice matures.
"""
from copy import deepcopy

from ledger import Rejected, require
from owner import tag


def request(bank):
    rows = bank["accounts"]
    keys = [bytes(r["address"]) for r in rows]
    ix = bytes(bank["ix"])
    derivations = {tuple(map(bytes, r["seeds"])): bytes(r["address"]) for r in bank["pdas"]}

    def decode(i, kind, size):
        require(rows[i]["program"] == bank["program"], "IllegalOwner")
        data = bytes(rows[i]["data"])
        require(len(data) >= 8, "AccountDataTooSmall")
        require(len(data) >= size and data[:8] == tag("account", kind), "InvalidAccountData")
        return data

    def derived(i, name, raw):
        query = (name, keys[i-1], raw[74:78], raw[9:10])
        require(derivations.get(query) == keys[i], "InvalidSeeds")

    try:
        require(len(rows) >= 3, "NotEnoughAccountKeys")
        require(ix[:8] == tag("global", "request_backstop_exit"), "InvalidInstructionData")
        require(rows[0]["signer"], "MissingRequiredSignature")
        require(keys[2] not in keys[:2] + keys[3:], 2040)
        root = decode(1, "Margin", 162)
        slots = int.from_bytes(root[150:154], "little")
        require(162 + 96 * slots <= len(root), "InvalidAccountData")
        cap = decode(2, "BackstopCapacity", 127)
        require(rows[2]["writable"], 2000)
        derived(1, b"margin", root)
        require(root[42:74] == keys[0], 2001)
        require(root[8] == 7 and root[79] == 2 and root[78] == root[82] == 0, 6006)
        derived(2, b"backstop_cap", cap)
        require(cap[10:42] == keys[1], 2001)
        require(cap[8] == 7 and cap[118] == 1, 6005)
        require(len(rows) == 3, 6000)

        now = int(bank["now"])
        previous = int.from_bytes(cap[110:118], "little", signed=True)
        cooldown = int.from_bytes(cap[102:110], "little", signed=True)
        deadline = now + cooldown
        require(previous == 0 and now >= 0 and cooldown > 0 and deadline < 2**63, 6038)
        sequence = int.from_bytes(cap[119:127], "little") + 1
        require(sequence < 2**64, 6010)
    except Rejected as exc:
        reason, = exc.args
        return ({"Custom": reason} if isinstance(reason, int) else reason), rows, []

    post = deepcopy(rows)
    post[2]["data"][110:118] = deadline.to_bytes(8, "little")
    post[2]["data"][119:127] = sequence.to_bytes(8, "little")
    event = (tag("event", "BackstopChanged") + bytes([7]) + root[10:42] + cap[74:78]
             + keys[2] + keys[1] + cap[42:74] + keys[0] + sequence.to_bytes(8, "little")
             + bytes([1]) + cap[78:110] + deadline.to_bytes(8, "little"))
    return None, post, [list(event)]
