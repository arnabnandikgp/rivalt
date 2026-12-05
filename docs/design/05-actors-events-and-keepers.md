# 05 — Actors, event contracts and keeper operations

[Index](README.md) · Previous: [Core engines](04-core-engines-and-implementation.md)

## 1. Actor and authorization model

Signatures authorize spending and intents, not correctness of a keeper calculation. Every handler rechecks financial conditions. Prefer permissionless execution for deterministic maintenance; use narrow authenticated role only where V1 actually trusts external data or requires governance. A keeper paying fees is not entitled to user collateral. Role registry stores domain/market scope, key, expiry and permission bits; rotate/revoke without changing user accounts. Separate funding reporter and risk guardian keys from governance and custody authority.

| Actor | Authorized actions | Not authorized |
|---|---|---|
| Trader owner | Create MA/IP, deposit/allocate, withdraw, place/cancel/replace order, submit fill, settle profit, materialize | Force liquidation of healthy user, credit own unpaid profit without pool |
| Delegated trader | Scoped signed execution/cancel and explicitly granted claimant profit-payment requests, limited by expiry | Withdraw or change authority by default |
| Maker authority | Commit own cash, manage own quote program, quote/reserve/fill through clearing, withdraw surplus | Arbitrary clearing mutation, access user vault, ignore caps |
| Backstop authority | Commit funded capital, opt into takeover rules, manage capacity/cooldown | Withdraw committed capital, bypass IM, choose arbitrary seizure |
| Router / SDK | Shortlist/preview candidates, prepare bounded risk pages, relay signed intent; clearing selects final route | Sign on behalf of user without delegation, invent fill terms |
| Permissionless keeper | Refresh authenticated oracle, finalize funding, prepare pages, execute valid intents, realize funding and open losses only, collect losses, record verified default pending, liquidate eligible accounts with committed backstop, materialize receipts | Arbitrary oracle/impact report, force healthy liquidation, bypass default |
| Funding reporter (gated) | Submit trusted impact bid/ask samples within market scope | Set risk mark, choose funding rate directly, withdraw cash |
| Emergency ADL keeper (gated V1) | Submit eligible paired close in authorized emergency mode | Arbitrary ranking/price, ADL nonbankrupt position, target unrelated cash |
| Risk guardian | Restrict affected market and authorize emergency path within policy | Unrestricted upgrade, cash transfer, arbitrary insolvency write-off |
| Governance | List/configure markets, role/cap changes, authorized reserve policy, upgrades | Treat user funds as protocol revenue; override conservation |
| Indexer | Read/replay state, publish analytics and candidates | Financial authority |

Normal liquidation and PnL settlement can be permissionless calls even if operated by a venue keeper. Backstop opt-in/capacity is on-chain preauthorization, no live counterparty signature per takeover unless configured. User signing required for wallet debit/withdrawal and voluntary trade intent, not loss collection or forced liquidation under contract rules. Emergency mode authorization is a deliberate V1 trust assumption, not permissionless proven global exhaustion.

## 2. Events: stable schema and replay

Use versioned events with common envelope `schema_version, market_id (optional), domain_id, slot, ix_sequence or entity_sequence, config_version, correlation_id`. Transaction signature, instruction index and log/event index are supplied by ingestion context (not necessarily available to on-chain program); dedupe by `(signature, instruction_index, event_index)` plus entity sequence. Parse only successful confirmed transactions and reconcile finalized state; logs from reverted tx are not committed economic events. Anchor event transport (logs vs event CPI) must be measured for cost and truncation; on-chain accounts are canonical, events are not sole source for reconstruction. Avoid logging secrets or unnecessary private order data. Amounts canonical signed integer units with scales known from market config.

