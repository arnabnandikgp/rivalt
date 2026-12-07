"""Run the staged frozen workload. Output one record per offered policy and order."""

import argparse
from functools import lru_cache
import gzip
import json
from pathlib import Path
from workload import Engine, make, admission, final
from policies import exact, convex, exhaustive, net, preview_menu, policy

WIDTHS = (2, 3, 4, 6, 8)
POPS = ("mixed", "ladder", "spline", "scalar", "batch", "sparse")


def run(seed, e, suite, out, matched=False):
    ix = seed if suite == "development" else seed - 1000
    n = (4, 8, 16, 32, 64)[ix % 5] if ix % 3 else 16
    q = (8, 12, 16, 24, 32)[(ix // 3) % 5]
    rows = (1, 4, 8, 16)[ix % 4]
    pop = "mixed" if ix % 2 else POPS[(ix // 2) % 6]
    buy = bool(ix % 2 ^ (ix // 6) % 2)
    drift = ix % 4 != 0
    trader = (-2 if buy else 2, 20000, 120, 33, -21, rows, 50, 0)
    pre = make(e, seed, n, q, rows, buy, False, pop)
    live = make(e, seed, n, q, rows, buy, True, pop) if drift else pre
    fc = 12
    limit = q * 1040 if buy else q * 960
    admitted, cert = admission(e, trader, buy, q, pre + live)
    # The fee cap covers every aggregate in this certificate. An all-in bound is side-monotone.
    assert cert and (max(admitted) + 4999) // 5000 <= fc

    def snap(books):
        return [
            [max(b.raw, default=0), b.raw.get(max(b.raw, default=0), 0)] for b in books
        ]

    sdk = json.loads(e.line(json.dumps(dict(books=snap(pre), buy=buy, q=q)), sdk=True))

    @lru_cache(None)
    def opt(land, ids, k):
        bs = live if land else pre
        return exact([bs[i - 1] for i in ids], q, k, buy, admitted, cert, fc, limit)

    checked = {}

    def audit(w, land=True):
        if w and (land, w[1]) not in checked:
            checked[land, w[1]] = final(
                e, trader, buy, q, live if land else pre, w[1], fc, limit
            )
        return net(buy, w[0]) if w else None

    universe = tuple(range(1, n + 1))
    g4 = opt(True, universe, 4)
    global4 = audit(g4)
    if n <= 8 and q <= 16:
        assert g4 == exhaustive(live, q, 4, buy, admitted, fc, limit)

    @lru_cache(None)
    def menus(ids, k):
        return preview_menu(
            [pre[i - 1] for i in ids], q, k, buy, admitted, cert, fc, limit
        )

    @lru_cache(None)
    def preview_ids(k):
        w = opt(False, universe, k)
        return [i for i, z in w[1]] if w else []

    for width in WIDTHS:
        if width > n:
            continue
        for k in range(1, min(4, width) + 1):
            glob = audit(opt(True, universe, k))
            sdk_ids = tuple(sdk[f"{n}/{width}/{k}"])
            preferred = preview_ids(k)
            # Same signed width. Seed quorum with exact off-chain discovery; fill spare
            # slots deterministically from SDK choices, then registry IDs if necessary.
            extended = tuple(
                sorted(
                    list(dict.fromkeys(preferred + list(sdk_ids) + list(universe)))[
                        :width
                    ]
                )
            )
            for shortlist, ids in [("sdk", sdk_ids), ("discovered", extended)]:
                pbooks = [pre[i - 1] for i in ids]
                lbooks = [live[i - 1] for i in ids]
                signed = opt(True, ids, k)
                snet = audit(signed)
                if width <= 4 and q <= 12:
                    assert signed == exhaustive(lbooks, q, k, buy, admitted, fc, limit)
                fields = dict(
                    seed=seed,
                    suite=suite,
                    N=n,
                    Q=q,
                    rows=rows,
                    pop=pop,
                    buy=buy,
                    drift=drift,
                    width=width,
                    legs=k,
                    shortlist=shortlist,
                    ids=ids,
                    global4=global4,
                    globalK=glob,
                    signed=snet,
                )

                def emit(
                    name, p, w, quotes, mchecks, tchecks, allocs, reason, pre_w=None
                ):
                    val = audit(w)
                    vals = [v for v in (global4, glob, snet, val) if v is not None]
                    assert vals == sorted(vals, reverse=not buy)
                    out.write(
                        json.dumps(
                            dict(
                                **fields,
                                algorithm=name,
                                points=p,
                                got=val,
                                route=w[1] if w else [],
                                quoted=quotes,
                                maker_checks=mchecks,
                                trader_checks=tchecks,
                                allocations=allocs,
                                reasons=reason,
                                preview=audit(pre_w, False),
                            ),
                            separators=(",", ":"),
                        )
                        + "\n"
                    )

                # Exact DP obtains all in-domain point offers, and certifies the trader gross box.
                possible = sum(len(b.domain) for b in lbooks)
                if not matched:
                    emit(
                        "exact",
                        q,
                        signed,
                        possible,
                        sum(len(set(b.domain) & b.raw.keys()) for b in lbooks),
                        len(admitted),
                        None,
                        {},
                        opt(False, ids, k),
                    )
                # A distinct convex marginal optimizer is only certified on fully observed prefix domains.
                if (
                    not matched
                    and buy
                    and width <= 6
                    and all(b.kind in ("ladder", "spline") for b in lbooks)
                ):
                    w = convex(lbooks, q, k, buy)
                    if w and net(buy, w[0]) <= limit:
                        assert w == signed
                        emit(
                            "convex",
                            q,
                            w,
                            possible,
                            sum(len(b.accepted) for b in lbooks),
                            len(admitted),
                            None,
                            {},
                        )
                seeds = menus(ids, k)
                # Main paired width/leg study uses 8 points. Secondary sweep holds width and legs fixed.
                quotas = (4, 8, 16, 32) if (width, k) in [(3, 2), (6, 3)] else (8,)
                if matched:
                    for label, name, budget in [
                        ("rotating", "rotating", 8 if width <= 4 else 12),
                        ("hybrid16", "hybrid", 16),
                    ]:
                        w, m = policy(
                            name,
                            pbooks,
                            lbooks,
                            q,
                            k,
                            8,
                            buy,
                            admitted,
                            fc,
                            limit,
                            seeds,
                            budget,
                        )
                        prev, _ = policy(
                            name,
                            pbooks,
                            pbooks,
                            q,
                            k,
                            8,
                            buy,
                            admitted,
                            fc,
                            limit,
                            seeds,
                            budget,
                        )
                        emit(
                            label,
                            8,
                            w,
                            len(m.quotes),
                            len(m.makers),
                            len(m.traders),
                            len(m.checked),
                            m.reasons,
                            prev,
                        )
                    continue
                for p in quotas:
                    for name in ("uniform", "adaptive", "finance", "sdk", "hybrid"):
                        budget = 32 if (width, k) in [(3, 2), (6, 3)] else 16
                        w, m = policy(
                            name,
                            pbooks,
                            lbooks,
                            q,
                            k,
                            p,
                            buy,
                            admitted,
                            fc,
                            limit,
                            seeds,
                            budget,
                        )
                        preview, _ = policy(
                            name,
                            pbooks,
                            pbooks,
                            q,
                            k,
                            p,
                            buy,
                            admitted,
                            fc,
                            limit,
                            seeds,
                            budget,
                        )
                        emit(
                            name,
                            p,
                            w,
                            len(m.quotes),
                            len(m.makers),
                            len(m.traders),
                            len(m.checked),
                            m.reasons,
                            preview,
                        )
    return len(checked)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("suite", choices=["development", "heldout"])
    parser.add_argument("output", type=Path)
    parser.add_argument("--count", type=int)
    parser.add_argument("--matched", action="store_true")
    args = parser.parse_args()
    total = args.count or (16 if args.suite == "development" else 120)
    engine = Engine()
    try:
        with gzip.open(args.output, "wt", compresslevel=3) as out:
            for ix in range(total):
                a = run(
                    ix + (1000 if args.suite == "heldout" else 0),
                    engine,
                    args.suite,
                    out,
                    args.matched,
                )
                if ix % 10 == 0:
                    print(ix, a, flush=True)
    finally:
        engine.close()
