# 04 — Core engines, implementation workstreams and verification

[Index](README.md) · Previous: [Instructions](03-instructions-and-transactions.md) · Next: [Operations](05-actors-events-and-keepers.md)

## 1. Component boundaries

The venue should not be implemented as a single handler that performs price discovery, margin, payout, liquidation and custody in one inseparable function. Use pure deterministic math modules, transition plans and thin account adapters. This allows Kani and model-based tests to work independently of Anchor/SVM. Actual mutation remains atomic at clearing instruction level.

```mermaid
flowchart TB
 subgraph PureRust[Pure deterministic clearing library]
  A[Position transitions and fixed point]
  B[Risk engine: isolated and cross]
  C[Settlement and payout engine]
  D[Backstop / default / ADL engine]
  E[Funding math and time accumulator]
  A --> B
  A --> C
  B --> D
  C --> D
 end
 subgraph Program[Solana clearing program]
  F[Account validation and transition planner]
  G[Risk bitmap / tick adapter]
  H[Cash, settlement and receipt adapter]
  I[Oracle and funding snapshot adapter]
  J[Custody SPL adapter]
 end
 F --> PureRust
 F --> G
 F --> H
 F --> I
 H --> J
 subgraph External[Off-chain]
  K[Maker quotes and candidate shortlist]
  L[Keeper and cross candidate index]
  M[Indexer and trader API]
 end
 K --> F
 L --> F
 F --> M
```

| Engine | Owns | Must not own |
|---|---|---|
| Risk calculation and upkeep | Exact E/MM/H, K/X/Y, bucket membership, aggregate bounds, cross certificates, admission | Token vault authority or unilateral profit credits |
| Payout / financial settlement | Cash allocations, signed unsettled PnL, loss collection, profit funding, withdrawal, receipt reserves | Quote selection or fabricated cash based on equity |
| Miscellaneous supporting engines | Funding observations/epochs, execution, backstop/default, market registry, order intents, authorization and events | Independent custody or risk rules that bypass clearing |

The default engine spans both core boundaries. It consumes eligibility and exposure from risk, then must allocate cash and any loss via payout before committing closure. The SDK supplies signed candidate sets and limits; clearing performs bounded execution-time selection and admission, never trusts a preview as proof of solvency. Oracle and funding snapshots are shared input, not mutable per-user fields.

## 2. Risk engine workstream

### 2.1 Pure interface

```rust
// Pseudocode; choose exact checked integer types and scales.
fn economic_equity(position: &Position, market: &RiskSnapshot) -> Result<Quote>;
fn maintenance_surplus(position: &Position, market: &RiskSnapshot) -> Result<Quote>;
fn admission_health(portfolio: &Portfolio, markets: &MarketView) -> Result<Quote>;
fn normalized_key(position: &IsolatedPosition) -> Result<Rational>;
fn tick_address(key: Rational, config: &TickConfig) -> Result<TickAddress>;
fn classify_interval(bounds: TickBounds, side: Side, snapshot: &RiskSnapshot) -> Result<BucketClass>;
fn aggregate_equity(agg: &Cohort, market: &RiskSnapshot) -> Result<Quote>;
fn bound_claims_and_debt(agg: &Cohort, bounds: TickBounds, close: &CloseSnapshot) -> Result<Bounds>;
fn full_portfolio_health(portfolio: &Portfolio, markets: &MarketView) -> Result<Health>;
fn default_aware_health(portfolio: &Portfolio, markets: &MarketView) -> Result<Health>;
```

Avoid dividing to evaluate health: `H = E - MM`, or compare sign-normalized risk key via cross products. Treat rounding exactly as normative contract, not an afterthought. The same math is used by trader, maker and backstop. A quote's collateral reservation is not a separate position. Derive exact K from c/u/B/J/q; optional cache only if validated on mutation. All isolated membership changes occur as part of the position transition. Compressed aggregates Q,W are invariant under equity-preserving settlement, but cash aggregate changes. Separate risk pages and financial ledger hot path only if membership/cash conservation still enforceable.

### 2.2 Indexing and candidate service

