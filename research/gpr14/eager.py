"""Economic reference using P01 average entries, direct pairing and immediate allocation."""

from collections import defaultdict
from pathlib import Path
import sys
import hashlib

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "gpr13"))
from reference import U, Leg, Market, opening, digest


# Select the exact economic sources and operation order used by the RPC fixtures.
def initial(n, x, mode):
    rows = opening(n, x)
    for k in range(n // 2):
        row = rows[2 * k]
        if mode == "window":
            row.cash = (12 + 15 * (k % 5)) * U
        if mode == "triple" and k % 16 == 7 and not row.kind and row.leg.lots:
            row.cash += 28 * row.leg.lots * U
    if mode == "waterfall":
        rows[2].leg = Leg()
        rows[3].leg = Leg()
        rows[2].cash = 30 * U
    return rows


def marks(mode):
    if mode == "window":
        return [(p * U, 0, U) for p in (80, 65, 50, 35, 20)]
    result = [(70 * U, U, 2 * U)]
    if mode != "waterfall":
        result.append((24 * U, -U // 2, 3 * U))
    if mode == "triple":
        result.append((4 * U, 0, 2 * U))
    return result


def apply(rows, m, peer, available):
    # Each owner's positive claims share a single floor, each debt uses its own cash.
    before = [s.leg.claim(m) for s in rows]
    assert sum(before) == sum(s.leg.lots for s in rows) == 0
    sellers = {1: [], -1: []}
    debt = {1: [], -1: []}
    offered = [0, 0]
    quantities = [abs(s.leg.lots) for s in rows]
    owners = defaultdict(list)
    faces = []
    collected = gap = 0
    for i, s in enumerate(rows):
        owners[s.owner].append(i)
        a = s.leg
        a.realize_funding(m.index)
        transfer = min(s.cash, max(0, -a.funding))
        net = a.claim(m) + transfer
        debit = transfer + min(s.cash - transfer, max(0, -net))
        shortage = max(0, -before[i] - debit)
        faces.append(max(net, 0))
        gap += shortage
        collected += debit
        health = s.cash + before[i]
        s.cash -= debit
        if s.kind in (1, 2):
            assert not shortage
        if s.kind == 2:
            assert (
                peer >= 0
                and 20 * (health + peer) > quantities[i] * m.price + 100 * U + peer
            )
        if not a.lots:
            continue
        side = 1 if a.lots > 0 else -1
        if shortage:
            debt[side].append(i)
        elif (
            s.kind in (0, 4)
            and a.open_pnl(m.price) >= 0
            and 20 * health > quantities[i] * m.price
        ):
            sellers[side].append(i)
            offered[int(side < 0)] += quantities[i]
    gross = sum(faces)
    assert gross == collected + gap
    draw = min(available, gap)
    budget = collected + draw
    assert 0 < budget < gross
    quota = bytearray(2 * ((len(rows) + 39) // 40))
    required = []
    for side in (1, -1):
        suppliers = iter(sellers[-side])
        other = None
        required.append(sum(quantities[i] for i in debt[side]))
        for i in debt[side]:
            borrower = rows[i].leg
            while borrower.lots:
                if other is None or not other.lots:
                    j = next(suppliers)
                    other = rows[j].leg
                take = min(abs(other.lots), abs(borrower.lots))
                borrower.fill(-side * take, m.price, m.index)
                other.fill(side * take, m.price, m.index)
                quota[2 * (j // 40) + int(side > 0)] += take
    assert sum(s.leg.lots for s in rows) == 0
    assert [s.leg.claim(m) for s in rows] == before
    clear = []
    for i, s in enumerate(rows):
        q = s.leg.lots
        old = quantities[i]
        extra = 100 * U + peer if s.kind == 2 else 0
        if q or extra:
            assert 20 * s.cash > abs(q) * m.price + extra
        clear.append(faces[i] * (old - abs(q)) // old if old else faces[i])
        s.leg = Leg(q, m.price if q else 0, m.index if q else 0)

    def floor(face):
        return face * budget // gross

    awards = locked = carry = 0
    for owner, indices in owners.items():
        s = rows[owner]
        if not any(rows[i].leg.lots for i in indices):
            s.locked = 0
        amt = floor(sum(faces[i] for i in indices))
        keep = amt - floor(sum(clear[i] for i in indices))
        awards += amt
        locked += keep
        carry += amt - sum(floor(faces[i]) for i in indices)
        s.rights += amt
        s.locked += keep
        assert 0 <= s.locked <= s.rights
    dust = budget - awards
    assert 0 <= dust < len(owners)
    assert draw - gap + (gross - awards) - dust == 0
    assert sum(s.leg.claim(m) for s in rows) == 0
    return dict(
        price=m.price,
        index=m.index,
        peer=peer,
        gross=int(gross),
        gap=int(gap),
        collected=int(collected),
        need_long=required[0],
        need_short=required[1],
        eligible_long=offered[0],
        eligible_short=offered[1],
        budget=int(budget),
        draw=int(draw),
        awards=int(awards),
        new_lock=int(locked),
        used_long=required[1],
        used_short=required[0],
        carry=int(carry),
        dust=int(dust),
        quota=hashlib.sha256(quota).hexdigest(),
    )


def replay(n, x, mode):
    rows = initial(n, x, mode)
    hashes = [digest(rows, False)]
    vault = sum(s.cash + s.rights for s in rows) + 11 * U
    pool = sum(s.rights for s in rows)
    insurance = 11 * U
    cap = 7 * U
    free = dust = 0
    if mode == "waterfall":
        # A new funded long voluntarily replaces the debtor at the live mark.
        rows[0].leg.fill(-1, 70 * U, U)
        rows[2].leg.fill(1, 70 * U, U)
        insurance += 100 * U
        cap += 100 * U
        vault += 100 * U
    elif mode != "window":
        rows[1].cash -= U
        free += U
        rows[0].cash += U
        rows[(n - 1) // 40 * 40 + 2].cash += U
        vault += 2 * U
        for s in rows[:2]:
            s.leg.fill(-s.leg.lots, 70 * U, U)
    output = []
    for e, (price, rate, peer) in enumerate(marks(mode), 1):
        if e == 2 and mode == "touch":
            s = rows[5]
            assert s.owner == 5 and not s.leg.lots and not s.locked and s.rights >= U
            s.rights -= U
            s.cash += U
            pool -= U
        result = apply(rows, Market(price, index=rate), peer, min(insurance, cap))
        cap -= result["draw"]
        insurance -= result["draw"]
        pool += result["budget"]
        dust += result["dust"]
        # Commit can precede all materialization. Only G1 has actually normalized
        # when G5 reuses its slot in the bounded-history fixture.
        classified = output[0]["dust"] if e == 5 or (mode == "early" and e == 2) else 0
        cash = sum(s.cash for s in rows)
        assert sum(s.rights for s in rows) == pool - dust
        assert vault == cash + free + insurance + pool
        result["balances"] = list(
            map(
                int,
                [vault, cash, pool - classified, insurance, cap, 0, classified, free],
            )
        )
        output.append(result)
        hashes.append(digest(rows, True))
    return hashes, output
