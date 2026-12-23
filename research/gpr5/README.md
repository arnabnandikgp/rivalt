# GPR5 · Can recovery finish on an active market?

**Recommendation for review — retain the release default process.** A single maker can now carry awards from successive recoveries. Clearing can also combine two whole groups of profitable positions with exact individual exceptions. The remaining obstacle is the work needed to collect losses from hundreds of independently funded accounts at one consistent cutoff. Even perfect compression of winners would leave too many cash accounts for the tested instruction.

[Financial contract](CONTRACT.md) · [Measurements and reproduction](EVIDENCE.md) · [GPR4 control](../gpr4/README.md) · [Venue rules](../../docs/design/01-architecture-and-math.md)

## What changed since GPR4

| Question | Observation | Limit |
|---|---|---|
| Can a second default reach the **same open source**? | In the [4,992-trader run](evidence/overlap.json) the maker earned 2,496 atoms, added inventory, then earned another 99,840. Half the inventory closed and 51,168 stayed locked. Payment followed the full close. Both default receipts drained. | Same-direction adds and reductions in this signed run had no new realized trading or funding claim to mix with the protected credit. |
| Can aggregate and individual review coexist? | [1,500 open shorts](evidence/hybrid.json) with two different sizes and two entries occupied two risk shards. Three additional positions required exact handling. One seal repriced risk, collected a loss and moved 3,000 long lots to a funded receiver. | Two complete first cells under a narrow sufficient condition. Each of the 1,500 old rows subsequently needed one projection. |
| Can ordinary obligations be ignored? | A live packed order prevented the seal until its owner canceled. [Two markets with a common cross account](evidence/history.json) remained pending. An older receipt paid its owner 2 atoms and unrelated BTC trading continued. | Correct refusal demonstrates containment. The signed candidate cannot complete a general cross or historical book. |
| Is the remaining problem just rounding? | [60 host books](evidence/stress.json) matched the release Rust planners. In 22 books with an uncovered deficit, receiver capacity and no eligible full pair, even the smallest case required 252 other cash debits under the eager rule. | These are conditional synthetic counts. The signed banks and the three-market host books are different experiments. |

## Two different scaling results

The [release control](evidence/baseline.json) and the overlapping-awards run shared the same first 4,992 entries and 4,992 closes. A mark change from 90 to 89 left a 79,040-atom gap. Insurance could supply only 1,664. The only size-matched opposite had 4,992 of current profit, far below the required sacrifice. The release insurance instruction refused. In the experiment, 4,992 **flat creditors** could share a proportional reserve computed without visiting their accounts during takeover. This says little about a market of 4,992 **active debtors**.

For example, in the synthetic 500-trader BTC crash, 507 other positions were open. Optimistically 79 could satisfy the simple winner test. That left 428 positions to review. Even granting a hypothetical perfect proof for every winner, 252 other sources had to contribute real cash, and all 252 debit amounts changed between observation and execution. A signed aggregate could describe their obligations. It could not move their cash through the current source-local debit contract without writing those accounts. The [adapter](../../programs/clearing/src/execution/accounts.rs) permits at most 64 remaining views, including ancillary accounts.

## Decision and next step

Keep the release waterfall, exact authorized ADL, ordinary owner exits and market-scoped restrictions. Preserve the experimental source-owned reserve split, replay oracle and mixed-book comparisons as controls. Discard the test instruction overloads, fixed markets, layout suffixes and special cell shape for any future integration. No approval for a haircut, broad market pause, haircut-funded margin or forced hedge closure is implied.

The next useful measurement is **how much unresolved work remains after ordinary recovery** in the planned venue stress tests. Record cash debtors still needing collection, active exceptions, cross dependencies, available receiver lots, insurance allowance, time under restriction and the frequency with which a new mark or fill invalidates collected evidence. If the remainder is routinely large, the concrete design question is how to establish an exclusive, current debit across multiple transactions while preserving deposits, risk reduction and unrelated withdrawals. That would need its own correctness argument and policy review. Increasing winner coverage alone cannot answer it.

No production program, account, SDK, authority, feature profile or deployed balance changes here. All signed runs use fresh genesis-preloaded local banks and v1 transactions. Research only.
