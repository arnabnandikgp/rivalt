"""Exact price sensitivities, repeated holds and capital screens. No runtime estimates."""

from collections import Counter, deque
from random import Random
import json
from pathlib import Path
from reconcile import U, M, fixture, Market, apply
from reference import opening
from eager import replay
from screen import prefix
from stress import MARKS, make, evaluate, eager


def key(row):
    a = row.leg
    return (
        a.lots,
        a.lots * a.entry,
        a.trading,
        a.lots * a.checkpoint + a.funding,
        row.cash,
        row.kind,
    )


def state(k, p, f):
    q, b, t, h, c, kind = k
    d = q * f - h
    paid = max(0, min(c, d))
    face = t + q * p - b - d + paid
    gain = max(0, face)
    take = paid + min(c - paid, max(0, -face))
    gap = max(0, d - t - q * p + b - c)
    assert gain - take - gap == t + q * p - b - d
    equity = c + t + q * p - b - d
    peer = 2 * U if kind == 2 else 0
    extra = 100 * U + peer if kind == 2 else 0
    minimum = next(
        (
            j
            for j in range(abs(q) + 1)
            if (abs(q) == j and not extra) or 20 * (c - take) > (abs(q) - j) * p + extra
        ),
        5,
    )
    point = (
        face >= 0,
        gap > 0,
        q * p >= b,
        20 * (equity + peer) > abs(q) * p + extra,
        minimum,
    )
    return (gain, gap, take), point


