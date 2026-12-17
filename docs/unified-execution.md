# Unified execution integration

R01, R02 and R03 concluded with approval of the R03 checkpoint. The integration branch starts at `1c42cc8b1b5fc36efa8884b391a8dab21bd8779b` on main. This is its exact merge base with the research checkpoint. Research code is a source of reviewed components and independent fixtures. [Approved handoff](https://github.com/arnabnandikgp/rivalt/blob/9048e17b4f302c3894f9e20e98dfc196f65701bd/research/r03/03-unified-implementation.md) · [Execution specification](https://github.com/arnabnandikgp/rivalt/tree/3e06874c0e9c5234aa5d40897c6817bc25a90d99/research/r02/phase6)

## Account and signing boundary

The `local-unified` test build uses clearing account, cash and intent version 7. A new collateral realm starts empty, with zero outstanding fees and freshly derived accounts on its own genesis. The common SPL vault continues to hold each domain's collateral. The program address alone does not identify the realm. Clients must pin genesis, program and schema. Existing funded deployments keep their binary, vault, owner exits and version-6 clients. An in-place upgrade from a funded older realm is outside this cutover. The local loader upgrade test must upgrade version 7 to the same compatible version and preserve live accounts. A same-cluster parallel release would require a separately authorized program identity and maker controller binding. No balance import or automatic migration instruction is authorized.

For a future voluntary move, an owner cancels or completes orders, settles liabilities and follows the original verified retirement and withdrawal process. The owner may deposit **actually received tokens** in another approved realm. A claim, receipt, disputed default, committed lane or locked residual cannot be copied into a second realm. A future coordinated migration would need a separate reconciled snapshot, disabled source writers, an exactly-once consumption record per entitlement, explicit handling of all defaults/locks and physical relocation of backing before destination spending. There is no administrative copy path in this design.

The schema-7 domain ledger's base active field includes funded participant atoms plus unposted fees. For each market, four canonical fee counters hold unposted whole atoms. If `R` is their sum across the domain, effective participant cash is `base_active − R` and total earned fees are `posted_fee + R`. Physical backing is the sum of the base active, posted fee and physical settlement buckets plus independently identified surplus. Fractions already held in settlement remain with their original owners. Ordinary fills debit owner cash and credit one counter atomically. Actual fee spending validates and folds all four market counters in the same transaction as the transfer. Per-market insurance is immediately entitled to `posted_insurance + floor((carry + pending_market)/4)`. A derived global sum never authorizes spending.

## Financial writer audit

| Operation | Source of spend authority and accounting update |
|---|---|
| Fill and durable chunk | Authoritative plan and signed limits, whole fee once on aggregate gross, reservations enforced, owned cash debit plus deterministic fee counter, atomic exposures, claims, consumed depth and tick movement. |
| Deposit and withdrawal | Owner and complete margin admission, SPL vault deltas, `CashLedger::allocated`, actual owner balance, base active moves by the physical transfer. |
| Collection, payout and withdrawal settlement | Signed claims and exact funded debtor or pool capacity. Reclassify whole backed amounts between base active and settlement. Each may leave unrelated fee counters outstanding. |
| Isolated takeover, collective receipts and ADL | Independently verified transferred exposure, debtor cash, validated cohort cash or funded receipt. Receipt reserve and fractional allocation retain the existing settlement owner. Shared custody writes on these operations remain. |
| Insurance draw, refund and fee sweep | Actual insurance vault, journal, budget and default policy authorize a draw and refund. The insurance sweep alone spends earned fees. Every future fee spend must authenticate the same complete counter set. |
| Risk rows, keeper and cross sessions | Original membership, generation, risk/price, exact normal maintenance and complete cross portfolio checks continue to authorize exposure movement. Indexer values are informative only. |

## Maker integration and execution

A maker keeps its existing governance-approved registration, owner, producer identity, isolated position, base budget, reservations and execution record. For independent capital the firm opens another separately funded registration. Canonical and binding quotations on a lane consume the same bid/ask depth and the same position. Updating one quotation cannot refill another. Retirement and owner withdrawals retain the existing financial checks.

A binding publication is one clearing-owned PDA derived from `["firm", lane]`. Governance and the registration owner enroll it. The owner publishes structural changes or revokes it. An authorized updater can move the anchor within its prevalidated interval using the expected sequence. A signed generation binds the structural terms, side-specific regions, caps, expiration and depth epoch. Both publication clocks must be fresh at execution. Each side supports up to 64 marginal regions. A ladder uses constant marginal prices, while a spline uses an integer per-lot slope within each region. Execution sums the marginal prices of exactly the unconsumed lots. The maker can calculate new parameters privately off chain. Clearing owns the consumption record, admission and settlement. [Pricing implementation](../crates/maker-interface/src/binding.rs) · [Maker kit](../packages/maker-kit/src/index.ts)

| Wallet policy | Signed choice and clearing guarantee |
|---|---|
| Explicit | Sign the exact allocation across the named canonical makers. Refuse if the nominated quantities cannot execute under the signed limits. |
| Strict Best | Sign up to three canonical nominees. Clearing runs the existing bounded search against current inputs and atomically commits its best financially admissible result. An omitted winning risk page refuses the order. A market-wide optimum or exhaustive integer allocation search is outside this contract. |
| BestOfMenu | Sign a separate schema-7 instruction, the ordered registry IDs and generations, up to 16 explicit lot vectors, gross and all-in limits and a fee ceiling. Clearing evaluates those exact vectors against live canonical and/or binding prices. Ties use the deterministic release ranking. |

All three policies execute at most two legs. The trader pays one aggregate rounded fee. The authoritative planner performs the final weighted trader transition and each maker's own price transition. A failed admission, quote, page, generation, nonce, second instruction or settlement rolls back all account changes. Durable orders retain the canonical terms authorized at placement. The shared planner, participant projections and funded accounting accommodate a future wider envelope. Widening the signed vectors, execution accounts, risk coverage and events needs separate qualification. [Selector](../programs/clearing/src/selection.rs) · [Menu execution](../programs/clearing/src/execution/menu.rs)

## Clients and finalized projections

The SDK enumerates funded lanes by clearing owner, discriminator, account size and market, checks the registration and derives each canonical lane, position and quote address. It fences the final coherent read at the registry snapshot slot. The schema-7 SDK accepts the complete market-ID-ordered portfolio, including flat unpaid claims, and prepares reusable participant admission checks. `discoverUnified` samples multiple lot sizes, market depth hints and complementary allocations, admitting makers individually and the trader on aggregate notional. SDK discovery can miss valid allocations. Clearing reads the landing bank independently. The local wallet reads quote, clock, risk, lane and trader data from one bank slot, displays the actual nominees, generations, limits and signed menu or exact split, then signs a v1 transaction with static account keys. Missing winning pages refuse at clearing. [SDK](../packages/sdk/src/unified-execution.ts) · [Wallet](../packages/local-demo/src/trader.ts)

The indexer pairs authorization and route events from the same successful top-level instruction. It verifies fills, lots, notional, fee, generations and the selected fee counter. It checks fee classification against the carry and sweep events, persists rows in the same PostgreSQL transaction as the finalized block watermark, and can resume on its recorded genesis. The account reader reconstructs effective custody from the complete domain market directory at one finalized bank and checks physical backing. The keeper binds an outstanding order's persisted original to its deployment schema, margin, order ID and revision. [Finalized journal](../packages/indexer/src/unified-replay.ts) · [Custody reader](../packages/sdk/src/unified-balances.ts)

## Activation and outstanding gates

| Capability | Boundary |
|---|---|
| Integrated schema-7 financial operations | Available under the explicit `local-unified` test profile. The default artifact retains its financial write gate. Production activation requires an independently reviewed artifact and separately approved genesis, governance, tooling and operational parameters. |
| Canonical, binding ladder and spline | Clearing validates the canonical and binding data with an independently funded lane. Representative maker replay, third-party onboarding, signer custody review and operational acceptance remain outstanding. |
| Sparse menus and arbitrary maker CPI | Sparse block consumption/replenishment, code identity and upgrade policy, default-bank third-party loading and arbitrary CPI failure isolation remain gated. A fresh deployment of the clearing program does not qualify a third-party executable. |
| Funding and durable orders | Existing trusted canonical impact reporting and ordinary durable-order economics continue. New isolated orders use [packed pages](verification/packed-orders.md). Cross orders retain individual PDAs. Neutral pricing for heterogeneous sources and placement/replay of durable binding orders require their own decisions and qualification. |
| Migration | Existing funded realms retain their current programs. No authorized in-place reinterpretation, dual spending path or public deployment. |
| Concurrency | Common vault and risk architecture remain. Shared selected or speculative maker lanes, overlapping pages, and fee-counter collisions can serialize trades. Short synthetic bursts establish scheduling behavior for the fixture. |

The signed runs, builds, independent financial comparisons, proofs and commands are indexed in the [qualification record](verification/unified/README.md).