| Handler family | Event(s) | Required payload beyond envelope |
|---|---|---|
| init/config | `DomainCreated`, `MarketListed`, `MarketConfigChanged`, `MarketStatusChanged`, `RoleChanged` | identity, old/new version/status, parameter hash, actor |
| margin | `MarginCreated`, `DelegateChanged`, `PositionCreated`, `AccountClosed` | MA/IP ID, mode/kind, owner, home shard, sequence |
| deposit/withdraw | `CollateralDeposited`, `CollateralWithdrawn`, `CashAllocated`, `CashTransferred` | cash source/dest IDs, amount, mint, allocation/shard, resulting balance |
| execution | `RouteExecuted`, `FillApplied`, `PositionChanged`, `FeeAccrued` | intent/route ID, signed candidate identities or digest, selected maker(s)/quantity, structural epochs, both financial participants, signed base, price, fee, q/B/J/u_T/u_F/c deltas, seq, prior/new risk ref |
| orders | `OrderPlaced`, `OrderCancelled`, `OrderReplaced`, `OrderTriggered`, `OrderFilled`, `OrderExpired` | order ID, parent, remaining quantity, nonce/generation, reservation delta, reason |
| risk pages | `RiskPagePrepared`, `CohortPrepared`, `TickMembershipChanged` | full identity, old/new member counts or aggregate deltas, occupancy, generation |
| oracle | `RiskSnapshotUpdated` | approved oracle, P, publish slot/time, confidence, snapshot sequence |
| funding | `PremiumSampleAccepted`, `FundingEpochFinalized`, `FundingEpochDegraded` | epoch, seq, report hash, impact bid/ask, notional, P, premium, coverage, avg, cap/rate, DeltaF, new F, reason |
| settlement | `LossCollected`, `ProfitFunded`, `ProfitFundingDeferred`, `OpenLossRebased`, `FundingRealized`, `RealizedCategoriesNetted` | account, market, category, signed balances before/after, eligible closed quantity if applicable, cash/pool delta, snapshot, T/S/X deltas |
| reconciliation | `ClaimsJournaled` (or typed payload on originating event) | reason, independent operation ID, market/lane, source/dest, T/S/X delta, actual backing transfer, write-off/impairment/rounding attribution |
| fee/insurance | `FeeSwept`, `InsuranceToppedUp`, `InsuranceDrawn`, `InsuranceRefunded` | source allocation, amount, reserve before/after, associated receipt/default ID |
| maker/backstop | `MakerBudgetChanged`; local `BackstopChanged` plus `CustodyMovement` | Capacity and position identities, market, owner, sequence, active state, base limit and reservation, stress, cooldown and effective deadline. The funded commit or release amount comes from the associated custody movement. |
| individual liquidation | `IsolatedTakenOver`, `TickMembershipChanged`, `TakeoverInsured` on an actual insurance transfer, `CrossLiquidationStarted`, `CrossLegTakenOver`, `CrossLiquidationFinished` | distressed/backstop IDs, quantity, mark and funding index, equity and surplus, funded residual, retained claim epoch, closure. The insurance event identifies the source fund and closure, draw, refund, retained refund units and exact write-off. |
| cohort liquidation | `CohortLiquidated` | cohort full ID, old/new generation, Q/W/cash sums, members, p/F, receipt ID, claim/refund bound, insurance draw, backstop |
| receipt | `ReceiptMaterialized`, `ReceiptFinalized` | IP/receipt IDs, exact claim/debt, remaining count/reserve, refund and released surplus |
| ADL/default | `AdlPairExecuted`, `DefaultPendingRecorded`, `RiskPolicyChanged`, `DefaultRecoveryStarted`, `DefaultStatusResolved`, `DefaultEpochStarted`, `DefaultClaimEnumerated`, `DefaultEpochFinalized`, `DefaultClaimPaid`, `DefaultRecapitalized` | distressed/opposite IDs, quantities, mark/bankruptcy execution price, haircut, deficit, cohort/claim IDs, totals/factor if finalized, reason, evidence identity/slot, old/new settlement status and policy version, claim epoch, journal deltas |

P02 encodes deposits, withdrawals, isolated cash moves and internal margin transfers in the versioned `CustodyMovement` event. Its kind is 0/1/2/3 respectively, with explicit source/destination identities, post-balances, owner, domain, sequence, slot and amount in funded atoms. Failed transaction logs carry no committed movement.

Do not emit one event per member in group closure; emit one cohort event, reconstruct membership by generation and use individual materialization events later. Position delta events must include enough for off-chain index to invalidate/rebuild old certificate; if log truncation or gap detected fetch account directly. Indexer tracks active vs historical generations explicitly. Add error counters off-chain for rejected transactions; event emission inside failed transaction not authoritative. Event ABI version changes backward-compatible or explicit migration.

## 3. Keeper architecture and task ownership