def pressure(keys, width):
    low = (70000 - width) * M
    high = (70000 + width) * M
    common = Counter(keys)
    slope = [0, 0, 0]
    anchor = [0, 0, 0]
    unstable = set()
    for k, count in common.items():
        a, cls = state(k, low, U)
        b, other = state(k, high, U)
        if cls != other:
            unstable.add(k)
            continue
        for j in range(3):
            assert (b[j] - a[j]) % (high - low) == 0
            anchor[j] += count * a[j]
            slope[j] += count * ((b[j] - a[j]) // (high - low))
    for p in (low, low + (high - low) // 3, 70 * U, high):
        exact = [0] * 3
        adjusted = [a + s * (p - low) for a, s in zip(anchor, slope)]
        for k, count in common.items():
            values, cls = state(k, p, U)
            for j, v in enumerate(values):
                exact[j] += count * v
                if k in unstable:
                    adjusted[j] += count * v
        assert adjusted == exact and exact[0] == exact[1] + exact[2]
    # Retaining stable monetary terms does not determine exposure order for exceptions.
    hot = [j for j, k in enumerate(keys) if k in unstable]
    return dict(
        half_width_milli=width,
        unstable=len(hot),
        pages=len({j // 40 for j in hot}),
        distinct=len(common),
        unstable_keys=len(unstable),
    )


def price_study():
    rows = fixture(10000)
    ks = list(map(key, rows))
    bands = [
        pressure(ks, w)
        for w in (1, 10, 100, 500, 1000, 2000, 5000, 10000, 20000, 30000)
    ]
    # Price reversal around insolvency, zero cash, funding crossings, equality.
    rng = Random(1515)
    stable = 0
    for _ in range(30000):
        q = rng.randrange(-4, 5)
        k = (
            q,
            rng.randrange(-50, 51),
            rng.randrange(-9, 10),
            rng.randrange(-9, 10),
            rng.randrange(20),
            0,
        )
        f = rng.randrange(-3, 4)
        a = rng.randrange(1, 16)
        b = a + rng.randrange(1, 10)
        lo, lower = state(k, a, f)
        hi, h = state(k, b, f)
        if lower != h:
            continue
        stable += 1
        for p in range(a, b + 1):
            now, c = state(k, p, f)
            assert c == lower
            for x, y, z in zip(lo, hi, now):
                assert (z - x) * (b - a) == (y - x) * (p - a)
    return dict(bands=bands, random=30000, stable=stable)


def coverage():
    results = Counter()
    expanded = Counter()
    drawable = Counter()
    exposure = Counter()
    for n in (500, 1500, 5000, 10000):
        for x in (0, 1, n // 100, n // 20, n // 4, n):
            rows = sorted(make(n, x), key=lambda s: s.key)
            for px, rate in MARKS:
                m = Market(px * U, index=rate * U)
                a, b = evaluate(rows, m.price, m.index)
                assert [prefix(rows, m, v) for v in [False, True]] == [a, b]
                results[a] += 1
                expanded[b] += 1
                deficit = 0
                need = [0, 0]
                capacity = [0, 0]
                for s in rows:
                    gain, gap, take, eligible = eager(s, m)
                    deficit += gap
                    side = int(s.q < 0)
                    if gap:
                        need[1 - side] += abs(s.q)
                    elif eligible and s.kind != "maker":
                        capacity[side] += abs(s.q)
                for budget in (0, 7, 1000, 10000, 100000):
                    if 0 < deficit <= budget * U:
                        drawable[budget] += 1
                if deficit > 7 * U:
                    lacking = sum(max(0, a - b) for a, b in zip(need, capacity))
                    exposure["residual"] += 1
                    exposure["no_shortage" if not lacking else "receiver_required"] += 1
                    exposure["lots_short"] += lacking
    assert sum(results.values()) == 144
    return dict(
        trader=results, expanded=expanded, deficits_covered=drawable, exposure=exposure
    )


def backlog(cap, interrupted=False, frozen=False):
    # One arrival every ten turns, shared four-generation ring. A work item is a full
    # page including acknowledgement. A frozen last page cannot be retired.
    waiting = deque()
    active = deque()
    completed = 0
    peak = blocked = peak_lag = 0
    for t in range(1, 801):
        if t <= 311 and t % 10 == 1:
            waiting.append(t)
        if waiting:
            if len(active) == 4:
                blocked += 1
            else:
                active.append([waiting.popleft(), 250])
        budget = 0 if interrupted and (80 <= t < 120 or t % 8 == 0) else cap
        while active and budget:
            when, left = active[0]
            k = min(left - int(frozen), budget)
            if not k:
                break
            budget -= k
            active[0][1] -= k
            if active[0][1] == 0:
                active.popleft()
                completed += 1
                peak_lag = max(peak_lag, t - when + 1)
        peak = max(peak, len(active))
        assert completed + len(active) + len(waiting) == min(32, 1 + (t - 1) // 10)
        if completed == 32:
            break
    return dict(
        service=cap,
        interrupted=interrupted,
        frozen=frozen,
        peak=peak,
        completed=completed,
        blocked_turns=blocked,
        slowest=peak_lag,
        elapsed=t,
        pending=len(active),
        waiting=len(waiting),
    )


def rates():
    # Homogeneous cost units. Classifying both endpoints costs two row evaluations.
    # Register a price change before each kth service turn. Count only uninterrupted activity.
    outcomes = []
    for kind in ("mark", "funding", "crossing"):
        for period in (3, 7, 15, 25, 26, 50):
            for policy in ("restart", "interval", "exceptions"):
                remaining = dict.fromkeys(range(9999, -1, -1))
                spent = 0
                for turn in range(1, 501):
                    if turn % period == 0:
                        if (
                            policy == "restart"
                            or kind == "funding"
                            or (kind == "crossing" and policy != "exceptions")
                        ):
                            remaining = dict.fromkeys(range(9999, -1, -1))
                        elif kind == "crossing":
                            remaining.update(dict.fromkeys(range(799, -1, -1)))
                    for _ in range(
                        min(len(remaining), 400 if policy == "restart" else 200)
                    ):
                        remaining.popitem()
                        spent += 1 if policy == "restart" else 2
                    if not remaining:
                        break
                outcomes.append(
                    [kind, period, policy, None if remaining else turn, spent]
                )
    return outcomes


def stress():
    # Every GPR14 mix, with larger host-only endpoints.
    result = []
    parent = json.loads(
        (Path(__file__).resolve().parents[1] / "gpr14/evidence/native.json").read_text()
    )
    original = {
        (c["n"], c["x"]): c["hashes"] for c in parent["cases"] if c["mode"] == "normal"
    }
    assert len(original) == 29
    for n in (500, 1500, 5000, 10000, 25000, 50000, 100000):
        for x in sorted(
            {0, 1, n // 100, n // 20, n // 4, n // 2, n} if n <= 25000 else {n}
        ):
            hashes, ledger = replay(n, x, "normal")
            if (n, x) in original:
                assert hashes == original[n, x]
            result.append([n, x, hashes[-1], [m["dust"] for m in ledger]])
    return result


def repeat_debtor():
    # One surviving short becomes the debtor in G2. G1 cash cannot be replaced by the old award.
    rows = opening(4, 0)
    for s, c in zip(rows, (12, 100, 150, 20)):
        s.cash = c * U
    one = apply(rows, Market(70 * U), U, 0)
    assert rows[3].leg.lots == -1 and rows[3].locked == rows[3].rights == 21 * U
    old = rows[3].rights
    two = apply(rows, Market(110 * U), U, 0)
    assert (
        rows[3].cash == rows[3].locked == 0
        and rows[3].rights == old
        and two["gap"] == 20 * U
    )
    assert all(s.leg.lots == 0 for s in rows)
    # Fresh external collateral, same returning debtor. No reuse of earlier rights.
    rows[0].cash += 12 * U
    for s, delta in zip(rows[:2], [1, -1]):
        s.leg.fill(delta, 100 * U, 0)
    three = apply(rows, Market(70 * U), U, 0)
    assert three["gap"] == 18 * U and sum(s.cash + s.rights for s in rows) == 294 * U
    return [one["gap"] // U, old // U, two["gap"] // U, three["gap"] // U]


if __name__ == "__main__":
    print(
        json.dumps(
            dict(
                prices=price_study(),
                history=[backlog(c, b) for c in (15, 25, 40) for b in (False, True)]
                + [backlog(40, False, True)],
                rates=rates(),
                returning=repeat_debtor(),
                coverage=coverage(),
                stress=stress(),
            ),
            indent=2,
        )
    )
