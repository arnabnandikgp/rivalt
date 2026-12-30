# 03 — Instruction handlers, atomicity and account access

[Index](README.md) · Previous: [Accounts](02-accounts-and-custody.md) · Next: [Engines](04-core-engines-and-implementation.md)

## 1. Conventions and common preflight

Account aliases in tables are from 02. `R` read-only, `W` writable, `S` signer. Lists are logical minimum/conditional sets, not generated Anchor IDL. Every instruction includes required program IDs, system/token program, payer and sysvars as appropriate; account metas deduplicated only after checking alias semantics. Never accept a maker margin as trader counterpart if it is the same financial record. Validate canonical owner/PDA/market/domain/custody shard/side/version, signer or delegated scope, current status, expected sequence/generation, and explicit limits. `remaining_accounts` must be parsed deterministically with exact required set and duplicate rejection; no user-controlled omission of adverse cross legs. Oracle freshness and funding epoch gates on economic mutations; only pure deposits, safe cancellation and administrative reconciliation may bypass stale price where no risk/claim valuation changes. All checked math errors fail atomically.

Handlers first load/validate existing state, resolve any stale liquidation generation (explicit pre-instruction or same atomic transaction with receipt accounts), compute transition plan in memory, verify every postcondition and reservation, then apply writes/CPIs and emit event. Transaction atomicity rolls back on error; never swallow CPI errors or accept partial FOK. In multi-maker split, aggregate final state and verify route total, user signed max cost/min proceeds, maker leg capacity and no intermediate bypass of margin. Ensure maker quote revalidation at execution. Price bounds and order expiry checked using on-chain clock/slot, not keeper clock.

```mermaid
flowchart LR
 A[Decode and authenticate] --> B[Resolve receipt / funding epoch]
 B --> C[Compute proposed financial transition]
 C --> D[Validate health, budgets, allocation and index]
 D --> E[Apply atomic updates and CPIs]
 E --> F[Emit committed transition event]
```

## 2. Initialization and configuration

| Handler | Authority | R | W | Purpose / checks |
|---|---|---|---|---|
| `initialize_protocol` | governance S | system | PC | Once, version and admin/upgrade controls. |
| `initialize_domain` | governance S | PC, mint | CD, VA, V, CL | Supported mint, authority, vault canonical. |
| `grant_role`, `revoke_role` | governance S | PC | RA | Scope role to domain/market, key, expiry. |
| `list_market` | governance S | CD, oracle identity | M, MS, F, FA, RP, SB, IL, IV, EB | Stable ID, risk limits, initial insurance/capacity; initialize bounded pieces across instructions, status non-trading until ready. |
| `configure_market` | governance S | CD | M, MS, RP, F/FA if schedule change | Version changes; no changing active tick width/shard modulus without migration. Timelock production. MMR/config update synchronized with authoritative snapshot. |
| `set_market_status` | governance or risk guardian S | M | MS/RP | Scope trading restriction; cannot bypass default epoch guards or reset settlement status. |
| `prepare_tick_page` | permissionless payer S | M | TP, optional RD nodes | Canonical sparse zero initialization; no occupancy without members. |
| `prepare_overflow_cohort` | permissionless payer S | M | TP, CO | Bounded ID/cap allocation; stable incarnation. |
| `register_maker` | governance + maker S | M/CD | MC, MB, MA/IP | Bind quote program and financial lane, no unfunded budget. |
| `register_backstop` | governance + backstop S | M/CD | BC, MA/IP | Committed margin, caps, cooldown. |
| `rebalance_exposure_budget` | governance/risk manager S | M | EB, MB/BC affected | Sum allocated <= configured global cap, cannot reduce below committed exposure/reservations. |

## 3. User and maker account lifecycle

| Handler | Authority | R | W | Effects |
|---|---|---|---|---|
| `create_margin` | owner S | CD | MA | Fixed mode/kind, custody shard, capacity; maker/backstop creation additionally approved. |
| `set_delegate` | owner S | CD | MA | Owner grants expiring trade, cancel and ordinary profit-payment permissions separately. Existing trade/cancel grants retain their scope. Withdrawal requires the owner. |
| `create_isolated_position` | owner S | MA, M | IP, MA count | Empty, unallocated, no tick. |
| `deposit` | owner/source token authority S | CD, VA, mint | wallet token, V, CL, MA | SPL transfer exact received amount, credit cash once. No health needed for pure free deposit. |
| `allocate_isolated` | owner S | M, risk P/F | MA, IP, old/new TP, RD if transition | Move free cash into IP; recompute risk key, no token CPI. |
| `deallocate_isolated` | owner S | M, risk P/F, MS | MA, IP, old/new TP/RD | Exact post health, free funded cash, no negative unpaid debt withdrawal. |
| `withdraw` | owner S | CD, VA, M/MS/P/F relevant | MA/IP, CL, V, destination, affected TP/RD | Resolve receipt, settle negative obligations, check post health, amount allocated to home shard, actual token transfer. Cross loads all legs. |
| `transfer_internal_cash` | owner S | domain, required risk data | source/dest MA/IP, TP/RD, CL if needed | Same domain. Settle due realized debt and apply post-transfer source admission and reservations. A different custody shard requires an actual backing transfer. |
| `close_empty_account` | owner S | CD | MA/IP | Only flat, both realized categories zero, no cash/reservation/receipt/epoch claims; replay identity retained. |

