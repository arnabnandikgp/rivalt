"""Host only. How much does risk reindexing depend on repeated entry prices?
Construct a static summary tree, then measure the nodes inspected at a cutoff.
"""

from collections import defaultdict
from dataclasses import dataclass
from fractions import Fraction as Q
import json

from market import positions, stress

WIDTH = Q(41, 2)


@dataclass(frozen=True)
class Node:
    count: int
    low_key: Q
    high_key: Q
    low_entry: Q
    high_entry: Q
    lots: int
    basis: Q
    cash: int
    children: tuple


def build(rows):
    if len(rows) == 1:
        q, e, c = rows[0]
        key = e - Q(c, q)
        return Node(1, key, key, e, e, q, q * e, c, ())
    half = len(rows) // 2
    a, b = build(rows[:half]), build(rows[half:])
    return Node(
        a.count + b.count,
        min(a.low_key, b.low_key),
        max(a.high_key, b.high_key),
        min(a.low_entry, b.low_entry),
        max(a.high_entry, b.high_entry),
        a.lots + b.lots,
        a.basis + b.basis,
        a.cash + b.cash,
        (a, b),
    )


def inspect(groups, ratio, mark, index, eager, sort):
    seen = leaf = whole = 0
    actual = defaultdict(lambda: [0, 0, 0, 0])

    def visit(node, shard):
        nonlocal seen, leaf, whole
        seen += 1
        q = node.lots
        # Only strictly winning sources that can afford their funding. The
        # marked gain net of a paid funding debit is q*(effective-entry).
        shift = mark - index + Q(max(0, q * index), q)
        low = node.low_key + (1 - ratio) * (shift - node.high_entry)
        high = node.high_key + (1 - ratio) * (shift - node.low_entry)
        if low // WIDTH != high // WIDTH:
            assert node.children
            for child in node.children:
                visit(child, shard)
            return
        leaf += int(not node.children)
        whole += int(bool(node.children))
        out = actual[(shard, low // WIDTH)]
        out[0] += node.count
        out[1] += q
        out[2] += node.basis - node.cash + (1 - ratio) * (q * shift - node.basis)
        out[3] += node.cash - max(0, q * index)

    for (shard, _), rows in groups.items():
        source = sorted(rows, key=lambda r: r[1] - Q(r[2], r[0])) if sort else rows
        visit(build(source), shard)
    assert actual == eager
    return dict(visited=seen, singletons=leaf, aggregates=whole)


def experiment(n, lanes, spec, disperse):
    wire, _, s = stress.book(n * 3, 0, lanes, spec)
    if s["release"] != "pending":
        return None
    _, _, p, index, *_ = spec
    # These are the unaugmented matched BTC controls, including their makers.
    ratio = Q(s["held"], s["gross"])
    small = positions(wire)[1:n]
    deals = [int(x) for x in wire.split()[9:]][4::4]
    assert len(deals) == len(small)
    original = [(q, Q(e), c) for q, e, c in small]
    chosen = original.copy()
    families = defaultdict(list)
    for i, (q, e, _) in enumerate(original):
        if q * (p - e) > 0:
            families[deals[i], q, e].append(i)
    if disperse:
        # One paired perturbation per two fills on the same lane and side.
        # At most 0.05 atom. Preserve summed entry notional by lane and
        # direction on this static book. This is not a fill-path replay.
        j = 0
        for ids in families.values():
            for a, b in zip(ids[::2], ids[1::2]):
                j += 1
                for i, sign in [(a, 1), (b, -1)]:
                    q, e, c = original[i]
                    chosen[i] = q, e + sign * Q(j, 100000), c
    groups = defaultdict(list)
    eager = defaultdict(lambda: [0, 0, 0, 0])
    moved = winners = 0
    unique = set()
    for inds in families.values():
        assert sum(original[i][0] * original[i][1] for i in inds) == sum(
            chosen[i][0] * chosen[i][1] for i in inds
        )
        for i in inds:
            q, e, c = chosen[i]
            assert abs(e - original[i][1]) <= Q(1, 20)
            key = e - Q(c, q)
            shard = i % 2
            groups[shard, key // WIDTH].append((i, chosen[i]))
            unique.add((shard, key // WIDTH, q, e))
            winners += 1
            paid = max(0, q * index)
            assert 20 * (c - paid) > abs(q) * p
            face = q * (p - e - index) + paid
            assert face > 0 and q * (p - e) > 0
            w = q * (p - index) - (c - paid) - ratio * face
            dest = (w / q) // WIDTH
            moved += int(dest != key // WIDTH)
            r = eager[shard, dest]
            r[0] += 1
            r[1] += q
            r[2] += w
            r[3] += c - paid
    groups = {k: [r for i, r in sorted(items)] for k, items in groups.items()}
    return dict(
        n=n,
        makers=lanes,
        name=s["scenario"],
        disperse=disperse,
        groups=len(groups),
        winners=winners,
        moved=moved,
        exact_runs=len(unique),
        unsorted=inspect(groups, ratio, p, index, eager, False),
        ordered=inspect(groups, ratio, p, index, eager, True),
    )


def boundary():
    """Pure tick counterexample. Holding more winners cannot guarantee compression."""
    rows = [(-1, Q(e), 152 - e) for e in (120, 124)] * 256
    groups = {(0, 7): rows}
    eager = {}
    for e in (120, 124):
        cash = 152 - e
        k = 88 + cash + (e - 88) * Q(3, 4)
        eager[0, k // WIDTH] = [256, -256, -256 * k, cash * 256]
    assert len(eager) == 2
    result = inspect(groups, Q(3, 4), 88, 0, eager, True)
    assert result["singletons"] == 512 and result["visited"] == 1023
    return result


def run():
    cases = [
        x
        for n, lanes in [(500, 8), (1500, 8), (5000, 16), (10000, 32)]
        for s in stress.scenarios()
        if s[0] in ("crash", "short_squeeze", "shorts_pay", "longs_pay", "cap_spent")
        for d in (False, True)
        if (x := experiment(n, lanes, s, d)) is not None
    ]

    return dict(cases=cases, boundary=boundary())


if __name__ == "__main__":
    print(json.dumps(run(), indent=2, sort_keys=True))
