"""Exact all-in optimization, finite signed recipes and bounded query accounting."""

from itertools import combinations
from heapq import heappush, heappop


def net(buy, g):
    f = (g + 4999) // 5000
    return g + (f if buy else -f)


def tie(route):
    return len(route), tuple(i for i, z in route), tuple(-z for i, z in route)


def rank(buy, g, r):
    return (net(buy, g) * (1 if buy else -1), *tie(r))


def best(options, buy):
    return min(options, key=lambda v: rank(buy, *v), default=None)


def exact(books, q, k, buy, allowed, certified, fee_cap, limit, excluded=frozenset()):
    """Multiple-choice DP. Under a full trader certificate only the best and its
    adjacent gross can participate in a winning sell fee plateau. Otherwise
    retain every attainable gross and defer trader decisions until the final row."""
    dp = {(0, 0): {0: ()}}
    for b in books:
        nxt = dict(dp)
        for (size, n), states in dp.items():
            if n >= k:
                continue
            for z in b.accepted:
                if size + z > q or (b.id, z) in excluded:
                    continue
                key = (size + z, n + 1)
                if key not in nxt:
                    nxt[key] = {}
                elif key in dp and nxt[key] is dp[key]:
                    nxt[key] = dict(nxt[key])
                dest = nxt[key]
                price = b.raw[z]
                for old, r in states.items():
                    g = old + price
                    if certified and dest:
                        extremum = (min if buy else max)(dest)
                        if g > extremum if buy else g < extremum - 1:
                            continue
                    rr = r + ((b.id, z),)
                    if g not in dest or tie(rr) < tie(dest[g]):
                        dest[g] = rr
                    if certified and len(dest) > 1:
                        extremum = (min if buy else max)(dest)
                        for x in list(dest):
                            if x != extremum and (buy or x != extremum - 1):
                                del dest[x]
        dp = nxt
    return best(
        (
            (g, r)
            for n in range(1, k + 1)
            for g, r in dp.get((q, n), {}).items()
            if legal(buy, g, allowed, fee_cap, limit)
        ),
        buy,
    )


def legal(buy, g, allowed, fee_cap, limit):
    return (
        g in allowed
        and (g + 4999) // 5000 <= fee_cap
        and (net(buy, g) <= limit if buy else net(buy, g) >= limit)
    )


def exhaustive(books, q, k, buy, allowed, fee_cap, limit):
    def walk(start, left, r, g):
        if left == 0:
            if legal(buy, g, allowed, fee_cap, limit):
                yield (g, r)
            return
        if len(r) == k:
            return
        for j in range(start, len(books)):
            b = books[j]
            for z in b.accepted:
                if z <= left:
                    yield from walk(j + 1, left - z, r + ((b.id, z),), g + b.raw[z])

    return best(walk(0, q, (), 0), buy)


def convex(books, q, k, buy):
    """Certified buy-only marginal optimizer for prefix-admitted convex books.
    Enumerate active subsets to enforce leg budget; lower ID wins a tied increment."""
    if not buy:
        return None
    for b in books:
        zs = sorted(b.accepted)
        if zs != list(range(1, len(zs) + 1)):
            return None
        diffs = [b.raw[z] - b.raw.get(z - 1, 0) for z in zs]
        if diffs != sorted(diffs):
            return None
    choices = []
    for count in range(1, min(k, len(books)) + 1):
        for group in combinations(books, count):
            if any(1 not in b.accepted for b in group) or count > q:
                continue
            sizes = [1] * count
            heap = []

            def add(i):
                b = group[i]
                z = sizes[i]
                if z + 1 in b.accepted:
                    heappush(heap, (b.raw[z + 1] - b.raw[z], i))

            for i in range(count):
                add(i)
            for _ in range(q - count):
                if not heap:
                    break
                _, i = heappop(heap)
                sizes[i] += 1
                add(i)
            if sum(sizes) == q:
                choices.append(
                    (
                        sum(b.raw[z] for b, z in zip(group, sizes)),
                        tuple((b.id, z) for b, z in zip(group, sizes)),
                    )
                )
    return best(choices, buy)


def compositions(n, k):
    if k == 1:
        if n > 0:
            yield (n,)
        return
    for v in range(1, n - k + 2):
        for tail in compositions(n - v, k - 1):
            yield (v, *tail)