`deposit` can fund MA then allocate in a second instruction; atomic bundle if desired. Do not expose a stale-generation cash amount as spendable. Maker and backstop withdrawals validate committed budgets. On 2026-12-02 the owner approved immediate release for an ordinary maker after clearing verifies the lane is flat, both claim categories and all reservations are zero, and the capacity allocation is retired. Only committed backstop capital has a cooldown. Once the backstop gives withdrawal notice, its committed capacity remains available for new takeovers until the effective time. At and after that time, stop new assignments. Release requires zero open exposure, outstanding claims and reservations. An assignment accepted during notice can therefore keep the funds locked beyond the notice deadline. Cross new leg created in a free slot on fill; existing slot reused only when no obligations. Isolated order-bearing IP excluded from group tick on first order, reinsert when safe; group eligibility isn't a substitute for individual margin checks.

## 4. Execution and order management

### 4.1 Atomic market route (ADR-011/012)

`execute_best` / `execute_route` is signed-intent execution entry; `apply_fill` internal to clearing or tightly bound authorized CPI, not arbitrary maker call. SDK shortlists candidate makers (prototype 3); signed intent binds candidate identities, market, side, quantity, all-in limit, fee ceiling, expiry, nonce, schema/signature domain, expected position generation/sequence and structural quote epoch guards. Allocation NOT fixed for JIT. At execution authenticate all candidate books/quote programs and available depth; materialize required generations or reject; evaluate bounded one/two-leg allocations using actual financial admission, caps, funded fee and reservations; validate chosen read-only quote CPI. Price-only update allowed within signed bounds; disabled/stale/epoch-mismatched candidates excluded under signed contract, insufficient capacity not executable. Unlisted maker cannot fill. Actual selected amounts, fees, consumed depth, both sides and all tick changes commit together or revert FOK. Ranking/ties deterministic within signed candidate/search scope; do not imply global optimum. Explicit-leg entry retains signed exact quantities for fallback/comparator, same financial rules. Fee 2bps aggregate taker/0 maker, checked actual execution notional, rounded once per route; no fee on rejection. Owner decision 2026-12-02: ordinary JIT and explicit fills admit positive supported sizes and notionals under signed limits, a funded fee and complete v0.3 post-fill admission. There is no additional fixed ±10% oracle execution band or 1,000-atom venue minimum. The authenticated oracle remains the margin mark.

SDK prepares bounded destination pages/cohorts for trader and all candidate makers (see 02 §8.1). Actual computed destination validated before commit. If best otherwise-admissible route lacks prepared account, `MissingPreparedPage`; reject rather than silently choose inferior route. If preparation unbounded/exceeds packet budget, narrow signed search/candidates or use signed explicit-leg path; no deferred index update. Current old page, receipt, sequence, funded cash and structural epoch all validated. Declared writable accounts lock even if unselected.

| Handler | Authority | R | W |
|---|---|---|---|
| `execute_best` / `execute_route` / internal `apply_fill` | user/delegate or keeper with valid signed order | M, MS/RP, F, MC, candidate maker quote program/state, all cross risk inputs | trader MA/IP, candidate maker MA/IPs, MB, consumed depth, all prepared old/new TP/CO, RD only for page preparation or future reclaim, FS/CL fee allocations, OD if applicable |
| `place_order` | owner/delegate S | M, MS/P/F, all cross risk inputs | MA/IP, OD, reservation, TP/RD if group exclusion |
| `cancel_order` | owner/delegate S or permissionless expired/liquidation | M, OD identity | MA/IP, OD, TP/RD if safe reinsertion (requires fresh risk if financial change; can defer reinsertion) |
| `replace_order` | owner/delegate S | M, risk inputs | old/new OD, MA/IP, reservations, affected index |
| `execute_order` | permissionless keeper | OD signed intent, M, quote/risk inputs | route set, OD/reservation; nonce and expiry |
| `trigger_stop` | permissionless keeper | authenticated trigger price, OD | OD state or atomic route; trigger cannot bypass signed limit |

