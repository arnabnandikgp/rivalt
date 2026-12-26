"""Independent finite scenarios. No prices, amounts or signs inferred from bank deltas."""
from ledger import Leg

U = 10**12  # schema 7 quote units per atom


def same(actual, expected, where):
    if actual != expected:
        raise ValueError(f"{where}: {actual!r} != {expected!r}")


def ints(row, *fields):
    return tuple(int(row[name]) for name in fields)


class Book:
    """All legs in these fixtures start at index zero and never accrue funding."""
    def __init__(self, cash, wallets):
        self.cash = cash
        self.legs = [Leg() for _ in cash]
        self.wallets = [0] * wallets
        self.fees = self.orders = self.pool = self.extra = 0
        self.draw = self.refund = self.topup = self.loss = self.paid = 0
        self.remaining = None
        self.final = False
        self.frozen = set()
        self.receipt = 0
        self.status = self.epoch = 0

    def fill(self, buyer, seller, price, qty=1):
        self.legs[buyer].fill(qty, price * U, 0)
        self.legs[seller].fill(-qty, price * U, 0)
        for actor in (buyer, seller):
            if actor != 3:  # maker's fee is zero
                self.cash[actor] -= 1
                self.fees += 1

    def transfer(self, actor, atoms):
        # Positive for profit paid, negative for debt collected.
        self.legs[actor].apply_subatoms(atoms * U)
        self.cash[actor] += atoms
        self.pool -= atoms

    def withdraw(self, actor, amount, wallet=0):
        self.cash[actor] -= amount
        self.wallets[wallet] += amount

    def check(self, row, initial):
        label = row["label"]
        balances = list(map(int, row["balances"]))
        origin = list(map(int, initial["balances"]))
        change = self.extra + self.draw - self.refund - sum(self.wallets)
        same(balances, [origin[0] + change, 1 + self.topup - self.draw + self.refund,
                        *[a+b for a, b in zip(origin[2:], self.wallets)]], label + " tokens")
        same(len(row["positions"]), len(self.cash), label + " participants")
        claims, exposure = self.receipt * U, 0
        for i, (pos, leg, cash) in enumerate(zip(row["positions"], self.legs, self.cash)):
            if cash is None:
                same(pos, None, label + " unprepared receiver")
                continue
            orders = self.orders if i == 1 else 0
            same(ints(pos, "q", "basis", "trading", "cash", "checkpoint", "funding", "orders", "reservations"),
                 (leg.lots, leg.entry * leg.lots, leg.trading, cash, 0, 0, orders, 11 * orders),
                 label + " actor " + str(i))
            if i not in self.frozen:
                exposure += int(pos["q"])
                # Common mark term cancels only if open exposure sums to zero.
                claims += int(pos["trading"]) - int(pos["basis"])
        same(exposure, 0, label + " signed exposure")
        same(ints(row, "pending", "fees"), (self.fees, self.fees-int(initial["pending"])), label + " fees")
        same(ints(row["shard"], "poolSubatoms", "dustSubatoms"), (self.pool * U, 0), label + " shard")
        same(ints(row, "status", "epoch"), (self.status, self.epoch), label + " policy")
        # During transfer the two original cash balances become settlement
        # resources. Their unchanged historical position bytes are not cash.
        settled = (75 + self.draw - self.refund - self.paid) if self.remaining is not None else self.pool
        adjustment = self.draw - self.refund - self.loss
        same(claims - settled * U + adjustment * U, 0, label + " T-S+X")
        active, fees, reserve = ints(row["ledger"], "activeAtoms", "feeAtoms", "settlementAtoms")
        a0, f0, s0 = ints(initial["ledger"], "activeAtoms", "feeAtoms", "settlementAtoms")
        same((active, fees, reserve), (a0 + change - settled, f0, s0 + settled), label + " allocation")
        # Includes a pre-existing unallocated donation. Never spend it.
        same(balances[0] - active - fees - reserve, 7, label + " surplus")
        if row["journal"] or self.draw:
            same(ints(row["journal"], "drawnTotal", "refundedTotal", "writtenOffUnits"),
                 (self.draw, self.refund, self.loss * U if self.final or self.remaining is None else 0),
                 label + " insurance journal")
        if self.remaining is not None:
            same(ints(row["progress"], "remaining", "signedRemaining", "paidUnits", "writtenOffUnits", "finalized"),
                 (self.remaining, self.receipt*U, self.paid*U, self.loss*U, self.final), label + " frozen receipt")
            same(ints(row, "claims", "resources", "external"),
                 (claims, settled*U, adjustment*U), label + " emitted journal")
        else:
            same(row["progress"], None, label + " unexpected receipt")


def orders(rows):
    book = Book([201, 201, 201, 1500], 1)
    trades = iter([(0, 1, 1000), (1, 0, 990), (2, 1, 980), (1, 2, 970)])
    for row in rows:
        k = row["label"].removeprefix("portfolio individual ")
        if k.startswith("relay "):
            book.fill(*next(trades))
        elif k == "cash collect on release":
            book.transfer(0, -10)
        elif k == "cash partial":
            book.transfer(1, 4)
        elif k in ("cash complete", "cash second complete"):
            book.transfer(1, 6 if k == "cash complete" else 10)
            book.withdraw(1, 10)
        elif k == "cash explicit collection":
            book.transfer(2, -10)
        elif k.startswith("cash reserve"):
            book.orders += 1
        elif k.startswith("cash cancel"):
            book.orders -= 1
        book.check(row, rows[0])
        same(int(row["poolChanges"]), book.pool * U, k + " event pool")
    same((list(trades), book.wallets, book.orders, book.pool, book.fees), ([], [20], 0, 0, 8), "two cycles")


def receipt(rows):
    book = Book([21, 102, 56, 80, 60], 0)
    book.fill(0, 1, 120)
    book.fill(2, 1, 120, 3)
    for row in rows:
        k = row["label"].removeprefix("portfolio individual ")
        if k.startswith("fund twelve"):
            book.topup = 11
        elif k == "receipt transfer":
            book.frozen = {0, 2}
            book.legs[4].fill(4, 101 * U, 0)
            book.draw, book.pool = 12, 64
            book.remaining, book.receipt = 2, -1
        elif k in ("receipt debtor", "receipt creditor"):
            who = 2 if k == "receipt debtor" else 0
            equity = book.cash[who] + book.legs[who].open_pnl(101 * U) / U
            book.loss += max(-equity, 0)
            book.paid += max(equity, 0)
            book.receipt -= equity
            book.remaining -= 1
            book.legs[who], book.cash[who] = Leg(), 0
        elif k == "receipt refund":
            book.final, book.refund, book.pool = True, book.draw - book.loss, 76
        book.check(row, rows[0])
    same((book.final, book.paid, book.refund, book.loss), (True, 1, 10, 2), "receipt close")


def cross(events):
    same(len(events), 2, "cross events")
    same((events[0]["id"], events[0]["step"]), (events[1]["id"], events[1]["step"]), "single collection")
    cash = 60
    for mid, event in zip([10, 11], events):
        paid = min(cash, 50)
        cash -= paid
        same(ints(event, "market", "atoms", "cash", "debt", "credit", "dust"),
             (mid, paid, cash, (50-paid)*U, paid*U, 0), "ordered cross allocation")