def grid(books, q, k, units=4):
    for n in range(1, min(k, len(books), units) + 1):
        for weights in compositions(units, n):
            zs = [q * v // units for v in weights]
            zs[-1] += q - sum(zs)
            if 0 in zs:
                continue
            for subset in combinations(books, n):
                yield tuple((b.id, z) for b, z in zip(subset, zs))


def neighbors(route, books, q, k, step):
    original = dict(route)
    for a, za in route:
        for b in books:
            if a == b.id:
                continue
            for move in sorted({1, step, za}):
                if move > za:
                    continue
                r = dict(original)
                r[a] -= move
                r[b.id] = r.get(b.id, 0) + move
                rr = tuple(sorted((i, z) for i, z in r.items() if z))
                if len(rr) <= k:
                    yield rr


def informed(books, q, k):
    for b in books:
        for z in sorted({1, q, abs(b.spec[0]), b.domain.start, b.domain.stop - 1}):
            if 0 < z < q and k >= 2:
                for c in books:
                    if c.id != b.id:
                        yield tuple(sorted(((b.id, z), (c.id, q - z))))
    yield from grid(books, q, k)


def preview_menu(books, q, k, buy, allowed, cert, fc, limit):
    # Generate a diverse set by forbidding one previously used point per solve.
    w = exact(books, q, k, buy, allowed, cert, fc, limit)
    if not w:
        return []
    choices = [w]
    for point in w[1]:
        r = exact(books, q, k, buy, allowed, cert, fc, limit, {point})
        if r:
            choices.append(r)
    return list(
        dict.fromkeys(r for g, r in sorted(choices, key=lambda a: rank(buy, *a)))
    )


def declare(routes, ids, q, k, p, budget, base=()):
    """Defines a finite signed set (or a signed deterministic second round).
    Budget truncates generation, never an already declared evaluation."""
    out = list(base)
    seen = set(out)
    points = {i: set() for i in ids}
    for r in out:
        for i, z in r:
            points[i].add(z)
    for r in routes:
        if len(out) >= budget:
            break
        if r in seen:
            continue
        assert (
            0 < len(r) <= k
            and sum(z for i, z in r) == q
            and all(z > 0 and i in ids for i, z in r)
        )
        if any(z not in points[i] and len(points[i]) >= p for i, z in r):
            continue
        seen.add(r)
        out.append(r)
        for i, z in r:
            points[i].add(z)
    return out


class Meter:
    def __init__(self, books, buy, allowed, fc, limit):
        self.bs = {b.id: b for b in books}
        self.buy = buy
        self.allowed = allowed
        self.fc = fc
        self.limit = limit
        self.quotes = set()
        self.makers = set()
        self.traders = set()
        self.checked = {}
        self.reasons = {}

    def check(self, r):
        if r in self.checked:
            return self.checked[r]
        reason = "ok"
        g = 0
        if any(z not in self.bs[i].domain for i, z in r):
            reason = "cap"
        else:
            for i, z in r:
                self.quotes.add((i, z))
                if z not in self.bs[i].raw:
                    reason = "unavailable"
            if reason == "ok":
                for i, z in r:
                    self.makers.add((i, z))
                    if z not in self.bs[i].accepted:
                        reason = "maker"
                    g += self.bs[i].raw[z]
                if reason == "ok":
                    self.traders.add(g)
                    if not legal(self.buy, g, self.allowed, self.fc, self.limit):
                        reason = "trader_or_limit"
        self.reasons[reason] = self.reasons.get(reason, 0) + 1
        self.checked[r] = (g, r) if reason == "ok" else None
        return self.checked[r]

    def run(self, items):
        return best((v for r in items if (v := self.check(r)) is not None), self.buy)


def policy(name, preview, live, q, k, p, buy, allowed, fc, limit, seeds, budget=16):
    meter = Meter(live, buy, allowed, fc, limit)
    ids = [b.id for b in live]
    if name == "rotating":
        # Same pre-signed allocation recipe as the native profiles, with a generic Q.
        # Derive on the SDK from ordered nominee IDs, before observing landing prices.
        rotations = []
        for shift in range(len(ids)):
            for legs in range(k, 0, -1):
                if legs > q:
                    continue
                r = tuple(
                    sorted(
                        (ids[(j + shift) % len(ids)], q // legs + int(j < q % legs))
                        for j in range(legs)
                    )
                )
                rotations.append(r)
        menu = declare(rotations, ids, q, k, p, budget)
        return meter.run(menu), meter
    adaptive = name in ("adaptive", "hybrid")
    if name in ("sdk", "hybrid"):
        from itertools import chain

        recipe = chain(
            seeds,
            *(neighbors(r, preview, q, k, max(1, q // 4)) for r in seeds),
            grid(preview, q, k),
        )
    elif name == "finance":
        recipe = informed(preview, q, k)
    else:
        recipe = grid(preview, q, k)
    menu = declare(recipe, ids, q, k, p, budget // 2 if adaptive else budget)
    w = meter.run(menu)
    if adaptive:
        second = (
            neighbors(w[1], live, q, k, max(1, q // 8)) if w else informed(live, q, k)
        )
        menu = declare(second, ids, q, k, p, budget, menu)
        w = meter.run(menu)
    # Independent linear verification of exact winner within the complete authorized menu.
    offers = []
    for r in menu:
        if all(z in meter.bs[i].accepted for i, z in r):
            g = sum(meter.bs[i].raw[z] for i, z in r)
            if legal(buy, g, allowed, fc, limit):
                offers.append((g, r))
    assert w == best(offers, buy)
    return w, meter
