# Project status

For work already underway on a branch, use the [agent handoff](../AGENTS.md#resume-after-compaction) to recover its decisions, checks and next action.

The P00–P13 stack landed on main at `a61afc53`. This cutover promotes that implementation into the root workspaces. The primary local clearing release uses schema and signing version 6. The default release refuses financial writes. The [history](HISTORY.md) identifies the immutable checkouts for both comparisons.

## Qualified local behavior

- One collateral mint, isolated capital and bounded cross portfolios. The BTC/ETH browser demo exercises owner-funded isolated positions. Cross accounts support up to 16 occupied market slots.
- Up to three signed maker candidates and two executed legs in an atomic market fill. The SDK retains the explicit-leg comparator. A bounded search can refuse a feasible fill. The P12 search sweep recorded 232 such refusals in 768 cases and optimal all-in terms for every committed fill.
- Initial margin uses funded admission. Liquidation uses exact normal maintenance. Realized debt and due funding settle before ordinary withdrawals, and remaining open losses count in full. Cross settlement rounds once and allocates in market-ID order.
- Isolated and cross liquidation, fully funded backstops, scoped default holds, opt-in collective transfers and full-pair emergency isolated ADL each retain their local feature gates. Durable orders enforce 16 live orders per isolated position. The full-pair ADL test at the merge boundary released 32 orders atomically.
- The local keeper reports trusted impact prices. Stronger funding verification, partial or cross-account ADL, final claim impairment and cross-market loss spreading require separate work and approval. Independent participant gates P15B/P16B are open. The 24-hour endurance run is deferred. Production and funded deployment require separate authorization.

## Architecture research

R02 concluded with a recommendation to keep canonical strict Best and explicit execution, add authenticated binding ladders and splines through a separately signed BestOfMenu path, and use financially aware SDK discovery. Three nominees and two executed legs are the initial integration reference. Production integration awaits explicit review and approval. [Final decision and evidence](../research/r02/phase6/README.md) · [Implementation roadmap](../research/r02/phase6/05-roadmap.md) · [Open gates](../research/r02/phase6/07-gates.md)

R03 recommends four local fee accrual accounts per market and a mandatory complete fold at insurance sweep. In the matched native split-lane burst, 19 of 28 explicit fill pairs became lock-independent. Genuine maker-lane and speculative JIT dependencies remain. The R01–R03 implementation cohort awaits explicit review. [R03 decision](../research/r03/README.md) · [Joint integration specification](../research/r03/03-unified-implementation.md)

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

The full prior formal inventory, stress qualifications and scale sweeps are tied to their original revisions in the [verification report](verification/verification.md) and [scaling report](verification/scaling.md). The cutover merged in [PR #315](https://github.com/arnabnandikgp/rivalt/pull/315). The next proposed qualification is to replay identical trader demand under two maker update schedules and compare executable prices, refusals and participant costs. It is one of the [six open venue questions](venue-design-questions.md).

The root workspace at `90198739` passed a clean frozen install, SDK regeneration, TypeScript typecheck, 41 client tests and the browser production build. The same checkout passed 90 default-profile Rust tests, 92 local-profile Rust tests, 13,525 fine-index differential comparisons and the signed Chrome lifecycle. The CLI also regenerated the six IDLs from Rust and matched the published files byte for byte with the profile compatibility filter. The reorganization uses the existing Anchor 2.0.0-rc.2 pin.

Cross-market qualification exposed an old profile decoder reading the second schema-6 margin slot at the wrong offset in a test. The affected settlement and liquidation fixtures now select codecs by deployment schema. A two-market SDK regression covers the slot stride and rejects a mismatched schema.
