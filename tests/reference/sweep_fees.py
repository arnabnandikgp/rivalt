"""Schema-7 four-counter journal, in whole atoms and quarters of an atom."""

from copy import deepcopy
from fractions import Fraction
from struct import unpack_from

from ledger import Rejected, require
from market_reserves import TOKEN, little
from owner import tag

MAX = (1 << 64) - 1
CAP = 10**15


def sweep_fees(bank):
    rows, calls, events = bank["accounts"], [], []
    keys = [bytes(r["address"]) for r in rows]
    owners = [bytes(r["program"]) for r in rows]
    data = [bytes(r["data"]) for r in rows]
    ix, pid = bytes(bank["ix"]), bytes(bank["program"])
    derived = {tuple(map(bytes, a["seeds"])): bytes(a["address"]) for a in bank["pdas"]}

    def pda(i, *seeds):
        require(derived.get(seeds) == keys[i], "InvalidSeeds")

    try:
        require(ix[:8] == tag("global", "sweep_fees"), "InvalidInstructionData")
        require(len(rows) >= 11, "NotEnoughAccountKeys")
        for i in (2, 5, 6, 8, 9):
            require(keys.count(keys[i]) == 1, 2040)
            require(rows[i]["writable"], 2000)
        for i, name, width in ((0, "Domain", 82), (1, "Market", 83), (2, "MarketInsurance", 92),
                               (6, "CashLedger", 76), (9, "FeeLane", 69)):
            require(int(rows[i]["lamports"]) > 0, "UninitializedAccount")
            require(owners[i] == pid, "IllegalOwner")
            require(len(data[i]) >= 8, "AccountDataTooSmall")
            require(len(data[i]) >= width and data[i][:8] == tag("account", name),
                    "InvalidAccountData")
        require(keys[10] == TOKEN and rows[10]["executable"], 2007)
        require(owners[3] == TOKEN, "IllegalOwner")
        require(len(data[3]) == 82, "InvalidAccountData")
        for i in (5, 8):
            require(owners[i] == TOKEN, "IllegalOwner")
            require(len(data[i]) >= 165, "AccountDataTooSmall")
            require(len(data[i]) == 165, "InvalidAccountData")
            require(data[i][108] != 0, "UninitializedAccount")

        dom, market, ins = data[:3]
        ledger, lane = data[6], data[9]
        did, mid, zero = dom[10:12], market[42:46], bytes(2)
        pda(0, b"domain", did, dom[9:10])
        pda(1, b"market", mid, market[9:10])
        pda(2, b"ins", mid, ins[9:10])
        pda(4, b"ins_auth", mid, ins[75:76])
        pda(5, b"ins_vault", mid, keys[3], ins[74:75])
        pda(6, b"cash", did, zero, ledger[9:10])
        pda(7, b"vault_auth", did, zero, dom[77:78])
        pda(8, b"vault", did, zero, keys[3], dom[76:77])
        pda(9, b"fee", mid, zero, lane[9:10])
        require(market[10:42] == ledger[10:42] == keys[0], 2001)
        require(ins[10:42] == lane[10:42] == keys[1], 2001)
        require(all(r[8] == 7 for r in (dom, market, ins, ledger, lane)), 6004)
        require(ledger[42:44] == lane[42:44] == zero, 6004)
        require(dom[12:76] == keys[3] + keys[8], 6003)
        require(ins[42:74] == keys[5], 6013)
        for i in (5, 8):
            require(data[i][:64] == keys[3] + keys[i-1], "InvalidAccountData")

        require(len(rows) <= 75, 6011)
        require(len(set(keys[11:])) == len(keys) - 11, 6008)
        require(len(rows) == 15, 6013)
        pending = 0
        # Resolve by canonical shard number, independent of supplied ordering.
        for shard in range(4):
            (match, bump), = [(key, seed[-1][0]) for seed, key in derived.items()
                      if seed[:-1] == (b"fee_counter", keys[1], bytes([shard]))]
            require(match in keys[11:], 6013)
            i = keys.index(match, 11)
            require(rows[i]["writable"], 6028)
            require(owners[i] == pid and not rows[i]["executable"], 6004)
            require(len(data[i]) == 59 and data[i][:8] == tag("account", "FeeCounter"), 6004)
            require(data[i][8:43] == bytes([7, bump, shard]) + keys[1], 6013)
            atoms, fills = unpack_from("<QQ", data[i], 43)
            require((atoms == fills == 0) or (0 < fills <= atoms), 6013)
            pending += atoms
            require(pending <= MAX, 6010)

        active, posted, settlement, ls = unpack_from("<QQQQ", ledger, 44)
        protocol, prior, carry, fs = unpack_from("<QQBQ", lane, 44)
        funded, ins_seq = unpack_from("<QQ", ins, 76)
        source, = unpack_from("<Q", data[8], 64)
        before, = unpack_from("<Q", data[5], 64)
        allocated = active + posted + settlement
        if pending:
            require(pending <= CAP and carry < 4, 6010)
            entitlement = Fraction(pending + carry, 4)
            new = int(entitlement)
            residual = int(4 * (entitlement - new))
            retained = pending - new
            require(new + prior <= MAX and retained + protocol <= MAX, 6010)
            require(allocated <= CAP and pending <= active, 6013)
        else:
            new, retained, residual = 0, 0, carry
        events.append(list(tag("event", "FeeCountersFolded") + bytes([7]) + mid + keys[0]
                           + little(pending) + bytes([carry, residual]) + little(retained) + little(new)))
        amount = prior + new
        require(amount > 0, 6009)
        require(allocated <= CAP and source >= allocated and before >= funded and carry < 4, 6013)
        require(amount <= posted + pending and funded + amount <= CAP, 6013)
        calls.append(dict(program=list(TOKEN), accounts=[list(keys[i]) for i in (8, 3, 5, 7)],
                          data=[12, *little(amount), 6]))
        require(data[5][108] == data[8][108] == 1, 17)
        require(data[3][44] == 6, 18)
        require(before + amount <= MAX, 6013)
        require(max(ls, fs, ins_seq) < MAX, 6010)
    except Rejected as exc:
        code, = exc.args
        error = {"Custom": code} if isinstance(code, int) else code
        return dict(error=error, post=rows, calls=calls, events=events)

    assert 4 * new + residual == carry + pending
    assert 0 <= residual < 4 and new + retained == pending
    assert active - pending + posted + pending - amount + settlement + funded + amount == allocated + funded
    assert source - amount >= allocated - amount and before + amount >= funded + amount
    post = deepcopy(rows)
    for i in range(11, 15):
        post[i]["data"][43:59] = bytes(16)
    post[9]["data"][44:69] = little(protocol + retained) + bytes(8) + bytes([residual]) + little(fs + 1)
    post[6]["data"][44:60] = little(active - pending) + little(posted + pending - amount)
    post[6]["data"][68:76] = little(ls + 1)
    post[8]["data"][64:72] = little(source - amount)
    post[5]["data"][64:72] = little(before + amount)
    post[2]["data"][76:92] = little(funded + amount) + little(ins_seq + 1)
    events.append(list(tag("event", "FeesSwept") + bytes([7]) + keys[0] + mid + zero
                       + little(amount) + keys[8] + keys[5] + little(funded + amount)
                       + little(protocol + retained) + bytes([residual]) + little(source - amount)
                       + little(before + amount) + little(fs + 1) + little(ins_seq + 1)))
    return dict(error=None, post=post, calls=calls, events=events)
