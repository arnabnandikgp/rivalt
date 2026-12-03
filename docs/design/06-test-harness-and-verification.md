# 06 — Test harness, financial verification and scalability experiments

**Revision:** 0.3 · Companion to the clearinghouse handoff · 2026-12-02

[Index](README.md) · [Implementation milestones](04-core-engines-and-implementation.md)

## 0. Mandate and scope

Build the testing infrastructure alongside the clearing engine, starting at P00/P01. This document elaborates, not replaces, the P00–P13 roadmap, T01–T25 vectors in 04 and I01–I23 invariants in 01. The latter remain normative. Test names/paths and commands below are proposed contracts for the implementation agent; inspect the actual repository first, pin compatible versions and record deviations. No current implementation or test results are asserted here.

User priorities: first establish happy-path financial correctness and complete operational bookkeeping, then characterize scaling in trader count, order count, maker count and market count. Advanced bankruptcy, ADL, insurance exhaustion and cascade experiments are lower priority. However basic fail-closed checks, rollback, collateral conservation and a minimal negative-equity test are required as soon as their respective feature exists. Do not ship an implemented adverse path without its minimum safety tests. Defer advanced scenarios and disable unverified features, not safety invariants. Production remains blocked on the existing insolvency and security gates.

### Priority and test classification

| Priority | Meaning | Examples |
|---|---|---|
| A | Required at first applicable phase | Exact math, normal fills, registration, custody, authorization, rollback, no unfunded cash, basic failure cases |
| B | Performance experiments and broadened functional coverage | 1k–100k users, many orders/markets, concurrent maker lanes, risk pages, keeper throughput |
| C | Extended adverse/economic stress | Cascades, adversarial quote reporter, cross-domain contagion, partial ADL, exhaust-all-reserves |

Test layers: U = pure Rust unit; D = differential/property/state machine; K = Kani bounded proof; S = compiled SVM instruction/transaction integration; E = full RPC/service E2E; L = load/benchmark. A scenario may require several layers because proving arithmetic is not proving runtime authorization. Negative tests for normal instructions (wrong signer, bad PDA, insufficient funds, stale input, overflow) are priority A, not deferred crisis tests.

## 1. Harness architecture

```mermaid
flowchart TB
    SC[Scenario DSL and deterministic workload generators]
    SC --> REF[Independent exact reference ledger]
    SC --> CORE[Production pure Rust clearing core]
    SC --> SVM[LiteSVM compiled program adapter]
    SC --> RPC[Surfpool RPC / services adapter]
    SC --> LOAD[Concurrent Agave validator / target runtime driver]
    CORE --> K[Kani bounded proofs]
    REF --> CHECK[Canonical state comparison and invariants]
    CORE --> CHECK
    SVM --> CHECK
    RPC --> CHECK
    LOAD --> MET[Latency / CU / lock / throughput collector]
    CHECK --> ART[Reproducible run artifacts and CI gates]
    MET --> ART
```

Use a **single shared scenario vocabulary**, not one giant test executable. Rust core and reference model can run without any Solana dependency; SVM adapter executes actual compiled program; TypeScript RPC adapter uses existing generated SDK and actual instructions, not private state mutators. Each backend implements only supported capabilities and reports unsupported tests rather than silently passing. Scenario expected outcomes may be mathematical exact values, explicit rounding outcomes, state deltas, or required error codes. Keep golden values independently derived. Do not use the production risk calculation as the test oracle.

### 1.1 Proposed repository layout

```text
crates/
  clearing-core/                  # production deterministic financial math
    src/{position,risk,funding,settlement,default,rounding}.rs
    tests/                       # small unit/property tests as appropriate
    src/proofs/                  # cfg(kani), calls real production functions
  reference-ledger/               # independent rational / BigInt state machine
  testkit/                        # actor fixtures, action schema, assertions, seeds
programs/                        # existing clearing, aggregator, makers
  ...                            # do not rename unnecessarily
tests/                           # adapt to existing workspace layout
  vectors/                       # versioned JSON, decimal integer strings
  svm/                           # Rust LiteSVM compiled-program tests
  e2e/                           # TypeScript SDK/RPC scenario driver
  scenarios/                     # financial, lifecycle, funding, isolated, cross, operations
  workloads/                     # seeded load generation and profiles
  regressions/                   # minimized counterexamples and bug reproductions
  fixtures/                      # deterministic oracle, quotes, mints, test-only programs
  scripts/                       # start/reset environment, run suites, summarize metrics
  reports/                       # schemas and small committed baseline manifests
```

Avoid creating duplicate test harnesses per program; maker and aggregator use common fixtures. Keep generated big traces and account dumps in CI artifacts, not git. Preserve existing Surfpool integration tests and add the new scenario layer around them if they are suitable. Do not require replacing the existing SDK or test runner.

### 1.2 Tool allocation

- Native Rust unit tests: position transitions, risk, funding, signed rounding, settlement planning, allocations, receipt math, caps. Milliseconds to seconds, no RPC.
- `proptest` (or already installed equivalent): constrained arbitrary states, boundary-biased generators, stateful action sequences and shrinking. Test invalid actions too; assert no state delta on rejection.
- Kani: symbolically verify production pure functions with bounded integers and explicit assumptions. No attempt to prove the validator, concurrency, keeper fairness, token program or whole exchange in one harness.
- LiteSVM: primary fast compiled SBF instruction/transaction tests, real token CPI, owner/signer checks, address/seed validation, multi-instruction rollback, time manipulation. Load actual .so artifacts. Direct account fixtures allowed for narrow tests; lifecycle tests must create state via real instructions.
- Mollusk optional: isolate instruction-level CU, explicit account arrays, useful microbenchmarks. Do not maintain a duplicate integration suite merely to use it.
- Surfpool: actual RPC-driven SDK, multiple programs, indexer and Postgres, keeper services, websocket/event behavior and reproducible E2E. Reuse existing stack after verification.
- Agave local validator or target-runtime staging: concurrent submissions, writable locks, fees, retries and confirmation latency. Do not infer real scheduler throughput from sequential LiteSVM or a simulator that serializes work. Verify target feature set and scheduler. No real-capital deployment.

