# Default recovery contract

[I01 · Implementation sequence](../implementation.md) · [Financial authority](01-architecture-and-math.md#72-default-detection-settlement-priority-and-last-resort-recovery-adr-015) · [Ledger oracle](../../tests/reference/recovery.py)

**Scope.** This contract defines a conservative, fully backed exit for a verified default. The first implementation target is an opt-in unified market. The release has no general isolated exit. The [R05 prototype](https://github.com/arnabnandikgp/rivalt/blob/93752c691bc814a1066c1c320cd72971f553ab69/research/r05/README.md) is evidence for two small books. Its append-only counter, test market ID and token capacity thresholds are excluded from this design.

## Three questions for each affected market

1. Who owns the exposure? Continue eligible risk-reducing actions, funded takeover and the existing guardian-authorized equal opposite isolated pair. A remaining position belongs to its actual holder, including a backstop. Zero signed lots alone can conceal two open sides.
2. Which claims have backing? Stop ordinary payments when the first attributable default commits. Keep custody, settlement resources, residuals, pending fees and source-owned insurance refunds disjoint. A previously funded balance remains funded. Include pending receipt entitlements exactly once. Preserve earlier valid payments and check the full portfolio before any new payment or withdrawal.
3. Which new risk can the market carry? Test fresh independent marks, current funding, index and page readiness, active receiver commitments and remaining insurance draw limits separately. A new deposit does not itself answer the first two questions.

## Transitions and authority

| Input | Required effect | What remains possible |
|---|---|---|
| Empty pool, solvent debt | Stay ordinary. A minimum payment may fail. | Collect, then pay the eligible claim and allow an otherwise eligible owner withdrawal. |
| Verified isolated deficit | Record evidence once and advance the epoch and policy as applicable. An existing cross hold can already own the epoch. | Continue authorized recovery operations. Other markets remain independent. |
| Verified cross deficit | One hold per affected session and debtor market, complete portfolio valuation, shared cash in ascending market order. | Remove only the dependency that actually settled. The last cross collection can clear a cross-only hold. |
| Escalation | Preserve evidence and epoch, advance policy once. | Ordinary payout stays disabled. A payout cannot be inferred from the stored evidence. |
| Reconciliation in progress | Bind a bounded observation to market, epoch, policy, contributing state revisions and complete membership. | Resume after interruption. A changed dependency requires replacement or restart of its affected work. No stale seal can authorize a transition. |
| Full financial reconciliation | Report the result separately from authority. Never use a keeper-provided claim sum or an indexer as proof. | Only a separately verified settlement path may fund an eligible claim. Keep the risk hold. |
| Return to normal | Require current backing, zero other holds, qualified risk data, adequate sustainable capacity, correct revision and one policy transition. | Invalidate pre-transition work and preserve old evidence. The next verified incident gets a new epoch. |

The full-reconciliation observation is deliberately conservative. The first path requires flat positions, no negative claims or unsettled competing entitlements, no unresolved reservations or orders, no unprocessed receipts or insurance obligations, no unresolved fractions or dust, exact matching of the available pool to eligible positive claims and physical custody coverage. Unsupported portfolios or uncertain membership stay held. No instruction may apply this restriction to an unrelated healthy market.

**[Approved economic rule](../DECISIONS.md#26-december-2026--fully-backed-payment-during-an-isolated-risk-pause).** Two flat winners have claims of 50. At 80 collected, both claims remain 50. Insurance of 19 cannot settle the complete 20 debt. With 20 drawn, the pool becomes 100 but the source can be empty. Paying from a reconciled pool while keeping risk paused is a distinct permission. Under the approved rule both may collect after full reconciliation. The release gate remains in place pending qualification. With 21 funded and a gross limit of 20 the leftover atom is still unavailable for another draw in the same funding epoch.

## Writer inventory

Each public entry point appears once in the primary responsibility list below. This list is a review obligation for changes to the ABI. It does not certify program writes. An operation may affect more than one category. A future adapter must inspect the actual post-state and update every affected contribution atomically. Reads and pure preparation do not warrant a new global write per fill.

| Responsibility | Entry points | What to track or recheck |
|---|---|---|
| Deployment and market configuration | `initialize_protocol` `initialize_domain` `list_market` `configure_market` `set_market_status` `activate_local_market` `revise_market_maintenance` | Identity, configured revisions, risk terms and life cycle. |
| Authority | `initialize_signing_domain` `grant_role` `update_role` `set_delegate` | Recheck current authorization at action time. Never turn review authority into custody authority. |
| Price and funding | `initialize_local_risk` `refresh_risk_snapshot` `initialize_funding` `refresh_funding_mark` `sample_premium` `finalize_funding` | Mark freshness, boundary, finalized index, funding epoch, sequence and policy. |
| Registry and ticks | `configure_risk_layout` `prepare_directory_root` `prepare_directory_child` `prepare_tick_page` `prepare_position_record` `prepare_cross_record` | Distinguish registration from open exposure. A flat position with a claim can lack an active tick. |
| Membership | `create_margin` `create_isolated_position` `attach_cross_market` `close_isolated_position` `close_empty_margin` | Handle retirement, reuse, generation and portfolio changes. |
| Custody | `deposit` `withdraw` `release_position_cash` `move_isolated_cash` `transfer_internal_cash` `prepare_trader_residual` | Disjoint allocations and collection on withdrawal, including affected cross legs. |
| Price publication | `enroll_binding` `publish_binding` `reprice_binding` `revoke_binding` | Publication eligibility and reservations. A quote is never admission capital. |
| Fills | `execute_best` `execute_route` `execute_best_of_menu` `unwind_maker` `execute_resting_order` `execute_packed_order` | All participating legs, accrued fee, order status, reservation, membership and portfolio. |
| Reservations | `initialize_resting_order` `place_resting_order` `cancel_resting_order` `initialize_order_page` `close_order_page` `place_packed_order` `cancel_packed_order` | Track live orders even with zero held atoms. Distinguish page storage from obligations. |
| Settlement | `initialize_market_reserves` `collect_loss` `settle_profit` `initialize_fee_counter` `sweep_fees` | Exact claims and pool, gross losses, fee liabilities and wallet eligibility. |
| Insurance | `initialize_insurance_journal` `top_up_insurance` `insure_flat_default` | Actual source delta, physical transfer, refund carry, gross budget and written-off debt. |
| Exposure | `liquidate_isolated` `liquidate_isolated_insured` `liquidate_committed_lane` `liquidate_committed_lane_insured` `liquidate_cohort` `materialize_receipt` `finalize_receipt` | Old and new holders, insurance, residual ownership, unmaterialized and reserved entitlements. |
| Cross | `begin_cross_liquidation` `liquidate_cross_leg` `record_cross_deficit` `collect_cross_debt` `finish_cross_liquidation` | Every changed market, shared cash once, session serial and step, independent holds. |
| Local reopening | `resume_isolated` | Requires governance and a current isolated case. Changes risk status and advances policy and risk sequences without moving funds. Disabled outside local-recovery. |
| Default | `record_default_pending` `authorize_emergency_adl` `adl_pair` `enter_default_recovery` | Evidence, permit consumption, both generations, reservations, claims and policy revision. |
| Backstops | `initialize_exposure_budget` `configure_exposure_budget` `register_backstop` `request_backstop_exit` `release_backstop` | Commitments, encumbrances, notices and configuration are checked again before admitting risk. |
| Maker capital | `register_maker` `open_maker_lane` `manage_maker_lane` `retire_maker_lane` `release_flat_maker_capital` `adjust_maker_capital` `retire_maker` | A released principal can leave a live claim. A stopped quote never retires the financial claim. |

The [reference oracle](../../tests/reference/recovery.py) covers the existing ledger's state, including its explicit cross-session and durable-order extensions. It performs a complete scan, keeps positive and negative sides separate, and never mutates the market. It cannot authenticate a scan, process an unrepresented receipt, or confer a payment right. Test program account coverage and requalification separately.
## I02a · Bounded accounting primitive

[Implementation](../../crates/financial-core/src/obligations.rs) · [Full scan comparison](../../tests/reference/test_obligation_replay.py) · [Boundary tests](../../crates/financial-core/tests/obligations.rs)

Initialize one zeroed summary per configured shard in a fresh market. The core accepts 1, 2, 4, 8, 16 or 32 shards, matching the risk layout. The owning adapter must derive the shard from canonical identity, bind the domain and incarnation and require exactly one live contribution per financial slot or unresolved receipt. It must use authenticated before and after states from the same mutation. A bare aggregate and a caller-supplied old value cannot prove that a position exists. No release handler consumes these totals.

Keep seven quantities per shard. Count open slots, encumbered slots, live cross dependencies, fractional slots and outstanding receipts. Separately sum flat positive and flat negative units after netting trading with funding within each slot. Open positions block regardless of net signed exposure and never require a whole-register rewrite at each mark. Funded cash is outside this sum. A zero-cash reservation can still have a live order. One unresolved receipt blocks the observation even if its former position disappeared.

Subtract the old contribution and add the replacement with checked arithmetic. Retiring a settled slot leaves no history-dependent scan cost. An identical contribution leaves the sequence alone. This sequence only versions that aggregate. Re-read any other controlling state, including the policy, custody, capacity, journal and holds, before acting. A valid flat-credit result means only that those five counts and the debt are zero. Require the entire canonical shard set at the point of observation.

The host tests compare 81 observations per precision profile, including nine observations from actual reference transitions. The remainder exercise structural membership and churn at 24, 25, 1,000 and 10,000 identities over 1, 8 and 32 shards. These include a receipt phase and a full retirement followed by reuse. The structural books are arithmetic fixtures, with no claim of market reachability. Kani checks the replacement algebra with bounded magnitudes, sequence handling including overflow and signed rounding around one whole atom. Run `pnpm test:financial` and `cargo test -p rivalt-v03-core --test obligations --features unified`. The Kani harnesses are discoverable through the existing proof inventory.

A rolling summary costs at most one changed summary per touched shard if aggregated in the adapter. It can introduce new shared writes on opening and closure. Compare this with a revision-bound paged snapshot before selecting an account layout. Native keys, writable overlap, bytes, CU, liveness under concurrent changes and completeness of writer integration remain open.
## I02b · Resumable directory comparison

[Scan primitive](../../crates/financial-core/src/obligations/scan.rs) · [Comparison](../../crates/financial-core/tests/recovery_scan.rs)

Pin the market layout, epoch and policy across all work. Start each shard from its current directory incarnation, revision and dense member count. Apply at most 16 consecutive, authenticated contributions per step. A partial page never commits on failure. Re-read all current directories when combining the results. A changed directory invalidates its own scan, even if membership count is unchanged. Reuse other shards only when the global scope and their versions still match.

The host comparison assigns records round-robin, runs both paths, changes one outstanding receipt on the first shard after the last page and verifies the old combined result refuses. A replacement scan for that shard must reproduce the rolling totals. All 12 books also agree before the change. The table counts pages with members. Final checks still include empty shards.

| Members | Shards | Initial pages | Members to reread | Retry pages |
|---:|---:|---:|---:|---:|
| 24 | 1 | 2 | 24 | 2 |
| 25 | 1 | 2 | 25 | 2 |
| 1,000 | 8 | 64 | 125 | 8 |
| 10,000 | 1 | 625 | 10,000 | 625 |
| 10,000 | 8 | 632 | 1,250 | 79 |
| 10,000 | 32 | 640 | 313 | 20 |

Reproduce with `cargo test --locked -p rivalt-v03-core --features unified --test recovery_scan -- --nocapture`. The page limit is a host bound. Pages are not measured Solana transactions. One final observation checks up to 32 pairs of directory and result values. Storing each in a separate account would consume 64 keys at 32 shards before any other account. A future adapter must co-locate values, choose fewer shards or use an independently qualified layout. Repeated changes to a busy directory could also starve a scan.

Prefer rolling totals for the ordinary recovery path, using the slower complete scan to check them independently. Both paths require authenticated membership and versioning. Neither can prove that an unobserved writer participated. Compare actual account writes and signed costs before selecting the live layout. The release remains unchanged.

## I02c · Canonical account projection

The unified [reader](../../programs/clearing/src/execution/recovery.rs) takes the actual bytes of an isolated position and its margin, a cross margin, or a receipt and its settlement. It checks address, owner, type, exact size, version, bump and local relationships before projecting a contribution. The identity is the market and physical address. A generation change is distinct from a change in claim value. Portfolio cash stays at the root. A closed child must be clear and can remain in history. A receipt with no remaining members continues to block until finalization.

The [host replay](../../programs/clearing/examples/recovery_bank.rs) reads small local bank images in increasing slot order. It checks child counts, preserves the previous member set and applies only changed contributions. During a default epoch it also rebuilds the book using paged scans from scratch. The two algorithms share a decoder. The TypeScript fixture checks its own beneficiaries, custody, fee and exposure equations independently.

To reproduce with the archived R05 fixture available locally, follow the [R05 setup](https://github.com/arnabnandikgp/rivalt/tree/93752c691bc814a1066c1c320cd72971f553ab69/research/r05) for the Agave 4.2.2 validator, unified companion binaries and the baseline clearing build. Source `ops/env.sh`. With `RIVALT_AGAVE_VALIDATOR` and `RIVALT_UNIFIED_OUT` set, run `python3 ops/recovery-bank.py --control-elf PATH_TO_BASELINE_SO` from this checkout. It checks the control hash, makes a new ignored archive and instruments only its RPC fixture. Recheck a completed run with `python3 ops/recovery-bank.py --fills PATH_TO_FILLS`. Use `cargo test --locked -p rivalt-v03-clearing --features local-unified --test recovery` without historical fixtures.

Each snapshot is one confirmed program-account read. After the signed trial finishes, the collector requires its slot to finalize with the same block hash before writing the snapshot. Reading the most recent finalized slot immediately after confirmation can observe an earlier transaction. Retain no evidence from such an unmatched read. The private file header is the hex domain address, decimal market and decimal slot. Each following row is a hex address, hex owner, executable flag and hex account data, separated by spaces.

An RPC enumeration cannot establish that every root was returned. The test uses the fixture's known membership as an independent check. The reader does not verify every journal, prove membership in production or change payment eligibility. No new account or instruction is deployed.

**Control replay.** The pinned schema-seven clearing ELF (`0ad8245f2f3a440bc12573560e830f7d26878056b7fb97b28df84f8ab3287d1a`) ran on a fresh private native Agave bank. The reader ran on the host. All five observations matched the signed control's independently decoded register of expected participants and claims. The four epoch-one scans agreed with the rolling projection.

| Checkpoint | Finalized slot | Members | Open | Flat credit / pool, atoms | Status |
|---|---:|---:|---:|---:|---|
| Price gap | 262 | 4 | 2 | 0 / 0 | Ordinary |
| Attributed default | 263 | 4 | 2 | 0 / 0 | Pending |
| Authorized pair closed | 265 | 4 | 0 | 100 / 100 | Pending |
| Receiver added | 269 | 5 | 0 | 100 / 100 | Pending |
| Payment refused | 270 | 5 | 0 | 100 / 100 | Pending |

The two open claims were −120 and +120 in the control's marked calculation. Neither is flat credit. Registering the flat receiver changed membership without changing contribution totals. Directory revisions must therefore advance independently of aggregate sequences.

## I02d · Live membership

[Register and ordered scan](../../crates/financial-core/src/obligations/live.rs) · [Tests](../../crates/financial-core/tests/live_register.rs)

Maintain one register per shard. Its directory counts nonempty contributions. Moving into or out of that set updates the count. Any changed contribution or new generation of a live member advances its revision, including replacements that preserve the amounts. An empty receiver is part of the physical inventory in I02c and absent from the live set. Its capacity still needs an independent check before risk resumes.

Given an exact program-maintained count, a page can present only canonical live members in strictly increasing address order, retaining the last address between pages. All supplied records must belong to that shard and market. A subset of a finite set with the same cardinality is the whole set, so no persistent list of former registrations is needed. Recheck each directory, the epoch, policy, count and per-shard totals at the end. That argument requires an authenticated initial state and every financial writer. A keeper-supplied count or unrestricted replacement would invalidate it.

The I02c snapshots gave 2, 2, 1, 1 and 1 live obligations as the physical count grew from four to five. Across 12 host books (24, 25, 1,000 and 10,000 records with 1, 8 or 32 shards), a new receipt invalidated the previous result, rescanning the changed shard restored comparison and retiring the whole book left zero pages. Use `cargo test --locked -p rivalt-v03-core --features unified --test live_register`. A bounded Kani harness for a single live generation change checks revision overflow and count preservation. This work does not measure SBF costs or establish writer coverage.

## I02e · Atomic shadow writes

[Writer](../../programs/clearing/src/execution/shadow.rs) · [Fixed representation](../../crates/financial-core/src/obligations/live/codec.rs) · [Private fixture](../../ops/recovery-bank.py)

The opt-in `local-recovery-shadow` feature adds a writable register for each touched shard in a routed fill and an authorized ADL pair. This is a private measurement profile. Default and unified release builds omit the writer. No program uses the register to authorize settlement, withdrawal or a new order. Only use the comparison with an initially empty fixture. I03b–I03d below extend the writer and replace the initial setup.

The additional PDA uses `recovery_shadow`, market u32 and shard u16, both little endian, under clearing. The 120-byte image contains the eight-byte tag `RIVLREG1`, market, shard count, shard ordinal, incarnation, directory revision, live count, aggregate sequence, five blocker counts and two u128 gross claim totals. All other integers following the ordinal are u64. I02e supplied the empty PDA at genesis. [I03d](#i03d--fresh-market-initialization) replaces that setup with atomic creation on a fresh layout. There is no import path.

A fill captures the old contributions of the trader and selected makers. A pair captures both positions before retiring their generations. For each new contribution the same instruction loads the latest image, including any earlier changes to that shard, and replaces the contribution. This can add shared writable locks even if the totals stay constant. In a transaction with two instructions the maker can become active and flat again between two host observations. Compare the program's revision against all four participant changes, not the net change.

With the environment from I02c and `RIVALT_PLATFORM_TOOLS` set to the v1.54 platform tools directory, run `bash ops/build-recovery-shadow.sh` then `python3 ops/recovery-bank.py --shadow`. Replay the saved directory with `--fills`. The comparison uses the same control fixture with one rejected two-instruction trade added. The failed transaction must leave the register and the ordinary writable financial accounts unchanged. The host replay checks the PDA against projections from actual accounts.

**Native result.** On separate private Agave 4.2.2 banks, the control from I02c and shadow build `abacc8d16c59e443fd63e36d95851bf9ee9e77483df4917bc82229a0dd8ba647` produced identical financial checkpoint rows. The latter finalized at slots 268, 269, 271, 275 and 276. The register revision was 5 after the two-instruction maker relay, 7 after ADL and unchanged thereafter. Four live changes in the relay collapse to two changes between the first and last position images. A rejected relay failed on instruction 1 (zero-based) with 6026 after the first instruction executed, used 221,882 CU and left the register and ordinary writable fixture accounts unchanged. A preliminary fixture that omitted the PDA instead failed with 6027 and was excluded.

| Signed v1 transaction | Control CU | Shadow CU | CU increase | Bytes | Total keys | Writable keys |
|---|---:|---:|---:|---|---|---|
| Two fills through the same maker | 263,395 | 289,654 | 9.97% | 1,569 → 1,603 | 29 → 30 | 14 → 15 |
| Authorized equal pair | 52,383 | 65,172 | 24.41% | 953 → 986 | 24 → 25 | 12 → 13 |

One market, one shard and one matched success per transaction type. The results measure complete transactions, including PDA checks and serialization. They do not isolate scheduling overhead or predict throughput. Both payments remained blocked by the control policy. Remaining work includes a bounded shard initialization contract, the other financial writers, multi-shard signed loads, independent directory coverage and measuring contention before any release choice.

## I03a · Settlement-only accounting

[Owner decision](../DECISIONS.md#26-december-2026--fully-backed-payment-during-an-isolated-risk-pause) · [Independent reference](../../tests/reference/recovery.py) · [Rust planner](../../crates/financial-core/src/obligations/payment.rs) · [Differential cases](../../tests/reference/test_reconciled_payment.py)

For a pending isolated default, funding eligible flat profit and admitting new risk have distinct conditions. An exhausted reserve does not prevent a fully backed payout. A held insurance refund, unresolved case, cross hold, outstanding receipt, unsettled fraction, negative claim, open position, order or reservation still blocks this path. Existing funded cash and prior valid payments stand. A payment never resets the default epoch, policy revision or trading restrictions.

The reference scans the full ledger before each restricted settlement and audits the result. The baseline ledger still refuses ordinary payment. The Rust calculation requires current ordered scans for every configured register and the actual beneficiary from the matching pass. It checks the beneficiary's address, generation and amount, validates the target's exact pool coverage and reconciles physical custody. Other settlement allocations plus this pool must equal the funded settlement balance. Pending fees stay inside active atoms and posted fees remain separate. A surplus cannot supply a missing allocation.

An eligible payment transfers only whole atoms. It reduces the pool and flat claims by the same amount, moves the same atoms from settlement to active cash, preserves the vault and makes the previous target scan stale. The claimant may still need a separate authorized withdrawal. With the approved two claims of 50, paying 17 leaves a pool of 83 covering 33 and 50. A request requiring a minimum of 34 from the first claimant must fail. Requesting 33 succeeds after rechecking current inputs. Both orders of full payment leave the risk pause intact.

Run `pnpm test:financial` and `cargo test --locked -p rivalt-v03-core --features unified --test reconciled_payment`. The differential test compares both balances, pool and live count for 50 prefixes, two beneficiaries and five request/minimum pairs, in default and unified precision. The two-creditor reference also exercises a simulated withdrawal. No signed token transfer or risk resumption has been demonstrated by this change.

The ordered comparison is a correctness check. Requiring a complete fresh scan per payout would make a full exit quadratic in the number of creditors. Production use needs authenticated rolling updates and bounded rechecks. The caller must still derive complete membership, canonical journal and custody inputs, current beneficiary and signing authority, fresh portfolio state, and commit the updates together. No on-chain handler calls this planner.

Kani 0.68 with CBMC 6.11 checked `recovery_payment_preserves_the_second_creditor` under unified precision. The harness fixes the two 50-atom claims and the 100-atom pool, varies the valid positive request up to `MAX_CASH` and checks the transfer, remaining claim coverage and journal. Both partial and full payment covers were reached. The earlier attempt with two arbitrary u16-sized claims was interrupted without a verdict. The proof does not cover the entire planner, authority or the Solana program.

## I03b · Cash writers across shards

[Cash fixture](../../tests/rpc-contract/recovery-cash.ts) · [Native comparison](../../ops/recovery-bank.py)

The private profile now derives membership changes from the actual slot immediately before and after claim management, collection on withdrawal and maker cash release. A pure cash movement that leaves the projection unchanged needs no register. Each changed cross leg uses its own market layout. A supplied peer layout must match the clearing PDA, domain, version, bump and market. The host compares the full projected totals and live count **per shard**, including empty shards. Matching a summed market balance alone is insufficient.

Run the I02e build and `python3 -B ops/recovery-bank.py --cash`. Repeat the host comparison with `--fills <saved fills directory>`. The fixture starts with 201 atoms each for A, B and C, plus 1,500 for the maker. The two round trips cost eight atoms in fees. Each close leaves a 10-atom loss and a 10-atom gain. The fixture checks net lots, settlement, fee counters, cash, custody, the actual token accounts and the clearing ledger. The host checks the expected allocations and error locations against the saved trace.

On private Agave 4.2.2, build `167de589298816a3cc028061757af0210b1c580ced6b3240a560b9bfaf6603b6` assigned A, B, C and maker to 3, 6, 1 and 1 of eight shards. The register revisions start at one per shard. Each distinct transaction in this table was signed. Amounts are whole atoms. Wallet amounts are cumulative receipts.

| Finalized slot | Observation | Flat debt | Flat credit | Pool | Wallet | Revision sum |
|---|---|---:|---:|---:|---:|---:|
| 275 | First close | 10 | 10 | 0 | 0 | 16 |
| 277 | Collect when releasing A's cash | 0 | 10 | 10 | 0 | 17 |
| 278 | Pay four then request ten, rolled back | 0 | 10 | 10 | 0 | 17 |
| 279 | Pay four | 0 | 6 | 6 | 0 | 18 |
| 280 | Pay six, move and withdraw ten | 0 | 0 | 0 | 10 | 19 |
| 288 | Second close | 10 | 10 | 0 | 10 | 27 |
| 289 | Collect C's debt explicitly | 0 | 10 | 10 | 10 | 28 |
| 290 | Pay ten, move and withdraw ten | 0 | 0 | 0 | 20 | 29 |

Empty-pool payment failed with 6035 at instruction zero. The two-payment transaction failed with 6012 at instruction one. Partial payment used 26,309 CU, 14 keys and 678 bytes. Each combined payment, move and withdrawal used 42,211 CU, 19 keys and 891 bytes. Relays used 285,587–309,041 CU across two or three distinct registers. These samples establish neither cost distributions nor scheduling behavior.

Only ordinary solvent isolated collection and payment ran here. The default epoch stayed zero. This does not exercise the I03a planner, recovery authorization, risk resumption, cross legs or maker release. Keep the registers observational.

## I03c · Reservations and exposure transfers

[Private writer](../../programs/clearing/src/execution/shadow.rs) · [Packed orders](../../tests/rpc-contract/recovery-cash.ts) · [Cohort test](../../tests/rpc-contract/recovery-receipt.ts)

The opt-in profile now tracks the following changes in the financial instruction that commits them. These rules describe blockers and gross flat claims. They never substitute for reading the cash ledger, insurance journal, active holds or price inputs.

| Operation | Register rule |
|---|---|
| Placement, replacement, expiry, cancellation | Use the actual slot before the order edit, including a first cross reservation in a new market. An order counts even with zero reserved atoms. Stored fills already capture before releasing any reservation. |
| Individual or committed transfer | Capture source and receiver, including both fractional balances. Derive both replacements after the transfer and residual allocation. If they share a shard, the second edit reads the first edit's result. |
| Flat insurance payment | Retire the actual debt once the position is clear. The insurance journal and token transfer remain independently required. |
| Cross transfer and collection | Update source and receiver in the transferred market. A collection uses the relevant layout for every changed peer. Never allocate shared cash into each of several markets. |
| Residual release | Use the old and new funded fraction. A maker who releases principal can retain a claim. A cleared position can retire without adding history to the live count. Owner residual balances still need separate accounting. |
| Cohort transfer | Update the receiver and add one receipt in the source cell's shard. Keep historical positions as blockers until their individual materializations. A materialized position with a funded fraction stays live. Retire the receipt only on finalization. |

A frozen position remains visible in the physical open-slot count, so that count cannot be used as open interest. Economic lots transfer at cohort close. Count the receiver and exclude frozen historical lots for exposure conservation. The receipt owns the remaining signed member equity and reserved funds.

**Order evidence.** Run `python3 -B ops/recovery-bank.py --cash` on the private build. The repeated solvent case and four additional checkpoints passed on Agave 4.2.2 with ELF `45aa9650bfed06eeaff283cfb7913abaeda4cd7cf2cb041fba033cdee073a2c8`. At slots 291–294, B had no position or claim. Two packed orders reserved 11 atoms each. The fixture compared the following post-states to the canonical slot and every shard.

| Edit | Orders | Reserved | Live slots | Encumbered | Revision sum | CU | Keys | Bytes |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| First placement | 1 | 11 | 1 | 1 | 30 | 32,790 | 15 | 891 |
| Second placement | 2 | 22 | 1 | 1 | 30 | 30,026 | 14 | 858 |
| First cancellation | 1 | 11 | 1 | 1 | 30 | 13,690 | 10 | 546 |
| Last cancellation | 0 | 0 | 0 | 0 | 31 | 15,338 | 11 | 579 |

The middle two instructions omit the register. Changing the reservation amount without changing blocker status or generation leaves the recovery projection unchanged. Ordinary order and margin sequences still advance.
**Receipt evidence.** Run `python3 -B ops/recovery-bank.py --receipt`. In the same build on a separate one-shard bank, two traders bought one and three lots at 120. Their funded balances after fees were 20 and 55. At 101 their equities were +1 and −2. A funded receiver took the four lots opposite the independent short. A 12-atom draw funded the initial reserves. After paying one atom and writing off two, ten went back to the insurance vault. The final settlement pool of 76 covered the short's gain at this mark.

| Finalized slot | Observation | Physical nonzero slots | Receipt blockers | Live rows | Pool | Net draw | Revision |
|---|---|---:|---:|---:|---:|---:|---:|
| 271 | Transfer and invalid second instruction rolled back | 3 | 0 | 3 | 0 | 0 | 8 |
| 272 | Receiver takes four lots | 4 | 1 | 5 | 64 | 12 | 10 |
| 274 | Materialize debtor | 3 | 1 | 4 | 64 | 12 | 11 |
| 275 | Materialize creditor | 2 | 1 | 3 | 64 | 12 | 12 |
| 276 | Finalize and refund | 2 | 0 | 2 | 76 | 2 | 13 |

The signed transfer used 66,998 CU, 26 keys and 1,071 bytes. Materializations used 28,327 and 27,636 CU. Finalization used 25,040 CU. Insufficient insurance (6037), an invalid member after a transfer (6023 on instruction one) and premature finalization (6012) left writable state unchanged. The host re-read all five checkpoints. The register tracked only the blockers and flat claims. The fixture independently checked lots, signed equity, the funding adjustment, pool, ledger and token balances.

These tests do not qualify cross transfers, individual or committed transfers, flat insurance, fractional retirement or general writer completeness. They do not consume a register for payment.
## I03d · Fresh market initialization

[Private program](../../programs/clearing/src/execution/shadow.rs) · [Private transaction builder](../../tests/rpc-contract/recovery-shadow.ts)

In the shadow build only, the governance instruction that creates an immutable risk layout must also create all of its registers. Its remaining accounts are exactly the writable PDAs for that market in shard order, from zero to the configured count minus one. The existing layout rules require a power of two from one through 32. Governance pays the rent. The program checks the address, write privilege, system owner and empty data, creates the PDA through the system program and writes a 120-byte empty record. Incarnation and directory revision start at one. The aggregate sequence, live count and every total start at zero.

Creation has no separate initializer, lazy path or reset instruction. Failed creation rolls back the layout and every register together. An already configured market cannot use this path to infer a zero balance. The writer remains disabled in the default and ordinary unified profiles. Those profiles retain the original empty remaining-account contract.

This replaces the private genesis allocation from I02e. Existing saved checkpoint directories can still be replayed using `--fills`. Fresh shadow runs must use the matching program and builder. These checks do not migrate an existing bank, permit an upgrade onto active financial state or enable any new payout.
**Native evidence.** On private Agave 4.2.2, `bash ops/build-recovery-shadow.sh` produced `a8ae55796806b7a408131c4b02b924e750df208a7d801b6efb659edf8e93fe94`. Run `python3 -B ops/recovery-bank.py --cash`. The harness verified all 40 initial images byte for byte before starting the eight-shard financial workload. Each success below includes exposure budget creation and the immutable layout. The refusals exercise layout creation alone.

| Signed transaction | CU | Keys | Bytes | Result |
|---|---:|---:|---:|---|
| Primary market, 32 shards | 83,397 | 40 | 1,560 | All 32 created |
| Test market, seven of eight supplied | 4,525 | 14 | 680 | 6027, no layout or registers |
| Test market, final two out of order | 18,707 | 15 | 713 | 6021, earlier creations rolled back |
| Retry with all eight in order | 25,808 | 16 | 772 | All eight created |

These are individual v1 transactions on a private bank. Maximum-size market creation does not establish the cost of reading every register during a payment or sustained writer throughput.
The same run then repeated all 12 I03b–I03c solvent and order checkpoints at slots 305–328. Per-shard comparisons passed, the wallet received 20 atoms, and after the last cancellation no live obligation remained. This is a solvent round trip. The protocol has no new authority to release payments during a default.
## I03e · Payment under a hold

Only the private `local-recovery` binary interprets the additional accounts on `settle_profit`. Start a fresh isolated-only market with the full I03d layout. Use `withRecoveryPayment` to append the current case, original source position, market insurance journal, custody vault and every register in shard order. Only the beneficiary register needs write access. The normal beneficiary, authority, margin, portfolio, current mark and funding checks still apply. The incident must be pending or escalated at its corresponding policy revision, with a clear source and zero cross holds. All current obligations must be whole flat credits with complete pool backing. Refuse unresolved debt, open positions, encumbrances, dust, fractions, receipts, insurance refunds and other settlement allocations. The vault must cover the complete ledger. An insurance limit or deposit alone adds nothing to the pool.

Under the transaction locks, derive the current member from the canonical account, check its shard, plan the exact debit and compare the normal payment result and both ledger balances. Register changes and the existing claim event share the financial commit. The hold persists. No scan receipt, cached total or keeper-supplied balance conveys authority. Safety depends on every writer maintaining the registers. This experiment does not qualify any unsupported writer.

The Rust comparison pays 24, 25, 1,000 and 10,000 whole claims on each of one, eight and 32 shards. All 33,147 payments read one claimant and the register set. Full scans agree before, halfway through and after each series. This measures host accounting, without transaction or contention extrapolation.
Reproduce on the private Agave 4.2.2 setup above with `bash ops/build-recovery-shadow.sh --payments` followed by `python3 -B ops/recovery-bank.py --payments` and `--insurance` in separate runs. Clearing SHA256 `43d5a63782d791c92ae91d69487aa0930cf135fb39f28da4ec6193642bb6daa7`. Both banks used eight test-market shards. The following are signed, finalized v1 results.

| Scenario | Account comparison | Outcome |
|---|---|---|
| Equal ADL | Six checkpoints, slots 305–313 | An incomplete witness set failed. Requesting 40 then 100 in one transaction reverted both. Forty paid for 53,862 CU. The next 60, move and SPL withdrawal of 100 used 69,769 CU, 29 accounts and 1,222 bytes. Duplicate payment and new risk failed. |
| Two flat claims | Eight checkpoints through slot 324 | Pool 80, maker debt 20, two claims of 50. Early payment and a draw with only 19 failed. With 20, the full draw used 31,775 CU. C then A each received 50 for 52,475 and 53,853 CU. Both pool and insurance ended empty, with the escalated hold intact. |

All 14 account snapshots agreed per shard with the full independent reader. The two-claim test checks position cash. The first test checks an actual wallet delta. An earlier build used an incomplete vault seed and refused the partial payment. The fix derives the vault with the mint. One earlier validator timed out during setup. Both runs above started with fresh banks.
## I03f · Governance requalification

`resume_isolated` requires protocol governance and a fresh isolated-only market. Pass the exact epoch and policy revision, a positive whole-lot stress size and a positive insurance floor. Append the current case, source, canonical custody vault and every ordered register. The private build checks a current snapshot, active market, case and cleared source, zero cross holds and zero outstanding register totals. It refuses any settlement allocation, dust or journal refund. A canonical active backstop with no notice, inventory or reservations must independently accept both directions. Funded insurance and remaining gross budget must each meet the requested floor. The fixture requires the journal at the current funding epoch. The instruction changes only the risk entry. It advances policy and risk sequences, retains the incident epoch and emits `IsolatedResumed`. Every other build rejects the operation. The SDK delta is generated from the private IDL. The generation check requires all common schema-7 definitions to stay identical.

Run `python3 -B ops/recovery-bank.py --resume` on the private payments build. On Agave 4.2.2 with clearing `abcaf337bef51725808b1aae563c05a4d07c009c90d3ddb9b785fd9a6b8337f9`, all 12 snapshots matched the independent ordered scan. Replaying the 101 finalized receipts twice projected one reopening and two incidents. The test asks for two insurance atoms and one lot. One insurance atom failed. After topping up one, a two-lot request failed. Two identical instructions reverted together. The single successful instruction used 48,746 CU, 29 keys and 1,189 bytes. A trade at 880 and mark at 760 opened epoch two with a ten-atom deficit. The existing authorized pair closed it. First-epoch instructions failed. The wallet received another 110 atoms under the second hold for a cumulative 210.

For operators, a claim payment changes the position balance. Check the token account for wallet delivery. The [finalized projection](../../packages/indexer/src/recovery.ts) consumes a complete, ordered stream from market creation and skips reverted transactions and duplicate receipts. A resumed event records an earlier governance decision. Always read current state before signing new risk. The fixture thresholds exercise the mechanism only. Choosing production floors, authenticating every writer and qualifying a broader domain are still outstanding.
