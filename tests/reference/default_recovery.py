"""Scoped guardian recovery for a current isolated default."""
from copy import deepcopy

from adl_permit import HEADERS, current, position, num
from default_pending import membership
from ledger import Rejected, require
from market_reserves import little
from owner import tag, word


def enter_default_recovery(bank):
    rows, calls, events = bank["accounts"], [], []
    keys = [bytes(r["address"]) for r in rows]
    funds = [int(r["lamports"]) for r in rows]
    data = [bytes(r["data"]) for r in rows]
    ix, pid = bytes(bank["ix"]), bytes(bank["program"])
    now = int(bank["now"])
    derived = {tuple(map(bytes, a["seeds"])): bytes(a["address"]) for a in bank["pdas"]}
    book = {s[:-1]: (key, s[-1]) for s, key in derived.items()}

    def pda(i, *seeds):
        require(derived.get((*seeds, data[i][9:10])) == keys[i], "InvalidSeeds")

    def has(i, at, j):
        require(data[i][at:at+32] == keys[j], 2001)

    try:
        require(ix[:8] == tag("global", "enter_default_recovery"), "InvalidInstructionData")
        require(len(rows) >= 11, "NotEnoughAccountKeys")
        require(rows[0]["signer"], "MissingRequiredSignature")
        require(keys[:11].count(keys[5]) == 1, 2040)
        for i, (name, length) in enumerate(HEADERS, 1):
            require(funds[i], "UninitializedAccount")
            require(bytes(rows[i]["program"]) == pid, "IllegalOwner")
            require(len(data[i]) >= 8, "AccountDataTooSmall")
            require(data[i][:8] == tag("account", name) and len(data[i]) >= length, "InvalidAccountData")
        require(len(data[7]) >= 162 + 96 * int.from_bytes(data[7][150:154], "little")
                and data[5][242] <= 1, "InvalidAccountData")
        require(rows[5]["writable"], 2000)
        domain, market, state, role, risk, case, margin, ip, layout, rec = data[1:11]
        did, mid = domain[10:12], market[42:46]
        pda(1, b"domain", did)
        pda(2, b"market", mid)
        has(2, 10, 1)
        require(domain[8] == market[8] == 7, 6004)
        pda(3, b"mstate", mid)
        has(3, 10, 2)
        require(state[8] == 7 and state[50] in (2, 3), 6007)
        pda(4, b"role", did, mid, bytes([2]), keys[0])
        has(4, 10, 1)
        require(role[8] == 7 and role[78] == 2 and role[87] == 1 and
                role[42:78] == keys[0]+mid, 6001)
        pda(5, b"risk_snap", did, mid)
        has(5, 11, 1)
        has(5, 43, 2)
        require(risk[8] == 7 and risk[75:79] == mid and risk[213] == 1, 6020)
        pda(6, b"default_case", keys[1], mid, risk[222:230])
        has(6, 10, 1)
        require(case[8] == 7 and case[42:62] == mid+risk[222:230]+risk[214:222], 6034)
        pda(7, b"margin", margin[42:74], margin[74:78])
        has(7, 10, 1)
        require(margin[8] == 7 and not margin[78] and not any(margin[80:83]), 6006)
        pda(8, b"iso", keys[7], mid, ip[42:44])
        has(8, 10, 7)
        require(case[62:94] == keys[8], 6034)
        require(ip[8] == 7 and ip[44] == 0 and ip[53:57] == mid, 6005)
        pda(9, b"risk_layout", mid)
        has(9, 10, 1)
        require(layout[8] == 7 and layout[42:46] == mid, 6021)
        pda(10, b"exec", keys[8])
        has(10, 42, 1)
        require(rec[8] == 7 and rec[10:42] == keys[8] and rec[74] == 0 and rec[75:79] == mid, 6023)
        require(keys[5] not in keys[11:], 2040)
        require(len(rows) <= 75, 6011)
        require(len(set(keys[11:])) == len(keys[11:]), 6008)
        require(now < num(role, 79), 6001)
        require(num(case, 182, 16) > 0 and case[94:102] == ip[129:137], 6034)

        price, index = current(state, risk, int(bank["slot"]), now)
        leg = position(ip)
        membership(rows[11:], pid, book, mid, ip, layout, rec, leg)
        q, basis, checkpoint, trading, funding, cash = leg
        equity = cash + q * (price - index) - basis + trading + funding + checkpoint
        require(equity < 0, 6033)
        revision = word(risk, 214) + 1
        sequence = word(risk, 230) + 1
        require(max(revision, sequence) < 2**64, 6010)

        event = (tag("event", "DefaultRecoveryEntered") + bytes([7]) + keys[1] + mid + risk[222:230]
                 + keys[6] + keys[8] + keys[0] + little(-equity, 16) + little(sequence) + little(revision))
        events.append(list(event))
    except Rejected as exc:
        code, = exc.args
        error = {"Custom": code} if isinstance(code, int) else code
        return dict(error=error, post=rows, calls=calls, events=events)

    post = deepcopy(rows)
    updated = risk[:213] + bytes([2]) + little(revision) + risk[222:230] + little(sequence) + risk[238:]
    post[5]["data"] = list(updated)
    return dict(error=None, post=post, calls=calls, events=events)
