# R02 final decision checkpoint

**Recommend binding-first immediate execution.** Keep the canonical maker contract, explicit execution and strict Best. Give makers an optional way to publish firm ladder or spline terms that clearing prices directly. Give traders a separately signed **BestOfMenu** policy that chooses among exact allocations at landing. Use financial state in SDK discovery and retain the authoritative planner for every winner. Bring exact-size sparse publications into a second, gated increment. Retain batched read-only maker CPI for strategies that need execution-time logic. Keep scalar CPI as a comparison harness.

This is the final research recommendation, pending explicit approval to start integration. The release control is Rivalt 0.3.0, schema/signing version 6, at `1c42cc8b`. The last approved research checkpoint is `3493a499`. Three nominees and two executed legs are the initial integration reference. The market’s population of registered makers is a separate dimension. [Architecture decision](01-architecture-decision.md) · [Revisions, binaries and evidence](09-evidence.md)

## What the experiments establish

| Evidence | Finding | Consequence |
|---|---|---|
| R01 and R02.0, host arithmetic and release trace | Of 768 canonical orders, 672 were independently feasible. Release selected 440. All 232 feasible refusals reached the work cap. In 140 of them the search had already admitted an allocation. R01 recovered all 672 on this book. | A refusal can preserve the strict signing promise. Distinguish exhausted search from insufficient liquidity. The R01 solver is an oracle on its supported inputs. |
| R02.1–2, signed quote experiments | For eight sizes on one ramp the native median quote-transaction cost was 75,424 CU scalar, 55,719 batched, 7,952.5 binding ladder and 4,404.5 binding spline. On a four-level step book the two binding costs were within nine CU. | Pick a representation for the shape a maker will bind. A binding read removes that maker’s executable from the quote path. A live call can respond to context at landing. |
| R02.3, financial parity | Across 12,000 supported proposals the cached classifier matched authoritative acceptance and refusal. Independent arithmetic also checked 1,312 participant transitions among 530 admitted routes. Four bounded financial Kani harnesses passed with 12 reachable covers. | Separate pricing from admission. Preserve rounding, restricted valuations, portfolio completeness and coefficient bounds. Maintain an independent oracle and a final full plan. |
| R02.4, synthetic quality and signed planning | On 120 nested books a fourth nominee with two legs improved 4 incumbent prices and added zero feasible orders. A third leg at width four improved 68 prices and added three orders. The 4/3 rotating binding plan took 374,251 median CU in 30 native planning transactions. | More legs can unlock fragmented depth. These trials used synthetic makers and stopped at a plan. A wider stateful fill still needs qualification. |
| R02.5, signed stateful execution | Six two-leg round trips and two strict round trips matched decoded financial state on release and research banks. Eighteen same-snapshot signed LiteSVM pairs matched writable instruction accounts byte for byte. The native two-winner binding menu cost 311,342.5 median CU versus 307,501 for release explicit (12 per bank). | A shared settlement path can serve multiple quote sources. At this size the explicit control had the lower median CU. |
| R02.5, synthetic SDK discovery | Across 240 offers per condition and 165 feasible at landing, financially aware discovery with alternatives filled 152 under drift, versus 57 for depth ranking. Eight feasible orders were lost to nomination and five to the signed vectors. The signed-nominee optimum considers all two-leg splits among those nominees. Of 157 orders feasible in that domain, 152 had an executable signed vector. Conditional p95 regret was 43.2 bps within the signed domain and 200.7 bps against the market-wide two-leg optimum. | Improve discovery before enlarging the signed message. The 99% and 5 bps historical references remain unmet on this drifting workload. Maker replay is needed for economic decisions. |
| R02.5, native scheduling | Eight different traders spread across three explicit maker lanes still shared writes in all 28 transaction pairs. In a separate burst all 16 pairs with partially overlapping shortlists locked their common nominee even when one group left that maker unused. | Maker diversity alone cannot remove fee, custody or speculative nominee locks. Pursue parallel clearing separately. |

Two failures set boundaries for the design. A structured unavailable quantity allowed another allocation. A producer error aborted the whole routed transaction. The same bank subsequently allowed an owner to cancel an order naming that maker, release 13 reserved atoms and withdraw all 40 funded atoms. In the page test, live repricing moved a winning fill onto an unprepared page. Clearing refused atomically and filled at the same winning price after the page was supplied. [Stateful results and fixture limits](../phase5/README.md)

## What to review

| Question | Specification |
|---|---|
| Which interfaces to offer, who binds capital, and what the maker can keep private | [ADR R02-002 and initial maker contract](01-architecture-decision.md) |
| What the wallet authorizes and what can change at landing | [Execution and signing](02-execution.md) |
| Which arithmetic to reuse, cache and verify | [Financial admission and settlement](03-finance.md) |
| How to turn market-wide observations into a signable transaction | [SDK design](04-sdk.md) |
| How to sequence changes, dispose of prototype code and qualify more legs | [Implementation and extensibility roadmap](05-roadmap.md) |
| Which writes can be localized while preserving entitlements | [Parallel-clearing research brief](06-parallel-clearing.md) |
| What must pass before enabling each capability | [Integration gates and security register](07-gates.md) |
| Which observations an independent firm or market replay must supply | [Maker qualification and data plan](08-maker-replay.md) |
| Where to reproduce a number and what its evidence covers | [Evidence index](09-evidence.md) |

Approval at this checkpoint would authorize only the integration scope explicitly selected by the reviewer. Production deployment, maker outreach and changes to financial policy each require their own authorization.
