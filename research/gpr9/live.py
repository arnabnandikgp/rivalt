"""Independent eager replay, in quote atoms, of the post-record recovery.
The old G1 book is reconstructed with the reference ledger, not risk pages.
"""

from copy import deepcopy
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "gpr8"))
from shock import expected, Market, Leg  # noqa: E402


class Ledger:
    def __init__(self, shards, room):
        self.shards = shards
        self.n = len(shards) * 3 // 4
        out = []
        prev = expected(len(shards), lambda *args: out.extend(deepcopy(args)))
        self.cash, self.legs, self.old, self.fees, self.vault, self.insurance, self.draw = out
        self.total = self.insurance + self.vault
        # Bank with a larger gross cap spent all initial insurance at G1.
        # Lower the initial borrower principal by exactly the extra draw.
        if room:
            self.draw += self.insurance
            self.total -= self.insurance
            self.insurance = 0
        self.cap = self.draw + room
        self.mark = Market(55)
        self.pool = 0
        self.journal = []
        self.history = {k: p.trading for k, p in self.legs.items() if p.trading}
        self.hold = True
        self.cross = 0
        self.closed = set()
        self.capacity = 0
        self.events = []
        self.gross = 0
        self.frozen = []
        self.written_off = 0
        self.audit()
        assert self.old == prev["locked"] + 3
        assert len(self.bad()) == self.n + 1

    def audit(self):
        assert sum(p.lots for p in self.legs.values()) == 0
        assert self.vault == sum(self.cash.values()) + self.fees + self.old + self.pool
        assert self.total == self.vault + self.insurance
        assert self.old == sum(self.history.values())
        assert all(self.legs[k].trading >= v for k, v in self.history.items())
        claims = sum(p.claim(self.mark) for p in self.legs.values())
        assert claims - self.old - self.pool + sum(self.journal) == 0
        assert claims + sum(self.frozen) - self.old - self.pool + self.gross - self.written_off == 0
        assert min(self.cash.values()) >= 0 and 0 <= self.draw <= self.cap and self.insurance >= 0
        assert self.hold or not (self.bad() or self.cross)

    def bad(self):
        return {
            k: int(-c - self.legs[k].claim(self.mark))
            for k, c in self.cash.items()
            if c + self.legs[k].claim(self.mark) < 0
        }

    def old_payment(self):
        assert self.history.pop("C") == 3
        self.cash["C"] += 3
        self.legs["C"].trading -= 3
        self.old -= 3
        self.audit()

    def receive(self, lots):
        assert "new" not in self.cash
        self.cash["new"] = 10 * lots
        self.legs["new"] = Leg()
        self.vault += 10 * lots
        self.total += 10 * lots
        self.capacity = lots
        self.audit()

    def topup(self, amount):
        assert amount > 0
        self.insurance += amount
        self.total += amount
        self.audit()

    def members(self, key):
        if key == "R":
            return ["R"]
        return [k for k in range(self.n) if int(self.shards[k]) == key]

    def take(self, key):
        bad = self.bad()
        members = self.members(key)
        if (
            not self.hold
            or key in self.closed
            or key != [0, 1, "R"][len(self.closed)]
            or not all(k in bad for k in members)
        ):
            return False
        lots = sum(self.legs[k].lots for k in members)
        needed = sum(bad[k] for k in members)
        if not self.capacity or min(self.insurance, self.cap - self.draw) < needed:
            return False
        candidate = deepcopy(self.legs["new"])
        candidate.fill(lots, self.mark.price, self.mark.index)
        required = (candidate.lots * self.mark.price + 9) // 10
        if (
            candidate.lots > self.capacity
            or self.cash["new"] + min(0, candidate.claim(self.mark)) < required
        ):
            return False
        principal = 0
        for k in members:
            p = self.legs[k]
            p.fill(-p.lots, self.mark.price, self.mark.index)
            assert -p.claim(self.mark) == self.cash[k] + bad[k]
            principal += self.cash[k]
            self.cash[k] = 0
            self.legs[k] = Leg()
        self.legs["new"] = candidate
        self.draw += needed
        self.insurance -= needed
        self.vault += needed
        self.pool += principal + needed
        self.journal.extend((needed, -sum(bad[k] for k in members)))
        self.closed.add(key)
        self.audit()
        # Delayed cells contribute negative receipt equity and an insurance
        # journal draw until their owners are materialized. Verify that
        # representation independently from the eager closure above.
        if key != "R":
            residuals = [-bad[k] for k in reversed(members)]
            assert sum(residuals) + needed == 0
            self.frozen.extend(residuals)
            self.gross += needed
        self.audit()
        self.events.append(
            dict(
                key=key,
                price=self.mark.price,
                lots=lots,
                principal=int(principal),
                draw=needed,
                remaining=len(self.bad()),
            )
        )
        return True

    def reconcile(self):
        # No inference from the initial deficit, number of submitted
        # transactions or dollar value of an unrelated settlement pool.
        if not self.hold or self.cross or self.bad():
            return False
        self.audit()
        self.hold = False
        self.audit()
        return True


