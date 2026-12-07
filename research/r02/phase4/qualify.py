"""Independent wide-plan audit, paired market-size experiment and point-budget sensitivity."""

from collections import Counter
import json
import random
from workload import (
    Engine,
    Book,
    make,
    admission,
    projection,
    Refusal,
    final,
    encode,
    HERE,
)
from policies import exact, exhaustive, net, declare, Meter


def financial(e):
    rng = random.Random(4242403)
    counts = Counter()
    for i in range(3200):
        k = i % 4 + 1
        buy = bool(rng.getrandbits(1))
        zs = [rng.randint(1, 6) for _ in range(k)]
        q = sum(zs)
        gs = [z * rng.randint(955, 1045) for z in zs]
        g = sum(gs)
        f = (g + 4999) // 5000

        def spec(maker, num):
            rich = i % 5 == 0
            return (
                rng.randint(-9, 9),
                rng.choice([100, 350, 1500, 9000]) if not rich else 9000,
                rng.randrange(90),
                rng.randrange(100),
                rng.randrange(-40, 40),
                1 if maker else rng.choice([1, 4, 8, 16]),
                rng.randint(2, 32) if not rich else 32,
                int(i % 7 == num and not rich),
            )

        trader = spec(False, 0)
        ms = [spec(True, j + 1) for j in range(k)]
        fee_cap = f - int(i % 19 == 0)
        limit = net(buy, g) + ((-1 if buy else 1) if i % 23 == 0 else 0)
        args = [
            f"{j + 1}:{z}:{p}/{encode(s)}"
            for j, (z, p, s) in enumerate(zip(zs, gs, ms))
        ]
        result = e.line(
            f"W {int(buy)} {q} {encode(trader)} {fee_cap} {limit} " + " ".join(args)
        )
        try:
            if f > fee_cap or (net(buy, g) > limit if buy else net(buy, g) < limit):
                raise Refusal("Minimum")
            sides = [projection(trader, False, buy, q, g)]
            for s, z, p in zip(ms, zs, gs):
                sides.append(projection(s, True, buy, z, p))
            assert [tuple(map(int, w.split(","))) for w in result.split()] == sides
            # Independently calculate conservation at the common funding index; other rows and
            # fractional allocations are unchanged. No pool is credited with unfunded claims.
            specs = [trader, *ms]
            delta_q = sum(post[1] - s[0] for s, post in zip(specs, sides))
            cash = sum(post[0] - s[1] for s, post in zip(specs, sides))
            claims = sum(
                post[10] - post[6] - (post[0] - s[1]) * 10**12
                for s, post in zip(specs, sides)
            )
            assert (delta_q, cash, claims) == (0, -f, 0)
            counts[f"accepted_{k}"] += 1
        except Refusal as exc:
            assert result == "ERR " + str(exc), (result, str(exc))
            counts[f"refused_{k}"] += 1
    return dict(counts)


def certify_arbitrary():
    rng = random.Random(924)
    a = Counter()
    for case in range(1200):
        q = rng.randint(3, 12)
        buy = bool(case % 2)
        books = []
        for i in range(rng.randint(2, 6)):
            s = (0, 5000, 0, 0, 0, 1, q, 0)
            points = {
                z: z * (500 + rng.randint(-5, 5))
                for z in range(1, q + 1)
                if rng.random() < 0.7
            }
            books.append(
                Book(
                    i + 1,
                    "batch",
                    s,
                    points,
                    {z for z in points if rng.random() < 0.8},
                    range(1, q + 1),
                )
            )
        domain = range(q * 495, q * 505 + 1)
        allowed = (
            {g for g in domain if rng.randrange(3) != 0} if case % 3 else set(domain)
        )
        k = rng.randint(1, min(4, len(books)))
        fc = (q * 505 + 4999) // 5000 if case % 3 == 0 else rng.choice([1, 2])
        lim = q * 505 + 4 if buy else q * 495 - 4
        ref = exhaustive(books, q, k, buy, allowed, fc, lim)
        assert ref == exact(books, q, k, buy, allowed, case % 3 == 0, fc, lim)
        a["certified" if case % 3 == 0 else "all_gross_states"] += 1
        a["feasible"] += int(ref is not None)
    return dict(a)


def matched_universe(e):
    out = []
    for i in range(32):
        seed = 7000 + i
        buy = bool(i % 2)
        q = 16
        trader = (0, 20000, 100, 25, 0, 8, 32, 0)
        pre = make(e, seed, 64, q, 8, buy, False, "mixed")
        land = make(e, seed, 64, q, 8, buy, True, "mixed")
        admitted, cert = admission(e, trader, buy, q, pre + land)
        raw = [
            [max(b.raw, default=0), b.raw.get(max(b.raw, default=0), 0)] for b in pre
        ]
        sdk = json.loads(e.line(json.dumps(dict(books=raw, q=q, buy=buy)), sdk=True))
        for n in (4, 8, 16, 32, 64):
            ids = sdk[f"{n}/3/2"]
            for name, bs in [("all", land[:n]), ("sdk", [land[j - 1] for j in ids])]:
                w = exact(bs, q, 2, buy, admitted, cert, 12, 32000 if buy else 1)
                if w:
                    final(e, trader, buy, q, land, w[1], 12, 32000 if buy else 1)
                out.append(
                    dict(
                        seed=seed,
                        buy=buy,
                        N=n,
                        scope=name,
                        net=net(buy, w[0]) if w else None,
                    )
                )
    return out


def point_sensitivity():
    # A block discount or a publishable exact lot can fall anywhere. 32-lot orders,
    # two makers; evenly spaced points, both end singles, and no extrapolated quotes.
    out = []
    for seed in range(1, 32):
        q = 32
        spec = (0, 20000, 0, 0, 0, 1, 32, 0)
        bs = []
        for i, hit in enumerate([seed, q - seed]):
            p = {z: z * 1000 - (160 if z == hit else 0) for z in range(1, q + 1)}
            bs.append(Book(i + 1, "batch", spec, p, set(p), range(1, 33)))
        allowed = set(range(31000, 33000))
        ref = exact(bs, q, 2, True, allowed, True, 10, 33000)
        for cap in (4, 8, 16, 32):
            grid = {round(j * 32 / cap) for j in range(cap + 1)}
            vectors = [
                tuple((i, z) for i, z in [(1, k), (2, q - k)] if z)
                for k in sorted(grid)
            ]
            menu = declare(vectors, [1, 2], q, 2, cap, 33)
            m = Meter(bs, True, allowed, 10, 33000)
            w = m.run(menu)
            out.append(
                dict(
                    seed=seed,
                    points=cap,
                    quoted=len(m.quotes),
                    regret_atoms=w[0] - ref[0],
                )
            )
    return out


if __name__ == "__main__":
    e = Engine()
    try:
        results = dict(
            financial=financial(e),
            search=certify_arbitrary(),
            universe=matched_universe(e),
            points=point_sensitivity(),
        )
        (HERE / "results/independent.json").write_text(
            json.dumps(results, indent=2) + "\n"
        )
        print(results["financial"], results["search"])
    finally:
        e.close()