Order intent fields: ID, owner/MA/IP, market, signed candidate universe/structural epochs or explicit-leg terms, schema/domain, side, amount/remaining, all-in limit, fee ceiling, trigger and trigger source, TIF, reduce-only, expiry slot/time, expected generation/sequence, reserved cash and quote exposure, status. Durable limit/stop does not guarantee fill. A resting order reserves funded cash at the current authenticated mark using its signed execution limit and maximum fee. A flat one-lot buy capped at 100, with a current mark of 100, 10% IM and a one-atom fee ceiling, locks 11 atoms. If the mark falls to 80, a fill at 100 needs 29 atoms. Clearing may use the order’s own reservation and available unreserved funds. It must keep sibling reservations intact, recompute full admission at execution and leave the order unfilled on failure. Oracle updates alone do not resize the reservation. After an authorized partial fill, reserve the original funded risk amount multiplied by remaining lots divided by original lots, rounded up once from the original terms. Retain all unspent fee allowance. Each partial execution must independently satisfy its share of the signed all-in limit. Multiply the original total by the chunk quantity and divide by the original quantity. Round maximum buy cost down and minimum sale proceeds up. Enforce the gross price limit on the same fill and deduct each actual fee from the remaining cumulative fee ceiling. Release the remaining allowance on terminal fill, expiry or cancellation. Reserve worst-case IM and fees at placement; prevent multiple fills of same remaining quantity. Partial execution only if intent allows it; each route chunk FOK internally. Reduce-only cannot reverse or increase absolute position. Stop/TP/SL bound to position identity and generation; close invalidates them. Cancel/replace races via sequence and writable lock. If existing repo has durable reservations, preserve semantics or document migration.

### 4.2 Trade sequence

```mermaid
sequenceDiagram
 participant U as Trader
 participant R as SDK shortlist and preparation
 participant C as Clearing execution
 participant M as Approved maker programs
 U->>R: Request size / market / bounds
 R->>R: Preview candidates and prepare bounded pages
 R->>U: Candidate-bound transaction
 U->>C: Sign candidate universe and constraints
 C->>C: Authenticate current quotes, risk, receipts, funding
 C->>C: Bounded JIT selection and post-state admission
 C->>M: Validate selected quote logic read-only
 C->>C: Validate exact destination pages and signed limits
 C->>C: Atomically consume depth, fees, positions, ticks
 C-->>U: Selected fills or full rollback
```

Index update: remove old contributions before add new in plan; old and new can be same TP/CO, apply net delta once. Reverse may change side and page. Cross positions use no on-chain virtual index in prototype, but emit enough delta/snapshot data to rebuild off-chain certificates. Quote state may be read-only for price computation; if maker state mutates inventory, declare its W access and account lock separately.

## 5. Oracle and funding instructions

| Handler | Authority | R | W | Validation |
|---|---|---|---|---|
| `refresh_risk_snapshot` | permissionless | approved oracle, M, Clock | RP (and MS if needed) | Authenticated feed, positive price, confidence, monotonic publication slot/time, configured age, update only P and metadata. Preserve authoritative policy status/epoch/version; no IP/tick writes. |
| `sample_premium` | authorized funding reporter S | M, RP, RA, Clock | FA | Report seq/epoch, impact notional, bid<=ask, both route depths, bounds, sample age; compute premium on-chain from report + authenticated oracle. Explicit trusted completeness. |
| `finalize_funding` | permissionless | M, Clock, boundary oracle/RP | F, FA, RP | Epoch due, coverage and cap; finalize once, atomic F snapshot, next epoch; no IP writes. |
| `finalize_degraded_epoch` | permissionless after grace | M, Clock, valid oracle policy | F, FA, RP | Deterministic zero-rate fallback, audit event; no caller-chosen arbitrary rate. |

Do not permit position mutations after a due epoch before required finalization; either include finalization as pre-instruction or retry after keeper. Risk price updates may continue even when funding due. Missed multiple epochs: process bounded epochs one at time (zero if no valid coverage), no retroactive charges against positions mutated during gap; mutations blocked until caught up. Use boundary oracle timestamp semantics from 05. Actual execution fill history is event/indexer data, not required for funding sampler.

## 6. PnL collection, settlement and insurance (ADR-013/014/015)

