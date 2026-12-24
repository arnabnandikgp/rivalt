# GPR15 · Operating during recovery

**Some ordinary work can resume before every position has caught up.** On a synthetic Solana market a signed buy updated four positions and traded while twelve other pages remained pending. It cost 46,564 CU. The same first buy on an already updated group cost 31,438 CU. Both used the actual unified financial-core route planner through a research adapter.

More important for Rivalt, the bank found 1,619 positions at or below maintenance after a rebound while **every position was still physically behind**. Checking the old positions at that same price would have missed all 1,619. A trading path that updates only its own participants cannot keep liquidation discovery complete.

| Question | Observation | Limit |
|---|---|---|
| Can we update fewer than forty positions? | Four rows preserved the supported joint owner floors. | Arbitrary owner groups remain open. |
| Can recovery progress through price changes? | At 10,000 and 25,000 rows the bank retained a review through twenty alternating marks of 60 and 80 and committed at 70. | Fixed funding and peer, demonstrably stable classifications. |
| Can deferred work run concurrently? | Four independent fee payers distributed a 248-page burst across four scheduler workers with a read-only root. | Acknowledgement and market commitments still write the root. |
| Can bounded history support a longer lifetime? | 32 successive signed recoveries with four history slots. | Oldest-page completion is still required before reuse. |
| What about larger books? | Host replay reached 100,000 rows. | The signed directory caps admission at 25,000. |

## What it cost

| 10,000 fully varied rows | GPR14 rerun | GPR15 | Change |
|---|---:|---:|---:|
| Initial snapshot through G1, quiet | 19,857,328 | 21,030,661 | +5.9% |
| Whole quiet trial, G1 pending at G2 | 172,121,385 | 146,201,226 | −15.1% |
| Initial snapshot through G1, active | 78,143,437 | 83,011,210 | +6.2% |
| Whole active trial | 230,407,494 | 208,181,775 | −9.6% |

All figures are compute units including diagnostic transactions. The activity runs had different landing orders. Applying G1 early brought the GPR15 quiet total to **119,267,327 CU**, versus the historical [GPR13 comparison](../gpr14/EVIDENCE.md) of 123,007,869. It also delayed the second decision in terms of cumulative work. The extra commitment cost missed a stated research target.

## Recommendation

Begin designing how effective generations, risk discovery and ordinary writers would fit together. Keep release ADL, insurance, holds and payout rules unchanged. GPR remains a candidate for allocating an unavoidable financial residual. Optional grouping can reduce costs. All core results here used zero grouped valuation certificates.

[Decision and gates](DECISION.md) · [Evidence and reproduction](EVIDENCE.md) · [Independent models](MODELS.md)

[Financial specification](FINANCIAL-SPEC.md) · [Architecture](ARCHITECTURE.md) · [Price changes](REPRICING.md) · [Keepers and history](OPERATIONS.md) · [Risk and writer coverage](INTEGRATION.md)
