"""Isolated risk-page witnesses for signed maximum-leg routing candidates."""

import json
from workload import Engine, HERE, S, make, admission, projection
from policies import policy, preview_menu


def pages(e, ids, states, specs):
    inputs = []
    expected = []
    for i, f, s in zip(ids, states, specs):
        cash, q, b, j, t, funding = f[:6]
        inputs.append(",".join(map(str, [i, s[3], q, b, j, t, funding, cash])))
        if not q:
            expected.append("-")
            continue
        w = b - cash * S - s[3] * S // 100 - t - funding - j
        tick = (w * (1 if q > 0 else -1)) // (abs(q) * 10 * S)
        expected.append(f"{i % 32}:{int(q < 0)}:{tick // 64}")
    got = e.line("D " + " ".join(inputs)).split()
    assert got == expected
    return set(got) - {"-"}


def witness(e, books, trader, buy, q, r):
    bs = {b.id: b for b in books}
    ids = [0] + [i for i, z in r]
    g = sum(bs[i].raw[z] for i, z in r)
    specs = [trader] + [bs[i].spec for i, z in r]
    original = [(s[1], s[0], s[0] * 999 * S, s[0], s[4] * S, 0) for s in specs]
    new = [projection(trader, False, buy, q, g)] + [
        projection(bs[i].spec, True, buy, z, bs[i].raw[z]) for i, z in r
    ]
    return pages(e, ids, original, specs), pages(e, ids, new, specs)


def main():
    e = Engine()
    report = []
    try:
        for seed in range(8100, 8164):
            buy = bool(seed % 2)
            q = 12
            trader = (-2 if buy else 2, 9000, 12, 51, -10, 1, 32, 0)
            pre = make(e, seed, 8, q, 1, buy, False, "mixed")
            live = make(e, seed, 8, q, 1, buy, True, "mixed")
            ok, cert = admission(e, trader, buy, q, pre + live)
            for n, k in [(3, 2), (4, 2), (4, 3), (6, 3), (8, 4)]:
                p = pre[:n]
                b = live[:n]
                lim = 13000 if buy else 11000
                seeds = preview_menu(p, q, k, buy, ok, cert, 4, lim)
                prev, a = policy("hybrid", p, p, q, k, 8, buy, ok, 4, lim, seeds)
                win, m = policy("hybrid", p, b, q, k, 8, buy, ok, 4, lim, seeds)
                prepared = set()
                for row in a.checked.values():
                    if row:
                        old, new = witness(e, p, trader, buy, q, row[1])
                        prepared |= old | new
                old, new = (
                    witness(e, b, trader, buy, q, win[1]) if win else (set(), set())
                )
                report.append(
                    dict(
                        seed=seed,
                        n=n,
                        k=k,
                        preview=prev,
                        landed_plan=win,
                        offered=len(m.checked),
                        preview_prepared=len(prepared),
                        winner_old=len(old),
                        winner_destination=len(new),
                        distinct_required=len(old | new),
                        missing=len((old | new) - prepared),
                    )
                )
    finally:
        e.close()
    (HERE / "results/pages.json").write_text(
        json.dumps(report, separators=(",", ":")) + "\n"
    )


if __name__ == "__main__":
    main()