| Handler | Authority | R | W | Effect |
|---|---|---|---|---|
| `realize_open_loss` (replaces unrestricted `realize_mark_pnl`) | permissionless | M, MS/RP/F | MA/IP | Only U<0: u_T+=U, B=qP. No positive open gain realization. Risk W unchanged before dust. Can combine collect. |
| `realize_funding` | permissionless or internal | M, RP/F | MA/IP | u_F+=G, J=qF; no cash; no trading rebase. Epoch gate. |
| `net_realized_categories` | internal/permissionless | M | MA/IP | Offset same-market opposite signed realized amounts equally; no cross-market netting or positive open U conversion. |
| `collect_loss` | permissionless | M, MS, RP/F; all cross inputs if cross | MA/IP, SB, CL, TP/CO cash_sum, reservation state if permitted | Loss-only rebase/funding realization and category netting; debit min collectible cash, credit market pool; preserve E/W, journal (+x,+x,0). |
| `settle_profit` | claimant owner S or current delegate S with profit-payment scope | M, authoritative MS/RP, current P/F and all relevant cross inputs | MA/IP, SB, CL, TP/CO cash_sum | Credit the claimant’s funded balance only. Normal status, current debt checks, realized eligible positive category and min/request/pool bound; journal (-x,-x,0); no token CPI. |
| `settle_and_withdraw` | owner S | combined current risk/status, mint, VA | combined settle/withdraw sets | Atomic bundle; if signed minimum withdrawal fails all changes roll back. |
| `sweep_fees` | permissionless or operations S | M/CD, VA/IA | FS, CL, V, IV, IL | Actual fee allocation transfer; Law II; no T/S change. |
| `top_up_insurance` | funder S | M, mint | IV, IL, source token | Actual transfer and reserve credit, not market S until drawn. |
| `initialize_insurance_journal` | governance S | market, domain, IL | new insurance journal | Initialize the source-specific sidecar and gross allowance once. |
| `insure_flat_default` | permissionless | current M/MS/RP, verified Pending epoch case, mint, risk layout, VA and IA | isolated debtor, margin, execution record, IV, IL, V, CL, SB, journal | Local fully insured case. Verify flat, exhausted, unreserved debt and generation. Transfer the entire draw, cancel exact debt and return whole source-owned refunds atomically. Preserve the market gate. |
| `draw_insurance` | internal liquidation/default only | M, IA/VA | IV, IL, V, CL, SB/reserve journal | Verified bad debt/reservation, caps, actual funds; injection (0,+I,+I) to S. |

The successor SDK exposes `buildV03ProfitPayment` and `buildV03SettleAndWithdraw` from `@rivalt/sdk/v03-execution`. Submit the latter's instructions together as one owner-signed transaction. Its payment and withdrawal share domain, ledger and margin. Supply the post-payment market accounts needed for debt settlement and admission. For isolated collateral, an explicit release from the position can precede the owner's external withdrawal.

In the local settlement profile, the delegate permission mask assigns bit 4 to ordinary profit requests. Existing trade and cancel grants retain bits 1 and 2. A verified negative-equity isolated account in Normal requires `record_default_pending` before ordinary collection. Record and collection may share one atomic transaction when the caller supplies their full accounts.

Preflight on eligible claims: settle due funding, recognize negative open trading obligations (positive U stays unrealized), offset same-market realized categories, check all occupied portfolio slots and other negative obligations; no positive claim funding while unresolved negative obligations under V1 conservative policy. If insufficient cash to collect, do not fabricate funded collateral; defer or resolve bankruptcy. Cross-market loss payments use shared cash once in deterministic market ID order. For settle_profit, exact portfolio preflight is check-only for non-target legs; when other legs require collection or realization, execute bounded explicit pre-instructions with their full writable sets or defer. Do not silently mutate omitted accounts. Affected trading/funding snapshots and default status must be current; risk/payout checks apply to flat claims too. Settlement partial/no-op allowed by signed minimum in Normal, distinguish `InsufficientFundedPool` from verified insolvency. `DefaultPending`/`DefaultRecovery` forbid ordinary claim funding on affected market all lanes; funded withdrawals remain subject to full debts, risk and locks. Never credit against receipt or unrelated allocations. Rebase/checkpoint/offset preserve W before rounding; cash collection/funding changes Ccash aggregates atomically even if K unchanged. Flat slot cannot be removed with unresolved category, receipt or epoch. Every transition checked against all three laws in 01 §5, including operation-derived T/S/X deltas and independent custody backing.

## 7. Liquidations and ADL

