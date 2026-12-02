# Project status

The v0.3 successor has passed local acceptance for P00–P10. The stacked PRs remain open for review. The predecessor stays available at `36d3524b` and uses separate financial accounts and signing domains.

Clearing selects up to two maker legs from the trader’s three signed candidates and commits an atomic fill. The independent ledger, Kani proofs and signed tests cover position and funding arithmetic, custody, portfolio admission, JIT page changes, generation checks and rollback. In P05, 1,000 separately funded traders reconciled across 32 risk shards. Finalized cross-margin discovery retained a healthy hedge with +25.9 atoms of maintenance surplus and detected the full −20.3 breach when only ETH moved.

On native Agave, striping 32 page preparations removed all shared writable pairs and used four workers. All 24 concurrently submitted ordinary fills succeeded across three bursts. Splitting explicit fills among three makers still used one worker because the market fee lane and custody ledger remained writable in every fill. Three-candidate JIT added six writable lane, position and record accounts for two unused makers, plus their destination pages.

P06 passed local acceptance. Signed tests covered claimant-authorized payments, partial claims, funding and trading debt, atomic withdrawal, and independent BTC activity during an ETH default. A native Agave race paid 50 atoms before default detection, preserved that payment and refused the second claimant with 30 atoms still in the pool. In another race the two claimants received 50 and 30 before detection. The signed insurance test refused a third draw at the gross epoch cap, then admitted it after the market’s funding epoch finalized. [Successor progress, revisions and measured resource costs](v03/progress.md)

P07 passed local acceptance in [PR 308](https://github.com/arnabnandikgp/rivalt/pull/308). Signed Surfpool transactions registered a backstop against the same exclusive lot budget as ordinary makers, committed 60 of the owner’s 100 funded atoms, enforced the withdrawal notice and returned all 100 through SPL custody. PostgreSQL replay reproduced eight committed events. Signed E05 then transferred 100,000 lots at the authenticated mark, removed the trader’s risk membership, indexed the funded receiver and protected a 0.6-atom trader entitlement. The successful transaction used 57,856 CU and 388 bytes with an address lookup table. The reference ledger and Rust core now also cover liquidated maker and backstop lanes. Their funded fractions improve exact lane health, pay the lane’s own debts and stay locked until verified retirement. Signed A01/A04 covered a $200 deficit with an actual insurance transfer and refused it when the fund was one atom short. During a separate verified default, a transfer retained the trader’s 4,000,000-atom claim in the cohort and the trader withdrew 42,080,000 already funded atoms. Signed A02 assigned 30 BTC to a 45 BTC receiver, refused an additional 25 BTC, then transferred those 25 BTC to an independently funded receiver. On fresh schema 3, signed tests also liquidated ordinary maker and backstop lanes, spent their own funded fractions, and exercised immediate maker retirement and delayed backstop release. Insurance covered only the maker’s final 0.4-atom shortfall and retained its 0.6-atom refund. An outstanding 50,000-lot reduction simulated successfully before takeover and was refused when its original signed wire arrived after closure. Signed funding and finalized replay also passed on schema 3.

P08 passed local acceptance. A signed cohort transferred 100 lots using 26 accounts (13 writable) at 1, 10 and 100 members. Members could settle in arbitrary order after tick reuse. The 200-atom mixed-sign case reproduced all four independent journal entries in finalized PostgreSQL replay. A separate signed case excluded a stale maker from fills and funding depth, preserved the frozen debt across a later funding epoch, and returned the unused insurance allocation to its source. Collective execution requires the explicit local schema-4 build. [P08 review](https://github.com/arnabnandikgp/rivalt/pull/309)

P09 passed local acceptance in [PR 310](https://github.com/arnabnandikgp/rivalt/pull/310). Signed emergency ADL closed three full pairs. When a short had two atoms of earlier realized profit and zero open profit, clearing refused the pair and preserved both accounts. On explicit market recovery the claim remained intact and ordinary payment stayed restricted. Two finalized PostgreSQL replays agreed over 1,118 blocks. The local emergency build also rejected ADL for an already flat debtor and funded two verified debts from insurance. The signed two-market DEF06 workload also passed. With 40 funded atoms the projected maintenance surpluses were +20, 0 and −30 at 100%, 60% and zero recovery, respectively. Admission stayed −10 and clearing refused the withdrawal. The 60% rate is a read-only scenario. K20 verified the full signed portfolio, the stated example across all recovery rates, and rate ordering on four bounded exposure classes.

P10 passed local acceptance. The signed schema-5 session paused BTC and ETH, collected 50 BTC-market atoms and 10 ETH-market atoms, resumed BTC ordinary payouts and left ETH restricted for 40. SOL paid during the restriction. A funded backstop received one lot, a repeated step refused, and a rebound protected the remaining nine lots. Two PostgreSQL replays agreed over 1,290 finalized blocks. A 16-leg LiteSVM session used 373,880 CU and 39 accounts. P11 is implementing durable reservations on the owner-approved placement mark, cancellation and generation-bound execution. An authorized partial fill keeps the remaining quantity on its original placement basis. The core and reference ledger passed the 11-to-29-atom regression, partial-fill and sibling-reserve tests. Signed schema-6 orders reproduced the partial-fill policy and recovered the original keeper signature after interruption. Sixteen simultaneous reservations passed, the seventeenth rolled back, and PostgreSQL replay agreed across 1,120 finalized blocks. Signed tests refused a 101-atom partial buy and a 99-atom partial sale at their respective half-atom boundaries. Frozen-cohort placement rolled back. The 100-market LiteSVM scheduling check passed. P11 is running cumulative signed SDK regression on schema 6. [P11 review](https://github.com/arnabnandikgp/rivalt/pull/312) [P10 review](https://github.com/arnabnandikgp/rivalt/pull/311)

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
