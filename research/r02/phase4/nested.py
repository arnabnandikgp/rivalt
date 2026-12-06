"""Frozen nominee ordering to separate width effects from leg-budget effects."""

from fractions import Fraction
import json
from workload import Engine, HERE, make, admission, final
from policies import exact, net
from sweep import POPS, WIDTHS


def main():
    e = Engine()
    rows = []
    try:
        for ix in range(120):
            seed = 1000 + ix
            n = (4, 8, 16, 32, 64)[ix % 5] if ix % 3 else 16
            q = (8, 12, 16, 24, 32)[(ix // 3) % 5]
            count = (1, 4, 8, 16)[ix % 4]
            pop = "mixed" if ix % 2 else POPS[(ix // 2) % 6]
            buy = bool(ix % 2 ^ (ix // 6) % 2)
            p = make(e, seed, n, q, count, buy, False, pop)
            b = make(e, seed, n, q, count, buy, True, pop) if ix % 4 else p
            t = (-2 if buy else 2, 20000, 120, 33, -21, count, 50, 0)
            allowed, cert = admission(e, t, buy, q, p + b)
            lim = q * (1040 if buy else 960)
            w = exact(p, q, 2, buy, allowed, cert, 12, lim)

            def quality(book):
                return min(
                    (
                        Fraction(g, z) * (1 if buy else -1)
                        for z, g in book.raw.items()
                        if z in book.accepted
                    ),
                    default=Fraction(10**9),
                )

            ids = list(
                dict.fromkeys(
                    ([i for i, _ in w[1]] if w else [])
                    + [v.id for v in sorted(p, key=lambda v: (quality(v), v.id))]
                )
            )
            for width in WIDTHS:
                if width > n:
                    continue
                fixed = sorted(ids[:width])
                bs = [b[j - 1] for j in fixed]
                for k in range(1, min(width, 4) + 1):
                    land = exact(bs, q, k, buy, allowed, cert, 12, lim)
                    if land:
                        final(e, t, buy, q, b, land[1], 12, lim)
                    rows.append(
                        [
                            ix,
                            n,
                            q,
                            buy,
                            width,
                            k,
                            fixed,
                            net(buy, land[0]) if land else None,
                        ]
                    )
    finally:
        e.close()
    (HERE / "results/nested.json").write_text(
        json.dumps(rows, separators=(",", ":")) + "\n"
    )


if __name__ == "__main__":
    main()
