# Rivalt — clearinghouse implementation handoff

**Revision:** 0.3 · 2026-12-02 · Research/implementation specification, not a deployment approval

This package supersedes the v0.2 handoff and earlier isolated-only design where inconsistent. All seven numbered documents are integrated; no separate amendment sheet is needed. It describes a Solana perpetual venue with competing programmable makers, a common clearing program, lazy financial accounting, sparse risk ticks, collective isolated liquidation, and native cross-margin account representation. It is meant to seed an implementation agent, not to assert that the current repository already implements these features.

The program and client paths in document 07 refer to the [pinned predecessor](https://github.com/arnabnandikgp/rivalt/tree/36d3524b028df19ca73c49cbf0e5b5c808522571). Current source locations and release evidence are in the [repository map](../../README.md) and [status](../STATUS.md).

## Reading order and authority

| File | Purpose |
|---|---|
| [01 — Architecture and mathematics](01-architecture-and-math.md) | Normative economic rules, derivations, diagrams, safety invariants and product decisions. Read first. |
| [02 — Accounts and custody](02-accounts-and-custody.md) | PDA namespace, data layouts, ownership, packing, sharding and financial allocation model. |
| [03 — Instructions and transactions](03-instructions-and-transactions.md) | Handler contracts, read/write sets, atomicity, error handling and transaction budgets. |
| [04 — Core engines and implementation plan](04-core-engines-and-implementation.md) | Risk, payout/default, funding/execution interfaces; verification, experiments and acceptance gates. |
| [05 — Actors, events and keeper operations](05-actors-events-and-keepers.md) | Authorization, event schema, keeper state machines, schedules, freshness profiles and observability. |
| [06 — Test harness and verification](06-test-harness-and-verification.md) | Test infrastructure, independent reference ledger, scenario catalog, Kani proofs, SVM/E2E/load tests and P00–P13 phase gates. Read alongside 04. |
| [07 — Existing implementation](07-existing-implementation.md) | Predecessor source map and reuse boundaries, updated with v0.3 acceptance rules. Read during P00; source links refer to the pinned predecessor checkout. |

If a lower-level document conflicts with 01's financial invariants, the invariants win; resolve the discrepancy explicitly in a design decision record (ADR) before implementing. All account field names, seeds, dimensions and parameter defaults are proposed, not a promise of binary compatibility. Existing order/position accounting must be reconciled before replacing it.

## Decisions locked for the prototype

- Linear USDC-settled perps; integer lots/ticks and checked arithmetic. Stable quote collateral only. No correlation-based portfolio margin, borrowing, or volatile collateral in this iteration.
- Competing maker quote programs; off-chain candidate shortlist, bounded execution-time on-chain allocation among signed candidates (initial target 3 candidates, max 2 executed legs), atomic FOK. Explicit-leg path retained as fallback/comparator. Clearing program is authoritative over custody and both sides of every fill. Retain existing 2 bps taker / 0 maker baseline unless repository configuration explicitly differs.
- Trading profit payable only on quantity closed; open losses collectible at authenticated mark, funding accounted separately. Three conservation laws (exposure, funded custody, signed claims reconciliation) govern every committed transition. Normal maintenance recognizes full economic PnL; admission/withdrawals exclude positive unfunded net gains; default-aware valuation is a separate restricted risk path.
- Shared clearing-domain custody; distinct market settlement allocations; isolated positions and bounded cross portfolios are first-class representations. Start with a single physical custody shard; preserve shard IDs and safe transfer interfaces for later.
- On-chain sparse hierarchical bitmap and risk tick pages for isolated positions, including makers and backstops. Cross candidate index off-chain initially; exact portfolio checks on-chain. No trader writes for a price or funding update.
- Funded backstop is the normal liquidation mechanism. Collective full-tick liquidation only after all members are provably eligible and funded settlement/capacity checks pass. Individual fallback for boundary ticks or capacity/solvency issues.
- Keeper-authenticated impact-price submissions for prototype funding (explicit trust assumption; TODO migrate to approved maker quote verification). Oracle-derived risk price, separate from actual fill prices.
- Relaxed freshness and configurable shortened funding epochs for local experimentation only. No unrestricted mainnet configuration.
- Default waterfall: funded takeover + insurance, then bounded emergency ADL for unabsorbed bankrupt exposure, then explicit affected-market default handling if unresolved. No general haircut of unrelated funded user cash; no promise of uninterrupted operation of an insolvent market. ADL selection initially keeper-driven with on-chain validity, not a provably globally ranked queue.

## Work protocol for the implementation agent

1. Inspect repository, current program IDs, Anchor/toolchain/SDK versions, migration requirements, tests and current clearing transitions. Produce a gap matrix against these docs. Do not assume prior discussion reflects HEAD. Predecessor source map reports Anchor 2.0.0-rc.2 at f424c9fc, web3.js/SDK and Surfpool/PostgreSQL infrastructure; verify manifests, lockfile and tooling before changing dependencies. Preserve compatible predecessor code as in 07.
2. Implement the pure financial math and independent reference model first. Use test vectors in 01 and proof/benchmark gates in 04. Keep all experimental code behind explicit configuration.
3. Implement isolated and cross account schemas together; exercise them with a single market before multi-market stress. Do not silently reinterpret balances from an existing deployment. Use versioned fresh test accounts or an explicit audited migration.
4. Sequence milestones in 04 and execute the corresponding testing gates in 06. At each gate record commit, test commands/output, CU, account count, transaction bytes, loaded data and known limitations. Never declare an invariant proven merely because a handful of tests passed.
5. Stop rollout (not development) on any failed conservation, receipt, oracle, funding, or insolvency test. For unresolved economic policy use a documented conservative fallback; do not silently mint funded cash or weaken risk checks.

## Revision 0.3 — approved amendments and implementation gates

| ADR | Decision | Authority |
|---|---|---|
| ADR-011 | SDK shortlist and signed candidate universe; bounded JIT maker selection at execution, max two executed legs | 01, 03 |
| ADR-012 | Atomic authoritative tick updates; prepare bounded destination pages or reject/rebuild; no delayed index repair | 02, 03 |
| ADR-013 | Closed-quantity trading profit eligibility; loss-only rebasing; separately tagged funding claims | 01, 03 |
| ADR-014 | Three conservation laws, operation-derived reconciliation journal; receipt transitions explicit | 01, 02, 04 |
| ADR-015 | Atomic verified-default gate, prospective claim priority, exceptional profit valuation and certificate invalidation | 01, 03, 05 |

These decisions supersede conflicting v0.2 language and historical predecessor economics. P00 must record ADRs, exact units, route/signature/account versions and reuse matrix. P01 must implement independent reconciliation before optimized financial code. P03 ports JIT selection; P05 qualifies tick-aware JIT; P06 introduces payout gate even before emergency ADL. P08 collective and P09 default paths remain feature-gated until their accounting proofs and integration gates pass. No retrospective fairness promise: ordinary funded payments before detection remain final. Conservative V1 choices: defer funding positive claims while unresolved negative obligations remain; same-market realized category offsets only; no partial pre-credit of distressed margin before ADL; zero temporary default valuation restricts risk without automatically forcing liquidation solely on that discount. These choices require product/implementation review if relaxed. Default claim enumeration, partial ADL and full production capital calibration are still unresolved, not approved shortcuts.

## Source notes (external precedents, not imported semantics)

Checked 2026-12-02. Fermi documents exposure reduction followed by negative-PnL/bankruptcy resolution; its final fallback uses a depositor index haircut. Rivalt borrows the separation, not that haircut. Phoenix and Flint describe backstop plus ADL as safeguards; our emergency ADL is a proposed distinct rule, not a reproduction of their engines. Hyperliquid documents impact-price funding and ranked ADL. Jupiter Lend/Fluid and Uniswap are useful data-structure precedents; none establishes correctness of this design.

- [Fermi liquidation](https://docs.fermi.trade/liquidation/), [bankruptcy/insurance](https://docs.fermi.trade/bankruptcy-insurance/)
- [Phoenix liquidation](https://www.phoenix.trade/learn/how-liquidation-works)
- [Flint perps](https://flint.trade/perps) (public overview; not audited source code)
- [Hyperliquid funding](https://hyperliquid.gitbook.io/hyperliquid-docs/trading/funding), [ADL](https://hyperliquid.gitbook.io/hyperliquid-docs/trading/auto-deleveraging)
- [Jupiter Lend](https://github.com/jup-ag/jupiter-lend), [Fluid contracts](https://github.com/Instadapp/fluid-contracts-public), [Uniswap TickBitmap](https://github.com/Uniswap/v3-core/blob/main/contracts/libraries/TickBitmap.sol)
- [Percolator](https://github.com/aeyakovenko/percolator), [Solana transactions](https://solana.com/docs/core/transactions), [accounts](https://solana.com/docs/core/accounts), [compute budget](https://solana.com/developers/docs/core/fees/compute-budget)

No live repository inspection or CU measurements were performed in preparing this handoff. All performance figures are targets or arithmetic estimates; production parameters and final insolvency waterfall require further validation.