On-chain isolated: sparse radix page directory, exact per-page occupancy, bounded cohorts. Directory allocation monotonic initially; off-chain read index maps position IDs to tick identities and vice versa. Scan range for longs K>=X_L and shorts K<=X_S. Full ticks processed first if backstop resources allow; exact member checks for boundary and order-bearing positions. No keeper-provided aggregate trust.

Cross: store a per-market ordered map (e.g. Rust `BTreeMap` or database sorted index) of virtual K to `(portfolio_id, leg, certificate_version)`. Recompute certificate on portfolio changes with verified snapshot or refresh; deduplicate portfolio candidates. Retain active breached set across updates. Track reverse dependencies so a move in any leg's market re-evaluates a flagged portfolio. Rebuild from authoritative accounts periodically, not only events. Certificates optimize discovery, never authorize liquidation. Version each dependency (including flat claims); default gate invalidates affected certificates, enqueue all affected portfolios and fall back to exact individual default-aware valuation. No collective liquidation on invalid assumptions. Temporary zero valuation restricts actions, not automatic forced liquidation solely on that basis. Do not mix cross entries with isolated on-chain aggregate groups.

Example certificate: portfolio has c=3000, BTC +0.1 at 100k, ETH -2 at 3000, SOL +20 at 150, all 5% MMR, no funding. Virtual allocations 1500/1000/500. At BTC 85k, ETH 2500, SOL 150: BTC h=-425, ETH h=1750, SOL h=350; H=1675, candidate healthy. At BTC 85k, ETH 3500, SOL 100: h=-425,-350,-600; H=-1375, candidate liquidatable. Verify sum equals exact health. Any alternative weighting must preserve allocation sum exactly; no false-negative claim under nonlinear margin or profit-discounted maintenance unless rederived.

### 2.3 Performance contracts

- Oracle/funding updates O(1) in trader count, zero position writes.
- Position health O(1) isolated, O(active legs) cross. No loop over all listed markets.
- Existing prepared page membership update bounded page/cohort writes; no global scan. Directory preparation costs bounded radix path and is separated from ordinary fill.
- Full cohort takeover O(1) in member count conditional on aggregate eligibility, reserve and backstop capacity. Actual affected-cohort count and lazy materialization work still scale.
- Risk index can produce a health/distribution view off-chain; it is not a global solvency proof. Never claim all price changes can be atomically processed in one SVM transaction.

## 3. Payout and settlement engine workstream

### 3.1 Pure transition contracts

```rust
fn plan_fill(a: &Position, b: &Position, fill: &Fill, snapshot: &RiskSnapshot) -> Result<FillPlan>;
fn plan_realize_open_loss(position: &Position, mark: &RiskSnapshot) -> Result<Plan>;
fn plan_realize_funding(position: &Position, snapshot: &RiskSnapshot) -> Result<Plan>;
fn plan_collect_loss(account: &Account, pool: &Pool, mark: &RiskSnapshot) -> Result<SettlementPlan>;
fn plan_fund_profit(account: &Account, pool: &Pool, view: &MarketView, requested: Quote, min: Quote) -> Result<SettlementPlan>;
fn plan_withdraw(account: &Account, market_view: &MarketView, cash: Quote) -> Result<WithdrawalPlan>;
fn plan_cohort_takeover(cohort: &Cohort, backstop: &Account, balances: &FundedAllocations) -> Result<TakeoverPlan>;
fn plan_receipt_claim(member: &IsolatedPosition, receipt: &Receipt, reserve: &ReceiptLedger) -> Result<ClaimPlan>;
fn plan_adl_pair(distressed: &Position, opposite: &Position, snapshot: &RiskSnapshot) -> Result<AdlPlan>;
```

Transition plans include independently derived T/S/X journal deltas per market (01 §5), signed exposure and actual funded custody allocation deltas. Check each identity before apply; no global hot counter, no balancing plug. Transition plans include exact deltas for funded allocation categories, signed unsettled obligations, position/base and membership, fees/dust, cap consumption, receipt reservation and events. Reject before apply if any negative funded balance or missing account. Programs never use off-chain calculated PnL as authority. All costs calculated using current snapshot or immutable receipt snapshot. SPL CPI only when physical token movement required.

### 3.2 Local atomic withdrawal condition

