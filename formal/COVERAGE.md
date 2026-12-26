# Proof coverage

Rows follow [the 23 implementation invariants](../docs/design/01-architecture-and-math.md). Every row remains open at the program level. Named theorems establish **only** their model statements under the premises in source. A dash means no assigned theorem.

| ID | Subject | Model results | Outstanding implementation obligations |
|---|---|---|---|
| I01 | Funded custody | `journalTrace`, `Payment.preserved`, `Cash.externalCash` | Complete disjoint shard projection and physical custody |
| I02 | Allocation | `journalTrace`, `feeConservation`, `finalDust`, `Pilot.moveSpec`, `Cash.projected`, `Cash.allocation` | Actual token movement, fee posting and all dust paths |
| I03 | Signed lots | `journalTrace`, `Risk.matched`, `Execution.matched` | All markets, generations and backstops counted exactly once |
| I04 | Matched fills | `journalStep`, `Risk.matched`, `Inventory.sliceFloor` | Program price binding, CPI and atomic rollback |
| I05 | Risk keys | `Risk.keyExact`, `Risk.breach`, `Risk.signedFloor`, `Risk.endpoints`, `Risk.interval` | Tick directory completeness, bounds and index updates |
| I06 | Price and settlement | `Risk.settleExact`, `Risk.noOpenGain` | All writers, rounding and lazy updates |
| I07 | Cohort membership | `Risk.aggregate` | Exact membership and aggregate equality |
| I08 | Cohort transfer | `Risk.interval` | Eligibility, snapshot and reserves |
| I09 | Receipts | `Default.receipt`, `Default.refund`, `Resolution.minimalDraw`, `Resolution.settlement` | Unique consumption, generation, reserve and final refund |
| I10 | Withdrawal | `Risk.fundingBound`, `Risk.withdrawBound`, `Cash.freeCash` | Actual reservations, freshness and portfolio checks |
| I11 | Funding | `Funding.committed`, `Funding.noReplay`, `Funding.hourly`, `Funding.conserved`, `Inventory.signedRemainder` | Observation validity, epoch storage and clock |
| I12 | Cross health | `Risk.virtualSum`, `Risk.crossCandidate`, `Execution.funded` | Complete portfolios and directory enumeration |
| I13 | Default accounting | `Default.singleBudget`, `Default.exactNeed`, `Default.pair`, `Default.shortfall`, `Default.drawable` | Bankruptcy price, ADL and source priority |
| I14 | Capacity | `Default.drawable`, `Resolution.ownCapacity` | Exclusive maker and backstop reservations |
| I15 | Identity | — | Canonical accounts, signatures, domains and replay |
| I16 | Refusals | `Pilot.fundSpec`, `Routing.missingPage` | Machine errors and rollback across all instructions |
| I17 | Default priority | `Payout.history`, `Payout.uniqueEnd`, `Payout.canFinish`, `Default.scope`, `Default.recapitalize`, `Default.vqCross`, `Payment.replay`, `Payment.terminal` | Complete cohort, dynamic holds and mixed portfolios |
| I18 | Pending orders | — | Generation checks, invalidation and release |
| I19 | Claims journal | `journalTrace`, `Payout.journal`, `Payout.replaceField`, `Payment.register`, `Payment.refines`, `Cash.injection`, `Inventory.markDelta` | Independent projection of every writer, receipt and flat claim |
| I20 | Eligible profit | `Risk.noOpenGain`, `Payment.categorySplit` | Actual cost slices, open positions and netting |
| I21 | Payout gate | `Payout.zeroBlockers`, `Payout.blocked`, `Payout.permitted`, `Pilot.realizesPayment`, `Default.deficit`, `Payment.amount`, `Payment.blocked`, `Payment.refused` | Incident evidence, atomicity and all affected shards |
| I22 | Discount | `Funding.discountOnlyGains`, `Funding.stressRange` | Versioned certificates, group invalidation and one-time application |
| I23 | Signed JIT | `Routing.limits`, `Routing.direction`, `Routing.feasible`, `Routing.feeCeiling`, `Routing.missingPage`, `Execution.exhaustive`, `Execution.oneCheckPerPlan`, `Execution.withinBudget`, `Execution.bestTwo` | Candidate and plan construction, live CPI quotes, ties and tick updates |
