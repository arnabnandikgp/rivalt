# Project status

For work already underway on a branch, use the [agent handoff](../AGENTS.md#resume-after-compaction) to recover its decisions, checks and next action.

The P00–P13 stack landed on main at `a61afc53`. This cutover promotes that implementation into the root workspaces. The primary local clearing release uses schema and signing version 6. The default release refuses financial writes. The [history](HISTORY.md) identifies the immutable checkouts for both comparisons.

## Recovery implementation

The [implementation sequence](implementation.md) starts with the [recovery contract](design/recovery.md) and a full-ledger reference observation. A pure sharded accounting primitive now matches full host scans. A resumable scan reproduces the totals after an interrupted observation and a changed directory. The unified reader projects serialized isolated positions, cross margins and receipts into the same accounting. The live register now excludes retired history and checks ordered scans per shard on the host. The opt-in shadow build persisted register changes through signed fills and an ADL pair on one shard. Two solvent round trips on eight shards reconciled at eight finalized checkpoints and returned 20 synthetic atoms to the wallet. Signed packed reservations and a funded cohort transfer also matched the projected blockers through cancellation and final insurance refund. The private build now creates the registers with the immutable risk layout, including a signed 32-shard setup and an eight-shard retry. The private local-recovery profile now rechecks a paused isolated payment against current registers, custody and the incident. Cross markets, mixed settlement allocations, other writers and contention still need qualification. Ordinary payouts and risk increases retain their existing restrictions. A private governance fixture reopened after actual replenishment, completed a new trade, then rejected stale evidence and delivered the second withdrawal. Its one-lot and two-atom thresholds have no release standing.

I01–I07 add staggered funding observation, a host preview for two stressed books and priority scheduling for durable originals. The signed [five-wave native comparison](application/dispatch.md#signed-comparison) and schema-6 application replay passed. The default signing policy and release waterfall remain unchanged. CI also tests the private recovery build separately.

[VQ01–02](verification/venue-qualification.md) and [VQ03–08](verification/venue-followup.md) covered 5,515 numbered transactions on 18 private banks. All 88 clearing entry points committed across three distinct profiles. The signed BTC/ETH case cleared 70 atoms per market after a 116-atom deposit and preserved two other holds. The hourly fork recovered after two silent hours. Two native banks reconciled 84 fills and resumed from committed database checkpoints. **Release qualification remains open.** Next select one candidate binary, reconcile every enabled financial writer on that profile and follow the mixed cross case through the point where no new capital arrives.

The [formal verification stack](../formal/README.md) adds model proofs for conservation, fully backed isolated payments, risk, funding, default accounting and bounded route selection. [FV07A](../formal/README.md#fv07a--current-register-payments) connects the isolated current-register payment model to FV03 and compares 25 histories with both Rust planners and the independent ledger. Bounded Kani checks cover the two-shard planner and selected blockers. The [coverage table](../formal/COVERAGE.md) records open assumptions for all 23 invariants. Verification still assumes canonical register maintenance across all writers, authenticated accounts and atomic application of each plan. FV07B–E add [executable comparisons](../formal/README.md#fv07b--custody) for custody, risk, funding, default and routed fills. They cover 13,680 generated cases in addition to FV07A. The routing comparison includes the unified clearing selector on the host. Its four-admission budget refused 50 of 2,016 synthetic Best orders. For 13 of those, separate explicit orders confirmed a feasible winner with the required pages. Next review FV07A–E as a stack, paying particular attention to writer coverage and the assumptions linking models to Rust. Release qualification remains separate.

## Rivalt Lean

The [first Lean milestone](../onchain-lean/README.md) builds the existing 87 named results from the same sources on Lean 4.19 and 4.36. The latter adds nine checked model promises, a bounded payment sequence and concrete [witnesses](../onchain-lean/Venue/Witnesses.lean). The [register](../onchain-lean/audit/handlers.tsv) covers 88 clearing names and four maker names. All program obligations remain open. The compiler check uses upstream fixtures only. [Open findings](../onchain-lean/audit/FINDINGS.md) include CPI certification, runtime alignment and the limits of recovery without an inflow.

The [signed pilots](../onchain-lean/pilots/README.md) exercise real token transfers, a withdrawal with 16 collections and both maker programs in LiteSVM. Eight Lean arithmetic results and 4,032 signed selector comparisons cover limited projections. On the pinned compiler all three binary proofs remain open and the custody pilot omits Anchor events.

The [C01–C07 compiler fork](../onchain-lean/pilots/COMPILER.md) checked the original selector ELF and successful outputs against the Lean entry. Quote replay now passes strict validation. Both pilots involving CPI still lack binary certificates. A separate event variant matched Rust on 14 signed custody cases including 36 committed and 31 reverted binary logs. Its own strict check fails. No full handler is discharged. Keep Rust and the original compiler pin. Next prove a complete checked transfer through machine replay. Qualification, cutover and release remain separate.

## Open Liquidity maker implementation

The coordinated maker branch implements producer-independent inventory reduction, flat principal release with an outstanding claim, and owner-only changes to live lane capital on the opt-in schema-7 profile. See the [maker checkpoint](verification/maker-capital.md) for signed evidence and operational limits. The Open Liquidity integration qualifies an ordinary PDA-owned trader and two independent reference vaults on a private native bank. The [developer contract](application/open-liquidity.md) and [qualification checkpoint](verification/open-liquidity.md) describe the authority boundaries, signed lifecycle evidence and public activation gates.

## Unified execution integration

The coordinated R01–R03 implementation adds an opt-in fresh schema-7 profile. The release control and its existing funded state retain their original account and signing boundary. The integrated profile is at the joint qualification checkpoint for review. Public deployment, funded migration, third-party live CPI and durable binding orders have separate gates. [Implementation contract](unified-execution.md) · [Verification](verification/unified/README.md)

## Qualified local behavior

- One collateral mint, isolated capital and bounded cross portfolios. The BTC/ETH browser demo exercises owner-funded isolated positions. Cross accounts support up to 16 occupied market slots.
- Up to three signed maker candidates and two executed legs in an atomic market fill. The SDK retains the explicit-leg comparator. A bounded search can refuse a feasible fill. The P12 search sweep recorded 232 such refusals in 768 cases and optimal all-in terms for every committed fill.
- Initial margin uses funded admission. Liquidation uses exact normal maintenance. Realized debt and due funding settle before ordinary withdrawals, and remaining open losses count in full. Cross settlement rounds once and allocates in market-ID order.
- Isolated and cross liquidation, fully funded backstops, scoped default holds, opt-in collective transfers and full-pair emergency isolated ADL each retain their local feature gates. Schema 6 retains 16 live orders per isolated position. The opt-in unified schema-7 profile supports [32 live isolated orders](verification/packed-orders.md) across two pages and releases up to 64 orders in a full ADL pair. Cross orders retain individual accounts.
- The local keeper reports trusted impact prices. Stronger funding verification, partial or cross-account ADL, final claim impairment and cross-market loss spreading require separate work and approval. Independent participant gates P15B/P16B are open. The [implementation stack](verification/implementation-stack.md) passed a one-minute rehearsal and verified 238 finalized custody movements before a host sleep interrupted a longer run. The 24-hour endurance gate is deferred. Local review can proceed with this limitation. Production and funded deployment require separate authorization.

## Transaction transport

Rivalt builds and submits v1 transactions at every size. All account addresses are inline. Transport-specific measurements and qualification scope are in the [v1 report](verification/transaction-v1.md).

## Historical root-workspace cutover verification

The release was compared with the merged v0.3 workspace before replacing the project entry points. Six published IDL files match the merged revision byte for byte. The deployed schema-6 clearing ELF for this comparison has SHA-256 `41232215aca8213eeef8079d5d04d65ac57540411084dafd790b34c25732db3d`.

| Environment | Observed result |
|---|---|
| Host | 68 independent ledger tests. The coarse differential checked 13,540 outputs over 2,880 actions. Rust and TypeScript matched 3,172 independent maker vectors. The two rerun Kani harnesses covered the fee ceiling and signed allocation. |
| LiteSVM | The gated default refused bootstrap and four financial operations on genuine funded prestate. The compatible control executed those four requests. |
| Signed Surfpool, WebSocket and PostgreSQL | 232 fill-scenario transactions and 149 durable-order transactions. The additional settlement suite ran 67 transactions and the funding suite ran 76, including expected refusals. After interruption the funding worker reconciled one original signature to one finalized event. |
| Chrome | A browser-held key funded, opened, closed and withdrew in both BTC and ETH. After deliberately losing a confirmation response, reloading recovered the original signature and preserved a single deposit. |
| Native Agave 4.2.2 | All 320 distinct page preparations committed. One of 32 simultaneous duplicate allocations succeeded. With 32 striped shards the scheduler used four workers and logged zero intersecting writable pairs. The single-leaf control used one worker with 496 pairs. Both results match the earlier schema-6 workload. |
| Signed route comparison | Live-repriced JIT measured 318,556 CU versus 318,673 on the merged control. The explicit close measured 292,376 versus 292,368 CU. Both paths used 703 bytes and 42 loaded accounts in both runs. |

The full prior formal inventory, stress qualifications and scale sweeps are tied to their original revisions in the [verification report](verification/verification.md) and [scaling report](verification/scaling.md). The cutover merged in [PR #315](https://github.com/arnabnandikgp/rivalt/pull/315). [VQ05](verification/venue-followup.md) compared identical economic demand with two maker update schedules. Real maker participation and execution under independently timed updates remain among the [open venue questions](venue-design-questions.md).

The root workspace at `90198739` passed a clean frozen install, SDK regeneration, TypeScript typecheck, 41 client tests and the browser production build. The same checkout passed 90 default-profile Rust tests, 92 local-profile Rust tests, 13,525 fine-index differential comparisons and the signed Chrome lifecycle. The CLI also regenerated the six IDLs from Rust and matched the published files byte for byte with the profile compatibility filter. The reorganization uses the existing Anchor 2.0.0-rc.2 pin.

Cross-market qualification exposed an old profile decoder reading the second schema-6 margin slot at the wrong offset in a test. The affected settlement and liquidation fixtures now select codecs by deployment schema. A two-market SDK regression covers the slot stride and rejects a mismatched schema.
