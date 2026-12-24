"""Balanced host books. Valuation, eligibility and settlement are distinct steps."""

from collections import Counter
from dataclasses import dataclass
from pathlib import Path
from random import Random
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / "tests/reference"))
sys.path.insert(0, str(HERE.parent / "gpr11"))
from ledger import Leg, Market
from index import Row, Block

U = 10**12
SIZES = (500, 1500, 5000, 10000)
MARKS = ((55, 0), (88, 0), (101, -2), (112, 3), (65, -5), (150, 4))


@dataclass(frozen=True)
class Scope:
    key: int
    owner: int
    q: int
    entry: int
    cp: int
    trade: int
    funding: int
    cash: int
    prior: int
    kind: str

    def term(self):
        return Row(
            self.owner,
            self.q,
            self.q * self.entry - self.trade,
            self.q * self.cp + self.funding,
            self.cash,
        )


def make(size, outside):
    # Only an exact canonical payoff may use a multiplier. An odd exception
    # has its own cash. Perturb the rest as balanced two-sided trades.
    rng = Random(8100 + size + outside)
    out = []
    for i in range(0, size, 2):
        varied = i + 1 < outside
        q, price, cp, trade, funding = 1, 88 * U, 0, 0, 0
        if varied:
            q = 0 if i % 14 == 0 else rng.randrange(1, 6)
            price = rng.randrange(65, 138) * U + rng.randrange(U) if q else 0
            cp = rng.randint(-4, 4) * U if q else 0
            trade = rng.randint(-8 * U, 8 * U)
            funding = rng.randint(-3 * U, 3 * U)
        for j, sign in enumerate((1, -1)):
            k = i + j
            varied_row = k < outside
            cash = (
                (0 if k % 11 == 0 else rng.randrange(1, 80) * U + rng.randrange(U))
                if varied_row
                else 23 * U
            )
            kind = ("maker" if varied_row and k % 9 == 0 else "trader") if q else "flat"
            owner = k - 2 if varied_row and k >= 2 and k % 5 == 2 else k
            old = rng.randint(1, 4 * U) if varied_row and k % 4 == 0 else 0
            out.append(
                Scope(
                    k,
                    owner,
                    sign * q,
                    price,
                    cp,
                    sign * trade,
                    sign * funding,
                    cash,
                    old,
                    kind,
                )
            )
    rng.shuffle(out)
    return out


def plain(r):
    return (
        r.owner == r.key
        and r.kind == "trader"
        and abs(r.q) == 1
        and (r.entry, r.cp, r.trade, r.funding, r.cash, r.prior)
        == (88 * U, 0, 0, 0, 23 * U, 0)
    )


def eager(s, market):
    # Independent P01 reference in internal units. Prior rights have their own reserve.
    leg = Leg(s.q, s.entry, s.cp, s.trade + s.prior, s.funding)
    leg.realize_funding(market.index)
    pay = min(s.cash, max(0, -leg.funding))
    leg.funding += pay
    value = leg.claim(market) - s.prior
    paid = pay + min(s.cash - pay, max(-value, 0))
    deficit = max(0, pay - s.cash - value)
    healthy = 20 * (s.cash + value - pay) > abs(s.q) * market.price
    return max(0, value), deficit, paid, healthy and leg.open_pnl(market.price) >= 0


def terms(r, p, f):
    # Three affine funding bands, independent of ledger mutations.
    t = r.q * p - r.basis
    d = r.q * f - r.checkpoint
    y = t - d if d <= 0 else t if d <= r.cash else t - d + r.cash
    gain = max(0, y)
    gap = max(0, d - t - r.cash)
    return gain, gap, gain - gap - t + d