def replay(shards, marks, room, incremental):
    n = len(shards) * 3 // 4
    initial = 13 * n + 34
    ledger = Ledger(shards, room)
    assert sum(ledger.bad().values()) == initial
    assert not ledger.reconcile()
    ledger.old_payment()
    assert not ledger.take(0)
    ledger.receive(2 * n + 1)
    ledger.topup(initial if not room else 1)
    assert not ledger.take(0)
    if not room:
        assert not ledger.reconcile()
        return dict(exhausted=True, open=len(ledger.bad()), insurance=int(ledger.insurance), pool=0)
    for key, price in zip([0, 1, "R"], marks, strict=True):
        ledger.mark.price = price
        ledger.audit()
        assert not ledger.reconcile()
        if incremental or key == 0:
            cost = sum(ledger.bad()[j] for j in ledger.members(key)) if incremental else initial
            ledger.topup(cost - ledger.insurance)
        assert ledger.take(key)
        assert not ledger.take(key)
        ledger = deepcopy(ledger)
    ledger.cross = 1
    assert not ledger.reconcile()
    ledger.cross = 0
    ledger.mark.price = 40
    ledger.audit()
    secondary = ledger.bad()
    assert list(secondary) == ["new"] and not ledger.reconcile()
    ledger.mark.price = 96
    assert ledger.reconcile() and not ledger.reconcile()
    resumed = None
    if n >= 1125:
        fee = (96 * n + 4999) // 5000
        ledger.legs["B"].fill(n, 96, 0)
        ledger.legs["M"].fill(-n, 96, 0)
        ledger.cash["B"] -= fee
        ledger.fees += fee
        ledger.audit()
        resumed = dict(
            charge=fee,
            maker=ledger.legs["M"].lots,
            trader=ledger.legs["B"].lots,
            trading=int(ledger.legs["B"].trading) * 10**12,
        )
    remaining = sum(ledger.frozen)
    while ledger.frozen:
        adjustment = ledger.frozen.pop()
        remaining -= adjustment
        ledger.written_off -= adjustment
        assert remaining + ledger.gross - ledger.written_off == 0
    ledger.audit()
    return dict(
        events=ledger.events,
        pool=int(ledger.pool),
        old=int(ledger.old),
        draw=int(ledger.draw),
        receiver_gap=secondary["new"],
        resumed=resumed,
        receipt_writeoff=ledger.written_off,
        basis=int(ledger.legs["new"].entry * ledger.legs["new"].lots),
    )


def rebound(shards, tight):
    b = Ledger(shards, 0)
    b.old_payment()
    path = []
    buckets = [0, 0]
    # Independently recover risk keys from individual entry, credits and funded cash.
    for i in range(b.n):
        p = b.legs[i]
        key = p.entry - (b.cash[i] + p.trading + p.funding) / p.lots - p.checkpoint
        bucket = int((2 * key - 123) * 256 // 41)
        shard = int(shards[i])
        buckets[shard] = max(bucket, buckets[shard])
    bound = (123 * 256 + 41 * (max(buckets) + 1)) if tight else 164 * 256
    for price in (55, 70, 78) if tight else (55, 70, 78, 96):
        b.mark.price = price
        b.audit()
        bad = b.bad()
        simple_bounds = 512 * price >= bound and price <= 123
        path.append(
            dict(mark=price, insolvent=len(bad), gap=sum(bad.values()), proved=simple_bounds)
        )
        if bad:
            assert not b.reconcile()
        if simple_bounds:
            assert b.reconcile()
    assert [r["insolvent"] for r in path] == [b.n + 1, 1, 0, 0][: len(path)]
    assert b.draw == b.n // 3 and not b.events and b.old == 8 * b.n
    assert not b.hold
    return dict(path=path, envelope=buckets if tight else None, edge_512=bound)


def stalled(shards):
    # The receiver and remaining cap are independent constraints. A cash
    # deposit cannot bypass either one. An adverse move can consume all room.
    n = len(shards) * 3 // 4
    gap = 13 * n + 34
    b = Ledger(shards, gap)
    b.old_payment()
    b.topup(gap)
    assert not b.take(0)
    b.receive(2 * n + 1)
    assert not b.take(1) and not b.take("R")
    b.capacity = sum(b.legs[i].lots for i in b.members(0)) - 1
    assert not b.take(0)
    b.capacity = 2 * n + 1
    assert b.take(0)
    b.mark.price = 54
    b.topup(2 * n + 1)
    assert b.take(1)
    assert not b.take("R") and not b.reconcile()
    amount = b.bad()["R"]
    assert b.insurance >= amount > b.cap - b.draw
    # A finalized funding epoch restores the gross allowance, not the
    # cash already drawn. A one-unit index increase further changes cost.
    old = b.draw
    b.draw = 0
    b.mark.index = 1
    b.audit()
    due = b.bad()["R"]
    assert due == amount + n
    if due > b.insurance:
        b.topup(due - b.insurance)
    assert b.take("R") and b.reconcile()
    return dict(old_gross=old, stalled=amount, after_index=due, events=b.events)
