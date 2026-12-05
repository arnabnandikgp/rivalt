# 02 — Account layouts, custody and state partitioning

[Index](README.md) · Previous: [Architecture](01-architecture-and-math.md) · Next: [Instructions](03-instructions-and-transactions.md)

## 1. Design objectives

The account model must support isolated and cross margin from the outset. Listing a market must not resize existing user accounts or change any existing market ID. An oracle update must not write a trader, maker, tick, or payout ledger. Ordinary fills should not touch SPL token vaults. No global writable account in the hot path unless deliberately accepted as a measured prototype bottleneck.

This is a logical schema. Names and integer widths below are proposals; derive actual `repr(C)` / Anchor zero-copy layouts with explicit padding, discriminator/version, alignment, `size_of` tests, no Rust enum/bool in POD data unless encoded as checked integer tags, and checked serialization. Never reinterpret an existing deployed account without migration. All amounts use canonical fixed-point units from 01; i128 fields may need wider intermediate multiplication. Store exact notional and checkpoint product/remainder where needed, not rounded price averages. Account discriminator and layout version are validated on every read.

## 2. Ownership, namespace and seed encoding

`clearing` owns all financial state, position records, risk ticks, receipts, vault authority and SPL custody control. `aggregator` handles authorized route execution but cannot directly modify clearing accounts. Each approved maker program owns its quoting state only. Oracle publisher owns oracle feeds; clearing verifies approved feed identity and freshness. Token program owns SPL vault data; authority is a clearing PDA. Keep role registry and governance distinct from funds.