For funded profit settlement, `amount<=eligible positive realized category after debt offset` and `amount<=available unreserved pool` in correct market and home custody shard. Apply pool debit and account cash credit together. Check default status/priority and avoid double settling. For withdrawal, check owner, funded free cash, negative obligations, exact current portfolio risk, actual vault balance, ledger allocation, status; update cash/index and token transfer in same transaction. No need to inspect all counterparties. Negative loss collection can be invoked before payout in same transaction if supplied, or asynchronously; no guarantee immediate full settlement.

Use separate signed `unsettled_trading` and `unsettled_funding` obligations instead of automatically crediting cash at fill close. Positive open trading PnL cannot be rebased into eligible claims; loss-only rebase and funding checkpoint preserve W. Enforce current negative obligations and same-market category netting without reclassifying trading gains as funding. Settlement preserves total E and W. Cross negative obligations across markets must use actual cash only once, not per-leg synthetic allocations. Market-specific pools prevent arbitrary cross-market profit funding. No collateral index haircut on unrelated cash.

### 3.3 Default and backstop plan

Atomic default gate: verified unresolved bankruptcy commits DefaultPending and risk_policy_version on authoritative MS/RP before ordinary payouts continue; if fully resolved within same atomic transition no extended restriction. Empty pool only defers payment. Prospective equal priority, no retrospective clawback. Exact default-aware health uses lambda=0 for positive net unsettled PnL of affected markets while unresolved; no forced liquidation solely on temporary haircut; no duplicate impairment after recovery. Separate trading restrictions and settlement gate.

Normal liquidations use committed capital and mark-price takeover, with zero fee in first test version. If E<0 and insurance covers D, inject exact deficit for individual or bound/reserve for cohort. If cohort cannot commit, fallback individual, then ADL if exposure still open and emergency authorization. Keep default stage distinct from takeover: already-flat negative u must be resolved as debt, not by trading phantom base. Pair ADL at bankruptcy price as 01; implement full-pair first with conservative checks, then partial if needed. Compare with Fermi (separate exposure and bankruptcy steps, insurance then depositor socialization) and Phoenix/Flint (backstop and ADL). Our policy targets loss at opposing exposure, not all USDC depositors. Emergency scoped status and explicit claim-cohort fallback only when safe; no guaranteed continuous unrestricted trading.

Important open problem: collective closure accounting needs a complete independent reference model including prior u, rounding, claim reservations, insurance refund, and interactions with external paid profits. Do not ship full cohort generation closure with merely correct aggregate E. First demonstrate the conservative reservation scheme in 01 against arbitrary mixes of cash/unpaid PnL and bankruptcy. If it is too capital-inefficient, optimize later with tighter bounds or explicit funding provenance. No hidden reserve reuse. If complete claim enumeration for residual defaults is not ready, do not implement an arbitrary ratio; restrict affected market and require recapitalization until safe.

## 4. Funding, execution and other components

| Component | Prototype | Later |
|---|---|---|
| Oracle | Authenticated feed + authoritative market snapshot; permissive test age only | Production confidence/freshness calibrated to latency, independent monitoring |
| Funding | Authorized keeper reports impact bid/ask and standardized size; on-chain TWAP accumulator, hourly discrete settlement | Verified approved maker quote logic, completeness proof/aggregation, stronger trust model |
| Maker pricing | Reuse predecessor canonical curves and read-only quote CPI; 3 candidate makers, max 2 executed legs, bounded JIT search; new financial admission | More makers, bounded quote aggregation and lane budgets |
| Order intents | FOK route plus durable limit/stop/reduce-only with generation/nonce | Group-compatible lazy order cancellation after proof |
| Cross portfolios | Packed 16 legs, exact additive margin, off-chain virtual certificates | 32/64/128 legs, packed market risk state, benchmark contention |
| Custody | One physical domain shard, market-specific logical pools | Exclusive cash/settlement lanes and physical vault shards |
| Insurance | Seed + fee share, separate actual vault | Stress-calibrated reserve target and draw policy |
| Backstop | One or more isolated independently funded lanes | Multiple lanes, dynamic budgets, partial cohort takeover research |
| ADL | Full isolated pair, bounded keeper selection, emergency only | Partial slices, fair ranking, cross path if verified |

