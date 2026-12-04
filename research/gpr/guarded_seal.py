"""Host candidate for a single all-flat cutoff. Amounts are smallest internal units.

One writer revision protects the financial projection. The unrestricted traversal in audit()
is the independent checker. The candidate seal itself never walks positions or owners.
"""

from dataclasses import dataclass, field
from fractions import Fraction
from itertools import permutations
import json


class Refusal(ValueError):
    pass


def require(ok):
    if not ok:
        raise Refusal("incomplete, changed or ineligible cutoff")


@dataclass
class Source:
    owner: str
    face: int
    cash: int = 0
    generation: int = 1


@dataclass
class Pass:
    revision: int
    extent: int
    pool: int
    gross: int = 0
    debt: int = 0
    next_face: int = 0
    next_owner: int = 0
    assigned: int = 0
    remainder: int = 0
    owner_faces: dict = field(default_factory=dict)


class FlatTrial:
    def __init__(self, rows, debtor, pool):
        self.rows = rows
        self.debtor = debtor
        self.pool = pool
        self.vault = pool + sum(s.cash for s in rows)
        self.revision = 1
        self.extent = len(rows)
        self.generation = 1
        self.reserve = self.dust = self.writeoff = self.impairment = 0
        self.owner_cash = {}
        self.paid = set()
        self.sealed = None
        self.runs = {}
        self.audit()

    def live_face(self, i):
        row = self.rows[i]
        return row.face if row.generation == self.generation else 0

    def start(self):
        require(self.sealed is None)
        scan = Pass(self.revision, self.extent, self.pool)
        self.runs[id(scan)] = scan
        return scan

    def current(self, p):
        require(self.runs.get(id(p)) is p)
        require(
            self.sealed is None
            and (p.revision, p.extent, p.pool)
            == (self.revision, self.extent, self.pool)
        )

    def visit(self, p, i, owners=False):
        self.current(p)
        require(0 <= i < self.extent)
        row = self.rows[i]
        face = self.live_face(i)
        if not owners:
            require(i == p.next_face)
            require(face >= 0 or (i == self.debtor and row.cash == 0))
            p.gross += max(0, face)
            p.debt += max(0, -face)
            p.next_face += 1
            return
        require(p.next_face == self.extent and i == p.next_owner and p.gross > 0)
        before = p.owner_faces.get(row.owner, 0)
        after = before + max(0, face)
        old, r_old = divmod(before * p.pool, p.gross)
        new, r_new = divmod(after * p.pool, p.gross)
        p.assigned += new - old
        p.remainder += r_new - r_old
        p.owner_faces[row.owner] = after
        p.next_owner += 1

    def seal(self, p):
        self.current(p)
        require(p.next_face == p.next_owner == self.extent and p.gross > 0)
        # Directly recheck the named, verified debtor and its funded resources.
        require(
            self.live_face(self.debtor) == -p.debt
            and p.debt > 0
            and self.rows[self.debtor].cash == 0
            and p.debt + self.pool == p.gross
        )
        dust, rem = divmod(p.remainder, p.gross)
        require(rem == 0 and p.assigned + dust == self.pool)
        # Generation switch makes the fully visited old faces ineffective. Records
        # retain their bytes until touched. The stale face cannot fund a live payout.
        self.generation += 1
        self.reserve = p.assigned
        self.dust = dust
        self.writeoff = p.debt
        self.impairment = p.gross * (1 - Fraction(p.pool, p.gross))
        self.pool = 0
        self.sealed = p

    def move_cash(self, signer, i, amount):
        """Positive amount moves funded cash from this source to the same owner's root."""
        row = self.rows[i]
        root = self.owner_cash.get(row.owner, 0)
        require(signer == row.owner)
        require(row.cash >= amount and root + amount >= 0)
        if amount and self.live_face(i) < 0:
            require(amount < 0)  # a debtor can receive new funded backing
            self.revision += 1
        row.cash -= amount
        self.owner_cash[row.owner] = root + amount

    def collect(self, i):
        require(self.sealed is None)
        row = self.rows[i]
        debit = min(row.cash, -self.live_face(i))
        require(debit > 0)
        row.face += debit
        row.cash -= debit
        self.pool += debit
        self.revision += 1

    def normalize(self, i):
        row = self.rows[i]
        if row.generation != self.generation:
            row.face = 0
            row.generation = self.generation

    def redeem(self, owner, signer):
        p = self.sealed
        require(p and owner == signer and owner not in self.paid)
        face = p.owner_faces.get(owner, 0)
        require(face > 0)
        award = face * p.pool // p.gross
        require(award <= self.reserve)
        self.paid.add(owner)
        self.reserve -= award
        self.owner_cash[owner] = self.owner_cash.get(owner, 0) + award

    def audit(self):
        assert (
            all(row.cash >= 0 for row in self.rows)
            and min(self.pool, self.dust, self.reserve) >= 0
        )
        assert self.vault == self.pool + self.reserve + self.dust + sum(
            row.cash for row in self.rows
        ) + sum(self.owner_cash.values())
        live = sum(self.live_face(i) for i in range(self.extent))
        historical = 0
        if self.sealed:
            p = self.sealed
            historical = sum(
                int(Fraction(face * p.pool, p.gross))
                for owner, face in p.owner_faces.items()
                if owner not in self.paid
            )
            assert historical == self.reserve
        assert (
            live
            + historical
            - self.pool
            - self.reserve
            + self.impairment
            - self.writeoff
            == 0
        )
        # This candidate admits only previously flattened positions. Active and receipt
        # adapters must establish an independent exposure certificate before use.