```mermaid
flowchart TD
 S[RPC / WS account stream + finalized reconciliation] --> Q[Canonical cache and sequence tracking]
 Q --> O[Oracle refresh worker]
 Q --> F[Funding sampler and finalizer]
 Q --> R[Risk discovery worker]
 Q --> E[Order execution worker]
 Q --> P[PnL loss collection worker]
 R --> I[Isolated bitmap / full cohort candidates]
 R --> C[Cross certificates / persistent candidate set]
 I --> L[Liquidation scheduler]
 C --> L
 L --> B[Backstop capacity allocator]
 B --> D[Insurance / emergency ADL escalation]
 D --> T[Scoped default guardian]
 P --> W[Profit funding queue]
 L --> M[Receipt materialization/reconciliation]
 E --> TX[Transaction builder and confirmation]
 F --> TX
 O --> TX
 B --> TX
 W --> TX
 M --> TX
 TX --> Q
```

Workers use on-chain clocks, commitment policy, bounded queues, per-account conflict locks in client scheduler, idempotency keys and retry classification. Do not use cached balances to authorize execution. Use per-market priority queue for bankruptcy risk, per-shard scheduling to avoid lock conflicts, and explicit budgets for funded backstop lanes. Backpressure: newest snapshot supersedes stale candidate, but pending default/session work not discarded. Multiple independent keepers can run same deterministic maintenance; duplicate attempts should reject/no-op safely. For funding reports, V1 one active authorized reporter per market or a documented failover; monotonically increasing report sequence. Do not let conflicting trusted reports silently overwrite past samples.

## 4. Configurable timing profiles

User requested generous freshness thresholds to accelerate local experimentation. Keep them in clearly named `LOCAL_DEV_RELAXED` profile, not hardcoded across all environments. Time AND slot checks are upper bounds; slot age isn't wall time, runtime slot length varies. Current authenticated feed may have independent built-in limits; adapter must respect its security checks, not forge timestamps. For local test fixtures use explicitly test-only mock oracle program, disabled outside test deployment. Never use stale or zero prices to bypass exact financial math. Production settings below are placeholders for calibration, not safe defaults certified by testing.

The successor local test oracle stamps every signed update with the actual runtime slot and timestamp. Clearing authenticates the configured source PDA, program, publication sequence and confidence before accepting a mark. A refresh preserves the existing funding index, epoch boundary and settlement policy. The local order domain binds its chain genesis once under governance.

| Setting | LOCAL_DEV_RELAXED proposed | STAGING_STRICT starting experiment |
|---|---:|---:|
| Oracle refresh target | 2–5s or on feed update | on update / ~1s target |
| Oracle max age | 600s and 4,000 slots | 5s and 40 slots, calibrate |
| Quote max age | 120s and 800 slots | 2s and 16 slots, calibrate |
| Impact report max age | 120s and 800 slots | 10s and 80 slots |
| Premium sample interval | 30s | 30s (compare 5/15/30s) |
| Max sample hold | 60s | 60s |
| Min epoch coverage | 80% | 80–95% after tests |
| Funding interval | 3600s; optional 60/300s local test | 3600s |
| Funding finalization grace | 120s (configurable; shorter for compressed tests) | 15s target |
| Boundary oracle permitted age | 600s local only | 5s or tighter calibrated |
| Keeper risk poll fallback | 1s | event-driven + <=1s fallback |
| Loss collection / profit queue poll | 2–5s | event-driven + 1–5s fallback |
| Receipt materialization | on demand + 5s batch poll | on demand + bounded background |
| Fee sweep | every 5min or threshold | hourly or threshold |
| Reserve/cap monitor | every 5s | event-driven + 5s fallback |
| Full account reconciliation | every 60s local small set | paginated 1–5min or per finalized checkpoint |

Select configuration via explicit deployment flag + stored profile/version and environment policy; release pipeline refuses relaxed/mock mode for production. Short funding epoch scales economics by epoch duration/(8h) and sample interval/hold/grace must be configured consistently (e.g. epoch=60s, sample 5s, hold 10s, grace 10s). Never permit trade using outdated funding after scheduled boundary merely because age threshold large; finalize (or deterministic zero after grace) first. For test harness can manually advance Clock and feed mock snapshots. Staleness and missing data errors must be distinguishable from liquidation/capital errors. Do not bypass confidence/owner/feed identity even in relaxed profile (mock adapter explicit).

## 5. Funding sampler workflow (trusted V1)