Add code comments and an ADR: `TODO(funding-trust-v2): replace trusted keeper impact reports with verifiable approved-maker quote evaluation; authenticity alone does not establish completeness.` Funding reporter is scoped, not a general price oracle. Never let a keeper's impact report become risk mark. Experimental freshness not a security feature; enforce explicit profile and forbid relaxed profile for production build/deploy.

### 4.1 Reuse boundary and JIT implementation

Read 07 during P00 at pinned predecessor f424c9fc; verify Anchor 2.0.0-rc.2 rather than downgrade. Port pure curve/selector, shortlist, depth consumption, owner/updater authorization, wallet signing/direct RPC and durability infrastructure; use fresh versioned financial layouts and independent expected values. The selector accepts a pure v0.3 admission callback over complete proposed post-route state (aggregate fees, current funding, all participants, reservations, caps, receipts). At P03 test signed repricing before submission, unlisted candidates, structural epochs and second-leg rollback; P05 extends same tests with actual old/new risk pages and generations. SDK uses bounded destination preparation; missing winning page fails atomically, no inferior silent route. Retain explicit-leg route for performance comparator/fallback with valid signature. P12 compares actual CU/accounts/bytes, fill quality relative to independent bounded optimizer, candidate width and unused locks. Reuse finalized ingestion/manifest and PostgreSQL replay infrastructure but regenerate event/IDL/SDK schema and projections (including closed generations and policy dependencies).

## 5. Implementation milestones / ordering

Companion testing specification: [06 — Test harness and verification](06-test-harness-and-verification.md), especially §10, maps each P00–P13 phase to required unit, differential, Kani, SVM, E2E and load-test gates. Retain the T01–T25 vectors below. Implement tests alongside each milestone; advanced stress is lower priority, but minimum invariant, rollback and default tests gate the corresponding features.

Run each stage as a vertical slice; preserve existing work where compatible. Existing repo baseline must be inspected by implementation agent. Suggested branch naming `ltce/pXX-*`; commit gates not just task checkboxes.

| Phase | Deliverable | Exit criterion |
|---|---|---|
| P00 | Repo survey, ADRs, exact integer units and limits, migration plan | Gap matrix incl 07 reuse, ADR-011–015, verified toolchain, route/schema/signature migration and test baseline |
| P01 | Pure position/financial/risk math + independent reference model | I01–I06/I19–I20 math, independent T/S/X and category journals, nonvacuous proofs, signed rounding, funding/entry transitions |
| P02 | Shared domain, cash allocation, market registry, native MA modes | Deposit/withdraw, market listing without user resize, no duplicated cash |
| P03 | Isolated & cross exact admission + atomic maker fills | Long/short/open/increase/reduce/reverse; JIT01–05/10/12, signed reprice, one/two maker FOK rollback |
| P04 | Authoritative oracle snapshots and trusted funding reporter | Epoch due gate, coverage/fallback, no trader writes, replay tests |
| P05 | Sparse tick pages/directory and indexer | Exact member sums; signed keys, prepare-page slow path, JIT06–09/11, atomic index; cross candidates |
| P06 | Funded loss collection/profit settlement, fee and insurance flows | A/B/C corrected closed-profit lifecycle; category/debt checks; pool shortage vs default; gate and three-law reconciliation |
| P07 | Individual funded backstop + maker/backstop caps | Positive/negative equity, order cancel, insufficient capacity, insurance |
| P08 | Cohort generation closure + materialization | Exact reference equivalence incl signed receipt T/S/X, mixed equity/reserves/refund; no stale use; Kani targets |
| P09 | Emergency ADL + affected-market default state | Gap > bankruptcy; atomic pending/recovery gates, ADL eligibility and journals; no unrelated haircut; exact default valuation |
| P10 | Cross candidate certificates + bounded liquidation session | Hedge false positives, persistent candidate, flat-claim dependencies and policy invalidation, multi-market debt and resume |
| P11 | Durable intents, events, keeper integration, SDK/indexer migration | Reuse predecessor wallet/indexer/keeper transport; replay/restart incl generation and journal, order races, direct withdrawal/cancel |
| P12 | Scaling experiments: shard/packing/lock contention | Report measured CU, tx bytes, accounts, loaded bytes, latency; fixed vs JIT, route quality/prepared page failures; choose initial settings |
| P13 | Hardening: partial ADL, complete-default claims if feasible, formal tests | No unresolved high severity invariant failures; explicit disabled feature list |