def rejected(fn, *args):
    try:
        fn(*args)
    except Refusal:
        return
    raise AssertionError("invalid transition accepted")


def both_passes(b):
    p = b.start()
    for phase in (False, True):
        for i in range(b.extent):
            b.visit(p, i, phase)
    return p


def run():
    # Alice alone can move funded cash from her second isolated source through her root.
    def original_book():
        return FlatTrial(
            [
                Source("alice", -2),
                Source("alice", 2, 1),
                Source("bob", 2),
                Source("idle", 0, 1),
            ],
            0,
            2,
        )

    checks = 0
    for after in range(9):
        for cure in (False, True):
            b = original_book()
            p = b.start()
            rejected(b.visit, Pass(b.revision, b.extent, b.pool), 0)
            calls = [(i, phase) for phase in (False, True) for i in range(4)]
            for i, phase in calls[:after]:
                b.visit(p, i, phase)
            before_digest = (p.revision, p.pool)
            rejected(b.move_cash, "bob", 1, 1)
            b.move_cash("alice", 1, 1)
            b.audit()
            if cure:
                b.move_cash("alice", 0, -1)
                b.audit()
                assert before_digest[0] != b.revision and before_digest[1] == b.pool
                rejected(b.seal, p)
                # Even a fresh scan must refuse the unexhausted debtor.
                rejected(b.visit, b.start(), 0)
                b.collect(0)
                b.audit()
                p = both_passes(b)
            else:
                for i, phase in calls[after:]:
                    b.visit(p, i, phase)
            competing = both_passes(b)
            b.seal(p)
            b.audit()
            rejected(b.seal, competing)
            assert b.rows[1].face == 2 and b.live_face(1) == 0
            rejected(b.seal, p)
            expected_pool = 3 if cure else 2
            assert b.writeoff == (1 if cure else 2)
            assert (b.reserve, b.dust) == (2, expected_pool - 2)
            rejected(b.redeem, "bob", "alice")
            for i in (3, 1, 0, 2, 2):
                b.normalize(i)
                b.audit()
            for who in ("alice", "bob"):
                b.redeem(who, who)
                b.audit()
                rejected(b.redeem, who, who)
            checks += 1
    # Independent exact eager results for split owners, zero backing, arbitrary
    # canonical source order, deferred source cleanup and redemption order.
    permutations_checked = 0
    for reserve in range(5):
        original = [("a", 1), ("a", 1), ("b", 3)]
        for order in set(permutations(original)):
            for claim_order in permutations(("a", "b")):
                rows = [Source(owner, face) for owner, face in order] + [
                    Source("debtor", reserve - 5)
                ]
                b = FlatTrial(rows, 3, reserve)
                p = both_passes(b)
                b.seal(p)
                b.audit()
                for who in claim_order:
                    b.redeem(who, who)
                    b.audit()
                expected = {
                    name: int(
                        Fraction(
                            sum(f for owner, f in original if owner == name) * reserve,
                            5,
                        )
                    )
                    for name in ("a", "b")
                }
                assert (
                    b.owner_cash == expected
                    and b.dust + sum(expected.values()) == reserve
                )
                permutations_checked += 1
    return {
        "mutation_interleavings": checks,
        "exact_eager_comparisons": permutations_checked,
        "old_face_effective_after_seal": 0,
        "economic_top_up_invalidates_even_when_pool_unchanged": True,
        "neutral_cash_withdrawal_invalidates": False,
        "scope": "Host only. External recovery funding, multiple outstanding generations, open exposure, cross portfolios and receipts require their own writer contracts.",
    }


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