Every interval for market: read authenticated oracle P, target standardized N (BTC initial $10k; tune $10k–20k), request executable bid and ask from every configured eligible maker off-chain using same one/two-maker routing logic. Calculate base Q=ceil(N/P) in executable lots so both routes cover the configured target and weighted average prices. Confirm quotes valid at observation time, capacity, no missing side; if insufficient depth skip sample and record reason. No actual test trade or last-fill requirement. Report `market_id, epoch, seq, observed_slot/time, impact_notional, actual_base_lots, bid_vwap, ask_vwap, bid_depth, ask_depth, oracle_reference_metadata, maker_universe_version, route_digest`. Sign reporter tx; program authenticates role and age/epoch/monotonic sequence, validates fixed point bounds, reasonable deviation, positive prices, bid<=ask, standardized depth/size and approved market version. Program uses authenticated P from current validated observation snapshot (not reporter's price); reject excessive report/oracle timestamp difference. Compute premium on-chain, add elapsed valid duration of previous premium, set new sample. Report digest aids audit only, not proof of completeness. Keeper never directly writes arbitrary funding index/rate.

At boundary: integrate only to exact end time, cap hold, compute avg on covered time. If coverage below threshold, finalize degraded zero and emit reason. Need boundary price from authenticated snapshot at/before boundary within age; define deterministic choice (latest accepted pre-boundary snapshot; keeper snapshots before due). If unavailable, after grace zero fallback, do not retroactively select favorable later price. Store epoch, rate, price and new F. In local compressed mode exact epoch duration factor. Duplicate finalization rejected; next epoch starts at prior boundary, not transaction time. If samples arrive after epoch end, finalize first, then new sample. No forward fill beyond cap. If long downtime, bounded catch-up zero/degraded intervals and block position-changing actions until synchronized. `TODO(funding-trust-v2)` in module and ADR explicitly describes future verified maker quote CPI path; future proof of completeness needed.

```mermaid
sequenceDiagram
 participant K as Funding keeper
 participant O as Oracle / risk snapshot
 participant Q as Approved maker quotes
 participant C as Clearing funding module
 K->>O: Read verified P and metadata
 K->>Q: Compute standardized executable routes
 Q-->>K: Bid/ask depth and prices
 K->>C: Signed impact report
 C->>C: Check role, sequence, age, bounds; accumulate premium
 Note over C: No trader writes
 K->>C: Finalize due epoch
 C->>C: Update F and authoritative snapshot atomically
```

## 6. Liquidation and settlement keeper algorithms

### 6.1 Isolated discovery / backstop scheduling

On oracle/F update, derive X_L/X_S/Y. Query each allocated shard directory and exact page occupancy or indexed cache. Compute all affected full ticks and boundary ticks; priority negative equity/nearest bankruptcy and larger stressed deficit, stable tie by market/shard/page/cohort. Re-read authoritative state before transaction. Select committed backstop lane based on actual free margin, cap and stress reserve. Prebuild required destination tick/receipt accounts, recheck current price and generation. Attempt full cohort if fully eligible and conservative funded reserve checks; otherwise individual. For individual order-bearing position cancel risk-increasing orders first under eligibility, then exact health and takeover. Negative equity with available insurance uses exact deficit or conservative group draw. If capacity exhausted or insurance insufficient, route emergency work to guardian; never retry same impossible transaction indefinitely. Oracle rebound invalidates current eligibility; drop/reevaluate rather than write stale liquidation flag.

### 6.2 Cross discovery and sessions

Maintain certificate version and market policy dependency versions for each portfolio, including flat unpaid claims. On DefaultPending/Recovery or policy change, invalidate affected certificates and enqueue all affected portfolios (not merely breached leg crossings); exact default-aware valuation and restriction checks, no collective stale authorization. Temporary haircut alone not forced-liquidation permission; check normal H or independently approved default rule. Reconcile/rebuild before restoring normal fast path. Maintain virtual leg ordered maps for each portfolio. On any relevant update, query breached ranges and union with currently flagged portfolios; evaluate exact portfolio from canonical state. Recompute certificate optionally if healthy false positive persists; update maps atomically in off-chain database. If unhealthy, begin liquidation session (on-chain exact check), cancel orders in bounded batches, choose worst-risk leg under deterministic policy and funded backstop. Resume session after failures/restart using sequence; check fresh portfolio health before each step. Recovered accounts exit only after required obligations resolved. Bankruptcy path collects actual shared cash once. Avoid processing thousands of permanent false positives via adaptive refresh and dependency queues; measure false-positive rates. Independent indexers/keepers can rebuild.

### 6.3 Loss collection / profit funding

Monitor signed realized trading/funding, negative open U, pending funding, pool shortage and actual bankruptcy separately. Prioritize flat debt and negative equity (liquidation/default evidence first); collect open losses only at authenticated mark, update basis, realize funding separately, offset opposite signed realized categories within market, enforce all current obligations. Positive open trading profit stays unrealized; never rebase for payout. Schedule pool funding per market/home shard; Normal only, eligible realized claims after debt checks, available unreserved cash and signed min. Partial/no-op for ordinary shortage, not default signal. Users may invoke same handler. Actual cash transfer and T/S/X deltas recorded atomically. Do not fund from receipt reserve or undrawn insurance. Funded withdrawals require exact current debt/margin/reservations. On verified unresolved bankruptcy, successful on-chain default gate before more ordinary payouts; if takeover fails do not assume reverted status is persisted. Separate settlement latency and insolvency metrics. Equal priority begins at committed gate; no retroactive clawback. Preserve unrelated funded balances and unrelated market liveness.

### 6.4 ADL and default escalation

Collect evidence of negative equity, actual insurance balance/draw limits and committed backstop availability. Try authorized funded takeover atomically if feasible; otherwise record verified unresolved bankruptcy and gate immediately before continuing multi-transaction resolution. If distressed exposure remains, guardian activates market-scoped emergency mode. Keeper searches opposite isolated profitable positions, ranks off-chain by published deterministic policy (suggest largest available economic profit/leverage, stable position ID tie; experimental), submits `adl_pair` at bankruptcy price computed and verified on-chain. Full pair first; if no matching size, partial path only once verified. Re-read after each chunk. If verified negative equity cannot be resolved atomically, record DefaultPending immediately before further ordinary profit payouts, not after exhausting multi-transaction attempts. If no valid pair or already-flat deficit remains, enter DefaultRecovery and restrict affected market/domain; other markets continue if independent. No user-funded cash haircut by default. Recapitalization can restore; complete claim enumeration and pro-rata impairment only after verified completeness feature enabled. Log every emergency activation, selected candidate rationale, haircut and unresolved amount. Guardian cannot manually declare debt zero.

### 6.5 Receipt worker

On cohort event, mark old generation economically closed in indexer, remove exposures from active health immediately. Keep historical membership to reconstruct. On user interaction or periodic bounded batch, materialize individual PDA using immutable receipt, update reservation ledger; no fresh oracle for historical result. Retry sequence races idempotently. Once remaining count zero, verify signed remaining entitlement zero, actual R-D equals frozen E (with explicit rounding), finalize reserves/refund, journal insurance and write-off exactly once. Never delete receipt before all claims resolved; prototype retains indefinitely. For UI show `liquidated_pending_materialization` with historical claim estimate vs actual funded claim and transaction status; never display stale cash as withdrawable.

## 7. Operational transaction construction

- JIT: preserve signed candidate universe and economic bounds; SDK prepares bounded destination pages for every plausible selected participant, with exact page validation in clearing. Price-only repricing allowed; structural epoch, candidate set, nonce and signature version enforced. Missing winning page -> atomic rejection/rebuild and new signature if message changes; explicit-leg fallback only with signed terms. Reuse predecessor executor reconciliation after ambiguous sends, never double-execute.
- Build a v1 transaction with all program, market and dynamic PDA addresses inline. Supply resource limits in the v1 header. Simulate before send where latency permits, set CU limit/headroom based on measured paths. Blockhash expiry and retry bounded; never re-sign a changed user intent without approval.
- Use expected account sequence, quote expiry, funding epoch and generation in instructions. Stale errors trigger reread/replan. Priority fees configurable; liquidation may prioritize higher, no infinite spam.
- Batch only independent work whose account count/CU fits measured bounds. Separate page preparation, fee sweep and funding from hot fills. Scheduler groups disjoint writes; avoid simultaneous same maker/backstop/settlement lane. No artificial global mutex across markets.
- Restart via last finalized checkpoint plus on-chain account enumeration; reconstruct pending receipts, sessions, epochs, orders and default status. Handle WS gaps, reorgs and duplicate events. Periodic reconciliation independent of event delivery.
- Metrics: oracle/funding age and missed epochs, premium sample coverage/deviation, candidate queue size/age, cross false-positive rate, breach-to-takeover latency, backstop available/reserved capacity, insurance target/actual, unpaid PnL and payout latency, vault-to-ledger reconciliation, pending receipt counts, account-lock/CU/packet failures, ADL/default frequency. Alarm on invariant mismatch, negative allocation, unauthorized signer, stale source, unresolved deficit or lost indexer sync.

## 8. End-to-end scenario checklist

1. Initialize domain/market, fund insurance/backstop and maker lanes; create trader isolated and cross accounts, deposit USDC.
2. Submit one/two-maker route, verify exposure and fee events, bitmap membership, exact health, no vault write on fill.
3. Price/funding updates without position writes; sample/finalize report; exact cross certificate candidate.
4. Profit close against new maker; collect open counterparty loss; fund profit and withdraw atomically, prove no over-allocation.
5. Trigger full cohort liquidation, verify backstop takeover and generation receipt without member PDAs; materialize in random order, duplicate attempt rejected, refund reserve reconciles.
6. Gap price into bankruptcy; insurance draw; simulate depleted reserve and emergency ADL; no eligible opposite fallback to scoped default. Independent market continues, affected unpaid claims gated.
7. Cross portfolio hedge false positive, then actual breach; session interrupted/restarted, all legs and negative cash obligations handled once.
8. Verify PnL claim reconciliation at every step, positive open gain cannot pay, funding separate, verified default gates all settlement lanes and invalidates active/flat cross dependencies; replay journal and receipt transitions.
9. List new market, add leg to existing cross MA, independent isolated new IP; account compatibility retained.
10. Kill/restart keepers/indexer, reorder events and inject forks; recover canonical sequence and pending work. Stress shared maker/settlement locks and compare sharding.

Acceptance: all financial invariants in 01 preserved; keeper omissions may delay actions but cannot fabricate eligibility, funded cash or closure. V1 trusted funding reporter and emergency guardian remain explicit exceptions for data completeness/selection, not exceptions to on-chain arithmetic. No production operation under relaxed test freshness.


### v0.3 operating additions

Keeper cadence/freshness unchanged from §4. Default detection is event-driven and periodic reconciliation, not delayed until a payout attempt or a full liquidation sweep. Monitor unresolved evidence and gate commit latency; no assertion of detection before every payout. Gate and policy version are on-chain, not a keeper cache. Log default evidence, status/epoch, journal counters, pending claims and recovery completeness; indexer handles only successful finalized canonical events, replays predecessor manifest/transport with new ABI. P03 signed repricing regression, P05 tick-aware retry and P11 full restart/ambiguous send replay from 07 are required. Retain `TODO(funding-trust-v2)` and LOCAL_DEV_RELAXED only for experimentation.

In clearing schema 3, `TickMembershipChanged` reports exact funded cash in accounting units. `CommittedLaneResidual` assigns the funded residual on a forced transfer to the originating lane. `LaneFractionChanged` records the fraction consumed in settlement. `LaneResidualReleased` reports the retiring position, its owner, both owner balances and the whole-atom credit. Resolve the market from that position for the retirement event. Bind event consumers and durable funding originals to the deployment, schema and signing domain.

On the fresh schema-4 page, reconstruct each cell's whole active atom count by summing the integer part of each individual member's exact funded cash. Compare this amount to the appended u64 for that cell. Rounding the aggregate would combine fractions belonging to separate members. Persist funding originals and signed fills under the schema-4 domain.

Emergency full-pair ADL events include the exact aggregate notional in the deployment's accounting units and the closed quantity in base lots. Both legs settle against this one notional. Consumers reconstruct any displayed per-lot price as a ratio.

The local schema-4 event names are `AdlAuthorized`, `AdlPairClosed` and `DefaultRecoveryEntered`. Persist the guardian's signed capacity report digest and record the named backstop when present. Clearing checks that receiver's actual capacity and the insurance available under the current gross epoch cap. The guardian attests to the search for eligible receivers. A later change in the role, epoch, generation, balances or prices can invalidate execution. Replay the exact aggregate from the close event and link it to the one-time permission. An unexecuted permission creates no financial posting. Explicit Recovery leaves the affected ordinary payment gate active and changes the policy revision without modifying claims.
