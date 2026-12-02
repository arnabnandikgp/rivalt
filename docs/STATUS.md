# Project status

The v0.3 successor has passed local acceptance for P00–P05. The stacked PRs remain open for review. The predecessor stays available at `36d3524b` and uses separate financial accounts and signing domains.

Clearing selects up to two maker legs from the trader’s three signed candidates and commits an atomic fill. The independent ledger, Kani proofs and signed tests cover position and funding arithmetic, custody, portfolio admission, JIT page changes, generation checks and rollback. In P05, 1,000 separately funded traders reconciled across 32 risk shards. Finalized cross-margin discovery retained a healthy hedge with +25.9 atoms of maintenance surplus and detected the full −20.3 breach when only ETH moved.

On native Agave, striping 32 page preparations removed all shared writable pairs and used four workers. All 24 concurrently submitted ordinary fills succeeded across three bursts. Splitting explicit fills among three makers still used one worker because the market fee lane and custody ledger remained writable in every fill. Three-candidate JIT added six writable lane, position and record accounts for two unused makers, plus their destination pages. P06 has started. Two K20 proofs and an independent mathematical ledger verified exact default valuation and strict negative-equity evidence. The owner approved claimant-authorized ordinary profit funding, including an expressly permitted, unexpired delegate. The reference model verified the scarce-pool race. The local settlement program passed 60 signed transactions, including ten expected refusals. A verified 30-atom ETH deficit blocked backed payment while a BTC-only trader closed and withdrew nine atoms. Finalized PostgreSQL replay recovered both ordinary payments, one loss collection and the gate. The physical fee sweep also passed. Finalized routes produced 16 BTC and eight ETH fee atoms, and the program transferred four and two atoms into the respective insurance vaults. An owner-signed cross-account payment and withdrawal passed, including rollback of a six-atom payment when a later withdrawal failed. The signed A/B/C lifecycle passed with the neutral maker flat after each atomic pair. A withdrew $1,500, B received $600 only after closing, and all four ending market claims reconciled to zero. A separate signed run paid $350 against a $500 claim, retained $150 due, then paid it after collection. A 40% close made $200 payable and left $300 open. An exact-capacity withdrawal left the full $660 of required IM. Next, qualify payout eligibility after a finalized funding checkpoint. P06 remains open. [Successor progress, revisions and measured resource costs](v03/progress.md)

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
