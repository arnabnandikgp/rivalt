"""Eager positions vs a per-lot award index with lazy owner assignment.
Only clean, equal entry at each cut. All interleaved fills trade at the last
cut, so they add no realized PnL to an earlier reserved balance.
"""

from copy import deepcopy
from fractions import Fraction as Q
from shock import Leg, Market

UNIT = 10**12


def sequence(length, allowance):
    mark = Market(200)
    legs = {"receiver": Leg()}
    cash = {"receiver": 3000}
    insurance = 240
    vault = 3000
    total = vault + insurance
    fees = 0
    spent = 0
    # Reference holds a separate amount and lock for every owner and event.
    rights = {}
    grants = []
    # Candidate settlement receipt, per-owner cursor, locked and assigned units.
    outstanding = []
    cursor = {}
    assigned = {}
    locks = {}
    payments = checks = 0

    def audit():
        nonlocal checks
        reserve = sum(outstanding) + sum(assigned.values())
        assert sum(a.lots for a in legs.values()) == 0
        assert sum(a.claim(mark) for a in legs.values()) == reserve
        assert sum(cash.values()) + reserve + fees == vault and vault + insurance == total
        assert min(cash.values()) >= 0 and min([insurance, *outstanding]) >= 0
        assert sum(w[0] for w in rights.values()) == reserve
        for owner in cursor:
            due = sum(grants[cursor[owner] :]) * abs(legs[owner].lots)
            value = sum(v for (k, _), (v, _) in rights.items() if k == owner)
            lock = sum(amount for (k, _), (_, amount) in rights.items() if k == owner)
            assert value == assigned[owner] + due == legs[owner].trading
            assert lock == locks[owner] + due <= value
            # Membership key after replay. Face changes only with owner state.
            a = legs[owner]
            if a.lots:
                assert (a.lots * a.entry - cash[owner] - value) / a.lots == a.entry + Q(
                    cash[owner] + value, abs(a.lots)
                )
                assert 20 * (cash[owner] + a.claim(mark)) > abs(a.lots) * mark.price
        checks += 1

    def touch(owner, expected):
        if cursor[owner] != expected:
            return False
        for g in range(expected, len(grants)):
            units = abs(legs[owner].lots) * grants[g]
            outstanding[g] -= units
            assigned[owner] += units
            locks[owner] += units
        cursor[owner] = len(grants)
        return True

    def deposit(k, amount, short=False):
        nonlocal total, vault
        assert k not in cash
        cash[k] = amount
        legs[k] = Leg()
        total += amount
        vault += amount
        if short:
            cursor[k] = len(grants)
            assigned[k] = locks[k] = 0
        audit()

    def trade(buyer, seller, quantity):
        nonlocal fees
        for k, d in ((buyer, quantity), (seller, -quantity)):
            a = legs[k]
            if k in cursor:
                assert touch(k, cursor[k])
                if d > 0:
                    assert d <= -a.lots
                    ratio = Q(abs(a.lots + d), abs(a.lots))
                    locks[k] *= ratio
                    for (holder, _), w in rights.items():
                        if holder == k:
                            w[1] *= ratio
            a.fill(d, mark.price, 0)
        cash[buyer] -= 1
        fees += 1
        audit()

    def redeem(k):
        nonlocal payments
        if legs[k].lots or not assigned[k] or locks[k]:
            return False
        amount = int(assigned[k])
        if not amount:
            return False
        cash[k] += amount
        assigned[k] -= amount
        legs[k].trading -= amount
        for (holder, _), w in rights.items():
            if holder == k:
                take = min(amount, w[0])
                amount -= take
                w[0] -= take
        assert amount == 0
        payments += 1
        audit()
        return True

    previous = None
    results = []
    for g in range(length):
        borrower = f"long{g}"
        deposit(borrower, 84)
        for i in range(4):
            name = "hot" if i == 0 else (g, i)
            if name not in cash:
                deposit(name, 250, True)
            trade(borrower, name, 1)
        assert all(a.lots != -4 for a in legs.values())
        assert cash[borrower] == 80
        mark.price -= 32
        audit_at_cut = sum(a.claim(mark) for a in legs.values())
        assert audit_at_cut == sum(outstanding) + sum(assigned.values())
        assert [k for k, a in legs.items() if cash[k] + a.claim(mark) < 0] == [borrower]
        if previous is not None:
            assert redeem(previous)
            assert not redeem(previous)
        assert not redeem("hot")
        net = {k: a.claim(mark) - a.trading for k, a in legs.items()}
        collected = debt = 0
        for k, v in net.items():
            if v >= 0:
                continue
            paid = min(cash[k], -v)
            cash[k] -= paid
            collected += paid
            debt += -v - paid
        draw = min(insurance, allowance - spent, debt)
        spent += draw
        insurance -= draw
        vault += draw
        face = sum(max(0, x) for x in net.values())
        assert face == collected + debt == 32 * 4 * (g + 1) and debt == 48
        budget = collected + draw
        outstanding.append(budget)
        grants.append(Q(budget, 4 * (g + 1)))
        assert grants[-1] * UNIT % 1 == 0
        loss = 0
        for k, a in legs.items():
            if a.lots:
                a.entry = Q(mark.price)
            if net[k] > 0:
                amount = Q(net[k] * budget, face)
                loss += net[k] - amount
                rights[k, g] = [amount, amount]
                a.trading += amount
        legs[borrower].fill(-4, mark.price, 0)
        legs["receiver"].fill(4, mark.price, 0)
        assert draw - debt + loss == 0
        assert 10 * cash["receiver"] >= abs(legs["receiver"].lots) * mark.price
        audit()
        # Forced restart from durable state. The untouched (0,1) keeps
        # accumulating. An earlier generation cannot be assigned twice.
        outstanding, cursor, assigned, locks = deepcopy((outstanding, cursor, assigned, locks))
        old = cursor["hot"]
        assert touch("hot", old)
        assert not touch("hot", old)
        audit()
        for member in [(g, 3), "hot"] if g else [(g, 3)]:
            replacement = f"replace{g}-{member}"
            deposit(replacement, 250, True)
            trade(member, replacement, 1)
        previous = (g, 3)
        assert locks["hot"] <= assigned["hot"]
        results.append(
            dict(
                generation=g + 1,
                draw=int(draw),
                face=int(face),
                budget=int(budget),
                locked=str(locks["hot"]),
                unassigned=str(sum(outstanding)),
            )
        )
    assert cursor[(0, 1)] == 0
    for k in reversed(list(cursor)):
        touch(k, cursor[k])
        audit()
    assert not any(outstanding)
    assert redeem(previous)
    assert not redeem(previous)
    return dict(
        events=results,
        checks=checks,
        paid_requests=payments,
        carry=str(sum(assigned.values())),
        receipts=length,
    )
