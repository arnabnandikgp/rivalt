"""Schema-7 cross-session evidence. Inputs are pre-transaction account images."""
from copy import deepcopy
from struct import unpack_from

from adl_permit import current, num
from ledger import Rejected, require
from market_reserves import little
from owner import tag, word


def u32(x, at):
    return unpack_from("<I", x, at)[0]


def check_step(x):
    require(x + 1 < 2**64, 6010)
    return x + 1


def leg(slot, price, index):
    q = num(slot, 4)
    basis, checkpoint, trading, funding = [num(slot, i, 16) for i in (12, 28, 44, 60)]
    require(abs(q) <= 10**8 and max(abs(trading), abs(funding)) <= 10**32, 6010)
    if not q:
        require(basis == checkpoint == 0, 6010)
    else:
        require(q*basis > 0 and abs(q)*10**6 <= abs(basis) <= abs(q)*10**21
                and not basis % 10**6 and not checkpoint % q
                and abs(checkpoint) <= abs(q)*10**21, 6010)
    marked = q*price - basis
    accrual = funding + checkpoint - q*index
    return marked + trading + accrual, trading + min(marked, 0), accrual, abs(q)*price


def record_cross_deficit(bank):
    rows, events = bank["accounts"], []
    keys = [bytes(r["address"]) for r in rows]
    data = [bytes(r["data"]) for r in rows]
    ix, pid = bytes(bank["ix"]), bytes(bank["program"])
    derived = {tuple(map(bytes, a["seeds"])): bytes(a["address"]) for a in bank["pdas"]}
    book = {s[:-1]: key for s, key in derived.items()}
    seen = set()
    post = deepcopy(rows)

    def pda(i, *seeds):
        require(derived.get((*seeds, data[i][9:10])) == keys[i], "InvalidSeeds")

    def witness(name, size, *seeds):
        k = book.get(seeds)
        require(k in keys[3:], 6027)
        i = keys.index(k, 3)
        seen.add(i)
        require(bytes(rows[i]["program"]) == pid and not rows[i]["executable"]
                and len(data[i]) == size and data[i][:8] == tag("account", name), 6004)
        return i

    try:
        require(ix[:8] == tag("global", "record_cross_deficit"), "InvalidInstructionData")
        require(len(rows) >= 3, "NotEnoughAccountKeys")
        require(len(ix) >= 24, "InvalidInstructionData")
        require(len(set(keys[:3])) == 3, 2040)
        for i, (name, length) in enumerate((("Domain", 82), ("Margin", 162), ("PortfolioLiquidation", 103))):
            require(int(rows[i]["lamports"]), "UninitializedAccount")
            require(bytes(rows[i]["program"]) == pid, "IllegalOwner")
            require(len(data[i]) >= 8, "AccountDataTooSmall")
            require(len(data[i]) >= length and data[i][:8] == tag("account", name), "InvalidAccountData")
        domain, margin, session = data[:3]
        n, m = u32(margin, 150), u32(session, 99)
        require(len(margin) >= 162+96*n and session[98] <= 1 and len(session) >= 103+4*m,
                "InvalidAccountData")
        require(rows[1]["writable"] and rows[2]["writable"], 2000)
        did = domain[10:12]
        pda(0, b"domain", did)
        require(domain[8] == 7, 6004)
        pda(1, b"margin", margin[42:74], margin[74:78])
        require(margin[10:42] == keys[0], 2001)
        require(margin[8] == 7 and margin[78:83] == bytes([1, 0, 0, 0, 0]), 6006)
        pda(2, b"liq_session", keys[1], session[74:82])
        require(session[10:74] == keys[0]+keys[1], 2001)
        serial = word(session, 74)
        require(session[8] == 7 and session[98] == 0 and serial > 0 and
                word(margin, 154+96*n) == serial, 6042)
        require(keys[1] not in keys[3:] and keys[2] not in keys[3:], 2040)
        require(len(rows) <= 67, 6011)
        require(len(set(keys[3:])) == len(keys[3:]), 6008)
        step, sequence = word(session, 90), word(margin, 101)
        require(step == word(ix, 8) and sequence == word(ix, 16), 6042)
        slots = [margin[154+96*i:250+96*i] for i in range(n)]
        cash, reserved = word(margin, 83), word(margin, 91)
        require(n <= 16 and sum(word(x, 84) for x in slots) == reserved, 6012)
        portfolio = []
        equity, upkeep = cash*10**12, 0
        for slot in slots:
            mid = slot[:4]
            market = book.get((b"market", mid))
            state = data[witness("MarketState", 51, b"mstate", mid)]
            i = witness("MarketRiskEntry", 243, b"risk_snap", did, mid)
            risk = data[i]
            require(risk[242] <= 1, 6004)
            require(state[8] == 7 and state[10:42] == market and
                    risk[11:79] == keys[0] + market + mid, 6027)
            price, index = current(state, risk, int(bank["slot"]), int(bank["now"]))
            claim, realized, funding, gross = leg(slot, price, index)
            equity += claim
            upkeep += gross*int.from_bytes(risk[179:181], "little")
            portfolio.append((u32(mid, 0), i, claim, realized, funding))
        markets = [r[0] for r in portfolio]
        require(markets == sorted(set(markets)) and reserved <= cash <= 10**15, 6027)
        require(equity < 0, 6033)
        held = [u32(session, 103+4*i) for i in range(m)]
        for market, i, _, realized, funding in portfolio:
            require(max(abs(realized), abs(funding)) <= 10**32, 6010)
            debt = -(realized + funding)
            if debt <= 0 or market in held:
                continue
            require(rows[i]["writable"], 6028)
            risk = data[i]
            hold = u32(risk, 238) + 1
            require(hold < 2**32, 6010)
            status, epoch, revision = risk[213], word(risk, 222), word(risk, 214)
            if not status:
                status, epoch, revision = 1, check_step(epoch), check_step(revision)
            fresh = check_step(word(risk, 230))
            require(len(held) < 16, 6042)
            held.insert(next((j for j, x in enumerate(held) if x > market), len(held)), market)
            updated = (risk[:213] + bytes([status]) + little(revision) + little(epoch)
                       + little(fresh) + little(hold, 4) + risk[242:])
            post[i]["data"] = list(updated)
            event = (tag("event", "CrossPayoutGateChanged") + bytes([7]) + keys[1] + little(serial)
                     + little(market, 4) + bytes([1]) + little(debt, 16) + bytes([status])
                     + little(epoch) + little(revision) + little(fresh))
            events.append(list(event))
        require(len(held) > m, 6033)
        require(len(seen) == len(rows) - 3, 6028)
        step, sequence = check_step(step), check_step(sequence)
        withheld = sum(max(claim, 0) for _, i, claim, _, _ in portfolio if post[i]["data"][213])
        normal = equity*10000 - upkeep
        conservative = normal - withheld*10000
        event = (tag("event", "CrossSessionChanged") + bytes([7]) + keys[1] + little(serial)
                 + little(step) + little(sequence) + bytes([0])
                 + normal.to_bytes(16, "little", signed=True) + conservative.to_bytes(16, "little", signed=True))
        events.append(list(event))
        tail = little(len(held), 4) + b"".join(little(x, 4) for x in held)
        require(len(session) >= 99+len(tail), "InvalidAccountData")
        post[1]["data"][101:109] = list(little(sequence))
        post[2]["data"][90:98] = list(little(step))
        post[2]["data"][99:99+len(tail)] = list(tail)
    except Rejected as exc:
        code, = exc.args
        error = {"Custom": code} if isinstance(code, int) else code
        return dict(error=error, post=rows, calls=[], events=events)
    return dict(error=None, post=post, calls=[], events=events)
