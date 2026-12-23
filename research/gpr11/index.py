"""Host-only exact pricing of non-identical isolated claims under changing marks.
A closed form per range, never a source of on-chain spending authority.
"""

from bisect import bisect_left
from collections import defaultdict
from dataclasses import dataclass, replace
from fractions import Fraction
from itertools import accumulate
import json
from random import Random
from progress import SIZES


@dataclass(frozen=True)
class Row:
    owner: int | str
    q: int
    basis: int  # signed entry notional less any realized trading claim
    checkpoint: int
    cash: int


def independent(rows, p, f):
    # Integer atoms only. Collect funding before offsetting any remainder.
    resources = loss = 0
    owners = defaultdict(int)
    for r in rows:
        due = r.q * f - r.checkpoint
        paid = min(r.cash, max(due, 0))
        leftover = r.cash - paid
        trading = r.q * p - r.basis
        net = trading - (due - paid)
        cost = min(leftover, max(-net, 0))
        resources += paid + cost
        loss += max(0, -net - cost)
        owners[r.owner] += max(0, net)
    gross = sum(owners.values())
    assert gross == resources + loss
    return gross, loss, resources, owners


# Normalize the quantity sign, then query sum(max(w*x-b,0)), w>0.
class Hinge:
    def __init__(self, pairs):
        data = sorted((Fraction(b, w), w, b) for w, b in pairs)
        self.cuts = [z[0] for z in data]
        self.qty = list(accumulate((z[1] for z in data), initial=0))
        self.base = list(accumulate((z[2] for z in data), initial=0))

    def at(self, x):
        i = bisect_left(self.cuts, x)
        return self.qty[i] * x - self.base[i]


class Band:
    """Prefix over a funding breakpoint. Each Fenwick bucket holds two price hinges."""

    def __init__(self, rows, cap):
        data = sorted(
            (Fraction(r.checkpoint + (r.cash if cap else 0), abs(r.q)), i)
            for i, r in enumerate(rows)
        )
        self.cuts = [k for k, i in data]
        self.nodes = {}
        self.cap = cap
        for end in range(1, len(data) + 1):
            block = [rows[i] for _, i in data[end - (end & -end) : end]]
            self.nodes[end] = (
                Hinge((abs(r.q), r.basis) for r in block),
                Hinge((abs(r.q), r.basis - r.checkpoint - (r.cash if cap else 0)) for r in block),
            )

    def delta(self, p, f):
        j = bisect_left(self.cuts, f)
        subtotal = reads = 0
        while j:
            spot, net = self.nodes[j]
            subtotal += spot.at(p) - net.at(p - f)
            reads += 2
            j -= j & -j
        return (-subtotal if self.cap else subtotal), reads


class Block:
    def __init__(self, rows):
        self.sides = {}
        self.entries = 0
        flat = [r for r in rows if not r.q]
        self.flat = len(flat)
        self.flat_gross = sum(
            max(0, -r.basis + max(r.checkpoint, min(0, r.checkpoint + r.cash))) for r in flat
        )
        self.flat_loss = sum(max(0, r.basis - r.checkpoint - r.cash) for r in flat)
        for sign in (1, -1):
            live = [r for r in rows if r.q * sign > 0]
            h = Hinge((abs(r.q), r.basis - r.checkpoint) for r in live)
            debt = Hinge((abs(r.q), r.checkpoint + r.cash - r.basis) for r in live)
            bands = [Band(live, c) for c in (False, True)]
            self.sides[sign] = (h, debt, bands)
            self.entries += 2 * len(live) + sum(
                len(x.cuts) + len(y.cuts) for b in bands for x, y in b.nodes.values()
            )

    def query(self, p, f):
        gross = loss = reads = 0
        for sign, (h, debt, bands) in self.sides.items():
            gross += h.at(sign * (p - f))
            loss += debt.at(-sign * (p - f))
            reads += 2
            for b in bands:
                delta, k = b.delta(sign * p, sign * f)
                gross += delta
                reads += k
        return gross + self.flat_gross, loss + self.flat_loss, reads