def assignment(rows, faces, gross, budget):
    # Compare cumulative floors in reverse arrival order with eager owner floors.
    earnings, pending, assigned = Counter(), Counter(), Counter()
    for s in rows:
        earnings[s.owner] += faces[s.key]
    target = {k: v * budget // gross for k, v in earnings.items()}
    seen = set()
    for s in [*reversed(rows), rows[-1]]:
        if s.key in seen:
            continue
        seen.add(s.key)
        a = s.owner
        old = pending[a]
        pending[a] += faces[s.key]
        assigned[a] += pending[a] * budget // gross - old * budget // gross
    assert dict(assigned) == target
    dust = budget - sum(assigned.values())
    assert 0 <= dust < sum(v > 0 for v in earnings.values())
    # Separate owner rounding from availability. No allocation between
    # differently locked sources is authorized by this comparison.
    return dust, sum(target.values()) - sum(v * budget // gross for v in faces.values())


def exercise(size, outside):
    rows = make(size, outside)
    assert sum(s.q for s in rows) == 0
    cached = Counter((s.q, s.entry) for s in rows if plain(s))
    tail = [s.term() for s in rows if not plain(s)]
    assert len(tail) == outside
    blocks = [Block(tail[i : i + 128]) for i in range(0, len(tail), 128)]
    prior = sum(s.prior for s in rows)
    vault = sum(s.cash for s in rows) + prior
    stats = Counter()
    for mark, rate in MARKS:
        p, f = mark * U, rate * U
        m = Market(p, index=f)
        faces = {}
        g = d = collected = 0
        need, available = Counter(), Counter()
        for s in rows:
            gain, gap, paid, eligible = eager(s, m)
            assert (gain, gap, paid) == terms(s.term(), p, f)
            assert 0 <= paid <= s.cash
            faces[s.key] = gain
            g += gain
            d += gap
            collected += paid
            if s.q:
                side = 1 if s.q > 0 else -1
                if gap:
                    need[side] += abs(s.q)
                elif eligible:
                    available[side] += abs(s.q)
            elif gap:
                stats["flat_deficits"] += 1
        assert g == d + collected
        # Range index and constant members valued at the same fresh inputs.
        group_g = group_d = reads = 0
        for (q, entry), count in cached.items():
            gg, dd, _ = terms(Row(None, q, q * entry, 0, 23 * U), p, f)
            group_g += count * gg
            group_d += count * dd
        for block in blocks:
            gg, dd, ops = block.query(p, f)
            group_g += gg
            group_d += dd
            reads += ops
        assert (group_g, group_d) == (g, d)
        stats["max_prefix_evaluations"] = max(stats["max_prefix_evaluations"], reads)
        if d == 0:
            stats["no_deficit"] += 1
        elif any(need[k] > available[-k] for k in need):
            stats["insufficient_opposing_lots"] += 1
        else:
            stats["passes_quantity_only"] += 1
        if g:
            dust, difference = assignment(rows, faces, g, collected)
            stats["owner_rounding_units"] += difference
            stats["dust_units"] += dust
            # Accounting counterfactual only. Quantity is a necessary check.
            reserve = prior + collected - dust
            assert vault - collected - prior + reserve + dust == vault
            writeoff, reduction = -d, g - (reserve - prior)
            assert writeoff + reduction - dust == 0
            assert reserve >= prior
    assert stats["no_deficit"] + stats["passes_quantity_only"] + stats[
        "insufficient_opposing_lots"
    ] == len(MARKS)
    return dict(
        size=size,
        outside=outside,
        groups=len(cached),
        kinds=dict(Counter(s.kind for s in rows)),
        entries=sum(b.entries for b in blocks),
        **stats,
    )


def collision():
    # Both sets share one long tick and the same (count,q,cash,w).
    def values(entries):
        ks = [e - 11 for e in entries]
        assert all(k * 2 // 41 == 4 for k in ks)
        return (
            len(ks),
            sum(ks),
            sum(max(95 - e, 0) for e in entries),
            sum(max(e - 95 - 11, 0) for e in entries),
        )

    a, b = values([94, 108]), values([101, 101])
    assert a[:2] == b[:2] and a[2:] == (1, 2) and b[2:] == (0, 0)
    return [a, b]


def run():
    return dict(
        collision=collision(),
        marks=MARKS,
        cases=[
            exercise(n, k) for n in SIZES for k in (0, 1, n // 100, n // 20, n // 4, n)
        ],
    )


if __name__ == "__main__":
    import json

    print(json.dumps(run(), sort_keys=True, indent=2))
