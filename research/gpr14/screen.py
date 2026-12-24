"""Host checks outside the deliberately balanced positive bank family."""

from collections import Counter, defaultdict
from random import Random
from itertools import product
import json
from eager import U, Market
from stress import make, MARKS, eager, evaluate


def prefix(rows, m, allow):
    need = [0, 0]
    pages = []
    gross = gap = cash = 0
    for start in range(0, len(rows), 40):
        offered = [0, 0]
        floor = [0, 0]
        weak = False
        for row in rows[start : start + 40]:
            face, d, take, healthy = eager(row, m)
            gross += face
            gap += d
            cash += take
            if not row.q:
                continue
            size = abs(row.q)
            side = int(row.q < 0)
            if d:
                if row.kind == "maker" and not allow:
                    return "maker deficit"
                need[1 - side] += size
                continue
            # Derive survivors by strict integer division instead of scanning all sizes.
            can_keep = max(0, (20 * (row.cash - take) - 1) // m.price)
            min_close = max(0, size - can_keep)
            if healthy and (row.kind != "maker" or allow):
                if min_close:
                    floor[side] = offered[side] + min_close
                offered[side] += size
            elif min_close:
                weak = True
        pages.append((offered, floor, weak))
    assert gross == cash + gap
    if gap == 0:
        return "no deficit"
    if gap <= 7 * U:
        return "covered by allowance"
    blocked = False
    for offered, floor, weak in pages:
        blocked |= weak
        for i in (0, 1):
            amount = min(need[i], offered[i])
            need[i] -= amount
            blocked |= amount < floor[i]
    if any(need):
        return "short capacity"
    if blocked:
        return "weak survivor"
    return "passes economic screen"


def broader():
    results = [Counter(), Counter()]
    cases = 0
    for n in (500, 1500, 5000, 10000):
        for x in (0, 1, n // 100, n // 20, n // 4, n):
            rows = sorted(make(n, x), key=lambda r: r.key)
            for price, index in MARKS:
                m = Market(price * U, index=index * U)
                observed = [prefix(rows, m, policy) for policy in (False, True)]
                assert observed == evaluate(rows, m.price, m.index)
                for j, v in enumerate(observed):
                    results[j][v] += 1
                cases += 1
    return dict(valuations=cases, trader=results[0], expanded=results[1])


def joint():
    # A cross-page owner needs a complete contribution count before release.
    rng = Random(140014)
    stats = Counter()
    for case in range(2000):
        n = rng.randint(81, 200)
        scopes = [
            (rng.randrange(17), rng.randrange(10**9), rng.randrange(1, 5))
            for _ in range(n)
        ]
        faces = defaultdict(int)
        cleared = defaultdict(int)
        totals = Counter(owner for owner, _, _ in scopes)
        parts = []
        for owner, amount, size in scopes:
            clear = amount * rng.randrange(size + 1) // size
            parts.append(clear)
            faces[owner] += amount
            cleared[owner] += clear
        gross = sum(faces.values())
        pool = rng.randrange(gross)

        def payout(v):
            return v * pool // gross

        exact = {a: (payout(v), payout(cleared[a])) for a, v in faces.items()}
        carry = sum(v[0] for v in exact.values()) - sum(payout(v) for a, v, _ in scopes)
        assert 0 <= carry < n
        stats["owner_carries"] += carry
        order = list(range(n))
        rng.shuffle(order)
        # Repeated, out-of-order deliveries with a reserved budget. Current positive
        # entitlements are disjoint from the old reserve and separate negative scopes.
        seen = set()
        running = Counter()
        ready = Counter()
        counts = Counter()
        paid = {}
        reserve = pool
        for i in order[1:] + order:
            if i in seen:
                stats["duplicates"] += 1
                continue
            seen.add(i)
            owner, amt, _ = scopes[i]
            running[owner] += amt
            ready[owner] += parts[i]
            counts[owner] += 1
            if counts[owner] < totals[owner]:
                assert owner not in paid
                continue
            earned = payout(running[owner])
            liquid = payout(ready[owner])
            assert 0 <= liquid <= earned <= reserve
            reserve -= earned
            paid[owner] = (earned, liquid)
        assert exact == paid and 0 <= reserve < len(faces)
        stats["orders"] += 1
        stats["sources"] += n
    return stats


def locks():
    counts = Counter()
    for gross in range(1, 41):
        for face, pool in product(range(1, gross + 1), range(gross)):
            award = face * pool // gross
            for q in range(1, 5):
                for closed in range(q + 1):
                    a = (face * closed // q) * pool // gross
                    b = award * closed // q
                    assert 0 <= a <= award and 0 <= b <= award
                    counts[
                        "equal" if a == b else "face_more" if a > b else "award_more"
                    ] += 1
    return counts


if __name__ == "__main__":
    print(
        json.dumps(dict(coverage=broader(), owner=joint(), partial=locks()), indent=2)
    )
