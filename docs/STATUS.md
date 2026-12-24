# Project status

For work already underway on a branch, use the [agent handoff](../AGENTS.md#resume-after-compaction) to recover its decisions, checks and next action.

The P00–P13 stack landed on main at `a61afc53`. This cutover promotes that implementation into the root workspaces. The primary local clearing release uses schema and signing version 6. The default release refuses financial writes. The [history](HISTORY.md) identifies the immutable checkouts for both comparisons.

## Isolated GPR research

[The integrated recovery experiment](../research/gpr3/README.md) uses disposable local banks to compare release clearing with a single-event partial-insurance prototype. [The evidence](../research/gpr3/EVIDENCE.md) separates the transfer, deferred payments, prior receipts and repeated-default hold. Final impairment remains disabled in the release. The open gates include active-position coverage, repeated-event liveness, integration with all financial writers and economic authorization.

[GPR4](../research/gpr4/README.md) extends the isolated comparison to moving marks, overlapping receipts and a restricted group of open winners. [Signed local runs](../research/gpr4/EVIDENCE.md) exercise 1,500 funded traders in each of two different books. That version left same-source overlap and general active inventory open.

[GPR5](../research/gpr5/README.md) handles two overlapping awards on one maker in a signed 4,992-trader experiment. It also combines two short cells and three exceptions in a separate 1,500-member run. [Signed and host evidence](../research/gpr5/EVIDENCE.md) supports retaining release recovery. A cash debit still needs its funded source. In 22 synthetic books, even perfect winner grouping would leave at least 252 other contributors at cutoff. The signed candidate declines shared cross obligations and prior collective histories. No production activation or change to release economics.

[GPR6](../research/gpr6/README.md) collected the losses of 1,500 and 4,992 continuing isolated longs in two signed local recoveries, each covering two complete cells. The urgent step used 38 accounts. Individual normalization remained linear. [Host and native results](../research/gpr6/EVIDENCE.md) leave joint gain/loss coverage, cross-wallet completion, stale readers and active-market progress open. Keep release recovery unchanged.

[GPR7](../research/gpr7/README.md) combines four risk cells, an explicit maker, a flat creditor and one cross wallet in a signed local recovery. The 500 and 1,500 member runs cost 174,881 and 174,933 CU for the immediate transfer. Updating all individual members later cost 11.77M and 35.34M CU. Earlier awards remained payable during a second hold. The second shock left multiple borrowers whose joint resolution is still open. Ordered risk bounds remain a host-only candidate. Keep the release waterfall and ADL unchanged. [Evidence](../research/gpr7/EVIDENCE.md)

[GPR8](../research/gpr8/README.md) verified the second shock across 1,126 distressed sources on a disposable bank. The 14,659-atom deficit stays pending with the original resources. A separate, fully funded bank transferred 2,251 lots before a hold in one 213,361-CU transaction. The later 1,500 updates cost another 39,967,869 CU. No release policy changed. The open question is progress after a recorded hold with scarce resources. [Evidence](../research/gpr8/EVIDENCE.md)

[GPR9](../research/gpr9/README.md) advanced an already recorded hold on local Agave. Two insured cells and a committed receiver transferred in independent steps with fresh prices. Reopening required a separate complete current review. The 1,500-position test executed a new ordinary fill before member catch-up. New insurance cash alone could not restore exhausted draw allowance. The result covers a bounded second event. Mid-recovery rebounds, arbitrary writer coverage and repeated holds remain open. [Evidence](../research/gpr9/EVIDENCE.md)

[GPR10](../research/gpr10/README.md) closed all 2,251 distressed lots in the exhausted 1,500-position replay at the common mark. The emergency experiment reduced 376 healthy hedges. It separated the 9,000 atoms of earlier awards from the new 14,659-atom shortfall. The signed cost includes 150 sequential review transactions before a 149,676-CU commit, followed by deferred account updates and owner payments. The holder review requires a stable set of pages and one eligible positive account per owner. Retain release ADL pending broader coverage. [Evidence](../research/gpr10/EVIDENCE.md)

[GPR11](../research/gpr11/README.md) established signed grouped recovery at 10,000 positions. [GPR12](../research/gpr12/README.md) verifies two exceptions alongside 9,998 certified positions at the same size. The mixed commit used 48 accounts and 180,494 CU. The GPR10 control can restart at its stored cursor after a cash edit. [Native evidence](../research/gpr12/EVIDENCE.md) remains distinct from [heterogeneous host models](../research/gpr12/MODELS.md). Complete enumeration, progress with changing reservations and shared-owner locks remain open. Keep release recovery and ADL unchanged.

[GPR13](../research/gpr13/README.md) valued every row in a separate synthetic journal with no certified positions. All 28 signed books up to 10,000 rows and one additional activity run completed two recoveries after writes settled. The [independent replay](../research/gpr13/EVIDENCE.md) matched 58 commits. Four late reservations discarded 164,540,588 CU of prepared work. [Progress under continued activity](../research/gpr13/LIVENESS.md), release writer coverage, general owner locks and payment remain open. Keep the release waterfall and ADL unchanged.

[GPR14](../research/gpr14/README.md) committed the funded budget and exposure reductions before calculating individual awards. All 75 signed commitments matched the [independent replay](../research/gpr14/EVIDENCE.md), including two pending generations across 25,000 synthetic rows. At 10,000 rows the first quiet commitment took 64% less compute from the initial snapshot than GPR13. With G1 still pending at G2 the whole quiet run took 40% more. A fifth generation needed complete application of the first. [Live repricing, ordinary writer costs and owner rights](../research/gpr14/DECISION.md) remain open. Keep release recovery and ADL unchanged.

[GPR15](../research/gpr15/README.md) separated forty-row review from four-row application. All 84 signed commitments matched [eager replay](../research/gpr15/EVIDENCE.md). A first trade with catch-up cost 46,564 CU. At 25,000 rows an exact fixed-index review retained work through twenty mark changes. A 500-row trial retired history across 32 cuts. [Effective risk discovery](../research/gpr15/INTEGRATION.md) recovered 1,619 candidates that old physical state would have missed. Release integration, general repricing, service of the slowest page and economic authority remain open. Retain the release waterfall and ADL.

[GPR16](../research/gpr16/README.md) completed the first integrated trial. Two signed local runs combined insured takeover, two proportional recoveries, resumed JIT trading, funding, exact risk discovery and complete redemption in a six-participant isolated market. Both payment schedules ended identically. The [evidence](../research/gpr16/EVIDENCE.md) covers immediate position and risk updates with deferred payments only. The [fresh-market blueprint](../research/gpr16/BLUEPRINT.md) remains a candidate pending a comparative decision. Keep unsupported paths restricted. The release remains unchanged.

[GPR17](../research/gpr17/README.md) is the final comparative research plan. Its [decision rules](../research/gpr17/DECISION.md) compare the existing waterfall, immediate proportional settlement and overlapping generations. The owner approved testing locked funding against losses on the same continuing exposure. The manifest and selector have planning checks only. No GPR17 financial results or commitment to implementation yet. Keep all release paths unchanged.

## Open Liquidity maker implementation

The coordinated maker branch implements producer-independent inventory reduction, flat principal release with an outstanding claim, and owner-only changes to live lane capital on the opt-in schema-7 profile. See the [maker checkpoint](verification/maker-capital.md) for signed evidence and operational limits. The Open Liquidity integration qualifies an ordinary PDA-owned trader and two independent reference vaults on a private native bank. The [developer contract](application/open-liquidity.md) and [qualification checkpoint](verification/open-liquidity.md) describe the authority boundaries, signed lifecycle evidence and public activation gates.

## Unified execution integration

The coordinated R01–R03 implementation adds an opt-in fresh schema-7 profile. The release control and its existing funded state retain their original account and signing boundary. The integrated profile is at the joint qualification checkpoint for review. Public deployment, funded migration, third-party live CPI and durable binding orders have separate gates. [Implementation contract](unified-execution.md) · [Verification](verification/unified/README.md)

## Qualified local behavior

- One collateral mint, isolated capital and bounded cross portfolios. The BTC/ETH browser demo exercises owner-funded isolated positions. Cross accounts support up to 16 occupied market slots.
- Up to three signed maker candidates and two executed legs in an atomic market fill. The SDK retains the explicit-leg comparator. A bounded search can refuse a feasible fill. The P12 search sweep recorded 232 such refusals in 768 cases and optimal all-in terms for every committed fill.
- Initial margin uses funded admission. Liquidation uses exact normal maintenance. Realized debt and due funding settle before ordinary withdrawals, and remaining open losses count in full. Cross settlement rounds once and allocates in market-ID order.
- Isolated and cross liquidation, fully funded backstops, scoped default holds, opt-in collective transfers and full-pair emergency isolated ADL each retain their local feature gates. Schema 6 retains 16 live orders per isolated position. The opt-in unified schema-7 profile supports [32 live isolated orders](verification/packed-orders.md) across two pages and releases up to 64 orders in a full ADL pair. Cross orders retain individual accounts.
- The local keeper reports trusted impact prices. Stronger funding verification, partial or cross-account ADL, final claim impairment and cross-market loss spreading require separate work and approval. Independent participant gates P15B/P16B are open. The 24-hour endurance run is deferred. Production and funded deployment require separate authorization.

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