Cross schema and exact health ship before collective optimization, so new markets don't force a migration. Cross candidate optimization and liquidation session may be feature-gated until verified. If time constrained, keep safe individual backstop path while group receipt logic is unproven; do not remove financial checks to demonstrate performance. No production launch until insolvency/capacity policies are validated and documented.

## 6. Test vectors and formal verification

Use integer reference math with rational/BigInt off-chain; differential test against checked Rust. For each operation compare equity, exposure, cash categories, claims and dust before/after. Kani proofs are bounded to chosen domains and assumptions; report assumptions/coverage explicitly. Use induction over transitions for conservation. Add proptest/quickcheck for long random sequences; runtime integration tests for account aliasing, actual CPI and rollback. No proof of production safety from local simulation alone.

| Test | Input | Expected |
|---|---|---|
| T01 | Long 0.1, entry 100k, cash 1000, m=.05 | K=90000; liquidation 94736.842...; equality eligible |
| T02 | Short -0.1, same cash/entry | K=110000; liquidation 104761.904... |
| T03 | T01 F=500 | K unchanged; liquidation 95263.157... |
| T04 | Funding settlement G=-50, no q mutation | u/J change, E and W unchanged |
| T05 | Loss collection c->pool and u adjustment | E/W unchanged; Ccash changes; pool funded |
| T06 | A/B/C example 01 | C needs 1050 at 10x; A withdrawal 1500; B/C cash 500/450 and pool 600 at 99k while open; B closes before funding 600, then cash 1100/450 |
| T07 | BTC jump 95k -> 88k in T01 | E=-200; insurance or ADL required; not prevented by ticks |
| T08 | Tick [94700,94800), keys 94720/94750/94790, X_L=94755 | Only last eligible; full group reject |
| T09 | Long tick [90000,90025), Q=50, Y=89990 | Dmax=1750; Rmax=0; exact D from aggregate (all nonpositive) |
| T10 | Same tick, Y=90010 | Dmax=750; Rmax=500; exact per-member mixed results bounded |
| T11 | Same E aggregate 0, individuals +100/-100 | R=100,D=100; reject naive zero liability |
| T12 | Negative K=-1, d=25 | tick=-1, page=-1, offset=63 |
| T13 | Old generation receipt; page reused | old IP resolves historical p/F, no active base; duplicate claim rejects |
| T14 | Funding epoch finalize replay, stale sample, missing side | reject or deterministic degraded zero; no index double increment |
| T15 | Insufficient SB=350, u=500 | settle 350, u remains 150; no credit beyond funded allocation |
| T16 | Vault 10m all allocated, pool=0 | cannot fund profit despite physical vault balance |
| T17 | Bankrupt long 0.1 at 88k, opposite short from 100k | ADL at 90k; winner sacrifices 200; cash collected 1000; no new debt |
| T18 | Cross certificate example §2.2 | Candidate false positive then true breach; no false negatives |
| T19 | Backstop 45 BTC total cap; cohorts 30 & 25 | cannot promise both; second fails or alternative path |
| T20 | Two maker route second CPI fails | all deltas and fees revert |
| T21 | Market listing after MA initialized | existing accounts readable and new slot usable if eligible/capacity |
| T22 | Group closure and order placement race | canonical lock/seq prevents order against closed generation |
| T23 | Claim bound plus refund reserve | fund exactly once; after all materialization, pool delta A_cash+D-R |
| T24 | Cross flat negative obligation, positive funded cash | withdrawal blocked until obligation handled |
| T25 | Stale risk snapshot but fresh other leg | incomplete/stale full portfolio rejected |

Kani harness groups: (a) rational sign and rounding equivalence; (b) isolated tick membership, signed floor and bounds; (c) position/funding/cash transitions and paired net base; (d) reserve and receipt uniqueness; (e) virtual certificates sum and no false negatives; (f) caps/withdrawal/admission; (g) ADL paired reductions and debt noncreation. Prove under bounded input maxima; checked overflow rejection itself tested. Integration tests exercise duplicate account aliases, wrong PDA, unauthorized keeper, replay, races, out-of-order event delivery, fork rollback, stale generations, mismatched custody shards, blocked withdrawals, default recaps. Use malicious keeper and maker mocks.