| Handler | Authority | R | W | Effect |
|---|---|---|---|---|
| `liquidate_isolated` | permissionless caller; preauthorized funded backstop | M, MS, RP/F, MC/BC identity | IP, backstop MA/IP, BC/MB, old/new TP/CO/RD, SB/CL, IV/IL/V if deficit | Exact H<=0; cancel/release orders first or bounded atomic path; transfer base at mark, fund deficit/positive residual, close and settle. No partial unsupported exposure. |
| `liquidate_cohort` | permissionless caller; authorized backstop capacity | M, MS, RP/F, canonical interval | TP/CO, RD only if preparation/reclaim required, backstop MA/IP, BC, its TP/RD, SB/CL, LR/LS, IV/IL/V if needed | All members eligible, full Q, reserve checks, atomic generation change. Zero individual member writes. |
| `materialize_receipt` | permissionless or owner | LR, M, canonical IP RiskRef | IP, MA if count, LS, CL | Recompute exact residual, move funded reserve to cash, invalidate old exposure/sequence, decrement members once. No current oracle required for historical closure; no new exposure. |
| `finalize_receipt` | permissionless | LR | LS, SB/CL, IL/IV/V if refund | Count zero, reconcile actual totals, release claim excess/refund unused insurance from reserved funds. |
| `begin_cross_liquidation` | permissionless | all authoritative risk inputs | MA, LQ | Exact full H<=0; lock new risk/withdrawals, snapshot session identity. |
| `cancel_liquidating_orders` | permissionless | LQ, OD identity | MA/IP/OD/reservations | Bounded safe release, sequence checks; no forced new risk. |
| `liquidate_cross_leg` | permissionless | all current risk data, LQ | MA/CP, backstop and cap, TP/RD, SB/CL, optional insurance | Deterministic selected leg, reduce exposure, current health; stop on recovery per policy. |
| `finish_cross_liquidation` | permissionless | current portfolio risk | MA, LQ, affected settlement allocations | Confirm recovered target or flat; resolve remaining debt, no double cash use. |
| `adl_pair` | authorized emergency keeper initially | M, MS/RP/F, RA | bankrupt IP, opposite IP, their TP/RD, SB/CL, orders if bounded | Exact negative E; insurance/capacity insufficiency documented and verified under defined eligibility; price at bankruptcy, current opposing unrealized trading profit covers the entire sacrifice, existing realized claims are protected, post-close health checked, equal opposite reduction; no rank claim. |
| `record_default_pending` / `begin_default_epoch` | permissionless with verified negative equity/unresolved obligation; guardian may separately restrict trading | M, canonical evidence, current P/F and complete cross view if applicable | MS/RP, DF | If not fully resolved atomically, record evidence and epoch; gate ordinary unpaid payouts for all shards, bump policy version; commit successful status-only transition even if takeover unavailable. Empty SB alone insufficient; negative virtual cross leg alone insufficient; exact full cross equity and attribution required. |
| `enter_default_recovery` | permissionless verified transition / scoped guardian | DF, evidence of residual unresolved shortfall | MS/RP, DF | Gate persists; assign claims to complete recovery cohort; no arbitrary keeper haircut. |
| `enumerate_default_claims`, `finalize_default_epoch`, `claim_default` | permissionless | authoritative cohort proof | DF/DB, SB/CL, claim MA/IP | Research gated: complete enumeration required; never trust asserted denominator. Until implemented only recapitalization/reconciliation. |
| `recapitalize_default` | funded signer | DF, M | V/CL/SB, DF/journal | Actual new cash; injection journal, no premature reopening. |
| `resolve_default_status` | permissionless verified reconciliation / scoped governance | DF, obligations/capacity proof | MS/RP, DF | Restore Normal only once reconciled, reserves/capacity restored and index assumptions requalified; bump policy version. |

All liquidation paths consult current policy version. If default-affected, no stale collective/certificate authorization: exact individual checks under normal and default valuations. Temporary haircut alone does not authorize forced liquidation; normal H<=0 or separately verified emergency rule required. Allow safe deposits/cancels/reductions; restrict new risk and unsafe withdrawals across dependent portfolios including flat claims. When a takeover cannot resolve verified bankruptcy, separate successful record_default_pending must persist gate; returning Err rolls back all writes, including status. No per-SB mass update: MS/RP gate authoritative. Receipt journal transitions follow 01 §5.3; signed remaining entitlement and exact cash reserve are separate.

The signed local `register_backstop` instruction creates a dedicated root and position, moves the owner’s funded commitment to that position, and reserves the approved base limit from the shared market budget. Governance and the owner sign the terms. `request_backstop_exit` fixes the effective timestamp. `release_backstop` checks expiry, an empty position, zero reservations and an unindexed execution record before returning the lot allowance and moving cash to that owner’s backstop root.

The local `prepare_trader_residual` instruction prepares the owner’s canonical entitlement account. `liquidate_isolated` binds the old generation, both execution-record sequences and the current policy revision. The solvent trader path reads custody and writes the protected entitlement, settlement allocation, closure and both authoritative risk memberships in the transfer transaction. `liquidate_isolated_insured` additionally binds both token vaults, vault authorities, collateral mint, market insurance and the gross funding-epoch journal. For a verified deficit it requires full funding and both measured token balance changes before committing the takeover. Fractional insurance refunds remain owed to their originating fund. During an existing default, an eligible trader can take out its already funded residual while a positive unpaid claim stays on the flat leg at the original epoch.

Schema 6 admits at most 16 live orders on each isolated position, including limit, trigger and reduce-only orders. Replacing a live order retains its slot. A full ADL pair supplies the complete set of live order PDAs for both isolated positions. Clearing authenticates their addresses, generations, counts and summed reservations. It cancels all obligations backed by the exhausted debtor collateral and all current-generation orders on the opposing position. Older-generation orders on the opposing position can be supplied read-only and keep their reservations. Each changed financial account emits one compact `AdlOrdersReleased` event with the released amount and terminal revision for every affected order. A failed pair restores all reservations, orders and authority state. Standalone keeper cancellation still requires the existing authority, expiry or verified maintenance breach. The limit is provisional and applies to new placements. Existing account layouts retain their meaning.

