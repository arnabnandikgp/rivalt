"""Conservative host alternative. Summarize each homogeneous quantity by extrema."""

import json
from collections import defaultdict
from dataclasses import dataclass
from itertools import product, combinations_with_replacement

from books import U, MARKS, SIZES, make, terms, eager, Market, Row


@dataclass
class Summary:
    q: int
    n: int
    a: int
    j: int
    c: int
    max_a: int
    min_a: int
    min_j: int
    max_j: int
    min_jc: int
    max_jc: int
    min_aj: int
    max_aj: int
    min_ajc: int
    max_ajc: int

    @classmethod
    def of(cls, rows):
        q = rows[0].q
        assert all(r.q == q for r in rows)
        a = [r.basis for r in rows]
        j = [r.checkpoint for r in rows]
        c = [r.cash for r in rows]
        jc = [x + y for x, y in zip(j, c)]
        aj = [x - y for x, y in zip(a, j)]
        ajc = [x - y for x, y in zip(a, jc)]
        return cls(
            q,
            len(rows),
            sum(a),
            sum(j),
            sum(c),
            max(a),
            min(a),
            min(j),
            max(j),
            min(jc),
            max(jc),
            min(aj),
            max(aj),
            min(ajc),
            max(ajc),
        )

    def certified(self, p, f):
        price = self.q * p
        index = self.q * f
        net = price - index
        t = self.n * price - self.a
        d = self.n * index - self.j
        # Distress and solvency are determined by y after all available cash.
        # Equality is sufficient for arithmetic, never authorization to liquidate.
        if net <= self.min_ajc:
            return 0, d - t - self.c, self.c
        if net < self.max_ajc:
            return None
        if index <= self.min_j:
            x, lo, hi, value = net, self.min_aj, self.max_aj, t - d
        elif index >= self.max_jc:
            x, lo, hi, value = net, self.min_ajc, self.max_ajc, t - d + self.c
        elif self.max_j <= index <= self.min_jc:
            x, lo, hi, value = price, self.min_a, self.max_a, t
        else:
            return None
        if lo < x < hi:
            return None
        g = value if x >= hi else 0
        return g, 0, g - t + d


def exhaustive():
    accepted = unknown = 0
    for q in (-1, 0, 1):
        choices = [
            Row(0, q, a, j, c) for a, j, c in product((-2, 0, 2), (-1, 0, 1), (0, 1, 3))
        ]
        for pair in combinations_with_replacement(choices, 2):
            group = Summary.of(pair)
            for p, f in product((1, 2, 3), range(-3, 4)):
                result = group.certified(p, f)
                if result is None:
                    unknown += 1
                else:
                    assert result == tuple(
                        map(sum, zip(*(terms(r, p, f) for r in pair)))
                    )
                    accepted += 1
    return dict(accepted=accepted, deferred=unknown)


def evaluate(n, width):
    rows = make(n, n)
    buckets = defaultdict(list)
    for s in rows:
        r = s.term()
        # Key can be reproduced at the writer. All values in internal units.
        bins = (
            ()
            if not width
            else (
                (r.basis - r.checkpoint - r.cash) // (width * U),
                r.checkpoint // (width * U),
            )
        )
        buckets[(s.kind, r.q, *bins)].append(s)
    groups = [(Summary.of([s.term() for s in rs]), rs) for rs in buckets.values()]
    result = []
    for mark, rate in MARKS:
        p, f = mark * U, rate * U
        m = Market(p, index=f)
        exact = single = grouped = 0
        for summary, rs in groups:
            value = summary.certified(p, f)
            if value is None:
                exact += len(rs)
            else:
                assert value == tuple(map(sum, zip(*(eager(s, m)[:3] for s in rs))))
                if len(rs) == 1:
                    single += 1
                else:
                    grouped += len(rs)
        assert n == exact + single + grouped
        result.append([grouped, single, exact])
    return dict(size=n, width=width, buckets=len(groups), by_mark=result)


def run():
    return dict(
        exhaustive=exhaustive(),
        marks=MARKS,
        cases=[evaluate(n, width) for n in SIZES for width in (0, 16, 4)],
    )


if __name__ == "__main__":
    print(json.dumps(run(), indent=2, sort_keys=True))
