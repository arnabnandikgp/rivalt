# Project status

The v0.3 successor has passed the local P00–P04 gates and the stacked PRs are in review. Clearing executes an atomic three-candidate order with at most two maker legs. The independent ledger and signed tests cover custody, portfolio admission, settlement of realized debt and fractional funding, and the rounded-up two-sided impact target. The signed funding reporter at `d406601e` finalized both covered and degraded epochs. A serial sweep through 10,000 open trader positions consumed 8,035 CU per finalization. The durable keeper subsequently recovered one signed report after interruption, with one finalized event and unchanged financial accounts. P05 now applies one aggregate change per physical tick cell. A signed withdrawal retained the sole member’s generation. K08/K09 and independent cell enumeration passed. The finalized PostgreSQL risk projection matched 256 cells with three live members and 768 cells with five live members, including six emptied cells. Signed JIT qualification now covers repricing across pages, two makers sharing one cell, a bounded explicit reversal and rollback when the winning page is absent. The active-market maintenance and sparse price-drift checks passed. At a boundary the finalized projector returned exactly one of two shorts. A signed LiteSVM cluster of 1,000 separately funded traders reconciled across 32 risk shards. The 1,001st fill rolled back at the cohort cap. The fixed probe used 645 bytes and 11 writable accounts at all three population sizes. Agave assigned 32 competing page preparations on one directory leaf to a single worker. Distributing them across 32 leaves used four workers and removed every shared writable pair. A same-page race created exactly one empty page. The signed cross-candidate scenario retained a healthy hedged portfolio after its BTC leg crossed a threshold, then detected its full maintenance breach when only ETH moved. A flat ETH debt continued to schedule checks until collected. Next, measure simultaneous signed financial fills and the unused writable accounts from the nominated makers. P06 default containment remains open. [Successor progress, commits and measurements](v03/progress.md)

The deployment results below belong to the predecessor.

The fresh local demo trades BTC and ETH with one test collateral mint. It uses
synthetic prices and three internally operated maker instances per market.
Default and devnet builds keep these trading paths disabled. The following
qualifications used separate program and harness revisions.

| Deployment or workload | Integrated result | Boundary |
|---|---|---|
| Fresh demo, `bounded-entry` | Isolated and cross accounts share clearing. Each immediate trade can fill against one or two makers. Reducing a position makes the closed quantity's gain eligible for backed payment. | Two inline market slots per margin account. Maker capital stays isolated by market. [Accounts](clearing/accounts.md) · [Settlement](clearing/accounting.md#ordinary-payouts-on-closed-quantity) |
| Wider local routing | The wallet discovered up to 32 maker registrations. One signed order filled atomically across eight funded makers. | Clearing chooses among the signed candidates. An omitted maker or a binding admission check can change the attainable price. [Routing](liquidity/routing.md#wider-atomic-fills) |
| Grouped BTC/ETH payout | On a 1,000-member book the worker paid closed profit and the owner withdrew during competing fills. Clearing also refused payment while an idle debtor lacked backing. | Group bounds depend on current prices. A stressed book can require individual row checks. [Measured costs](operations/performance.md#payout-with-incremental-debtor-groups) |
| Funded BTC/ETH/SOL venue, `listed-venue-default` | A single funded cross account held positions in all three markets. Fully insured and residual-loss episodes settled and owners withdrew. Finding 11 closed for this profile in [PR #250](https://github.com/arnabnandikgp/rivalt/pull/250). | The verifier admits at most 12 financial members and eight market columns, with bounded claims and plan search. An unsupported frozen book can remain frozen. General wider admission is open under Finding 10. [Verifier contract](clearing/default-plan-verification.md#default-on-a-funded-venue-with-a-listed-market) |

## Next action and open gates

Prepare a reproducible mixed-wallet trace for **Finding 6**. Finding 7 will reuse
it with independently timed maker and oracle updates. Finding 9 tracks actual
participant costs. Findings 5 and 8 are deferred to the combined shock and
recovery exercise. The [scorecard](operations/qualification-scorecard.md) gives
the acceptance criteria for each finding.

P15B requires an independently operated maker to reconcile and exit. P16B
requires independent review, risk calibration and authorization for a funded
pilot. The continuous 24-hour endurance run remains deferred.

**Verification baseline.** The funded default results use clearing `69c2f5d5`
and harness `49623912`. Scoped PR checks merged in [PR #251](https://github.com/arnabnandikgp/rivalt/pull/251)
at `ef9ba31a`. Use the [validation guide](operations/validation.md) to choose
between host checks and signed qualification.
