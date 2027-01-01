"""Observe one isolated position against the current schema-7 market."""
from copy import deepcopy

from adl_permit import QUANTUM, ZERO, current, position, verify
from ledger import Rejected, require
from market_reserves import little
from owner import tag, word

HEADERS = (("Domain", 82), ("Market", 83), ("MarketState", 51), ("MarketRiskEntry", 243),
           ("Margin", 162), ("Isolated", 157), ("RiskLayout", 64), ("ExecutionRecord", 124))
LIMIT = 2**64


def membership(rows, program, book, mid, ip, layout, record, leg):
    shard = record[79:81]
    require(int.from_bytes(shard, "little") < int.from_bytes(layout[54:56], "little"), 6023)
    if record[81] == 2:
        require(record[92:108] == bytes(16), 6023)
        require(not rows, 6028)
        return
    q, basis, checkpoint, trading, funding, cash = leg
    if not q:
        require(record[81] == 0, 6023)
        require(not rows, 6028)
        return
    width = word(layout, 46)
    require(1 <= width <= 10**15, 6021)
    w = basis - cash - trading - funding - checkpoint
    page, off = divmod(w // (q * width * QUANTUM), 64)
    require(-2**63 <= page < 2**63, 6021)
    side, page_id = bytes([int(q < 0)]), page.to_bytes(8, "little", signed=True)
    generation = word(record, 100)
    require(record[81] == 1 and record[82:91] == side + page_id and
            record[91] == off and word(record, 92) == 1 and generation, 6023)
    key, bump = book.get((b"tick", mid, side, shard, page_id), (None, None))
    account = next((a for a in rows if bytes(a["address"]) == key), None)
    require(account and bytes(account["program"]) == program and not account["executable"], 6022)
    verify(bytes(account["data"]), bump + mid + side + shard + page_id, off, generation, (q, w, cash))
    require(len(rows) == 1, 6028)


def record_default_pending(bank):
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

    def system(payload, *indices):
        calls.append(dict(program=list(ZERO), data=list(payload), accounts=[list(keys[i]) for i in indices]))

    try:
        require(ix[:8] == tag("global", "record_default_pending"), "InvalidInstructionData")
        require(len(rows) >= 11, "NotEnoughAccountKeys")
        require(len(ix) >= 16, "InvalidInstructionData")
        require(rows[0]["signer"] and rows[0]["writable"], "MissingRequiredSignature")
        require(keys[0] not in keys[1:11] and all(keys[:11].count(keys[i]) == 1 for i in (4, 9)), 2040)
        for i, (name, length) in enumerate(HEADERS, 1):
            require(funds[i], "UninitializedAccount")
            require(bytes(rows[i]["program"]) == pid, "IllegalOwner")
            require(len(data[i]) >= 8, "AccountDataTooSmall")
            require(data[i][:8] == tag("account", name) and len(data[i]) >= length, "InvalidAccountData")
        require(len(data[5]) >= 162 + 96 * int.from_bytes(data[5][150:154], "little")
                and data[4][242] <= 1, "InvalidAccountData")
        require(keys[10] == ZERO and rows[10]["executable"], 2007)

        require(rows[4]["writable"], 2000)
        domain, market, state, risk, margin, ip, layout, rec = data[1:9]
        did, mid = domain[10:12], market[42:46]
        address, bump = book.get((b"default_case", keys[1], mid, ix[8:16]), (None, None))
        require(address == keys[9], "InvalidSeeds")
        require(rows[9]["writable"], "PrivilegeEscalation")
        due = max(0, bank["base"] + 198 * bank["rate"] - funds[9])
        if funds[9]:
            if due:
                system(little(2, 4) + little(due), 0, 9)
                require(funds[0] >= due, 1)
            system(little(8, 4) + little(198), 9)
            require(bytes(rows[9]["program"]) == ZERO and not data[9], 0)
            system(little(1, 4) + pid, 9)
        else:
            system(bytes(4) + little(due) + little(198) + pid, 0, 9)
            require(funds[0] >= due, 1)

        pda(1, b"domain", did)
        pda(2, b"market", mid)
        has(2, 10, 1)
        require(domain[8] == market[8] == 7, 6004)
        pda(3, b"mstate", mid)
        has(3, 10, 2)
        require(state[8] == 7 and state[50] >= 2, 6007)
        pda(4, b"risk_snap", did, mid)
        has(4, 11, 1)
        has(4, 43, 2)
        require(risk[8] == 7 and risk[75:79] == mid, 6004)
        pda(5, b"margin", margin[42:74], margin[74:78])
        has(5, 10, 1)
        require(margin[8] == 7 and not margin[78] and not any(margin[80:83]), 6006)
        pda(6, b"iso", keys[5], mid, ip[42:44])
        has(6, 10, 5)
        require(ip[8] == 7 and ip[44] == 0 and ip[53:57] == mid, 6005)
        pda(7, b"risk_layout", mid)
        has(7, 10, 1)
        require(layout[8] == 7 and layout[42:46] == mid, 6021)
        pda(8, b"exec", keys[6])
        has(8, 42, 1)
        require(rec[8] == 7 and rec[10:42] == keys[6] and rec[74] == 0 and rec[75:79] == mid, 6023)
        require(not any(k in (keys[0], keys[4], keys[9]) for k in keys[11:]), 2040)
        require(len(rows) <= 75, 6011)
        require(len(set(keys[11:])) == len(keys[11:]), 6008)
        require(not risk[242], 6020)
        slot = int(bank["slot"])
        price, index = current(state, risk, slot, now)
        leg = position(ip)
        membership(rows[11:], pid, book, mid, ip, layout, rec, leg)
        q, basis, checkpoint, trading, funding, cash = leg
        equity = cash + q * (price - index) - basis + trading + funding + checkpoint
        require(equity < 0, 6033)

        # Preview the policy even when an existing cross hold keeps both values.
        epoch, policy = word(risk, 222), word(risk, 214)
        require(max(epoch, policy) + 1 < LIMIT, 6010)
        if risk[213] == 0:
            epoch += 1
            policy += 1
        else:
            require(risk[213] == 1, 6034)
        require(epoch == word(ix, 8), 6034)
        sequence = word(risk, 230) + 1
        require(sequence < LIMIT, 6010)
        event = (tag("event", "DefaultRecorded") + bytes([7]) + keys[1] + mid + keys[9] + keys[6]
                 + little(epoch) + little(policy) + little(sequence) + little(-equity, 16))
        events.append(list(event))
        require(funds[0] - due >= bank["base"] or funds[0] == due or due == 0, "InsufficientFundsForRent")
    except Rejected as exc:
        code, = exc.args
        error = {"Custom": code} if isinstance(code, int) else code
        return dict(error=error, post=rows, calls=calls, events=events)

    evidence = (tag("account", "DefaultCase") + bytes([7]) + bump + keys[1] + mid + little(epoch)
                + little(policy) + keys[6] + ip[129:137] + rec[108:116] + risk[111:119]
                + risk[197:205] + little(slot) + little(price, 16) + risk[181:197]
                + ip[57:65] + ip[45:53] + little(-equity, 16))
    updated = (risk[:213] + bytes([1]) + little(policy) + little(epoch) + little(sequence)
               + risk[238:242] + bytes([1]) + risk[243:])
    post = deepcopy(rows)
    post[0]["lamports"] = str(funds[0]-due)
    post[4]["data"] = list(updated)
    post[9].update(data=list(evidence), program=list(pid), lamports=str(funds[9]+due))
    return dict(error=None, post=post, calls=calls, events=events)
