"""Fixed-seed service and writer accounting. One unit is one valuation, not CU."""

from collections import deque, Counter
from random import Random
import json
from eager import initial, U
from deferred import terms


def prices(rows, p, f):
    return [
        terms(
            (
                s.leg.lots,
                s.leg.lots * s.leg.entry,
                s.leg.trading,
                s.leg.lots * s.leg.checkpoint + s.leg.funding,
                s.cash,
                s.kind,
            ),
            p,
            f,
        )[:3]
        for s in rows
    ]


def compare(n, x):
    book = initial(n, x, "normal")
    p, f = 70 * U, U

    def key(s):
        a = s.leg
        return (
            a.lots,
            a.lots * a.entry,
            a.trading,
            a.lots * a.checkpoint + a.funding,
            s.cash,
            s.kind,
        )

    counts = Counter(key(s) for s in book)
    # Hypothetical live classes have at least eight identical valuation keys.
    # Any edited member leaves the class, including a return to the original cash.
    common = {k: v for k, v in counts.items() if v >= 8}
    known = {i for i, s in enumerate(book) if key(s) in common}
    removed = 0
    certified = len(known)
    totals = Counter()
    exact = prices(book, p, f)
    rng = Random(1400 + x)
    for tick in range(1, 33):
        edits = [0] if tick % 3 else rng.sample(range(n), 12)
        moved = tick in (7, 18, 24)
        if moved:
            p, f = [(68 * U, -U), (69 * U, U // 2), (70 * U, U)][
                (7, 18, 24).index(tick)
            ]
        for i in edits:
            s = book[i]
            if i in known:
                known.remove(i)
                common[key(s)] -= 1
                removed += 1
            s.cash += U
        pages = {i // 40 for i in edits}
        totals["full"] += n
        totals["page"] += n if moved else sum(min(40, n - 40 * i) for i in pages)
        totals["row"] += n if moved else len(edits)
        totals["writers"] += len(edits)
        full = prices(book, p, f)
        for i in range(n) if moved else edits:
            exact[i] = terms(key(book[i]), p, f)[:3]
        assert exact == full
        # Verify the grouped replacement without assuming any reader can omit an unknown.
        sums = [0, 0, 0]
        for k, count in common.items():
            for j, v in enumerate(terms(k, p, f)[:3]):
                sums[j] += count * v
        for i, vals in enumerate(exact):
            if i not in known:
                for j, v in enumerate(vals):
                    sums[j] += v
        assert sums == [sum(v) for v in zip(*full)] and sums[0] == sums[1] + sums[2]
        totals["maintained"] += len(common) + n - len(known) if moved else len(edits)
    return dict(
        n=n,
        x=x,
        cached=certified,
        evicted=removed,
        initial_classes=len(common),
        work=totals,
    )


def simulate(policy, profile):
    n = 10000
    width = {"restart": n, "page": 40, "row": 1, "writer": 1}[policy]
    # Full restarts are scanned progressively and reset on each subsequent edit.
    q = deque(range(n))
    pending = set(q)
    stats = Counter()
    for turn in range(1, 601):
        if turn <= 500:
            global_revision = profile == "price" and turn % 7 == 0
            if global_revision:
                q = deque(range(n))
                pending = set(q)
            count = {
                "quiet": 0,
                "price": 0,
                "one": 1,
                "scattered": 12,
                "busy": 400,
                "missed": 360,
            }[profile]
            changes = (
                [0]
                if profile == "one"
                else [((turn - 2) * count + j) * 137 % n for j in range(count)]
            )
            stats["writes"] += len(changes)
            if changes and policy == "restart":
                q = deque(range(n))
                pending = set(q)
            elif policy == "writer":
                # This optimistic policy pays synchronous row costs in the writer.
                stats["writer_terms"] += len(changes)
                pending.difference_update(changes)
            else:
                for page in {i // width for i in changes}:
                    for k in range(page * width, (page + 1) * width):
                        if k not in pending:
                            q.append(k)
                            pending.add(k)
            if profile == "missed" and turn % 8 == 0:
                continue
        budget = 400
        while pending and budget:
            k = q.popleft()
            if k in pending:
                pending.remove(k)
                stats["reads"] += 1
                budget -= 1
        if not pending:
            return dict(turn=turn, quiet_tail=max(0, turn - 500), **stats)
    raise AssertionError("failed to drain")


def run():
    policies = ["restart", "page", "row", "writer"]
    result = {
        pattern: {k: simulate(k, pattern) for k in policies}
        for pattern in ("quiet", "one", "scattered", "busy", "missed", "price")
    }
    assert (
        result["one"]["page"]["turn"] < 500 and result["one"]["restart"]["turn"] > 500
    )
    assert all(o["turn"] > 500 for o in result["price"].values())
    return dict(service=result, edits=[compare(10000, x) for x in (0, 5000, 10000)])


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