def book(size):
    rng = Random(11000 + size)
    rows = []
    for i in range(0, size, 2):
        q = rng.choice([0, 1, 1, 2, 4, 9])
        a = q * rng.randrange(52, 143) + rng.randrange(-35, 36)
        j = q * rng.randrange(-6, 7) + rng.randrange(-8, 9)
        for side in (1, -1):
            rows.append(
                Row(rng.randrange(size // 2), side * q, side * a, side * j, rng.randrange(0, 93))
            )
    return rows


def measure(size):
    rows = book(size)
    rng = Random(12)
    blocks = {0: Block(rows)}
    # Mutable comparator with bounded reconstruction after a collateral edit.
    width = 128
    mutable = {i: Block(rows[i : i + width]) for i in range(0, size, width)}
    reads = []
    partial = []
    rebuild = 0
    trace = []
    for step in range(64):
        p = 55 + (step * 17) % 81
        f = (step * 7) % 41 - 20
        if step >= 32:
            i = 0 if step % 2 else rng.randrange(size)
            rows[i] = replace(rows[i], cash=rows[i].cash + 1)
            j = i // width * width
            mutable[j] = Block(rows[j : j + width])
            rebuild += mutable[j].entries
        gross, loss, pool, owners = independent(rows, p, f)
        assert sum(r.q for r in rows) == 0
        assert sum(r.basis - r.checkpoint for r in rows) == 0
        if step < 32:
            g, d, k = blocks[0].query(p, f)
            assert (g, d, g - d) == (gross, loss, pool)
            reads.append(k)
        g, d, k = map(sum, zip(*(b.query(p, f) for b in mutable.values())))
        assert (g, d, g - d) == (gross, loss, pool)
        partial.append(k)
        # An owner may have more than one isolated scope. No transfer of debt.
        U = 10**12
        awards = {a: face * pool * U // gross for a, face in owners.items() if face}
        dust = pool * U - sum(awards.values())
        assert 0 <= dust < len(awards)
        cut = sum(owners[a] * U - paid for a, paid in awards.items())
        assert cut - loss * U - dust == 0
        if step % 16 == 0:
            trace.append([p, f, g, d, pool, dust])
    return dict(
        rows=size,
        upper_queries=32,
        mutable_queries=64,
        edits=32,
        owners=len(owners),
        flat=blocks[0].flat,
        entries=blocks[0].entries,
        max_hinges=max(reads),
        block_hinges=max(partial),
        rebuilt_entries=rebuild,
        examples=trace,
    )


def run():
    # Same quantity, basis sum and collateral, different gross face.
    books = []
    for bases in ((90, 110), (100, 100)):
        r = [Row(i, 1, b, 0, 5) for i, b in enumerate(bases)] + [Row(2, -2, -200, 0, 40)]
        g, d, _ = Block(r).query(100, 0)
        assert (g, d) == independent(r, 100, 0)[:2]
        books.append([g, d])
    assert books == [[10, 5], [0, 0]]
    # Exhaust discrete edge cases, including equality at both funding breakpoints.
    checks = 0
    for q in (-2, -1, 0, 1, 2):
        for cash in (0, 1, 4):
            for b in (-3, 0, 4):
                for j in (-2, 0, 3):
                    row = Row(0, q, b, j, cash)
                    block = Block([row])
                    for f in range(-6, 7):
                        for p in (1, 2, 4):
                            gain = q * p - b
                            funding = j - q * f
                            paid = min(cash, max(0, -funding))
                            assert block.query(p, f)[:2] == (
                                max(0, gain + funding + paid),
                                max(0, -gain - funding - cash),
                            )
                            checks += 1
    return dict(counterexample=books, edges=checks, results=[measure(n) for n in SIZES])


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
