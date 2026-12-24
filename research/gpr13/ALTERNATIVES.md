# Alternatives worth retaining

## Exact work with optional acceleration

A useful analogy is [PostgreSQL's visibility map](https://www.postgresql.org/docs/current/storage-vm.html). Its positive information can save work, while an unset bit leaves the underlying condition unknown. A position outside a certified class still belongs to the economic census. The program must be able to price it exactly or keep the affected scope pending. The [valuation comparison](MODELS.md) shows a book in which exact equality grouping saves no first-generation term evaluations.

## Snapshot and commit

[SQLite's description of snapshot isolation](https://www.sqlite.org/isolation.html) illustrates why a stable read can coexist with later writes and why a stale snapshot can fail to become a writer. A snapshot of a recovery book can make keeper work reproducible. It cannot grant permission to reduce an exposure that subsequently closed, consume collateral that moved or ignore new funding. A production snapshot would require compatible write rules, dependency tracking and an atomic live check at commitment. Unlimited restarts do not supply progress.

## Reserve an exact pool, distribute later

[Liquity's Stability Pool derivation](https://www.liquity.org/blog/scaling-liquitys-stability-pool) shows how shared changes and per-user snapshots can move computation out of a common event. The GPR candidate would freeze the eligible profit denominator, reserve all available resources and defer the owner floor. The denominator itself depends on current price, funding, collections and the exact participating scopes. Every owner also has a separate history of locks. The pool analogy does not solve these requirements.

## Comparison for Rivalt

| Option | Reason to keep it | What would eliminate it |
|---|---|---|
| Exact eager staging | Independent baseline with complete observable outputs on a closed registry | Repeated last writers prevent completion without an accepted stable interval |
| Incremental review and deferred owner claims | Removes the dependence of every prepared award on the final denominator | Survivor health, exposure priority or old awards still require a global second pass before commitment |
| Optional aggregation | Can remove many identical valuation operations | Index maintenance and exception repair cost more than saved work on the same market |
| Existing funded and emergency paths | Preserve the current authorized behavior while studying coverage | Replacement needs equally explicit authority, eligibility, execution and recovery evidence |

The external references motivate designs. Only Rivalt's [measured runs](EVIDENCE.md) and [host models](MODELS.md) support the results reported here.