Sources for tooling (consult pinned compatible versions): [Kani usage](https://model-checking.github.io/kani/usage.html), [Kani proof bounds](https://model-checking.github.io/kani/reference/attributes.html), [LiteSVM](https://solana.com/developers/docs/tools/litesvm), [Mollusk](https://solana.com/developers/docs/programs/testing/mollusk), [Solana Foundation testing strategy](https://github.com/solana-foundation/solana-dev-skill/blob/main/skills/solana-dev/references/testing.md). Do not blindly adopt the latest dependencies.

## 2. Scenario runner and environment

### 2.1 Actors and fixture builder

Use named deterministic test identities: governance, risk guardian, funding reporter, unprivileged keeper, trader A/B/C, delegates, makers M0/M1/M2, backstops L0/L1, insurance funder and malicious/unapproved signer. Derive keys from test-only seeds (never production key material). Each actor has an explicit wallet SOL balance and USDC token account, all mint supply introduced by a known fixture mint authority. Record initial balances; airdrop SOL only for fees/rent, never confuse it with collateral. On-chain normal tests use canonical PDA derivations from the SDK, with independent seed checks.

Default world: one USDC domain, physical shard 0, BTC/ETH/SOL registered optionally, 2 bps taker / 0 maker, fixed lot/price scales, configured MMR/IMR, quote depth and expiry, two funded makers by default (three for JIT regression), two funded backstops, seeded insurance. Use zero fee only for the explicit math vectors that assume it; run fee-inclusive variants separately. Keep all values parameterized by the ADR-defined units. Empty initial state test must bootstrap protocol/domain/markets through real instructions. Never assume markets are ready before insurance/capacity initialization. Fixture variants: isolated-only, cross-enabled, multi-market, no pool funds, no insurance, small cap, many users.

### 2.2 Logical clock and oracle

No tests should sleep for an hour. Backend owns logical `slot` and `unix_timestamp`, advanced explicitly and independently where supported. Test-only oracle program publishes authenticated test snapshots via fixture API, respecting configured feed owner, freshness and confidence rules. Actual production adapter is tested with suitable verified feed fixtures; mock adapter prohibited outside test profile. Use `LOCAL_DEV_RELAXED` as specified in 05 (600s/4000 slots oracle, 120s/800 slots quote/report). Configure shortened 60s/300s funding epochs with matching sample/hold/grace; run boundary tests with both slots and seconds and a strict profile. Do not let relaxed freshness bypass due-epoch gate. Test-only clock warp is not production logic. RPC E2E use explicit controlled clock where supported, otherwise bounded wait against actual timestamps and observable readiness, not arbitrary sleeps.

### 2.3 Action vocabulary and adapter contract

```rust
// Illustrative, not required exact source API.
enum Action {
    ListMarket { market: MarketSpec },
    CreateMargin { actor: ActorId, mode: MarginMode },
    Deposit { actor: ActorId, atoms: u128 },
    AllocateIsolated { actor: ActorId, market: MarketId, atoms: u128 },
    RegisterMaker { maker: ActorId, market: MarketId, cap: Lots },
    CommitBackstop { actor: ActorId, market: MarketId, cash: u128 },
    TopUpInsurance { market: MarketId, atoms: u128 },
    PublishOracle { market: MarketId, price: Price, slot: u64, ts: i64 },
    SampleImpact { market: MarketId, bid: Price, ask: Price, sequence: u64 },
    FinalizeFunding { market: MarketId },
    ExecuteBest { user: ActorId, signed_candidates: Vec<MakerId>, bounds: OrderBounds },
    ExecuteExplicit { user: ActorId, legs: Vec<FillSpec>, limit: Price },
    RepriceMaker { maker: ActorId, quote: QuoteSpec },
    RealizeOpenLoss { actor: ActorId, market: MarketId },
    RealizeFunding { actor: ActorId, market: MarketId },
    RecordDefaultPending { market: MarketId, evidence: DefaultEvidence },
    PlaceOrder { actor: ActorId, spec: OrderSpec },
    CancelOrder { actor: ActorId, id: OrderId },
    CollectLoss { actor: ActorId, market: MarketId },
    FundProfit { actor: ActorId, market: MarketId, requested: u128, min: u128 },
    Withdraw { actor: ActorId, amount: u128 },
    LiquidateCohort { cohort: CohortId, backstop: ActorId },
    Materialize { actor: ActorId, receipt: ReceiptId },
    // Include all other handlers from 03 as they ship.
}
trait ScenarioBackend {
    fn apply(&mut self, action: &Action) -> Result<Outcome, HarnessError>;
    fn snapshot(&self, scope: Scope) -> Result<CanonicalState, HarnessError>;
}
```

Actual RPC backend asynchronous; trait is conceptual. Distinguish expected program errors from harness infrastructure failure. Scenario runner must record input action, seed, pre/post state, transaction signature/status, error, events, CU and elapsed time. Every rejected action compares relevant account data and token balances before/after (except expected payer fee, blockhash/clock or unrelated writes). Failed transaction logs are not committed events. For concurrent cases compare against a legal serialization of confirmed outcomes; do not impose the request submission order as execution order.

### 2.4 Canonical snapshot and invariant monitor

Build a read-only canonicalizer independent of the program's reported equity. Decode actual accounts, validate metadata and convert to exact signed quote/base quantities. Include:

- Domain/shard vault token balances, cash ledger allocations, user/maker/backstop cash, receipt reserves, fees, insurance (separate physical asset), unallocated funded pools and dust. Count disjoint categories once; don't sum a ledger subtotal and its component accounts twice.
- Position q/B/J/u_T/u_F/c, cross flat claims, open-order reservations, current oracle/funding state, reference membership and generation. For historical positions resolve economically closed state using immutable receipt; physical PDA bytes may still show old q.
- Per-market net signed exposure, tick Q/W/cash and exact occupancy; recompute from active members. Directory is allocated-page superset, not exact per-tick occupancy. Include overflow cohorts, caps, generations, receipts and finalized refunds.
- Per-market T_active from full unsettled economics at common mark, T_receipt from signed frozen remaining entitlement, T_other from explicit nonduplicated obligations; S from disjoint settlement allocations; X independently from typed journal source events/actual transfers. Assert T-S+X=0, not recompute X as difference. Include market status/epoch/policy version, flat dependencies and eligible vs ineligible profits.
- Economic entitlement, eligible admission collateral, withdrawable cash, and H independently recomputed. Never conflate those three balances.
- Orders with remaining lots, nonce/generation, outstanding reservation; event correlation and entity sequences.

At each deterministic step in small scenarios evaluate all relevant I01–I23; for large load runs verify local transition checks for every outcome and periodic full reconciliation at quiescent checkpoints. A reduced sample is not evidence for full-market conservation. Use consistent finalized checkpoint or stopped workload, not non-atomic RPC reads across moving slots. Record slot/version for each snapshot. Preserve real token transfer fee assumptions (USDC standard mint in prototype).

```mermaid
sequenceDiagram
    participant R as Runner
    participant M as Independent reference
    participant S as SVM/RPC backend
    participant C as Canonical reconciler
    R->>M: Apply action and compute expected result
    R->>S: Execute same economic action
    S-->>R: Receipt / result / actual deltas
    R->>C: Compare normalized state and events
    C->>C: Check applicable invariants
    C-->>R: Pass or replayable failing trace
```

## 3. Independent mathematical reference and financial tests

Use rational/BigInt off-chain. Implement 01 from equations, not by importing production math helpers. Use an exact economics layer and an independent discretization layer implementing agreed ADR-001 rounding/dust policy; compare atom-exact where defined, otherwise check the explicit rounding interval and reconciled dust, never a blanket epsilon. Reference state tracks signed u_T/u_F and open/closed obligations separately; independently models journal reason and deltas at each committed step, signed receipt entitlements, default policy and claim eligibility. Test fee and funding effects explicitly. Define all vector inputs and expected outputs in canonical integer strings or rationals; no JS floating point for financial values.

### 3.1 Core formula catalog (priority A)

| ID | Test case | Expected result | Layers | Invariants |
|---|---|---|---|---|
| F01 | Long and short equity at entry/up/down | E=c+u+qP-B-qF+J, correct signs; flat q=0 retains u | U,D,K | I03,I05 |
| F02 | Long/short liquidation at exact equality, one atom either side | H<=0; K comparison with sign-normalized denominator agrees | U,D,K | I05 |
| F03 | T01/T02/T03: .1 BTC, entry 100k, cash 1000, MMR 5%, F=0/500 | K 90k/110k; thresholds 94736.842…/104761.904…; long F=500 threshold 95263.157… | U,D | I05,I06 |
| F04 | Open, add same side at different price, partial reduce, fully close, reverse both signs | Exact q/B/J/u, allocated cost and dust; flat B=J=0 | U,D,K | I03,I04 |
| F05 | Funding settled before q changes | No charge on newly added exposure for previous funding; no duplicate realization | U,D,K,S | I06,I11 |
| F06 | Negative-only trading rebase, funding realization and eligible collect/pay | E and W invariant modulo explicit dust; category provenance and cash/pool deltas correct; positive open U never payable | U,D,K,S | I01,I02,I06,I07,I19,I20 |
| F07 | Same fill, two sides, valuation at arbitrary mark | Pair economic equity conserved before fees; net q unchanged | U,D,K | I02,I03,I04 |
| F08 | Fee 2 bps and maker 0, tiny fill / rounding / multiple route legs | Aggregate taker fee rounded once per route; allocation sums to exact collected fee | U,D,S | I02 |
| F09 | IM vs MM, rising leverage, risk-reducing action below IM | Maintenance economic health and stricter admission distinguished; no risk increase below IM | U,D,K,S | I10,I16 |
| F10 | Positive unpaid gain and negative flat claim | No borrowing unpaid gain; no withdrawal around negative obligations | U,D,K,S | I01,I10,I12 |
| F11 | Signed extremes, max lot/price/F, zero and negative key, q=0 | Checked error or valid result; no wrap/panic, flat excluded | U,D,K | I05,I16 |
| F12 | Cross positions of mixed signs, shared cash, multiple flat claims | Exact sum across all legs, cash counted once, no missing leg | U,D,K,S | I10,I12 |
| F13 | Virtual certificate sum; negative virtual allocations; rounding residual | sum h=H; H<=0 implies some h<=0 for additive model | U,D,K | I12 |
| F14 | Same market funding common increment, equal/opposite aggregate q | Net pending funding zero before explicit rounding dust | U,D,K | I03,I11 |
| F15 | Maker quote reservation, fill cap, fees, reduction | Admission based on actual post-state including reserved obligations | U,D,K,S | I14,I18 |

### 3.2 Worked golden lifecycle — A/B/C (T06)

On 2026-12-02 the owner selected the existing v0.3 account roles for the signed scenario. Relay each opposing pair through an independently funded neutral maker in one atomic transaction at the same price. Verify the maker finishes each pair flat and record both aggregate taker fees. Keep the direct three-account example below in the independent reference ledger. Document the separately funded fee budgets and actual balances for each profile.

Zero fee and funding fixture, 10x initial leverage, 5% MMR. A/B each deposit 1000, A long .1 BTC vs B short at 100k. Price 105k, A closes against C with C deposit 1050. Verify A q=0, u=500; B remains -.1 with economic E=500. Collect B loss (cash 500, adjusted basis); fund A from market pool; A cash 1500; withdraw 1500. Vault 1550. Move oracle to 99k; collect C loss 600; B cash stays 500, U=+600, E=1100, C cash 450 and pool 600. Assert funding B open trading profit fails/no-ops. B closes .1 against C at 99k (both flat), realizes trading claim 600; fund B from pool, B cash 1100, C cash 450, pool 0. Net base zero and total lifetime A/B/C PnL +500/+100/-600. Compare T/S/X at each step: after collecting B 500/500/0, after paying A 0/0/0, after collecting C 600/600/0, after paying closed B 0/0/0. At every step compare W, cash_sum, membership, pool and funded allocations. Repeat with normal fees, separately computed values; never assert zero-fee numbers for fee-on scenario. Run U/D against core, S against actual program and E through SDK/keeper.

### 3.3 Funding and oracle tests

| ID | Scenario | Required observation | Layers |
|---|---|---|---|
| FU01 | Impact bid 100140, ask 100340, index 100000 | Premium +14 bps; zero if index within bid/ask spread; negative when both below | U,D,S |
| FU02 | Constant and piecewise premium, irregular sample spacing | Exact time-weighted integral, bounded sample hold, valid coverage | U,D,K |
| FU03 | Missing side, missing coverage, stale report, crossed quote | Defined reject/degraded behavior, no arbitrary premium | U,S |
| FU04 | Before/during/after epoch boundary; missed multiple epochs | Due gate; deterministic finalize once; no retroactive q change | U,D,K,S,E |
| FU05 | Positive and negative capped rate, shortened epoch duration | Correct 8h convention and proportional duration; exact common DeltaF | U,D,K,S |
| FU06 | Unauthorized/duplicate/out-of-order report; wrong oracle owner, zero price, invalid confidence | Reject, no accumulator or risk mutation | S,E |
| FU07 | Oracle/funding changes with 1/100/10000 positions | Only declared market/funding accounts change, no IP/MA/tick writes | S,L |
| FU08 | Mock clock vs strict profile; exact age boundary in seconds and slots | Both constraints honored; mock/relaxed deployment guard | S,E |

Trusted keeper reports are intentional V1. Test authenticity, depth fields, freshness, monotonicity, bounds and deterministic arithmetic; do not claim report completeness or economic executability proven. Future migration TODO(funding-trust-v2) retains stronger validation test backlog.

## 4. Risk indexing, cross certificates and liquidation correctness

| ID | Scenario | Assertion | Layers / priority |
|---|---|---|---|
| R01 | K=-1, width 25, 64 ticks/page; exact multiples and positive keys | tick=-1, page=-1, offset=63; Euclidean floor; canonical PDA | U,D,K,S / A |
| R02 | Sparse signed pages across wide ranges; price 60k→120k | Only prepared pages allocated; price move never allocates pages | S,E,L / A/B |
| R03 | Insert, remove, resize, move within/across page and side; q=0 | Recomputed Q/W/cash/count equal active members; exact page bits | U,D,K,S / A |
| R04 | Page preallocated but empty; first/last member | Directory remains allocated superset; page bit exact; no ghost exposure | U,D,S / A |
| R05 | [94700,94800) keys 94720/94750/94790 at X_L=94755 | Only last liquidatable; full cohort rejects; mirror short endpoints | U,D,K,S / A |
| R06 | Price/funding/ uniform MMR change only | Keys fixed; direct health comparison agrees; no reindex | U,D,K,S / A |
| R07 | Settle funding/negative PnL without changing q | W unchanged; cash_sum updated where needed; no membership churn unless rounding changes interval | U,D,K,S / A |
| R08 | Cluster 1000 users same tick across shards/cohorts | Deterministic mapping, no double counts; cap enforced; aggregate exposure conserved | S,L / B |
| R09 | Cross virtual BTC breached but ETH offsets; then other market moves | False positive not liquidated; persistent candidate rechecked; no missed full breach | U,D,K,E / A |
| R10 | Add/remove cross leg, negative flat u, optional refresh | Certificate version invalidated, allocations sum effective C; off-chain index rebuild consistent | D,E / A |
| R11 | Cross missing/duplicate/stale market entry; market listing | Exact full check rejects missing input; no list-wide iteration | S,L / A/B |
| R12 | Cross risk snapshot packed 8/16/32 entries vs dedicated | Identical canonical health for same snapshot; freshness per entry | S,L / B |
| R13 | Fully breached, all positive residual, funded backstop | Atomic Q transfer and generation advance; no member PDA writes; exact receipt claim | U,D,K,S,E / A when P08 |
| R14 | Rebound before commit, wrong generation or live orders | Reject full cohort safely; individual fallback when applicable | S,E / A when P08 |
| R15 | Materialize in arbitrary order, retry, price/funding after close | Historical p/F fixed; no new funding; claim exactly once; refund exact | U,D,K,S,E / A when P08 |
| R16 | Cohort with positive and negative equity, bound reserve | Actual D/R bounded, cash allocations backed; defer broad stress but minimum mixed case mandatory | D,K,S / A when P08 |

For cross certificate test generator use signed virtual collateral and include negative flat obligations in effective C. Under current additive model, `H=sum h_j` and nonpositive total implies at least one nonpositive leg; all-flat negative debt needs separate queue because no active leg. Do not assert no false negatives for nonlinear/tiered models. Keep candidate breached-set persistent across unrelated market updates and deduplicate portfolio IDs; an untrusted index never authorizes liquidation. Test exact boundary when fixed-point quantization could otherwise miss candidates. Kani proof on conservative rounding must use canonical integer policy, not float.

## 5. Bookkeeping and SVM integration catalog (priority A)

Every handler in 03 gets at least one happy path, one authorization/identity negative case and one applicable financial/error case. Build a coverage manifest `{handler, phase, cases, invariants, event_names, backend, status}`; no handler counts as covered because a high-level test incidentally calls it without assertions. For normal actions compare expected write set, actual account diffs, token deltas and committed events.

| ID | Handler family / scenario | Checks |
|---|---|---|
| BK01 | initialize_protocol/domain; grant/revoke role | canonical IDs, version, mint/authority, duplicate init, expired/unauthorized role |
| BK02 | list_market/configure/status | stable ID; pending non-trading; safe cross eligibility; reject unsupported changes; old accounts remain valid |
| BK03 | create_margin, isolated child, cross slots, delegates | owner/kind/mode/capacity; duplicate/foreign IDs; no delegate withdrawal by default |
| BK04 | deposit exact USDC, multiple deposits, zero/dust, wrong mint | source debit=vault credit=ledger credit; wrong signer/token owner/authority rejected |
| BK05 | allocate/deallocate/transfer internal | sum cash conserved; no token CPI intra-shard; margin gates; across shards actual backing transfer if enabled |
| BK06 | withdraw free cash; partial/full; below margin; negative u | token CPI and allocation delta atomic; no unrelated cash; recipient validated by policy |
| BK07 | maker registration, approved quote program, funded lane | maker/governance auth, wrong CPI, unfunded cap rejected; deposit before trading |
| BK08 | backstop registration/commitment/withdrawal/cooldown | exclusive funded budgets, no premature withdrawal, cap changes not below commitments |
| BK09 | insurance seed/top-up/sweep/draw | actual token custody, fee shares reconcile; draw only authorized verified deficit/reserve; no double count |
| BK10 | execute_route/apply_fill one/two-maker | signed user intent, actual limits, maker depth/cap, exact fee, net base, zero token movement on ordinary fill |
| BK11 | second maker failure after first mutation | full transaction rollback: q,B,J,u,c, fees, pool, order and tick state unchanged; payer fee exception |
| BK12 | order place/replace/cancel/execute/trigger | reservation lifecycle, partial intent remaining lots, reduce-only, expiry, signed limits, nonce and generation |
| BK13 | loss collection, profit settlement, settle_and_withdraw | partial min logic; pool/shard/market identity; atomic bundle; no cash creation |
| BK14 | $10m fully allocated with pool=0; u=500, pool=350 | no funding from gross vault; fund 350 only or fail if min higher; unpaid remains 150 |
| BK15 | close_empty_account, recreate identity | only flat/no cash/claims/orders/receipt; incarnation/replay safe; rent accounting |
| BK16 | risk page/cohort preparation | canonical page, bounds, owner, no false occupancy, competing prepare idempotency or expected retry |
| BK17 | exposure-budget rebalance | sum budgets <= global max; reject below committed exposure; no same capital double reserved |
| BK18 | duplicate accounts / aliases / malformed data / wrong version | fail closed even if total math superficially valid; no unintended writes |
| BK19 | listing new market after user and maker exist | open new leg from existing cross account without layout rewrite; old positions still valid; isolated child creation |
| BK20 | flat negative claim and stale-generation withdrawal/order | cannot erase debt or reuse closed exposure; receipt materialization exact |

Use actual CPI-compatible maker mocks that can intentionally fail, return malicious invalid quote/depth or try wrong account ownership. Test SPL token program CPI success/failure and atomic rollback; tests using direct account balance injection do not replace bookkeeping tests. Test signatures with verification enabled. Use generated SDK transaction builders to catch serialization, PDA derivation and ALT/address budget issues; assert expected program errors, not just any failure. Separate order-count workload from position-count workload: one net position per market may have many live orders. An unfilled order is not open interest; reserved margin is not an additional position.

## 6. Kani proof plan

Keep proof harnesses small and tied to real functions. Start P01 with scalar/small-pair properties; compose transition preservation proofs later. Use `#[cfg(kani)]`, `#[kani::proof]`, symbolic inputs, precise `kani::assume` matching reachable state and checked-result assertions. Record domain bounds, integer scales, loop unwind and tool versions. Check reachability/nonvacuity with supported cover facilities or concrete witnesses; do not assume the desired result. Timeouts/unwinding failures are inconclusive, never pass. Prove rejection of overflow separately from correctness on valid bounded inputs. Extract counterexamples to regression tests. Kani is not a throughput or whole-program scheduler proof.

| Proof ID | Target property | Phase |
|---|---|---|
| K01 | Signed canonical floor, rational comparison and H eligibility for both sides; q=0 rejected for risk key | P01/P05 |
| K02 | Checked arithmetic bounds; no successful overflow/wrap; fee/dust rules | P01 |
| K03 | Open/add/reduce/reverse and pair sum q/equity conservation before fees; cost allocation exact within rounding | P01/P03 |
| K04 | Realization and cash settlement preserve E,W,q; funded pool transfers conserved | P01/P06 |
| K05 | Funded allocation transfer and debit; withdrawal postconditions, no unpaid gain mint | P02/P06 |
| K06 | Admission/cap checking incl reservations; accepted risk increase satisfies policy | P03/P07 |
| K07 | Funding delta pair cancellation, epoch transition at most once, no retroactive checkpoint | P04 |
| K08 | Tick add/remove/move, occupancy and aggregate preservation for bounded members | P05 |
| K09 | Interval soundness; full tick implies each member eligible; short/long endpoint rounding | P05 |
| K10 | Bankruptcy and positive residual bounds, all-positive/all-negative exact sum, mixed reserves | P07/P08 |
| K11 | Cohort takeover preserves exposure and cash allocation, closure only with successful reserve/cap plan | P08 |
| K12 | Generation/receipt materialization uniqueness, remaining count/reserve monotonic, refunds conserved | P08 |
| K13 | Paired full ADL reduces equal/opposite q; no new debt or unfunded credit under defined assumptions | P09 |
| K14 | Cross H sum and certificate candidate guarantee for bounded active legs and signed virtual allocations | P01/P10 |
| K15 | Bounded order reservation, remaining quantity, replay and cancel/execute transitions | P11 |
| K16 | Default payout factor only from complete cohort; claim uniqueness, reserved balance not exceeded | P13 if enabled |
| K17 | Operation-derived T/S/X delta conservation (including open/flat categories and independent journal); nonvacuous accepted transitions | P01/P06 |
| K18 | Positive open gain never payable; loss-only rebase/funding tag/category offset preserves W and eligibility provenance | P01/P06 |
| K19 | Signed receipt T and reserve S independently conserved across generation commit/materialize/write-off/refund | P08 |
| K20 | Default valuation monotonic, full negative recognition, gate/status and policy version transitions; no double impairment | P06/P09/P10 |
| K21 | Bounded JIT selector respects signed candidates and limits; actual destination pages complete before any commit (pure plan) | P03/P05 |

Example shape (adapt actual functions and bounds; not runnable as written):

```rust
#[cfg(kani)]
#[kani::proof]
fn funded_transfer_conserves_allocations() {
    let cash: u64 = kani::any();
    let pool: u64 = kani::any();
    let claim: u64 = kani::any();
    let requested: u64 = kani::any();
    // Assumptions encode actual domain limit, not the property being proven.
    kani::assume(cash <= MAX_QUOTE && pool <= MAX_QUOTE);
    let result = production_plan_fund(cash, pool, claim, requested);
    if let Ok(plan) = result {
        assert!(plan.paid <= claim && plan.paid <= pool && plan.paid <= requested);
        assert_eq!(u128::from(plan.cash_after) + u128::from(plan.pool_after),
                   u128::from(cash) + u128::from(pool));
        assert_eq!(plan.claim_after, claim - plan.paid);
    }
    // Separate proof: feasible inputs produce success; invalid or overflowing inputs fail safely.
}
```

Avoid an always-reject implementation passing preservation assertions: include liveness/success properties for valid feasible inputs and concrete success vectors. For proof of whole transition conservation start from valid pre-state, prove accepted next state valid; SVM integration checks adapter actually applies the exact plan atomically. Record if mocks/stubs omit important behavior. Use `cargo kani --harness <name>` for targeted iteration; retain actual proof inventory and outcomes.

## 7. End-to-end suites and service contracts

E2E uses actual deployed clearing, aggregator, approved makers, mock oracle, token program, SDK, quote router, keeper and indexer/Postgres. Use real instruction paths. Run small deterministic worlds for CI, large worlds separately. Each scenario may have a core-only and SVM sibling. Run keeper actions both manually (deterministic assertions) and through service scheduling (liveness/restart). Observe confirmed state and final reconciliation; API state is not financial authority.

| ID | Scenario | Assertions | Priority / phase |
|---|---|---|---|
| E01 | Bootstrap USDC domain; market; register users/makers/backstops; seed insurance | All account identities/balances/events match; old accounts can add new market | A / P02–P03 |
| E02 | Open long and short, add, partial close, reverse, close; one/two-maker routes | Actual quote/SDK path; exact health, caps, fee allocations | A / P03 |
| E03 | Controlled oracle moves and funding interval; no trade required for funding | Accepted samples, epoch finalization, no member writes, keeper recovery | A / P04 |
| E04 | A/B/C counterparty replacement, collect open losses, settle closed A, withdraw, price reversal, close B before funding | Full corrected golden lifecycle, three laws at each step, reject open positive payout | A / P06 |
| E05 | Isolated single liquidation with positive residual | Funded takeover, correct remaining claim, counterparties untouched | A / P07 |
| E06 | Cohort takeover 10/100 members, reuse generation, claim randomly | Same economic state as reference per-member closure at same snapshot, no member writes on commit | A / P08 |
| E07 | Cross BTC/ETH/SOL positions, shared cash, new market add | Hedge true/false health, exact margin on withdraw, no cash duplicated | A / P03/P10 |
| E08 | Cross candidate persists, real breach, begin session, take leg, restart | Resume exactly once; recovery stop policy; no withdrawal during session | A / P10 |
| E09 | Durable orders, cancellation race, partial limit, stop and generation invalidation | No duplicate fill, released reservations once; no stale exposure | A / P11 |
| E10 | Stop/restart keeper and indexer with pending funding/claims; duplicate/reordered logs | Rebuild canonical state, replay idempotent, detect gaps, no stale candidates lost | A / P11 |
| E11 | Concurrent isolated fills and new market listing, many users | Only legal serialization, cap and vault invariants, no unrelated migration | B / P12 |
| E12 | Gap into bankruptcy, insurance, ADL, default/recovery | Scoped behavior, no unrelated haircut, no fake cash | minimum A at P07/P09; extended C |

Service-specific integration: indexer parser replays successful logs with `(signature, ix_index, event_index)` dedupe and entity sequence; failed tx logs ignored; intentionally truncate/omit and recover from accounts. Test fork rollback with synthetic competing histories; real fork behavior only on backend that supports it. Funding reporter retries with monotonic epoch/sequence, never submits stale data as valid. Keeper job queue keyed by market/cohort/generation or portfolio/session; duplicates safe, backoff bounded, stale preparation replan. Test permissionless recovery with alternate signer. SDK direct withdraw/cancel remains available without router/indexer; clients must resolve historical generation. Verify event payload q/B/J/u/c and allocation deltas against authoritative accounts. Do not emit per-member event for group commit.

## 8. Scalability and performance harness (priority B, instrument from P02)

Scalability is not a single test with 100k accounts. Separate state cardinality, active load, per-transaction complexity, lock contention and keeper work. Generate fixtures in batches using real registration/deposits for lifecycle tests; for very large pre-seeded benchmarks an audited snapshot generator is acceptable, labeled `synthetic-preloaded`, reconciled against reference and a small real-bootstrap twin. Report bootstrap cost separately from steady-state cost. Do not benchmark user creation as though it were trade throughput.

### 8.1 Workload axes

| Axis | Smoke | Medium | Stress / research | Keep fixed in isolated-axis sweep |
|---|---|---|---|---|
| Registered traders | 10 | 1k / 10k | 100k | Active traders, orders/user, markets |
| Active positions | 10–100 | 1k / 10k | 100k; 1m off-chain only | Tick density, portfolio width |
| Live orders per trader | 0/1/4 | 16/32 | 64 or configured maximum | Active positions and reserved equity |
| Live orders per maker lane | 0/1 | 16/64 | configured maximum; binding quote reservations separately | Maker capital/exposure budgets |
| Maker count and funded lanes | 1/2 | 4/8 | 16/32 where supported | Total exposure budget and quote depth |
| Markets listed | 1/3 | 10/32 | 100/256 | Active legs/account and active market subset |
| Cross active legs | 1/4 | 8/16 | 32/64/128 research only | Market count; portfolio value |
| Risk shards/side | 1/4 | 8/16 | 32 | Exposure, tick width, distribution |
| Tick width BTC | $10/$25/$50 | same | per-market tuned | Risk range, shard count |
| Tick page width | 32/64 | same | compare alternatives | Tick spacing / account count |
| Full cohort size | 1/10 | 100/1k | 10k if exposure bound allows | Aggregate Q, reserve, backstop capital |
| Risk-state packing | dedicated | 8/16 | 32 entries/page | Freshness/update rate |
| Concurrent clients | 1/4 | 16/64 | 128/256+ calibrated | Offered actions, duration, state distribution |
| Funding observation markets | 1/3 | 10/32 | 100+ | Sampling cadence and quote count |

Orders are durable intents or binding reservations if the implementation supports them; not all maker indicative quotes are orders. Separate maker quote generation rate, outstanding binding reservation count, and maker net positions. Never bypass margin to manufacture impossible order counts. Track per-user and maker maximum configured capacities and explicit rejected attempts. Larger research capacities require actual account/SDK support; no false pass by trimming requested positions.

### 8.2 Workload families

| ID | Workload | Primary measurements |
|---|---|---|
| L01 | Account cardinality sweep, constant one fill workload | CU, loaded bytes, accounts touched independent of total users |
| L02 | Oracle/funding update with increasing active positions | Zero position writes; constant instruction cost vs N (compare fixed transaction shape) |
| L03 | User order fan-out and maker reservation fan-out | Place/cancel/replace/fill CU, reservation scans, lock conflicts, capacity reject |
| L04 | Uniform keys vs hot same tick, 1/4/8/16/32 shards | Confirmed goodput, retry/lock cost, page rent, lane conflict heatmap |
| L05 | Multiple trader lanes vs one shared maker/settlement ledger | Isolate actual bottleneck; compare independently funded maker lanes |
| L06 | Market count sweep, fixed active legs | No linear scan over listed markets; new market init time/rent and compatible existing accounts |
| L07 | Cross active-leg sweep, fixed market count | Exact health CU, named/loaded accounts, portfolio mutation cost, max supported capacity |
| L08 | Packed risk state 8/16/32 vs dedicated hot accounts, concurrent oracle refresh | Read/write contention vs account budget; freshness skew, p95 latency |
| L09 | Cohort 1→10k members, same aggregate Q and snapshot | Full takeover CU/account count independent of members; no member writes; materialization total cost separate |
| L10 | Many independent breached cohorts, fixed backstop budgets | Cohorts/sec, queue depth, breach-to-commit latency, failed cap checks; no duplicate commitments |
| L11 | Candidate discovery 10k–100k portfolios, clustered/hedged legs | Candidate query time, false positives, recall against exact full scan, persistent-candidate work |
| L12 | Profit funding, same pool vs exclusive allocated shards, high receipt claims | Settlement latency, vault write conflicts, no over-allocation, claim materialization and refund |
| L13 | 100 markets × 30s premium observations | ~3.33 observations/sec offered before finalization/other actions; missed deadlines, CPU/RPC, coverage |
| L14 | Price drift 60k→120k plus negative funding-adjusted keys | Sparse page allocation, directory depth, no global migration, rent growth |
| L15 | Realistic mixed workload: fills, orders, deposits/withdrawals, funding, market data and risk jobs | Throughput vs latency, valid/failure mix, reconciliation, queue stability |
| L16 | Worst legal transaction: two-maker FOK reversal, new page, portfolio width, receipt materialization | Packet, account metas, CU, loaded bytes, CPI; split prepare/settle path when needed |

For L09 keeping aggregate Q constant isolates algorithmic member-count scaling; separate sweep increasing exposure measures funded capacity limitations, not just compute. Record setup/read costs and lazy claim total; no claim that total lifetime liquidation work O(1). Boundary bucket discovery can require member enumeration; measure it separately. L02 measures program writes, not off-chain recalculation or indexer read work. A high population of permanently breached but healthy cross certificates can still require linear keeper work; capture that worst case separately.

### 8.3 Methodology and metrics

1. Pin git revision, Anchor/Solana/SBF/runtime feature set, CPU/RAM, storage, test runner, RPC/commitment, validator scheduler, CU price/budget, transaction format/ALT, deterministic seed, scenario config. Keep production knobs unchanged during paired comparisons.
2. Warm up, then run a fixed-duration or fixed-committed-operation window. Example local starting protocol: 10s warm-up, 60s measured interval, 3 repeats/seed; adjust based on variance. Report actual duration and sample count; do not extrapolate p99 from tiny samples.
3. Separate sequential microbenchmarks (instruction CU) from concurrently submitted transactions. Use distinct payer accounts/blockhash/intent IDs where needed to avoid artificial fee-payer locks or duplicate signatures. Deliberately benchmark shared payer as separate control. Vary open-loop offered rate and closed-loop concurrency; cap queues, record timeouts/retries and avoid coordinated omission when comparing latency.
4. Capture submitted/confirmed/failed/retried transactions, unique successful financial actions, goodput, latency from enqueue/send/confirm/finalize, error categories, CU per actual transaction, instruction mix, packet bytes including signatures, unique resolved account keys (including ALT), writable keys, loaded data bytes, rent/account growth, token CPI count, account-lock/conflict telemetry when runtime exposes it. Do not infer every failed transaction is a lock failure. Distinguish attempted tx/s from committed action/s; one route may contain multiple fills.
5. Compare identical logical operations on paired baseline implementations: unsharded vs sharded, off-chain-only candidate discovery vs tick directory, individual vs cohort liquidation, dedicated vs packed risk snapshots, signed explicit-leg vs execution-time JIT with identical economic constraints. Optional naive per-position price updater as deliberately inefficient baseline; label it synthetic, not production baseline. For each parameter sweep change one dimension first, then selected interactions and realistic mix.
6. Reconcile actual vault/ledger/tick/member/receipt/cap state at finalized quiescent checkpoints; record correctness failures separately from expected rejects. Any unexpected conservation failure invalidates performance run. Persist minimized failing seed/actions and relevant account bytes.

### 8.4 Performance acceptance criteria

Hard contracts already specified in 04: zero trader/position/tick writes for market price or common funding update; bounded membership writes independent of N; exact health O(1) isolated and O(active legs) cross; full cohort commit O(1) in member count conditional on correct aggregate state, capital and reserves; v0 baseline <=64 accounts and <=1232 packet bytes, CU below applicable runtime cap (1.4M conservative baseline in 04). Confirm runtime feature set; measure actual limits. No global account scan on fills, profit funding, ordinary isolated withdrawals. Do not pretend these asymptotic targets are measurements.

Initial provisional engineering gate: identify any transaction exceeding conservative runtime budget, then establish per-instruction CU/packet/write-set baselines with headroom and regressions tolerance (e.g. flag >10% CU increase on identical deterministic workloads for investigation, not an absolute throughput SLA). No fixed TPS or latency promise without a measured baseline. Track trade-offs by data: sharding may shift contention to maker/cash ledgers, packed risk snapshots may reduce keys but worsen shared locks, increasing page size may increase loaded bytes. Test actual accounts, not theoretical Rust struct sizes alone.

### 8.5 Benchmark result schema

```json
{
  "schema": 1, "commit": "<git SHA>", "runtime": "<pinned>",
  "backend": "agave-local", "scenario": "L04", "seed": 42,
  "fixture": "real-bootstrap", "markets": 10, "active_positions": 10000,
  "orders_per_user": 4, "shards_per_side": 8, "makers": 2,
  "concurrency": 64, "offered_rate": null, "measurement_seconds": 60,
  "submitted": null, "confirmed": null, "unique_actions": null,
  "error_counts": {}, "retry_count": null,
  "cu_p50_p95_p99": null, "packet_bytes_max": null,
  "resolved_keys_max": null, "writable_keys_max": null, "loaded_bytes_max": null,
  "latency_ms_p50_p95_p99": null, "rent_lamports": null,
  "invariant_failures": [], "reconciliation_checkpoint": null
}
```

Nulls are placeholders, not observations. Attach raw per-transaction JSONL, environment manifest, actual command, plots/tables and summary. Include cold vs warm data/setup distinction. Do not compare CU from different transaction compositions or runtime versions without explaining difference.

## 9. Adverse tests — minimal gates now, extensive stress later

The requested deprioritization is implemented as follows: minimal tests for any implemented default path run at P07–P09; comprehensive correlated shock and exhaustion campaigns are priority C and should not delay early math/bookkeeping experiments. Keep disabled/unimplemented paths explicitly gated. Risk guardrails remain active.

| ID | Scenario | Expected result | Priority |
|---|---|---|---|
| A01 | 0.1 BTC long at 100k, c=1000, P gaps 95k→88k | E=-200; no tick guarantee of solvency; correct insurance or explicit unresolved debt | A at P07 |
| A02 | Backstop cap 45 BTC, cohorts 30+25 | No double commitment; second reject or alternate funded lane | A at P07 |
| A03 | Tick mixed positive/negative equity; prior u and cash vary | Exact reference reserve proof, no netting-away individual claims | A at P08 |
| A04 | Insurance covers individual deficit, insufficient insurance variant | actual draw only; no minted cash, correct remaining default state | A at P07/P09 |
| A05 | Full isolated paired ADL at bankruptcy price, eligible opposite; replay/ineligible opposite | T17: 90k price for .1 long at 88k; 200 sacrifice vs mark; exposure conservation, no phantom position | A at P09 |
| A06 | Flat bankrupt debt cannot use ADL as if exposure still open | Resolve debt or scope default; no phantom q | A at P09 |
| A07 | No eligible opposite/backstop and exhausted reserve | affected market/domain restriction; unrelated funded cash untouched; independent market continues only where safe | A at P09 |
| A08 | Cross liquidation interrupted, loss across markets, recovery during session | no duplicate cash or claim; bounded resume; correct status | A at P10 |
| A09 | Multi-market correlated shocks, funding spikes, maker/backstop insolvency | measured deficits, capacity exhaustion, claim fairness and queue liveness | C |
| A10 | Large price gap and many tick generations, keeper/RPC outage | restart, partial progress safe, funded allocations reconcile | C |
| A11 | Malicious report bias/omission within authenticated bounds | quantify trusted V1 risk; no mark-price corruption; stronger trust research | C (basic auth A) |
| A12 | Partial ADL, competing claimants, complete default epoch | no claim factor before complete enumeration; no preferential spend; exact haircut policy if enabled | C / P13 |

A05 numeric test assumes the complete paired setup in 01/04; do not hardcode a result for arbitrary positions. This plan does not promise uninterrupted trading in an insolvent domain. Do not substitute a fake happy path or bypass reserve checks when no backstop can absorb exposure. Extended negative equity tests must pass before real capital even if deferred from prototype development.

## 10. Phase-by-phase execution and acceptance matrix

Preserve phase labels and deliverables in 04. Build reusable fixtures at P00–P02 rather than waiting until P11. Add tests in the same PR as functionality. Cases referenced below include previous T01–T25 in 04; retain those vectors and their exact assumptions. Priority B work begins with baseline instrumentation rather than waiting until all features complete; P12 is the systematic matrix, not first measurement.

| Phase | Implemented capability from 04 | Required test gate | Performance / deliverable |
|---|---|---|---|
| P00 | Repository survey, ADRs, baseline | Inventory existing suites, run existing commands; document failures; deterministic runner scaffold, versions, fixtures and artifact schema; CI dry run | Record baseline SVM/toolchain and current CU/packet where available; gap matrix incl 07 reuse and ADR-011–015; no dependency churn |
| P01 | Pure financial/risk math + independent reference | F01–F15 where applicable; T01–T05, T08–T12 math; K01–K04, K14/K17/K18 arithmetic; CONS01–04, PAY01–03, differential seeded transitions | Reference-ledger CLI, golden vectors, per-function timing only; signed rounding ADR |
| P02 | Shared custody, native margin modes, market registry | BK01–BK06, BK15, BK19 registry portion; T21 schema; K05 allocation; E01 domain/user subset | First real token CPI tests, account layout sizes/rent, actual write set; test one physical shard first |
| P03 | Exact isolated/cross admission and atomic routes | F04/F07–F12/F15, BK07/BK10/BK11, T20/T21, K03/K06; E02 and E07 happy path; valid/invalid maker quote fixtures, JIT01–05/10/12, K21 selector | 1 vs 2 maker CU, account count/bytes, 1/4/16 cross legs where enabled; verify zero token CPI ordinary fill |
| P04 | Oracle and trusted funding reporter | FU01–FU08, T14/T25, K07; E03; replay/age/epoch boundary | L02 smoke, 1/10 market observations, no trader/tick writes; compressed clock deterministic |
| P05 | Sparse tick pages/directory and indexer | R01–R08, BK16, T08/T12; K08/K09; R09/R10 candidate prototype if available; JIT06–09/11, K21 page plan | L01/L04/L14 smoke, clustered vs sparse keys, page allocation/write set. Cross certificate optimizer still P10 |
| P06 | Loss collection, funded profit and fees/insurance | F06/F10, BK09/BK13/BK14, T05/T06/T15/T16/T24, K04/K05/K17/K18/K20; CONS01–06, PAY01–06, DEF01–03; E04 | L12 smoke, exact custody reconciliation, settle-and-withdraw atomicity, no market scan |
| P07 | Individual funded backstop and caps | BK08/BK17, K06/K10 individual, T07/T19, A01/A02/A04; E05 | Capacity and positive residual; minimum gap/insufficient insurance tests; individual takeover CU |
| P08 | Collective closure/materialization | R13–R16, BK20, T09–T13/T22/T23, K10–K12/K19, CONS07–08, A03; E06 | L09 smoke at 1/10/100 same Q; no member writes, reserve/reference equivalence required before enabling |
| P09 | Emergency ADL/default | T17, K13, A05–A07 and depleted A04; CONS05/06/09, DEF04–06, K20; E12 minimal | Bounded ADL account/CU budget and scoped default; no complex cascade requirement yet |
| P10 | Cross certificates and liquidation sessions | F12/F13, R09–R12, T18/T24/T25, K14/K20, DEF07–08, A08; E07/E08 | L07/L11 smoke, candidate recall incl persistent flags and flat debt; bounded chunk account budget |
| P11 | Durable intents, events, keeper SDK/indexer | BK12/BK18/BK20, K15, T22; E09/E10, replay JIT/receipt/journal/default events and predecessor ambiguous-send tests, all earlier E2E through SDK | L03/L13 smoke; queue retry/restart, event/version/reconciliation, direct user fallback |
| P12 | Scaling experiments | Prior gates green; L01–L17 systematic, E11, selected stress and full state reconciliation | Raw metrics, plots, config choice, bottleneck analysis; 1k/10k/100k as resources permit; explicit unsupported cases |
| P13 | Hardening, partial ADL/default if feasible | All earlier regressions, expanded A09–A12, K16 if enabled; full proof inventory, release profile/guard checks | Re-run representative benchmark baseline; security review, disabled feature list, unresolved production blockers |

The sequence is cumulative, not a reason to skip earlier tests. A phase may run only its fast subset during iteration; merge gate includes applicable prior regressions. If existing repo implements orders before P11, test existing order paths immediately, not later because of table label. Kani proofs may begin on pure components ahead of SVM adapter phase. P08 collective liquidation remains feature gated if aggregate reserve math fails; keep individual path. P09/P13 default functionality may be disabled in an experimental build, but test and document the conservative scoped fallback and reject unsafe actions. The user prioritizes normal scenarios; do not redefine insolvency safety to obtain an early demo.

## 11. CI, run commands and reproducibility

Proposed command surface (adapt existing Makefile/just/npm, do not assume it exists):

```sh
# developer loops
just test-unit
just test-property --seed 42
just test-proof K01
just test-svm
just test-e2e E04
# phase gate
just test-phase P06
# controlled scalability run
just bench L04 --users 10000 --shards 8 --seed 42
# long-running gates
just test-nightly
just test-release
```

`cargo test -p <core-crate>` and `cargo kani --harness <name>` are underlying examples. Define exact project commands in P00; scripts must return nonzero on assertion failure, missing required test, proof timeout or infrastructure error. Track expected unsupported/research cases separately. Unit tests and selected SVM tests on each PR; longer property suites and targeted proofs on affected financial changes; full bounded proofs, RPC E2E and medium loads scheduled/nightly or manual CI; large benchmark matrix and adverse stress explicitly triggered. No requirement to run 100k fixture creation on every small PR. Save failing randomized trace, seeds, state snapshot, compiler/runtime versions. Never auto-retry away a flaky financial invariant failure.

### Phase report template

```text
Phase: Pxx | Commit: ... | Toolchain/runtime: ...
Deliverables: ...
Test IDs required / passed / failed / skipped + reasons: ...
Commands, logs and artifacts: ...
Kani harnesses: bounds, unwind, success/counterexample/timeout: ...
Measured CU / tx bytes / account keys / loaded bytes / writes: ...
Financial reconciliation: vault allocations, net base, pool/claims, dust: ...
New ADRs and deviations from 01–05: ...
Feature flags and unsupported scenarios: ...
Known risks, next gate, production blockers: ...
```

## 12. Handoff to implementation agent: immediate actions

1. Inspect current code and all existing tests, document baseline and actual phase status; don't replace proven functionality without reason. Reconcile 04's test vectors with exact accounting and rounding ADR before claiming tests pass.
2. Implement reference ledger, deterministic actor/clock/market fixture and common assertion/reporting utilities first. Write core golden vectors and Kani harnesses alongside P01. Use financial scenarios that exercise actual state mutations, not only formulas.
3. Bring up compiled SVM tests early (P02), and RPC/SDK E2E bootstrap early (P02/P03). Reuse actual SDK, maker programs and token program. Extend with keeper and indexer as phases progress.
4. Instrument every financial transaction from first SVM integration; capture exact account write sets, CU and packet bytes. Build workload generators before P05 so indexing can be compared against simple baseline.
5. Maintain a versioned coverage manifest mapping every handler and invariant to tests, all T01–T25 legacy vectors, all new test IDs, phase gates, and explicit research-only cases. Keep proof failures and economic gaps visible. Do not fabricate benchmark results.
6. Prioritize happy-path math, bookkeeping and scalable execution; implement adverse tests in minimum safe scope as default features arrive, then broaden crisis campaigns after normal paths are stable. Keep release guard for mock feeds/relaxed timing and all financial safety gates.

**Definition of done for this testing workstream:** independently reproducible functional suites; deterministic financial oracle; compiled runtime validation; correct state/event/physical custody reconciliation; phase-mapped proof and regression inventory; reproducible load results at measured scale; documented disabled/unverified features. This document specifies what to build, not a claim of implemented harness, passing tests, proven economics or measured throughput.


## 13. Revision 0.3 — additional acceptance catalog (ADR-011–015)

All cases below are cumulative; U=unit, D=differential/reference, K=Kani bounded proof, S=SVM integration, E=RPC E2E, L=load. Test minima are required when corresponding path is enabled. Broader stress remains lower priority; no unsafe happy-path shortcut. Reuse predecessor scripts and fixture shapes (07); calculate v0.3 expected financial results independently.

### 13.1 JIT routing / account preparation

| ID | Scenario / expected result | Layers / phase |
|---|---|---|
| JIT01 | SDK previews A+B, user signs A/B/C, C price improves before submission; A+C selected if best admissible, correct consumed depth, quantities, fee and both positions | D,S,E / P03 |
| JIT02 | Prices worsen beyond all-in signed limit or fee ceiling: reject entire transaction | U,S,E / P03 |
| JIT03 | Unlisted maker best price: cannot fill; unauthorized candidate substitution rejected | U,K,S / P03 |
| JIT04 | Best quote lacks collateral/cap/depth; select financially admissible alternative or FOK reject; no fake quote capacity | D,S / P03 |
| JIT05 | Last CPI/leg fails: compare all maker depth, trader positions, fee, reservations and all accounts byte-for-byte (except runtime fee) | S,E / P03; re-run P05 |
| JIT06 | Repricing leads to different destination page, supplied canonical page accepted, exact membership and Q/W/cash totals | D,S / P05 |
| JIT07 | Best admissible route missing destination page: MissingPreparedPage, all deltas roll back; no silent inferior route; rebuild signed message | S,E / P05 |
| JIT08 | Maker reversal/near-flat residual leads to different side/page or unbounded preparation: correct bounded path or rejection, explicit route fallback | U,D,S / P05 |
| JIT09 | Candidate stale liquidation generation: resolve valid receipt or reject without stale exposure/cash | S / P05; repeat P08 |
| JIT10 | Price-only reprice allowed, signed structural epoch/disabled maker/nonce/expiry changes checked; distinct oracle/funding freshness | S,E / P03 |
| JIT11 | Candidates share writable pages, dedup physical metas while rejecting logical aliases; net aggregate changes exactly once | D,S / P05 |
| JIT12 | Funding epoch due after signing: finalize/revalidate or reject per current epoch policy; no stale funding mutation | S,E / P03 mocked; P04 real |

L17 (P12): candidate widths 2/3/4/6 etc only where feasible, max two selected; explicit vs JIT identical quotes/economic limits; price-only repricing before execution; concentrated and sparse destination pages, reversals. Record exact bounded-search quality relative to independent optimizer, candidate subset and quantity search count, CU, tx bytes/accounts, actual writable lock contention including unused candidates, page preparation/retry success, successful fills/sec, slippage and all conservation laws. Three candidates is target not guarantee; reject routes over measured budget.

### 13.2 Three conservation laws — independent checks

| ID | Scenario / expected intermediate deltas | Layers / phase |
|---|---|---|
| CONS01 | Paired open/add/close/reverse at arbitrary common valuation P/F, funding update/checkpoint: net q=0, T unchanged, fixed-point dust independently attributed | U,D,K / P01 |
| CONS02 | A/B open +500/-500 -> collect B -> T=500,S=500,X=0 -> pay closed A -> 0/0/0; assert at every action including realization | U,D,K,S / P01/P06 |
| CONS03 | Actual deposit/withdraw, cash fee and fee sweep, unallocated token surplus: funded allocation reconciles; no phantom T/S/X delta | U,D,S / P01/P02/P06 |
| CONS04 | Same-market category offset and partial collection, duplicate claim retry, flat negative obligations; no signed claim loss | U,D,K / P01/P06 |
| CONS05 | Inject insurance I: (0,+I,+I); refund unused I: (0,-I,-I), actual source token/reserve delta; insurance and backstop never counted twice | D,K,S / P06/P09 |
| CONS06 | Write off D: (+D,0,-D); impairment L: (-L,0,+L); funded recovery and impairment alternatives, cannot resolve same debt twice | D,K,S / P06 math, P09 actual |
| CONS07 | Mixed receipt: A=200,E1=100,E2=-100,I=125; commit (+200,+325,+125), positive (-100,-100,0), negative (+100,0,-100), refund (0,-25,-25); total (+200,+200,0); disjoint reserves and member signed sum zero | U,D,K,S / P08 |
| CONS08 | Receipt random claim order, stale PDA bytes, existing backstop position and unpaid PnL, cross-shard rejection, final rounding and refund; T never double counts active/stale member; compare at new common market mark | D,K,S,E / P08 |
| CONS09 | ADL equal-price paired reduction, exact deficit and journal, no phantom base for flat debt; recovery completeness and no duplicate impairment | U,D,K,S / P09/P13 if recovery enabled |

Independent reconciler must calculate X from named accepted journal operations, not use `X=S-T`. Inject intentionally corrupted cash credit, omitted pool debit, wrong market attribution, duplicated receipt, fabricated journal reason and missing write-off; monitor must fail even if other two laws pass. For Kani, assert feasible inputs succeed or explicit valid rejection; check nonvacuity, numeric domains, unwind limits. Do not claim whole-system proof from small harnesses.

For the P06 flat-insurance subset of BK09/CONS05, close and exhaust three isolated debtors with 0.4 atom left on each. With two atoms of gross allowance, verify two full draws, one SPL refund to the originating fund, a 0.2-atom backed refund remainder and refusal of the third draw. Reconcile actual token instructions and per-case T/S/X, including a transaction that fails after a valid draw instruction. Check that only a newly finalized market funding epoch renews the allowance. Collective reserve release and final claim impairment retain their separate acceptance gates.

### 13.3 Profit policy tests

| ID | Scenario / expected result | Layers / phase |
|---|---|---|
| PAY01 | Positive open trading U with abundant pool: no rebase into eligible trading claim, no cash funding/withdrawal of U | U,D,K,S / P01/P06 |
| PAY02 | Close 40% of +500 open profit: realize/pay at most 200, remaining U=300; reverse is close then new basis; fee/dust variants | U,D,K,S / P01/P06 |
| PAY03 | Permissionless negative rebase preserves q/E/W; partial collect with exhausted cash; positive open U not reclassified through funding checkpoint or offset | U,D,K,S / P01/P06 |
| PAY04 | Funding gains eligible separately after checkpoint; same-market signed category netting; outstanding negative obligations cannot be bypassed; no cross-market double cash | D,S / P06 |
| PAY05 | Pool only 350 against eligible 500: partial/no-op per minimum; no default solely due to low pool; actual custody may exceed available pool but still cannot pay more | D,S,E / P06 |
| PAY06 | Atomic settle-and-withdraw, open remaining margin and flat debt, cross full market inputs; insufficient signed withdrawal minimum rolls back settlement too | S,E / P06 |

### 13.4 Default and exceptional maintenance tests

| ID | Scenario / expected result | Layers / phase |
|---|---|---|
| DEF01 | Empty pool but collectible debt: Normal, no forced freeze; keeper schedules collection | U,D,S / P06 |
| DEF02 | Authenticated negative E unresolved (negative virtual cross leg alone is not evidence): gate commits DefaultPending and epoch/policy version successfully even if backstop unavailable; intentionally Err rolls back (never assume gate persisted) | D,S / P06/P07 |
| DEF03 | Two claims 50 each, pool 80; all settlement lanes consult authoritative gate; after detection ordinary funding rejected; payout vs gate race legal serialization; paid-before-detection final; no retrospective equal priority assertion | D,S,E / P06 |
| DEF04 | Insurance fully covers verified debt atomically: no extended freeze, journal exact; unresolved residual enters recovery; unrelated markets continue | D,S / P09 |
| DEF05 | Complete eligible cohort 100 with 80 available: each 50 ->40 if recovery enabled; incomplete/missing late claim proof cannot finalize; no arbitrary factor; already funded allocations protected | D,K,S / P09 gate/P13 feature |
| DEF06 | $40 cash, BTC -50, ETH +50, MM=20: normal H=20, lambda .6 H=0, lambda 0 H=-30; admission=-10; negative obligations full, risk discount not write-off, no double haircut | U,D,K,S / P09 |
| DEF07 | Cross account has active or flat ETH claim with stale certificate after default; version invalidation and affected dependency queue, exact risk fallback; no stale group/virtual authorization, no forced liquidation solely on temporary zero valuation | D,S,E / P10 |
| DEF08 | Safe deposit/cancel/risk reduction during restriction, new risk/unsafe withdrawal denied; recap/impairment once, restore normal after reconciliation and refresh, independent markets unaffected; restart/replay policy version | D,S,E / P10/P11 |

Default recovery and advanced stress remain feature-gated; minimal gate/restriction and conservation tests are not deferred. Validate default policy read-set for every payout path, no per-shard stale status bypass. Test all newly added fields and versioned event replay in P11; compare same final state against predecessor workload patterns without copying legacy expectations.
