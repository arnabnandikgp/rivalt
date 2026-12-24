# Independent checks and alternative designs

## Reference and virtual state

[The replay](reconcile.py) uses the [parent eager ledger](../gpr14/eager.py) with P01 average-entry legs. The generator and economic rule are shared with the parent. The SBF code uses signed coefficients, page quotas and deferred application. The eager implementation explicitly realizes funding, walks eligible opposite lots in order, closes at the mark and allocates owner floors immediately.

The comparison covers opening rows, every committed budget and exposure quota digest, all later awards, locks, collections and dust, and the projected financial bytes. The hash domain is the original 40 × 224 record bytes followed by 384 zero bytes, permitting comparison to GPR14 even though GPR15 uses the former padding. The extractor additionally checks page headers. Operational fields in the tail are verified separately where exercised. Signed continuation cases explicitly account for fee charges, the earlier credit and cash transfers after projection. Economic equality does not require identical metadata between schedules.

[Random processing order](layers.py) independently derives group transitions from signed coefficients and ordered eligible prefixes. A fixed seed chooses when to update each group. The test reconstructs current cash, quantities, basis, funding, rights, ownership and locks for all 36,000 row reads over 32 small cuts and two 10,000-row cuts. It repeats reads to check stability. A deliberately inactive group requires retirement service. The deepest reads replay four generations. [Results](evidence/layers.json)

[Core risk comparison](views.py) feeds independently priced portfolios to [the Rust comparator](risk.rs). The unmodified unified core matched 40,000 portfolio evaluations, including 20,000 two-market cases and 8,836 nonflat primary tick calculations. This checks funded admission and exact maintenance at supplied inputs. The second leg is a test input. The cross settlement algorithm was not integrated.

## Bounded proofs

All six [Kani harnesses](proofs.rs) passed with one reachable cover each. The fixed-funding harness calls the bank's actual valuation function. The other harnesses check local algebra or state transitions independently.

| Harness | Domain and result |
|---|---|
| group_quota | Up to 160 eligible lots per page, 16 per group. The difference in remaining prefix quotas equals direct group allocation. |
| disjoint_progress | All ten-bit completion masks and two distinct fresh groups. Setting the bits commutes and detects the final pair. |
| prefix_lifetime | Sixteen-bit epochs with up to four pending. Review can reuse a fifth prefix slot without overwriting outstanding inputs. |
| fixed_funding_affine | Signed eight-bit trading endpoints, interior value and funding, unsigned eight-bit cash. Stable branch labels imply exact affine updates. |
| moving_page_replacement | Signed eight-bit anchors, slopes from −4 through 4 and price steps from −2 through 2. Removing one updated page leaves the correct other-page contribution. |
| ordered_retirement | Sixteen-bit page, service and arrival counts. Oldest-first work preserves total backlog and retires the first cohort when covered. |

An exploratory wider multiplication harness was stopped during solving. Only the stated bounded result is claimed. These proofs do not establish complete instruction correctness, general arithmetic safety or eventual service.

## Financial coverage

The [host study](study.py) reproduced both GPR14 classification policies over four sizes, six mixes and six price/index pairs. It compared the direct evaluator against independent page-prefix screening.

| First result among 144 valuations | Trader-only | Including makers experimentally |
|---|---:|---:|
| No deficit | 28 | 28 |
| Fully covered by seven atoms | 2 | 2 |
| Maker deficit excluded | 94 | 0 |
| Insufficient opposite exposure | 4 | 11 |
| Weak survivor | 3 | 70 |
| Passes the economic screen | 13 | 33 |

Classification order can obscure simultaneous problems. A separate direct count found that 40 of 114 valuations with a residual would lack sufficient eligible trader lots if all distressed positions, including makers, had to close. The other 74 had enough quantity before checking survivor health and authority. Neither number establishes that a willing receiver was available. Hypothetical drawable amounts of 1,000, 10,000 and 100,000 atoms fully cover 21, 57 and 100 of the 116 positive deficits respectively. Those numbers describe funding alone. They give no permission to add capital or close a hedge. [Machine-readable results](evidence/study.json)

The economic replay also recomputed all 29 GPR14 ordinary cases and matched their hashes. It covered seven mixtures each for 500, 1,500, 5,000, 10,000 and 25,000 rows plus fully varied 50,000 and 100,000 endpoints. Those last two were host-only. They test arithmetic and allocation, without the bank directory or transaction limits.

## External design references

[SQLite checkpointing](https://www.sqlite.org/wal.html) illustrates the effect of outstanding readers on retirement. Here the blocking dependency is an unacknowledged generation. [DBSP](https://docs.feldera.com/vldb23.pdf) informed the comparison between incremental updates and complete recomputation. Our narrower test requires exact branch and survivor checks. [Liquity's stability pool](https://www.liquity.org/blog/scaling-liquitys-stability-pool) illustrates deferred individual accounting. A single product does not encode the successive exposure closures and owner-specific floors used here.

The [Solana transaction pipeline](https://solana.com/docs/core/transactions/transaction-pipeline) describes account scheduling and processing. The queue measurements in this cohort come from the local instrumented validator. The [CPMI-IOSCO recovery report](https://www.bis.org/publications/recovery-financial-market-infrastructures-revised-report) provides background on recovery planning. These references supply design context. No external protocol result, regulatory conclusion or public performance claim is inferred.