PDA namespace uses short fixed ASCII prefixes and fixed-width LE numeric seeds (u16/u32/u64, i64 two's-complement); use public-key bytes for authorities and parent PDAs. Never concatenate variable-length ambiguous values; enforce Solana seed lengths/count; store canonical bump and validate owner, discriminator, identity, domain, market, side, shard, page and version. Signed page IDs use order-preserving biased key only for radix indexing, not for signed LE PDA identity. Avoid seed changes across upgrades. Account kind/mode is checked, not inferred from signer name.

| Symbol | Account | Seeds (prefix, components) | Primary writer |
|---|---|---|---|
| PC | ProtocolConfig | `cfg` | Governance |
| CD | ClearingDomain | `domain, domain_id:u16` | Governance / init |
| RA | RoleAuthority | `role, domain_id, market_id:u32, role_tag, signer` (market-scoped grants) | Governance |
| VA | VaultAuthority | `vault_auth, domain_id, shard:u16` | Clearing signer seeds |
| V | CustodyVault | `vault, domain_id, shard, mint` | SPL Token via clearing |
| CL | CashLedgerShard | `cash, domain_id, shard` | Clearing cash transitions |
| M | MarketConfig | `market, market_id:u32` | Governance |
| MS | MarketState | `mstate, market_id` | Status, epochs, risk control |
| RP | MarketRiskPage | `risk_snap, domain_id, page_id:u32` | Verified snapshot refresh |
| F | MarketFunding | `fund, market_id` | Funding finalizer |
| FA | FundingAccumulator | `fund_acc, market_id` | Funding sampler |
| SB | SettlementShard | `settle, market_id, custody_shard` | PnL allocation |
| FS | FeeShard | `fee, market_id, lane:u16` | Fills / sweeps |
| IV | InsuranceVault | `ins_vault, market_id, mint` | SPL Token via insurance authority |
| IA | InsuranceAuthority | `ins_auth, market_id` | Clearing signer seeds |
| IL | InsuranceLedger | `ins, market_id` | Deposit, sweep, draw |
| MA | MarginAccount | `margin, owner, account_id:u32` | User/clearing |
| IP | IsolatedPosition | `iso, MA, market_id, sub_id:u16` | Clearing |
| CP | CrossPositionPage (future) | `cross, MA, page_id:u16` | Clearing |
| MC | MakerConfig | `maker, maker_id:u32` | Governance / maker authority |
| MB | MakerBudget | `maker_cap, maker_id, market_id, lane` | Fills / reallocation |
| BC | BackstopCapacity | `backstop_cap, MA, market_id` | Backstop / clearing |
| TP | RiskTickPage | `tick, market_id, side:u8, shard:u16, page_id:i64` | Clearing |
| RD | RiskDirectoryNode | `rdir, market_id, side, shard, level:u8, prefix:u64` | Clearing occupancy changes |
| CO | OverflowCohort | `cohort, TP, offset:u8, cohort_id:u16` | Clearing |
| LR | LiquidationReceipt | `liq_receipt, TP, offset, cohort_id, incarnation:u64, generation:u64` | Create once |
| LS | ReceiptSettlement | `liq_claim, LR` | Materialize / final release |
| OD | OrderIntent | `order, MA, order_id:u64` | User/keeper |
| LQ | PortfolioLiquidation | `liq_session, MA, session_id:u64` | Clearing |
| DF | DefaultEpoch | `default, market_id, epoch:u64` | Clearing resolution |
| DB | DefaultClaim / book page | `default_claim, DF, claim_id` | Resolution / claimant |
| EB | ExposureBudget | `exposure_cap, market_id, lane:u16` | Governance / local consumption |

M and MS separate static configuration from mutable status. For prototype use one dedicated risk snapshot per hot market, and authoritative F; later packed snapshots can be introduced with explicit consistency rules. Avoid duplicate sources of truth. Domain ID not necessarily a seed of every child when parent identity already commits it; validate the domain relation anyway. No account per possible tick. Market IDs monotonically allocated, never recycled; close market only once positions, claims, receipts, orders and reserves are exhausted. New market needs no MA migration.

## 3. Custody and cash ledger

### 3.1 Single physical shard first; scalable logical architecture

Use one USDC domain vault initially. All user, maker and backstop cash is held under clearing PDA authority. Separate per-market insurance SPL vaults. Settlement pools are internal funded allocations, not separate required SPL accounts. Deposits transfer USDC in; withdrawals transfer out; trade/PnL/funding changes internal balances. No user wallet authority is required for collecting authorized loss from deposited cash. Maker programs have no vault signing permission.

```mermaid
flowchart TD
 D[USDC clearing domain] --> V[Physical custody shard 0]
 V --> U[Funded user and maker cash]
 V --> S[Market settlement allocations]
 V --> R[Reserved receipt allocations]
 V --> F[Accrued fee allocations]
 S --> B[BTC pool]
 S --> E[ETH pool]
 S --> N[New market pool]
 I[Separate market insurance vault] -->|actual draw| V
 U -->|deposit / withdraw| W[Wallet token accounts]
```

Ledger categories must be disjoint. `CashLedgerShard` tracks aggregate actual allocations; individual MA/IP and SB/LS/FS balances refine them. Funded backstop cash is included in active cash (not extra insurance). Cash that belongs to a closed generation is no longer active even if its stale PDA still shows it; materialization reads receipt to avoid double counting. Reserve transfer and claim state are atomic.

Proposed fields:

```rust
struct CashLedgerShard { // logical
    domain_id: u16, shard: u16, mint: Pubkey, vault: Pubkey,
    active_cash: u128, pool_allocated: u128,
    receipt_reserved: u128, fee_allocated: u128,
    other_allocated: u128, rounding_dust: u128,
    sequence: u64,
}
struct SettlementShard {
    market_id: u32, custody_shard: u16,
    available_funded_cash: u128,
    outstanding_realized_credit: u128, // optional metric, not spendable
    outstanding_realized_debt: u128,   // optional metric, not spendable
    default_epoch: u64, status: u8, // mirrored for audit only; MS/RP is authoritative
    journal_insurance_in: u128, journal_insurance_out: u128,
    journal_debt_writeoff: u128, journal_claim_impairment: u128,
    journal_external_recovery: u128, journal_recovery_refund: u128,
    journal_dust_signed: i128,
    sequence: u64,
}
struct InsuranceLedger {
    market_id: u32, vault: Pubkey,
    committed_available: u128, pending_refund: u128,
    draw_limit_per_epoch: u128, drawn_this_epoch: u128,
    epoch: u64, target_reserve: u128,
}
struct FeeShard {
    market_id: u32, lane: u16, custody_shard: u16,
    protocol: u128, insurance: u128, operations: u128, dust: u128,
}
```

Metrics for outstanding claims may become expensive global writes; keep optional/off-chain unless used for normative default resolution. The actual available pool and reserved balances are authoritative. Every reallocation has equal debit/credit. For the approved final flat fractional-debt collection, track subatom settlement carry per market/shard and a separate funded market dust balance. The two sum to the single atom debited from cash. Only complete available settlement atoms may fund ordinary claims. Exclude the dust reserve from S, and count both suballocations exactly once at subatom precision when reconciling physical custody. CL aggregate writers are a real lock bottleneck if every fill moves cash to fees; in prototype measure it, then partition fee/settlement/cash allocations into independently funded ledger lanes with explicit sums. A single physical vault can back disjoint lanes without being written for every internal allocation; an on-chain root does not have to be updated for every lane-local movement if invariant is inductively enforced by exclusive budgets. Do not simply drop total tracking while allowing unbounded lane spending.

### 3.2 Sharded custody extension

Assign each cash-owning account a home shard at creation, independent of risk shard. A settlement allocation belongs to a specific `(market, custody_shard)`; transfer credit to an account in another shard requires actual token movement between vaults plus both ledger updates, or a formally specified prefunded rebalancing mechanism. Never credit cash in shard B by debiting A's ledger without moving backing. For cohort liquidation, all members must have the same custody shard or maintain per-shard sums and include every required shard atomically. Recommended: include home custody shard in risk cohort identity or deterministically map risk shard to home shard for isolated accounts. Prototype shard=0 simplifies this. Cross account cash is in one home shard; claims attributed per market. Risk sharding does not itself partition cash.

The fresh single-shard implementation records the gross draw cap, last charged funding epoch, gross draws in that epoch, source-owned refundable units, cumulative draws, actual refunds and canceled debt in a separately initialized `InsuranceJournal`. Its PDA seeds are `ins_journal`, domain address, little-endian market ID (`u32`) and little-endian custody shard (`u16`, currently zero). It binds the originating market insurance ledger. The allowance is market-wide. Supporting multiple custody shards requires either one market-level gross draw counter or exclusive shard allowances whose sum is capped by the market total. The physical custody ledger includes this backed carry among settlement allocations. Only the market’s available allocation can fund ordinary eligible creditors.

Insurance top-up: signer transfers USDC into insurance vault, IL credits. Fee sweep: decrease accrued insurance allocation and CL fee balance, SPL transfer from custody to IV, IL credit. Insurance draw: decrement available reserve and actual IV tokens, credit SB/CL in receiving shard. Refund only from reserved same-cohort funds. Reconciliation checks actual SPL amounts against allocated ledgers, mint decimals, token program, owner and authority. Unsolicited direct transfers create surplus, not user credit. Production should use supported USDC mint / token program only; no transfer-hook/fee mint without explicit accounting support.

## 4. Margin and position layouts

A wallet may own multiple margin subaccounts. Mode fixed after initialization except migration of a flat, debt-free, reservation-free account. An isolated MA is a container for available unallocated cash and independent IPs; allocated IP cash is not simultaneously in MA free cash. A cross MA owns one cash balance and its packed portfolio. Use the same core math for Trader, Maker, Backstop tags; maker/backstop use isolated by default; enforce additional caps. Prototype IP PDA per `(MA,market,sub_id)`; optionally one active position per market/sub_id. Close/replace retains stable generation identity and order nonce; do not let account recreation reset replay protections.

```rust
struct MarginHeader {
    authority: Pubkey, delegate: Pubkey,
    delegate_expiry: i64, delegate_permissions: u32,
    domain_id: u16, custody_shard: u16, account_id: u32,
    mode: u8, kind: u8, status: u8, version: u8,
    free_or_cross_cash: u128, reserved_cash: u128,
    position_count: u16, position_capacity: u16,
    sequence: u64, liquidation_session: u64,
}
struct PositionCore {
    market_id: u32,
    q_lots: i64, cost_notional: i128, funding_checkpoint_product: i128,
    unsettled_trading: i128, // positive only from closed quantity; negative loss-only rebase
    unsettled_funding: i128, // separate realized funding
    // u = checked_sum(unsettled_trading, unsettled_funding)
    funding_epoch: u64, order_reserved_cash: u128,
    open_order_count: u16, sequence: u64,
    // optional UI basis/cumulative PnL is not financial authority
}
struct IsolatedPosition {
    margin: Pubkey, core: PositionCore, sub_id: u16,
    cash: u128, risk_ref: RiskRef,
    status: u8, version: u8,
}
struct RiskRef {
    market_id: u32, side: u8, shard: u16, page_id: i64,
    offset: u8, cohort_id: u16,
    incarnation: u64, generation: u64,
    indexed: u8,
}
struct CrossPortfolio {
    header: MarginHeader,
    slots: [PositionCore; 16], // prototype; occupancy bitmap or sentinel with explicit occupied flag
}
```

Flat slots with either unsettled category nonzero, unresolved claim/default epoch or open orders remain occupied; close only when base=0, both categories zero (after explicit permitted netting), no reservations or receipt. Cross portfolio capacity counts occupied slots, not total listed markets. No two active legs for same market in one cross account (net them). Every cross risk check enumerates all occupied slots, verifies supplied market data exactly covers required markets, no duplicate or omission. Virtual allocations/certificate data off-chain; not stored as authoritative cash. Additional packed pages later require complete page set or verified summary, and no silent partial health check. A user may open new markets in existing eligible cross account up to capacity. Isolated can create independent IPs without expanding the MA. Cross mode compatibility gate per market/risk group and domain.

## 5. Risk storage and bitmaps

### 5.1 Sparse signed radix directory

Risk page width 64 ticks; 64-bit occupancy word per page. Signed page ID mapped into unsigned order by XOR sign bit (`(page_id as u64) ^ (1<<63)`). Use base-64 radix groups over biased page key: up to 11 levels for 64 bits; top level only valid 4 high bits. A node stores a 64-bit mask of allocated children (a conservative occupancy superset). Prefix is canonical high bits at that level; level 0 leaf-directory bits identify pages, upper bits identify child directory nodes. Create only required nodes; set ancestors during page preparation. Do not clear directory bits on ordinary membership changes. The page occupied word is exact; empty allocated pages can be skipped. Verify canonical path and masks. Sparse hierarchy trades bounded worst-case account path for no arbitrary price range; experiment with smaller configured signed domain plus extension if account count too high. Keep separate directories per `(market,side,shard)`. Indexer can enumerate page PDAs without traversing on-chain directory; bitmap on-chain useful for verification/discovery. No global root writes on common trades.

```rust
struct DirectoryNode {
    market_id: u32, side: u8, shard: u16,
    level: u8, prefix: u64, allocated_children: u64,
    version: u8,
}
struct CohortState {
    incarnation: u64, generation: u64, members: u32,
    q_sum: i128, w_sum: i128, cash_sum: u128,
    // optional exact diagnostic aggregates u_sum, B_sum, J_sum
    cohort_cap_base: u128, flags: u16,
}
struct TickSlot {
    primary: CohortState,
    overflow_count: u16, active_overflow_count: u16,
    next_cohort_id: u32, // never reuse IDs without incarnation change
}
struct TickPage {
    market_id: u32, side: u8, shard: u16, page_id: i64,
    layout_version: u8, incarnation: u64,
    occupied: u64, slots: [TickSlot; 64],
}
```

Actual 64-slot struct size must be measured; primary target ~6–8 KiB plus header, but optional aggregates/metadata could exceed it. If >10 KiB creation/growth path or compute unsuitable, use 32 slots/page or staged initialization; page width is versioned and immutable for active market. Use fixed records and direct offsets, avoid Borsh deserializing entire large page on every fill. Overflow cohort account same cohort state plus parent/identity. In initial build cap one primary cohort per tick shard, then bounded overflow after group liquidation proven. If capacity full, safe rejection/retry/alternative cohort; no arbitrary reassignment that changes K. Risk shard assignment stable hash(IP address, market/version) modulo N; if custody sharded, partition within home shard. Start 4/8/16 benchmark. Do not rehash live positions when changing N; new epoch layout plus explicit migration or retain old layout until empty.

Every membership mutation subtracts exact old Q/W/cash contribution, adds exact new contribution, updates count and the exact page occupancy mask on transitions, validates side/key interval and cohort cap. Zero base or ineligible-for-group order-bearing position is excluded from group aggregates; still tracked off-chain and individually liquidatable. Position with active order may move to individual-only index on order placement; return when reservations clear, all atomically. This deliberately trades group coverage for safety; revisit group-compatible lazy cancellation later.

Page creation: payer funds rent, initialize canonical all-zero state, set allocated directory paths in preparation transaction. Actual membership sets only exact page occupancy. No trust in preflight. Fast path omits directory writes; if destination page missing, fail `MissingPreparedPage`, prepare and retry. Clearing directory bits is a separate future reclaim operation. Writable flag itself causes locks even when not written. Sparse page can be reclaimed only if empty, no live cohort, and persistent incarnation allocator/receipt identities prevent old references resolving to new state. Prototype avoid reclaiming pages; receipts retained. Later rent return policy and tombstone registry needed.

### 5.2 Worked storage estimate

BTC risk key width $25, page span $1,600. K=90,012 -> tick 3600, page 56, offset 16. K=108,000 -> tick 4320, page 67, offset 32. Allocate both pages only if needed; no gap pages. For aligned $60k span ~2,400 ticks, ~38 pages/shard (39 possible if unaligned). 8 shards/side x2 sides x38=608 pages, ~4.75 MiB at 8 KiB/page, excluding headers/overflow/receipts; real sparse population may smaller. 100k positions do not require 100k risk pages; IP storage still O(N). Negative and very large funding-adjusted keys must pass checked range bounds.

The successor's local fine-index build is fresh clearing schema 2 with cash ledger 4, signed intent version 2 and event schema 2. Its financial coefficients, settlement allocations and cohort W use 10¹² quote units per funded atom. Published oracle prices and initialized tick widths still use 10⁶ price subatoms per quote atom. Maker quote ABI 1 is independently versioned. Deploy into a fresh zero-balance bank. An in-place conversion would require a separately approved migration covering every balance, open and flat claim, checkpoint, index, page, signature domain and projection.

## 6. Market and funding state

```rust
struct MarketConfig {
    id: u32, domain_id: u16, oracle: Pubkey, oracle_adapter: u8,
    base_lot_size: u64, price_scale: u64, funding_scale: u64,
    risk_tick_width: u64, page_width: u16, risk_shards: u16,
    imr_bps: u16, mmr_bps: u16,
    maker_imr_bps: u16, backstop_imr_bps: u16,
    cross_group: u16, cross_eligible: u8,
    impact_notional: u64, funding_cap_bps: u16,
    config_version: u64,
}
struct MarketRiskEntry {
    market_id: u32, config_version: u64,
    price: i128, funding_index: i128,
    oracle_publish_slot: u64, oracle_publish_ts: i64,
    funding_epoch: u64, snapshot_sequence: u64,
    imr_bps: u16, mmr_bps: u16, status: u8,
    settlement_status: u8, risk_policy_version: u64,
    default_epoch: u64, // authoritative gate; valuation derived from status
}
struct MarketFunding {
    market_id: u32, cumulative_index: i128,
    epoch: u64, next_boundary_ts: i64,
    last_boundary_price: i128, last_rate: i128,
}
struct FundingAccumulator {
    market_id: u32, epoch: u64,
    start_ts: i64, last_sample_ts: i64, last_premium: i128,
    integral: i128, covered_seconds: u32, sample_count: u32,
    report_sequence: u64, last_report_hash: [u8;32],
}
```

For isolated use direct authoritative market data; for cross pack 8/16/32 market entries per page, hot BTC/ETH dedicated entries as needed. Critical freshness decision: never allow cache to lag authoritative F while accepted as current. Prototype prefer one authoritative risk entry containing P/F/config used by both engines; update entry atomically in funding finalization / oracle refresh. `MarketFunding` owns accumulator schedule, not a second divergent authoritative F; if both store F, update together and check equality where both passed. If using packed page as authority, all consumers use it; no separate newer state invisible to readers. Oracle/funding refresh must preserve authoritative settlement gate, epoch and risk_policy_version; no stale snapshot overwrite of default status. Market config changes publish corresponding entry atomically or invalidate trading until synchronized. Per-entry freshness, not page freshness. Packed page writers conflict with all readers; benchmark. Static registry pages can be read-only. Hundreds of market listings need not enlarge per-portfolio state.

## 7. Backstop, receipts and default state

```rust
// Opening a lane consumes available market capacity. Verified retirement releases it once.
struct ExposureBudget {
    market_id: u32, maximum: u64, assigned: u64, maker_stress_bps: u16, risk_revision: u64,
}
// This maker's capacity is isolated in the named market and lane.
struct MakerBudget {
    maker_id: u32, market_id: u32, lane: u16,
    margin: Pubkey, max_abs_base: u128,
    reserved_base: u128, allocation_version: u64,
}
// The canonical isolated position holds committed cash once. The capacity PDA
// binds its identity and exclusive terms to the same market exposure budget as maker lanes.
struct BackstopCapacity {
    version: u8, bump: u8, margin: Pubkey, position: Pubkey, market: u32,
    max_abs_base: u64, reserved_base: u64, stress_atoms: u64,
    cooldown_seconds: i64, exit_after: i64, active: u8, sequence: u64,
}
// Local individual closure: the immutable individual_close PDA binds the isolated trader
// position and its pre-transfer generation. A frozen gain remains owned by the flat leg.
// The trader_residual PDA binds the funded subatom balance to domain, wallet and custody shard.
struct LiquidationReceipt { // immutable
    market_id: u32, side: u8, shard: u16, page_id: i64,
    offset: u8, cohort_id: u16, incarnation: u64, generation: u64,
    close_price: i128, funding_snapshot: i128, funding_epoch: u64,
    config_version: u64, close_slot: u64,
    total_q: i128, total_w: i128, total_cash: u128,
    members: u32, claim_bound: u128, insurance_draw: u128,
    signed_frozen_equity: i128, // sum E_i*; computed from Q/W and receipt snapshot
    refund_bound: u128, backstop: Pubkey, custody_shard: u16,
}
struct ReceiptSettlement { // mutable
    receipt: Pubkey, remaining_members: u32,
    claim_reserved_remaining: u128, refund_reserved: u128,
    actual_claims: u128, actual_bad_debt: u128,
    remaining_signed_entitlement: i128, // initial E_tick, subtract signed E_i* on materialize
    finalized: u8,
}
struct PortfolioLiquidation {
    margin: Pubkey, session_id: u64, start_slot: u64,
    status: u8, remaining_legs: u16,
    // cursor/selected market, risk snapshot metadata, debt tracking
}
struct DefaultEpoch {
    market_id: u32, epoch: u64, status: u8,
    recorded_shortfall: u128, funded_recovery: u128,
    detection_slot: u64, risk_policy_version: u64,
    evidence_position_or_receipt: Pubkey, evidence_sequence: u64,
    // epoch assignment and signed obligation transfer history
    authoritative_expected_claims: u64, enumerated_claims: u64,
    total_eligible_claims: u128, payout_numerator: u128,
    payout_denominator: u128,
    // complete-cohort commitment/cursor; not finalized without proof
}
```

Receipt identity includes incarnation and generation; no overwriting old snapshots. Member materialization authenticates stored RiskRef and consumes its entitlement exactly once by transitioning IP out of closed generation with sequence bump; optionally per-member claim PDA if needed for audit. Do not trust a caller-supplied claim amount. Receipt mutable counters update atomically; final release only when count zero and bounds checked. Receipt close/rent reclaim disabled in prototype. Insurance draw/refund are actual token/account allocation operations, not a negative cash balance. Default epoch claim completeness is an unresolved research gate; no haircut finalization until proof exists. Trading status `Normal`, `ReduceOnly`, `Retired` is independent of settlement status `Normal`, `DefaultPending`, `DefaultRecovery`, `Resolved`. Authoritative MS/RP gate and risk_policy_version must be updated atomically; all SB lanes consult it, not stale per-shard status. Domain-wide restriction only if shared obligations make it necessary.

## 7.1 Reconciliation and default-policy data (ADR-014/015)

For an individual forced takeover, account for any fractional funded residual by trader and collateral domain. Keep that allocation disjoint from the market’s spendable pool, ordinary market dust and the originating insurance fund’s refund. Subsequent credits and whole-atom releases must be reconciled against the same trader’s backed balance (document 01 §5.5).

No global writable reconciliation root. The journal columns in SB are illustrative lane-local cumulative counters; keep independent operation IDs/events and explicit source balances. `X = insurance_in - insurance_out + external_recovery - recovery_refund - debt_writeoff + claim_impairment + signed_dust_and_other_authorized_adjustments`; other recovery refunds debit their own counter. Counters must be updated with the corresponding financial operation, not from an after-the-fact difference. Define versioned journal reason enum and exact deltas in pure plans. No compulsory SB write on T-neutral fills. Per-market T is derived from all current open and flat claims (both categories) plus signed receipt and transferred obligations. S sums available and reserved claim/refund/recovery allocations once, excluding active cash. The reference ledger and indexer independently reconstruct the three laws (§01.5). Any rounding reserve must have explicit ownership and no double counting with CL. If implementing separate journal account, use `journal, market_id, custody_shard, lane`, exclusively allocated lane with atomic writes; not an authoritative global total on every trade.

ReceiptSettlement.remaining_signed_entitlement equals frozen signed E minus materialized member signed E, not remaining cash reserve. At remaining_members=0 require signed entitlement zero (or named bounded rounding residue), actual R/D reconciled to frozen E, claim/refund balances nonnegative; release/refund only as specified in 01. A write-off or impairment must have unique debt/claim identity and epoch, and cannot repeat. Transfer unresolved negative balance to explicit signed debt record if not written off (proposed `debt, market_id, epoch, position_id, sequence`; never duplicate receipt). DefaultEpoch completeness mechanism remains gated; do not use optional SB statistics as proof of enumeration.

MarketRiskEntry publishes authoritative settlement_status and policy version alongside P/F; MS is control record, both synchronized if duplicated. No loop to rewrite SBs or IPs on default entry. Cross dependency index off-chain tracks market ID for occupied flat and active slots; certificates include market policy version vector/hash. All financial instructions with affected claims consult authoritative status, not a cached virtual allocation. Isolated group eligibility disabled while policy non-normal. Default recovery finalization must not silently reclassify funded allocations. Preserve state/version boundaries between predecessor accounts, v0.2 design and implemented v0.3 schemas.

## 8. Account-lock and size engineering

Rivalt v1 transport limits are 4,096 signed packet bytes, 64 enforced transaction accounts, 1.4M CU maximum, 10 MiB account data, 10 KiB instruction growth; verify actual feature set on target runtime. All account addresses are inline. The runtime independently enforces locks and loaded-data limits. All referenced PDAs must be supplied; no dynamic read of arbitrary tick from bitmap. Use zero-copy bounded arrays. Precreate page paths when needed, avoid huge account init inside fill. No global mutable market registry on fills. Keep optional OI, analytics, reverse mappings off-chain unless needed for financial authority.

| Hot lock | Prototype | Scale path |
|---|---|---|
| Price snapshot | dedicated market | pack cold markets; avoid grouping hot writers |
| Risk pages | 4–16 independent shards | tune page width/shard count, bounded overflow |
| Directory | page preparation only | monotonic allocated-page masks; no ancestor writes on fills |
| Maker margin | one lane per maker | multiple separately funded lanes/caps |
| Settlement/cash | single custody shard, market pools | exclusive allocation lanes, explicit transfers |
| Backstop | independent funded account | multiple capacity lanes |
| Token vault | only deposit/withdraw/sweep/draw | physical vault sharding |
| Cross portfolio | one writable MA | concurrency per independent portfolio, not within same portfolio |

For each handler measure actual loaded accounts, writable accounts, bytes, CU, lock collisions under skewed workload. Do not claim a 128-leg cross portfolio fits until risk-page and settlement account paths benchmarked. See 03 for transaction sets.


### 8.1 JIT candidate preparation and writable locks (ADR-011/012)

SDK prepares canonical old pages for trader and each potential selected maker; derive bounded candidate destination sets under price, amount, fee, funding, collateral, position generation/sequence and structural quote constraints. Use exact integer range bounds; near-zero/reversal can blow up K so never assume a price-only range. Precreate missing page/directory and bounded overflow cohort as needed; validate canonical identity/incarnation in clearing. Deduplicate accounts without allowing duplicate logical participant aliases. If actual best admissible route needs a missing page or receipt/capacity record, fail atomically; no delayed tick update, no silent inferior route. Restrict candidate/price/quantity search contract or build signed explicit-leg fallback when set exceeds transaction bounds. Price-only repricing within the signed contract may change winner; structural epoch/identity changes cannot. SDK preview includes candidate count separately from executed-leg count. Every writable declared account locks even if unselected; compare three candidates vs two, explicit route vs JIT, clustered vs dispersed page sets. P05/P12 qualify actual packet/account/CU and retry rates. All affected quote-depth accounts writable only where consumption is committed through authorized interface; pricing CPI itself read-only and no vault signer.

### Local settlement allocation for ordinary withdrawal

The fresh version 3 cash ledger is 76 bytes including its discriminator. Its active, fee and settlement atom totals are disjoint. Each market and custody shard has a canonical `settle, market_id, custody_shard` account. Its pool and dust balances are independently recorded in quote subatoms. Their sum across markets equals the cash ledger’s settlement atoms times the subatom scale. Ordinary withdrawal debits the full funded atom allocation and credits these two components in the same transaction. External SPL transfers cannot spend either component as active margin. This layout requires freshly initialized accounts. Version 1 and 2 cash bytes retain their historical meanings.

### Fresh exact funded lane accounts

Clearing version 3 appends an eight-byte funded remainder to `Isolated`. The remainder is less than one atom and belongs to the originating committed lane. In this profile, funded cash is whole cash times 10¹² plus that remainder. Tick cells retain 60 bytes and record their cash sum in those same exact units. Cash-ledger version 5 backs the settlement pools, ordinary dust, owner residuals, active-lane residuals and source-owned insurance refunds with its whole settlement allocation. Whole capacity can move from settlement to active only after deducting the exact corresponding entitlement. Each position, market and owner is counted once. All accounts and order-signing domains are freshly initialized. Schema 1 and 2 bytes retain their original meanings.

### Collective custody on fresh local schema 4

The 4,393-byte tick page retains the 41-byte header and 64 contiguous 60-byte cells. A final array of 64 little-endian u64 values holds the sum of whole active member atoms for each cell. Every authenticated membership change updates both the exact funded total and the whole sum. Closing a cohort reclassifies exactly those whole active atoms into settlement. Its funded fractions already reside in settlement. Local clearing, event and signature versions are 4, the cash ledger is version 6 and the isolated position retains the schema-3 funded remainder. Initialize a fresh domain. Previous page bytes retain their own layout and economic meaning.

### Emergency ADL authorization on local schema 4

The permission PDA uses `adl_auth, evidence_address, guardian_role_address, nonce_le_u64`. It stores the domain, market, detecting evidence, current policy revision and distressed generation, guardian role, nominated keeper, optional named backstop, expiry and single-use flag. The role must remain active at execution. Only a successful whole-pair close consumes the permission. Entering explicit Recovery increments the market risk-policy revision and preserves its evidence epoch, account balances and claims.

### P10 local cross-session layout

Fresh schema 5 extends `Margin` with a `u64` active session ID and `MarketRiskEntry` with a `u32` cross-case count and an independent isolated-default flag. `PortfolioLiquidation` binds domain, margin, session ID, start slot, committed step, completion and up to 16 debtor market IDs. A new epoch opens on the first restriction. A verified isolated case joins an already pending cross epoch. The last cross-case release restores ordinary payout eligibility only if independent isolated evidence is absent. This local profile requires fresh accounts and signature version 5. It retains the existing cash ledger’s version 6.
