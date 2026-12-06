"""Compare strict release traces and finite policies on the same 768 L17 orders."""

import gzip
import json
from collections import Counter
from policies import convex, exact, exhaustive, net, policy, preview_menu, best
from workload import Book, HERE


def main():
    records = []
    metrics = {}
    with (
        gzip.open(HERE.parent / "raw/release-l17.jsonl.gz", "rt") as f,
        gzip.open(HERE.parent / "phase3/raw/l17.tsv.gz", "rt") as qualified,
    ):
        for line, rust_row in zip(f, qualified, strict=True):
            r = json.loads(line)
            n, seed, side, q, optimum, *rest = map(int, rust_row.split())
            buy = bool(side)
            assert (n, seed, buy, q) == (r["width"], r["seed"], r["buy"], r["quantity"])
            books = []
            for i, b in enumerate(r["books"], 1):
                domain = range(1, min(q, b["base_cap"]) + 1)
                raw = {
                    z: b["anchor"] * z
                    + (1 if buy else -1) * b["slope"] * z * (z - 1) // 2
                    for z in range(1, q + 1)
                }
                books.append(
                    Book(
                        i,
                        "spline",
                        (0, 100000, 0, 0, 0, 1, b["base_cap"], 0),
                        raw,
                        set(domain),
                        domain,
                    )
                )
            allowed = range(1, 30001)
            limit = 30000 if buy else 1
            reference = exhaustive(books, q, 2, buy, allowed, 8, limit)
            assert reference == exact(books, q, 2, buy, allowed, True, 8, limit)
            witness = r["witness"]
            assert (
                (net(buy, reference[0]) if reference else 0)
                == optimum
                == (witness["all_in"] if witness else 0)
            )
            if reference:
                assert list(rest[:n]) == [
                    dict(reference[1]).get(i, 0) for i in range(1, n + 1)
                ]
            passed = []
            for alloc in r["passed"]:
                route = tuple((i, z) for i, z in enumerate(alloc, 1) if z)
                passed.append((sum(books[i - 1].raw[z] for i, z in route), route))
            release = best(passed, buy) if r["outcome"] == "fill" else None
            seeds = preview_menu(books, q, 2, buy, allowed, True, 8, limit)
            methods = {"release_strict": release, "exact": reference}
            if buy:
                methods["convex_buy"] = convex(books, q, 2, buy)
                assert methods["convex_buy"] == reference
            for name in ("uniform", "adaptive", "finance", "sdk", "hybrid"):
                methods[name], _ = policy(
                    name, books, books, q, 2, 8, buy, allowed, 8, limit, seeds, 32
                )
            row = dict(
                width=n,
                seed=seed,
                buy=buy,
                quantity=q,
                outcome=r["outcome"],
                incumbent=bool(passed),
                all_in={},
            )
            for name, w in methods.items():
                count = metrics.setdefault(name, Counter())
                count["orders"] += 1
                count["feasible"] += int(reference is not None)
                count["selected"] += int(w is not None)
                count["exact_economics"] += int(
                    w is not None and net(buy, w[0]) == optimum
                )
                row["all_in"][name] = net(buy, w[0]) if w else None
            records.append(row)
    assert len(records) == 768 and metrics["release_strict"]["selected"] == 440
    out = dict(metrics=metrics, rows=records)
    (HERE / "results/control.json.gz").write_bytes(
        gzip.compress(json.dumps(out, separators=(",", ":")).encode(), mtime=0)
    )
    print(json.dumps(metrics, indent=2))


if __name__ == "__main__":
    main()
