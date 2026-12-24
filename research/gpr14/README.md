# GPR14 · Can financial recovery commit before calculating each award?

**Yes in a bounded ledger.** On a local Solana validator, 25,000 synthetic positions crossed two recovery generations before the first owner award was materialized. The bank committed exact resources and which exposure would close. The resulting lots, balances, awards and locks matched a separate ledger that calculated everything immediately.

This changes which work has to finish before a market decision. It also creates a new cost. Reading an unnormalized position requires replaying its outstanding generations.

| 10,000 fully varied rows | GPR13 rerun | GPR14 | Change |
|---|---:|---:|---:|
| First market snapshot through first commit, quiet | 55,119,295 CU | 19,857,328 CU | −64.0% |
| Same interval with competing edits and four late writes | 260,895,361 CU | 78,069,979 CU | −70.1% |
| Whole quiet trial, including both generations | 123,007,869 CU | 172,121,385 CU | +39.9% |
| Whole trial under activity | 328,783,935 CU | 230,334,036 CU | −29.9% |

The measurements include control transactions. [Evidence](EVIDENCE.md) defines the intervals. Both programs are research journals. The GPR14 quiet trial intentionally leaves G1 outstanding through G2. Normalizing G1 first lowered the total to 145,577,055 CU.

## What is new

* The bank eliminated GPR13's second pass to prepare individual awards. One transaction could cancel the last test reservation, review its page and commit the generation.
* A fifth generation correctly waited for the oldest of four pending generations to clear. This is an explicit progress dependency.
* A separate build linked Rivalt's actual unified financial-core route planner. It normalized one page and executed a signed test fill while twelve other pages remained outstanding. This is a limited integration result.
* The wider 144-valuation economic screen still passed just 13 trader-only cases. Earlier commitments cannot supply missing capital, eligible exposure or authority.

**Recommendation** — keep GPR as a candidate financial recovery architecture. Use optional grouping to reduce work where it is justified. Keep release recovery and ADL unchanged. The principal next question is how to bound work on the ordinary path while maintaining complete coverage.

## Reading guide

[Decision](DECISION.md) · [Signed evidence](EVIDENCE.md) · [Independent checks](MODELS.md)

[Architecture](ARCHITECTURE.md) · [Financial specification](FINANCIAL-SPEC.md) · [Commitment](COMMITMENT.md) · [Incremental state](INCREMENTAL-STATE.md)

[Exposure](EXPOSURE.md) · [Entitlements](ENTITLEMENTS.md) · [Normalization](NORMALIZATION.md) · [Multiple generations](MULTI-GENERATION.md)

[Liveness](LIVENESS.md) · [Waterfall](WATERFALL.md) · [Integration](INTEGRATION.md) · [Economic decisions](ECONOMICS.md) · [Alternatives](ALTERNATIVES.md)
