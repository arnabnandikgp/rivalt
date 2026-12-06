"""Prepare concrete SDK-discovered allocations for the signed matched ramp fixture."""

import argparse
import json
from workload import Book, Engine, HERE, admission, table
from policies import preview_menu, policy


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--density", action="store_true")
    density = parser.parse_args().density
    configs = (
        [(3, 2, 8), (3, 2, 16)]
        if density
        else [(3, 2, 8), (4, 3, 8), (6, 3, 8), (8, 4, 8)]
    )
    enc = {}
    e = Engine()
    try:
        for n, k, points in configs:
            store = {}
            for buy in (True, False):
                bs = []
                q = 24 if density else 12
                fee_cap = 8 if density else 4
                for i in range(n):
                    spec = (2, 8000, 19, 33, 0, 1, 32, 0)
                    raw = {
                        z: 1000 * z
                        + (1 if buy else -1) * z * (z + (3 if buy else 5)) // 2
                        for z in range(1, q + 1)
                    }
                    valid = table(e, spec, True, buy, q, list(raw.items()))
                    bs.append(Book(i + 1, "spline", spec, raw, valid, range(1, q + 1)))
                t = (-4, 24000, 123, 0, -3, 8, 64, 0)
                allowed, cert = admission(e, t, buy, q, bs)
                limit = q * 1000 + (1000 if buy else -1000)
                seeds = preview_menu(bs, q, k, buy, allowed, cert, fee_cap, limit)
                win, m = policy(
                    "sdk",
                    bs,
                    bs,
                    q,
                    k,
                    points,
                    buy,
                    allowed,
                    fee_cap,
                    limit,
                    seeds,
                    32 if (n, k) in [(3, 2), (6, 3)] else 16,
                )
                assert win and len(m.checked) <= 32
                store["buy" if buy else "sell"] = [
                    [dict(r).get(i + 1, 0) for i in range(n)] for r in m.checked
                ]
            name = f"{n}x{k}-q24-p{points}" if density else f"{n}x{k}-sdk"
            enc[name] = store
    finally:
        e.close()
    if density:
        # Same three owners; nested symmetric lot grids hold quotation and margin
        # conditions fixed while forcing the allowance to bind on the middle lane.
        for points in (8, 16):
            halves = [3, 6, 9] if points == 8 else [3, 6, 9, 1, 2, 4, 5]
            sizes = sorted({12, *halves, *(24 - z for z in halves)})
            vectors = [[24, 0, 0], [0, 24, 0], [0, 0, 24]]
            for z in sizes:
                vectors.extend(([z, 24 - z, 0], [0, z, 24 - z]))
            vectors = vectors[:32]
            assert max(len({v[i] for v in vectors if v[i]}) for i in range(3)) == points
            enc[f"3x2-q24-grid{points}"] = {"buy": vectors, "sell": vectors}
    p = HERE / "results" / ("density-menus.json" if density else "native-menus.json")
    p.write_text(json.dumps(enc, indent=2) + "\n")


if __name__ == "__main__":
    main()