For both individual and packed orders, a live direct cancellation requires the owner or the current delegate with mask 2 and a grant expiry strictly after the current time. Replacing or revoking the grant takes effect on the next instruction. Mask 1 authorizes trade operations including order initialization. The separate order-expiry and maintenance-breach checks remain available to keepers. [Decision and one-atom example](../DECISIONS.md#30-december-2026--apply-the-cancellation-mandate-to-both-order-formats)

On the unified schema-7 profile, new isolated durable orders use up to two position-local pages with 16 reusable rows each. The limit is 32 across all kinds. The owner or current trade delegate initializes a page and places or replaces an order. Only the recorded payer can close an empty page. Packed place, cancel and execute bind the full order ID and expected revision. Existing authorization, placement reserves, price limits, triggers, fresh admission, atomic settlement and membership rules apply. A full ADL pair supplies every page with live rows. A page with any affected row must be writable. Count and reservation coverage include older opposing rows even when they remain untouched. See the [storage contract and qualification](../verification/packed-orders.md).

Normal backstop liquidation consumes actual capacity and updates backstop risk membership. If a full tick fails cap or reserve checks, return specific error; keeper selects smaller cohort or exact member fallback. If tick no longer eligible after rebound, reject without writing generation. No flag-only closure without exposure transfer. For group receipt reserve formula and mixed-equity refund see 01 §6. V1 no liquidation fee; optional later explicit capped residual fee. For individual ADL only full-size pair first; partial slice and cross extensions behind verification gate. ADL emergency authority may not bypass mathematical conditions; it must not select arbitrary healthy opposing users without disclosed eligibility. A proof of *global* backstop insufficiency is not cheap; prototype trusted risk guardian authorizes emergency mode after keeper evidence, plus on-chain checks on named capacity/insurance; production needs bounded capacity registry or verifiable exhaustion. Never claim permissionless optimal ranking.

### 7.1 Cross session semantics

Begin requires complete exact health check. Subsequent chunks use current P/F, not start snapshot; deterministic order, max lots and backstop available. Each chunk must reduce exposure and preserve financial conservation. Before every step, recompute exact normal maintenance on all current legs and flat obligations. When its surplus is strictly positive, stop forced transfers immediately. Initial-margin admission still applies to new risk and withdrawals. A remaining default or payment restriction continues under its own policy. At zero surplus, liquidation remains eligible. Bound a chunk by the first whole lot that restores positive surplus at the current mark. Session can be resumed by any valid caller, not original keeper only. No blanket ability to force arbitrary healthy legs; policy requires risk reduction, and exact portfolio validation. A failed chunk leaves previous committed chunks intact (multi-transaction not globally atomic), no new exposure/withdraw until session finishes. Track remaining legs and sequence; restart-safe.

After clearing verifies negative equity on the complete cross portfolio, each market with a current net collectible debt on that portfolio pauses ordinary claim payments. A market with no such obligation stays open. The session's `collect_cross_debt` guard names the first actionable market. Supply every occupied market's current state and risk witness, each settlement shard receiving a credit, and writable risk entries for holds being released. A single guarded step spends shared cash once in ascending market-ID order and commits the full allocation and hold changes atomically. Per-market collection events carry the same session step. Reconcile physical debits against the sum of exact pool and dust credits for that step. Each committed collection removes this case’s restriction from a market only after its obligation settles. Other unresolved cases continue to restrict that market. With 60 funded atoms and BTC and ETH debts of 50 each, both markets pause. BTC receives 50 and can reopen, ETH receives 10 and stays pending for 40, and unrelated SOL stays open. The pause protects funded collateral and permits safe exposure reductions.

## 8. Account budgets and concurrency plan

Estimated logical account counts for prototype, excluding extra CPI/program/signers/system accounts and worst-case directory paths. These are not measurements.

| Path | Estimated core set | Main locks / concerns |
|---|---|---|
| One-maker isolated fill | 2 margin/position records + up to 4 old/new tick pages + 3 market/risk/config + maker budget/config + fee/cash lane (~12–16) | shared maker and fee/cash lanes; directory path conditional |
| Three-candidate JIT, max two selected | Candidate quote/cap/position accounts plus old and possible destination pages for all candidates and trader; no fixed count until measured | Unused writable locks, search and preparation cost; reject/rebuild if missing; explicit-leg fallback |
| Two-maker split | 3 financial participants, up to 6 tick pages, two quote/cap sets (~18–26) | worst-case side reversals and occupancy changes |
| Cross fill (16 active legs) | packed MA + maker IP + risk entries/pages + maker tick pages + fees/caps | direct per-market feeds may exceed budget if many auxiliary accounts; packed risk entries reduce |
| Price refresh | oracle, config, risk entry/page | page writer vs concurrent risk reads |
| Funding finalization | config, oracle, F, FA, RP | one market writer; no trader writes |
| Cohort takeover | cohort/page, backstop, cap, its old/new pages, receipt pair, settlement/cash, risk state, optional insurance vaults (~12–22) | no member accounts; conditional directories/CPIs |
| Receipt materialization | IP, LR, LS, CL, MA as needed (~4–6) | same LS contention; multiple members can batch only measured bounds |
| PnL settle | user/IP, SB, CL, market status, tick cash aggregate (~4–8) | shared pool allocation |
| Withdraw | user/IP, CL, V, destination, VA, token program, risk/tick inputs | actual vault write lock |
| ADL pair | two IPs, risk, up to four pages, pool/cash, emergency config | order and directory paths, no rank scan |

Directory worst case up to 11 ancestors per changed page; if two participants move to entirely different signed radix prefixes, combined slow path may exceed 64-account v1 budget. Options: bounded configured directory range with shallow nodes; preinitialize directories/pages; treat occupancy as conservative superset (bits may remain set when page empty, no false negatives), defer cleanup to separate transactions; or split maintenance from atomic fill with authoritative page state and discoverability invariant. Recommended prototype use monotonic directory bits for allocated pages (not exact nonempty pages), exact TP.occupied for active ticks. Set directory path during prepare; fill then only changes page word. Indexer skips empty pages. Clearing path bits only under explicit reclaim protocol, never on normal trade. This is the directory policy specified in 02: directory tracks allocated/superset, TP bitmap exact. Keep bounded sparse paths and no false-negative discovery.

Include every account address inline and measure the signed v1 packet for each route. Precreate destination page(s) and directory paths before fill where needed, with permissionless payer and spam/rent policy. If expected membership changes before execution, reject and retry; never silently omit old page. For group liquidation, preparation may create receipt account in same atomic transaction or precreate inactive receipt shell; activation only in commit, immutable thereafter. Avoid writing global market state on every fill unless measured prototype accepts it; migrate to local exclusive budgets.

## 9. Error taxonomy and retry policy

`OpenProfitNotEligible`, `UnresolvedNegativeObligation`, `RiskPolicyVersionMismatch`, `CandidateNotSigned`, `StructuralEpochMismatch`, `Unauthorized`, `WrongDomain`, `WrongMarket`, `WrongAccountOwner`, `BadPda`, `BadVersion`, `DuplicateAccount`, `IncompletePortfolio`, `StaleOracle`, `OracleConfidence`, `FundingEpochDue`, `InvalidQuote`, `QuoteExpired`, `LimitViolation`, `InsufficientInitialMargin`, `NotLiquidatable`, `TickNotFullyBreached`, `TickCapacity`, `BackstopCapacity`, `InsuranceInsufficient`, `InsufficientFundedPool`, `NegativeObligation`, `ReceiptRequired`, `GenerationMismatch`, `AlreadyMaterialized`, `DirectoryTransitionRequired`, `MissingPreparedPage`, `DefaultRestricted`, `ArithmeticOverflow`, `InvariantViolation`.

Keeper retries stale sequence/generation or missing page after reread; stale oracle/funding trigger maintenance; capacity/insurance errors route to fallback; not-liquidatable drops current candidate but keeps cross breached monitoring; unauthorized/overflow/invariant errors alarm, do not retry blindly. Event emission never used as proof of economic commit without transaction success and confirmation. All multi-transaction sessions use monotonic IDs and reconcile after fork/restart.

## Local execution and owner decisions, 2026-12-02

The `local-fills` build exposes `execute_best` and `execute_route`. Both validate signed nominees, current publications, participant finances and canonical risk pages before committing. The active market requires configured budgets and funded market insurance. Each selected maker receives its own read-only quote CPI. Withdrawal settles realized debt and due funding first. An open trading loss enters the full post-withdrawal admission check at its current mark without a basis reset. Funding finalization must use a finer common index shared by both sides and attribute its increment to the current boundary. Discarded fractions never enter a subsequent epoch.

An ordinary cross withdrawal with obligations supplies each occupied market’s canonical read-only state and risk entry in addition to its cash accounts. Each market receiving a realized debt supplies its writable settlement shard. `release_position_cash` validates the isolated root, live membership and old/new pages, settles the child’s realized amount and transfers admitted cash to its owner’s root. The root withdrawal may follow in the same transaction. An open fractional realized debt rounds up on withdrawal, with exact settlement and separate dust credits. Restricted or funding-due inputs refuse the transaction. The P03 profile uses the authenticated local oracle and has no nonzero funding finalizer.

The local schema 3 instructions `liquidate_committed_lane` and `liquidate_committed_lane_insured` authenticate the victim's canonical active maker or backstop capacity as a read-only witness. The receiver supplies its own exclusive funding and exposure limit. A positive funded residual remains on the distressed position, including any fraction. Clearing spends that fraction on the lane's own financial obligations and includes it in exact maintenance, admission equity and tick membership. Admission requirements still round up. After all exposure, claims and reservations clear and any notice matures, retirement moves the lane's fractional entitlement into its owner's canonical residual account. Supply that writable account for a nonzero lane fraction. If the sum crosses a whole atom, also supply the collateral domain and writable cash ledger for the backed reclassification.

### Local schema-4 collective receipt instructions

The explicit local collective test build implements `liquidate_cohort`, `materialize_receipt` and `finalize_receipt` on custody shard zero. The immutable receipt PDA derives from the domain, canonical source page, offset, incarnation and old generation. A separate mutable settlement PDA derives from its receipt. Commit authenticates the current policy and interval, reserves both sources, transfers the entire signed quantity to the consenting funded receiver, reindexes it and advances the old cell. Every member retains its historical record until a permissionless materialization verifies that exact identity against the receipt. Positive trader residuals join the owner's funded entitlement. A committed lane retains its whole and fractional residual. Finalization requires complete signed reconciliation, releases only the unused earmarked funds and returns the actual refundable whole atoms to the same insurance fund. Concurrent receipts may finish in different funding epochs. Refunds preserve the gross draw counter.

### P10 local session instructions

`begin_cross_liquidation` verifies the entire current portfolio, binds a fresh session PDA and records every provisional debtor market when total equity is negative. `record_cross_deficit` extends a live case after deterioration. `liquidate_cross_leg` checks the committed step and both account revisions before a transfer to a consented backstop. `collect_cross_debt` posts at most one market’s share of actual funded cash per transaction. A keeper cannot pay a later market while an earlier market can collect. `finish_cross_liquidation` requires current recovery or a settled flat account and clears the session lock after the case has released all of its market holds. Each instruction revalidates the packed margin and current canonical snapshots. A transaction failure preserves the prior committed step.

## Ordinary maker recovery and live capital

The opt-in unified profile adds three instruction discriminators within schema and signature version 7. Existing PDA seeds, account sizes and legacy-profile interfaces are preserved. A client interpreting schema 7 must recognize maker lane state 2 as claim-only and execution policy 3 as maker unwind. Coordinate readers and writers before upgrading any funded deployment. The feature requires no conversion of existing balances.

| Instruction | Authority and inputs | Committed effect |
|---|---|---|
| `unwind_maker` | Top-level transaction signature of the maker root owner or its unexpired flag-8 delegate. Uses an explicit RouteIntent, current source registration and lane, and ordinary explicit counterparty accounts. A PDA owner may set a scoped delegate by signed CPI. | Strictly reduces the source's signed position without reversal. Selected willing makers supply all opposite exposure. Both sides pass the existing planner. The source has its own limit, funded remainder and reservations, and pays the normal aggregate fee. Source quote depth is untouched. Membership, route nonce, fees and settlement commit atomically. |
| `adjust_maker_capital` | Capital owner signature, positive whole-atom amount, direction, expected root and execution-record sequences. Supply the live registration, lane, isolated position, root, immutable domain identity, exposure budget, layout and record. | Transfers existing funded cash between that root and its active lane. Validates the old cell and generation, updates old and destination membership and funded contributions, advances root, lane and record sequences, and emits custody and budget events. A missing required page rolls the entire transaction back. |
| `release_flat_maker_capital` | Capital owner, ordinary retirement accounts, no open position, signed basis, funding checkpoint, negative trading or funding balance, live orders or reserved base/cash. At least one positive claim remains. | Moves whole cash to the root and releases any backed lane fraction through ordinary retirement accounting. Sets the lane to claim-only, returns its capacity once, and keeps the same position, child and market claim identity. Further funded payments can be released when they arrive. Ordinary retirement closes the account when every claim has cleared. |

For capital additions, the root supplies free cash. Required old and destination pages follow from the exact before and after risk contributions. For releases, also supply the current market-state and authenticated risk snapshot. Supply the domain CashLedger and the market settlement shard as writable remaining accounts if collection credits that shard. A debt-free transfer has no global custody, token vault, settlement or fee writer. The assigned market lot budget is read-only. Capital adjustment cannot refill consumed liquidity, edit the signed lot ceiling or refresh a quote. Withdrawals to SPL still use the ordinary root withdrawal.

For a release, realize due funding and offset signed realized obligations within the lane. Whole debt uses funded cash. For remaining fractional debt, use the lane's own backed remainder before charging a further whole atom. Credit the exact debt to settlement and the excess of that final charge to market dust. Leave open trading basis intact. With post-transfer funded units (F), whole reserved cash (R), unit scale (U), remaining net marked claim (C), absolute lots (Q) and authenticated price (P) in internal units per lot, require

```text
abs(position lots) + reserved base <= assigned base
F - R*U + min(0, C) >= U * (ceil(Q*P*IM_bps/(10000*U))
                              + ceil(Q*P*stress_bps/(10000*U)))
```

Positive unpaid claims remain subject to ordinary payout and market-default rules. An open trading loss enters admission without an obligatory basis reset. The old and new risk contributions use exact funded cash, including the lane-owned fraction. Price freshness, funding boundaries and closed cohort generations continue to govern their respective operations.

Version-1 transactions sign the instruction discriminator, account addresses and all order terms. The initial recovery route supports canonical explicit counterparties with a different approved executable from the source. It can refuse for exhausted depth, insufficient fee funding, stale inputs, inadequate admission or absent pages. The owner's right to seek a close does not supply a counterparty. [Verification](../verification/maker-capital.md)
