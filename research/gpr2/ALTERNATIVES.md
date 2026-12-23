# Alternative mechanisms and integration review

## Comparators

Four external mechanisms informed this review. These are analogies. Rivalt's funding priority, capital locks, reserve accounting and eligibility rules govern the tests.

- [Hyperliquid's ADL](https://hyperliquid.gitbook.io/hyperliquid-docs/trading/auto-deleveraging) ranks opposing positions by profitability and leverage and protects accounts without open positions from socialization. This neatly identifies a different policy choice. Rivalt's experimental loss allocation includes eligible flat, unpaid claims. Swapping in an ADL ranking cannot establish the corresponding obligations.
- [Deribit's insurance fund](https://support.deribit.com/hc/en-us/articles/25944777576477-Insurance-Fund) describes allocating excess bankruptcy losses among that day's winners after depletion. A market-specific, immutable event boundary avoids attributing a historical shortage to an independently backed later fill. A day-end interval would change who participates.
- [Liquity's stability pool](https://www.liquity.org/blog/scaling-liquitys-stability-pool) uses per-unit accumulation, depositor snapshots and epochs to avoid updating everyone on each liquidation. Its stake totals are known. Rivalt has signed, price-dependent claims, liability priority and lock conditions. The analogy supports deferred payout conversion once a denominator is proven.
- [OpenZeppelin's historical ERC20Snapshot](https://docs.openzeppelin.com/contracts/4.x/api/token/erc20#ERC20Snapshot) illustrates paying snapshot overhead on the first subsequent update. Recording the preimage when a position first changes could reduce freezes, but a historical value cannot authorize spending collateral already withdrawn. The money must be separately encumbered or the writer must settle the old obligation first.

## Disposition

| Mechanism | Strength | Failure mode or missing condition | Disposition |
|---|---|---|---|
| Current eligible receiver plus insurance | Already qualified for covered losses | May refuse a financially capable receiver when insurance is exhausted | First choice while funded |
| Existing full-pair ADL | No unfunded loss if the qualified opposite exists | Few eligible pairs, removes a hedge | Preserve existing fallback and authorization |
| Transfer and retain flat debt | Funded receiver takes current exposure independently of historical shortfall | Requires real default gate, actual residual liability, new risk handling | Advance under gate |
| Full book in one transaction | Snapshot and completeness are easy to reason about | Previous eight-slot pilot | Small-book control |
| Complete counted scan | Bounded transactions, linear work, simple recomputation of G | Long interruption if every participant must be touched | Exact diagnostic and fallback |
| Debt-side count | No scan of eligible flat credits. One combined count delta on fill | Requires exhaustive writer coverage and independently normalized journal | First implementation candidate |
| Conditional open cohort | Avoid even some open visits and defer exact index work | Worst-case linear. Old ticks need an additional discovery rule | Optional, after controls |
| Claim ticks or exact ordered tree | Efficient gross queries on suitable distributions | Earlier boundary contained 100,000 positions. Query does not collect cash or prove reservation. Additional account destinations on JIT fills | Off-chain discovery initially |
| Snapshot on first mutation | Potentially allows more voluntary exits | New writers can spend prior debt backing, multiple historical dependencies pile up | Defer until single-generation accounting is correct |
| Global revision, restart on change | Cheap rejection of stale scans | A busy user can prevent completion. Global write on each fill conflicts with R03 | Reject global hot writer |
| Local revisions and dirty work queues | Only changed partitions need revalidation | Need conflict-free final handoff, progress against continuous mutation, no double use of shared cross cash | Candidate for long events |
| Separate claims or proof supplied by keeper | Small final submission | Proof of a supplied list cannot establish absence of a missing account without an authoritative commitment | Do not authorize money from a list |
| Eager distribution or per-redemption reserve shard | Can isolate payout writes | Split owners, dust and shard funding must all be backed exactly | Measure after seal integration |
| One reset of all positions | Simple exposure accounting | Prior experiment closed 99,999 healthy positions for one distressed member | Reject routine use |
| Forced common-mark or proportional cancellation | Can close some zero-profit hedges | New forced rights, whole-lot selection and unequal disruption | No new rights. Retain previous experiments as controls |

The new result is structural. R03-style counters can accumulate **signed changes in review membership**, while the existing claims law can account for creditors that were never visited. A count has no independent validity if a writer skipped it. The counted scan and a conserved journal need different review strategies. Verify the former by induction over every writer and the latter by double-entry comparisons to the independent ledger.

## Writer obligations for a new realm

| Writer | Required integration check |
|---|---|
| Creation, allocation, deposit, internal transfer, withdrawal, retirement, reuse | Identify every scope and generation. A cash-only mutation can change a conservative open certificate or cure a debtor. A retired account with parked credit remains an economic source. No address reuse while historical rights remain. |
| Explicit, Strict Best, signed menu, durable fills, maker recovery | Include the trader and every executed lane exactly once in one signed delta on the selected counter. Reject old policy versions and account substitutions. Unused nominee locks remain. Validate extra account cost for off-fill writers. |
| Cancel, expire, reserve, release, packed-order page lifecycle | New reservations may change classification. Preserve any reserved funds. Recheck stale generation and nonce before execution or cancellation. |
| Oracle refresh, funding checkpoint, impact epoch | Common P,F movement never changes counts computed from stored coefficients. Select classes using the authenticated common snapshot. Stored J, q, basis and claims change on realization and must update membership. |
| Payment, collection, repayment, fractional release | Validate against authenticated balances and phase. Debit only available funds, including existing fractional rules and aggregate cross rounding. A cleared claim cannot re-enter via raw bytes. |
| Insurance and cash journal | Verify gross epoch limit, actual token transfer and segregated refunds. X and S enter once. Existing fee sweeps must retain the independent signed count. Do not reinterpret existing counters. |
| Individual takeover, ADL, collective receipt | Bind source, receiver, old order and tick generation. Subtract an old cohort only with authoritative counts and class totals. Preserve receipt principal, signed debt, refund and claimant dependencies until discharge. |
| Cross session | Classify all current and flat dependencies. Serialize shared cash by portfolio under canonical market order. Do not let two recoveries spend the same cash. Recompute ordinary maintenance before any forced action. A provisional valuation cannot independently authorize it. |
| Claim materialization, new fills and close, newer defaults | Use the old lock and ratio exactly once. Consume closed historical quantities only. Keep old reserve and journal distinct from all newer generations. No borrowing from protected principal. |
| Vault, SDK, indexer and keepers | Apply the same rules to program-owned accounts. Derive effective rights on read. Avoid paying LPs using unconverted face. Replay successful finalized events once and recover an interrupted send by its original signature. Never source spend authority from SQL. |

An ordinary writer may touch a different counter from a source's recovery visit. Local stripe values can be negative. Only the authenticated sum matters. Sweep and recovery need distinct lifetimes and clear overflow limits. A current fee counter has no membership or generation fields. Adding them is a versioned change requiring a new account namespace or a fully qualified migration. Do not attach a zero counter to a pre-existing funded book.

## Release blockers and next test

1. **Coverage.** Start empty and build the complete population through real creation, funding, trades and retirements. Independently count every obligation after each action. Include a rare writer that changes classification without a fill. A deliberate missed increment must fail the test. Verify no extra global writer or meaningful regression on normal JIT execution.
2. **Liquidity and scope.** Port the [small insurance trial](RESOURCES.md) to actual clearing accounts and prove the same priority under concurrent changes. Establish an exclusive normalized slice with old receipts, an overlapping prior reserve, cross dependencies and reserved orders. Test withdrawals, owner scope boundaries and insurance refunds at every stage.
3. **Risk and liveness.** Verify on-chain page removal and insertion across two generations. Move the price and finalize funding during preparation. New exposure can create a second deficit before the first seal. The single-event pilot cannot settle this. Prove conservative indexing and safe continuation or keep the affected paths restricted with an authorized resolution route.
4. **Settlement.** Implement actual historical credits into funded margin followed by an ordinary withdrawal. The test bank transfers the whole credited amount directly through SPL. Extend the [proportional rule](MIXED.md) to arbitrary histories with bounded execution costs and prove equivalent obligations for closed, partially closed and reversed quantities. Support residual owner fractions without putting joint value into a still-active lane.
5. **Operational controls.** Test restart after every stage, independent survivor activity, event replay, congestion and reserve contention on the integrated program. Include independent audits and versioned signatures before any activation.

The initial priority is establishing the contract covering real financial writers. A second routing study, a new pricing model or a wider forced-close policy is unnecessary for that decision.