### 6.1 Additional mandatory financial and routing gates

See 06 §13 for JIT01–JIT12, CONS01–CONS09, PAY01–PAY06 and DEF01–DEF08. Each relevant transition checks all three conservation laws at intermediate states (not only after full scenario), separately signed trading/funding categories, and funded allocation reconciliation. Use 07's predecessor tests as workloads, never old economics as expected output. Default tests remain minimal early gates; large stress campaigns later. P08 must reconcile signed frozen receipt E independently from cash reserves, including insurance draw/refund and write-off journal; P09 full-pair ADL only until partial and cross paths verified. P13 production blockers include complete cohort proof and policy-specific recovery, no haircuts with incomplete denominator.

## 7. Benchmark plan

Use Surfpool/local SVM or target repo's validator harness, capture runtime version and feature set. Benchmark pure math separately from actual transactions. Generate deterministic synthetic accounts and quote states; avoid confusing off-chain CPU measurements with on-chain CU. Save scripts and raw results.

| Dimension | Test matrix |
|---|---|
| Position count | 1k, 10k, 100k; off-chain 1m stress optional |
| Distribution | uniform keys, highly clustered single tick, price drift over wide signed range |
| Shards per side | 1,4,8,16,32 |
| Tick width | market-specific, BTC e.g. $10/$25/$50 |
| Page width | 32,64; compare data size & CU |
| Makers | 1,2 and multiple funded lanes |
| Cross positions | 1,4,16,32,64,128 (latter research only) |
| Market snapshot packing | dedicated, 8,16,32 entries/page |
| Liquidation | single, full tick 10/100/1k/10k members, boundary, mixed bankruptcy, cap exhaustion |
| Keeper load | 100 markets x 30s samples; price refresh skew; candidate bursts |
| Settlement | pool shortage, many same receipt claims, many withdrawals, insurance CPI |

Measure median/p95/p99 CU, tx packet bytes, number of named and writable accounts, loaded account bytes, throughput under actual concurrent submissions, account-lock/retry failures, allocation/rent cost, time from breach to committed takeover, time from claim to funded payout, and fraction of cross candidates false positive. Include worst-case two-maker reversal, fresh page preparation, stale-generation close + new order, multi-market cross liquidation, default path. Baseline naive per-position update and off-chain-only discovery. Target zero position writes per price/funding, O(1) group commit in member count, v1 <=64 accounts and <=4096 signed bytes, CU below runtime cap with headroom; choose actual budgets after measurement, not assumed. Single cash ledger/settlement pool may dominate contention before risk pages; measure and prioritize exclusive lane partitioning. If packed snapshot updates block hot trading reads, dedicate hot markets or use smaller pages.

## 8. Required ADRs and production blockers

ADR-001 integer units, rounding/dust and max bounds; ADR-002 custody shard/ledger exclusivity; ADR-003 directory occupancy semantics (allocated superset); ADR-004 exact funding boundary/zero fallback; ADR-005 cross eligibility and admission policy; ADR-006 group reserve/refund contract; ADR-007 backstop and ADL trigger, ranking fairness and price; ADR-008 default claim enumeration and market/domain restriction; ADR-009 freshness profiles and guardian powers; ADR-010 migration/versioning.

Unresolved before real capital: measured CU/concurrency, production freshness and funding manipulation resistance, backstop/insurance stress calibration, complete default claim handling or explicit published emergency restriction, fair ADL selection, cross-market contagion, auditing/Kani coverage and independent security review. This handoff is a proposed research spec, not a claim these blockers are already resolved.


### Revision 0.3 ADR additions

ADR-011 through ADR-015 listed in README are normative. Before writing financial adapters, P00 records precise category netting/claim eligibility, policy/epoch and signature version semantics, receipt journal representation and default recovery limitations. No old admission or payout function wholesale reuse. Open questions: conservative JIT page bounds under near-flat positions, actual measured candidate width, default claim completeness and late claims, cross default restrictions/partial ADL, production parameters. Use bounded explicit route and individual backstop when optimized paths cannot be safely qualified.
