# Design comparisons

The outside work below suggests engineering patterns. Only the [Rivalt runs](EVIDENCE.md) provide evidence about this journal.

* **Versioned readers.** [PostgreSQL's description of MVCC](https://www.postgresql.org/docs/current/mvcc-intro.html) explains how a transaction sees a coherent snapshot. [SQLite's WAL design](https://www.sqlite.org/wal.html) describes a stable end point for a reader and how older readers constrain checkpoint progress. Here every review needs a common valuation revision, and every reader needs an effective generation. Our four-slot history has an analogous retirement dependency. A market price change must still invalidate old valuations even if the old view is internally coherent.
* **Incremental totals.** [DBSP](https://docs.feldera.com/vldb23.pdf) develops incremental computation over changing collections. Subtracting an obsolete page contribution and adding a new one suffices for additive inputs. The sequence of eligible closures needs a separate ordered walk. A globally changed price or funding input can change the classification of every row.
* **Deferred per-user arithmetic.** [Liquity's stability pool design](https://www.liquity.org/blog/scaling-liquitys-stability-pool) uses common accumulators and depositor snapshots. In this study a single ratio suffices for a generation's proportional budget. Reconstructing an individual also requires its exact face, prior rights, collateral, owner membership, exposure reductions and rounding. A common multiplier alone has no rule for selecting the surviving hedge.

## Which alternative fits these observations?

| Candidate | Benefit | What limits it |
|---|---|---|
| Eager individual preparation as in GPR13 | Low cost to apply a prepared row and cheap final commitment | Late edits invalidated entire plans in signed runs |
| GPR14 with background application | Earlier commitment and cheaper later scans once caught up | The quiet trial still spent more total CU than GPR13 |
| GPR14 with virtual reads | A second recovery can precede the first application | Replay cost and finite history, especially on inactive pages |
| Maintain row values or common classes | Less recomputation in favorable host cases | Every writer must maintain exact dependencies, and wholly varied inputs erased the class advantage |
| Preserve a pending market | No unsupported distribution when capacity, funding or authority is missing | Delay for affected users, making earlier qualified access and unrelated collateral protection important |

A hybrid can favor early background application, retain virtual reads for a bounded backlog and use classes where every condition is demonstrable. Measuring the work of those writers and proving dependency coverage are prerequisites to adopting it.
