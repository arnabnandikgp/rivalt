# Project status

For work already underway on a branch, use the [agent handoff](../AGENTS.md#resume-after-compaction) to recover its decisions, checks and next action.

The P00–P13 stack landed on main at `a61afc53`. This cutover promotes that implementation into the root workspaces. The primary local clearing release uses schema and signing version 6. The default release refuses financial writes. The [history](HISTORY.md) identifies the immutable checkouts for both comparisons.

The [GPR research workstream](../research/gpr/README.md) reproduced the insured and underinsured takeover and ETH/BTC containment controls on release A. The independent exact ledger now reproduces proportional payments, locked open gains, protected receipt principal and finalized cross-market health. A gated five-source clearing run sealed 80 funded atoms against 100 of claims, executed a fresh same-market fill and reconciled both historical payments in PostgreSQL. A second signed default preserved the first reserve and allowed an independent BTC user to withdraw 98 atoms. Signed clearing skipped an earlier losing hedge and kept the case in recovery when the sole opposite had an open loss. The common-mark experiment now compares canonical and profit-prioritized counterparty selection, including the payout timing and concentration of hedge removal. See the research record for the exact model and signed evidence. Signed pagination now detects a changed position and permits a renewed identical mark. Its seal grew from ten writable accounts at five sources to thirteen at the eight-source limit. The exact host census separately verified 100,000 creditors. In three matched ordinary trading cycles a five-source registry added one read-only account and 0.91–1.61% CU to one- and two-maker fills on the same research binary. Scalable finalization, receipts, cross-margin sources and concurrent scheduling remain open. The partial release of multi-scope rounding units is verified in the independent model.

## Qualified local behavior

- One collateral mint, isolated capital and bounded cross portfolios. The BTC/ETH browser demo exercises owner-funded isolated positions. Cross accounts support up to 16 occupied market slots.
- Up to three signed maker candidates and two executed legs in an atomic market fill. The SDK retains the explicit-leg comparator. A bounded search can refuse a feasible fill. The P12 search sweep recorded 232 such refusals in 768 cases and optimal all-in terms for every committed fill.
- Initial margin uses funded admission. Liquidation uses exact normal maintenance. Realized debt and due funding settle before ordinary withdrawals, and remaining open losses count in full. Cross settlement rounds once and allocates in market-ID order.
- Isolated and cross liquidation, fully funded backstops, scoped default holds, opt-in collective transfers and full-pair emergency isolated ADL each retain their local feature gates. Durable orders enforce 16 live orders per isolated position. The full-pair ADL test at the merge boundary released 32 orders atomically.
- The local keeper reports trusted impact prices. Stronger funding verification, partial or cross-account ADL, final claim impairment and cross-market loss spreading require separate work and approval. Independent participant gates P15B/P16B are open. The 24-hour endurance run is deferred. Production and funded deployment require separate authorization.

## Cutover verification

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
