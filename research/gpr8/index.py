"""Risk summaries on the GPR7 price-dispersed cutoff fixtures.
Node counts are host operations. No mapping of tree nodes to SVM accounts.
"""

import csv
from collections import Counter, defaultdict
from fractions import Fraction as Q
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "gpr7"))
from bounds import WIDTH, stress, positions  # noqa: E402


def fixtures(n, lanes, spec):
    # Repeat the paired entry perturbation from gpr7/bounds.py. Only
    # qualifying open winners are inputs, not the rest of the review.
    wire, _, summary = stress.book(n * 3, 0, lanes, spec)
    if summary["release"] != "pending":
        return
    name, _, price, index, *_ = spec
    loss = 1 - Q(summary["held"], summary["gross"])
    source = positions(wire)[1:n]
    buckets = defaultdict(list)
    for i, (lane, (q, e, c)) in enumerate(
        zip(list(map(int, wire.split()[9:]))[4::4], source, strict=True)
    ):
        if q * (price - e) > 0:
            buckets[lane, q, e].append(i)
    counter = 0
    perturbed = source.copy()
    for ids in buckets.values():
        for a, b in zip(ids[::2], ids[1::2]):
            counter += 1
            for i, sign in [(a, 1), (b, -1)]:
                q, e, c = source[i]
                perturbed[i] = (q, e + Q(counter * sign, 100000), c)
    for j, values in enumerate([source, perturbed]):
        groups = defaultdict(list)
        for ids in buckets.values():
            assert sum(values[i][0] * values[i][1] for i in ids) == sum(
                source[i][0] * source[i][1] for i in ids
            )
            for i in ids:
                q, e, c = values[i]
                old = e - Q(c, q)
                paid = max(0, q * index)
                face = q * (price - e - index) + paid
                assert face > 0 and c >= paid
                d = Q(face, q)
                exact = Q(q * (price - index) - (c - paid) - (1 - loss) * face, q)
                assert old + loss * d == exact
                groups[i % 2, old // WIDTH, q > 0].append((old, d, i, exact, q, c - paid))
        yield test(name, n, lanes, j, loss, groups)


def test(name, n, lanes, disperse, loss, groups):
    metrics = Counter()
    for (_, origin, long), rows in groups.items():
        sorted_rows = sorted(rows, key=lambda x: (x[0], x[2]))
        eager = defaultdict(Counter)
        for k, d, i, exact, q, c in rows:
            destination = exact // WIDTH
            eager[destination].update(dict(n=1, q=q, w=q * exact, c=c))
            metrics["moved"] += int(destination != origin)
        metrics["winners"] += len(rows)
        # A relation between current K and subsequent K need not preserve rank.
        metrics["inversions"] += sum(a[3] > b[3] for a, b in zip(sorted_rows, sorted_rows[1:]))
        metrics["changed_cell_members"] += len(rows) * int(set(eager) != {origin})
        for policy in ("ordered", "hybrid", "envelope"):
            actual = defaultdict(Counter)

            def visit(chunk):
                metrics[policy + "_nodes"] += 1
                low = chunk[0][0] + loss * min(x[1] for x in chunk)
                high = chunk[-1][0] + loss * max(x[1] for x in chunk)
                assert all(low <= x[3] <= high for x in chunk)
                dest = low // WIDTH
                if dest == high // WIDTH and len(chunk) > 1:
                    # Arithmetic derivable from stored Q, W, face and cash.
                    actual[dest].update(
                        dict(
                            n=len(chunk),
                            q=sum(x[4] for x in chunk),
                            w=sum(x[4] * x[0] for x in chunk)
                            + loss * sum(x[4] * x[1] for x in chunk),
                            c=sum(x[5] for x in chunk),
                        )
                    )
                    return
                if len(chunk) <= (
                    1 if policy == "ordered" else 16 if policy == "hybrid" else len(rows)
                ):
                    metrics[policy + "_reads"] += len(chunk)
                    for k, d, i, _, q, c in chunk:
                        exact = k + loss * d
                        actual[exact // WIDTH].update(dict(n=1, q=q, w=q * exact, c=c))
                    return
                half = len(chunk) // 2
                visit(chunk[:half])
                visit(chunk[half:])

            visit(sorted_rows)
            assert actual == eager
        # Lazy key interval. Until a node is physically moved, every query
        # must include it under the envelope, even outside the original tick.
        lo = sorted_rows[0][0] + loss * min(x[1] for x in rows)
        hi = sorted_rows[-1][0] + loss * max(x[1] for x in rows)
        for x in (lo - 1, lo, (lo + hi) / 2, hi, hi + 1):
            actual = sum(r[3] >= x if long else r[3] <= x for r in rows)
            if x <= lo if long else x >= hi:
                answer = len(rows)
            elif x > hi if long else x < lo:
                answer = 0
            else:
                metrics["lazy_reads"] += len(rows)
                answer = sum(k + loss * d >= x if long else k + loss * d <= x for k, d, *_ in rows)
            assert answer == actual
        # A single point update in a fixed, balanced tree, before rotations.
        for p, leaf in (("ordered", 1), ("hybrid", 16)):
            count = len(rows)
            while count > leaf:
                metrics[p + "_ancestors"] += 1
                count = (count + 1) // 2
    fields = "winners moved changed_cell_members inversions ordered_nodes ordered_reads ordered_ancestors hybrid_nodes hybrid_reads hybrid_ancestors envelope_nodes envelope_reads lazy_reads"
    return dict(
        name=name,
        n=n,
        lanes=lanes,
        dispersed=disperse,
        groups=len(groups),
        **{f: metrics[f] for f in fields.split()},
    )


def run():
    runs = [
        r
        for n, lanes in [(500, 8), (1500, 8), (5000, 16), (10000, 32)]
        for spec in stress.scenarios()[3:8]
        for r in fixtures(n, lanes, spec)
    ]
    loss = Q(1, 4)
    group = [
        (Q(152), Q(88 - e), i, Q(152) + loss * (88 - e), -1, 152 - e)
        for i, e in enumerate([120, 124] * 256)
    ]
    worst = test("alternating", 512, 0, 0, loss, {(0, 7, False): group})
    assert worst["ordered_reads"] == worst["hybrid_reads"] == 512
    runs.append(worst)
    return runs


if __name__ == "__main__":
    series = run()
    with (HERE / "evidence/index.csv").open("w") as f:
        writer = csv.DictWriter(f, fieldnames=series[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(series)
