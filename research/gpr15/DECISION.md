# Decision after GPR15

**Proceed to integration design. Keep production financial behavior unchanged.** The evidence supports separating market recovery from physical application for a bounded subset of Rivalt. The main obstacle to broader use is ensuring that every reader, particularly liquidation discovery, has complete current information while state is split across generations.

## Deliverables

| Workstream | Finding | Remaining gate |
|---|---|---|
| 15.0 Baseline | [Fresh controls](EVIDENCE.md) at 500, 10,000 and 25,000 plus active, five-cut and route cases | Local scheduling varies |
| 15.1 Effective state | [Exact journal](FINANCIAL-SPEC.md), 36,000 deferred reads and all native projections agreed | Complete release claims and wallet dependencies |
| 15.2 Application | [Four-row groups](ARCHITECTURE.md) within forty-row reviews | Arbitrary owners crossing groups |
| 15.3 Background service | [Cold rediscovery](OPERATIONS.md), duplicate refusal, independent fee payers | Durable service under outage, fork and unavailable history |
| 15.4 Continuation | [Seven signed fills](INTEGRATION.md), reservation lifecycle, earlier credit and another recovery | Real JIT, live mixed-age positions, authority and token movement |
| 15.5 Risk | [Exact signed page bitmaps](INTEGRATION.md) detected a full-book rebound | End-to-end release index completeness and exact liquidation |
| 15.6 Repricing | [Stable intervals](REPRICING.md) survived twenty changes and a final update | Frequent funding, peers and threshold crossings |
| 15.7 History | [32 events](OPERATIONS.md) with four slots | One unserviceable oldest page still blocks progress |
| 15.8 Scheduling | 248 independent updates used four scheduler workers when the root was read-only | Shared summary, final accounting and capacity ceiling |
| 15.9 Coverage | [144 valuations](MODELS.md), 13 trader-only passes and 33 expanded passes | Real receiver discovery, maker authority and survivor health |
| 15.10 Scale | 30 candidate trials, 84 commitments and 25,000 native rows. Host arithmetic reached 100,000. | Public throughput and larger native directories unmeasured |
| 15.11 Decision | Design one integrated vertical slice for review | No migration, activation or ADL retirement |

## Evaluation against the proposed targets

The four-row first interaction cost 46,564 CU. Its 15,126 CU incremental cost met both targets. Early application reached 119,267,327 CU for the two-cut quiet trial, below the [historical 123,007,869 GPR13 control](../gpr14/EVIDENCE.md). The overlapping schedule cost 146,201,226 CU. The quiet first decision missed the GPR14 target by 5.9%. The four-generation history stayed bounded through 32 events only with timely service. Repricing progress is conditional. The ordinary path remains usable with zero valuation groups.

## What remains economically unresolved

First pursue ordinary liquidation, willing exposure, funded receiver capacity and drawable insurance. Revalue before applying any residual impairment. The test does not discover all available alternatives. A shortage of opposite lots, an excluded maker debtor or a surviving underfunded portfolio can leave the market pending even if a proportional budget exists. The experiment still reduces healthy hedges at the common mark. It supplies no authority to remove release ADL.

Before authorizing any payment change, decide partial release and shared destinations using the [small examples](FINANCIAL-SPEC.md). Also resolve continuing-age ties and maker participation. With two distressed long lots, one eligible trader short and one maker short, including the maker removes its hedge. Excluding it leaves a lot to place. Neither choice is made here. Keep the affected-market scope and unrelated funded access.

## Recommended next step for discussion

Design one isolated clearing integration around an actual risk-index position and an authenticated maker. Require complete discovery before relying on a recovered market, a fill with tick changes and reservations, a rebound while other positions remain behind, current maintenance revalidation and an exact refusal or authorized liquidation. Include a second funding epoch and one incomplete keeper task. Compare the entire path against a fully applied control.

Require an explicit answer to which component enforces coverage if nobody updates an inactive position. No trade, timeout or keeper assertion can prove that all other positions are safe. Preserve existing holds until that question has a measured answer. No further cohort is authorized by this document.
