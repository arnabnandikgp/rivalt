# Position-local durable orders

The opt-in `local-unified` profile (schema 7) supports **32 live durable orders per isolated trader position**. A position pays page rent when it first needs storage. Limits, stops, conditional orders, partial remainders and reduce-only orders share this cap. The 33rd creation fails even with spare cash. Replacement occupies the same row. Cross-margin orders and the schema-6 control keep individual PDAs. The control retains its 16-order isolated bound.

## Storage and identity

[Clearing codec](../../programs/clearing/src/execution/resting/page.rs) · [Order transitions](../../programs/clearing/src/execution/resting.rs) · [SDK helpers](../../packages/sdk/src/packed-orders.ts)

| Component | Contract |
|---|---|
| Address | Clearing PDA with seeds `["orders_v1", margin, isolated_position, number:u8]`. Page numbers 0 and 1 can be allocated independently. |
| Header | 109 bytes including the 8-byte discriminator, format 1, bump, margin, financial account, original rent payer, page number and little-endian u16 active bitmap. |
| Rows | 16 fixed 390-byte slices starting at byte 109. Each uses the existing `RestingOrder` discriminator and Borsh fields with the page bump. New slots are zero. Overwrites clear the tail. Terminal state can be overwritten on reuse. |
| Size | 6,349 bytes per page, 12,698 bytes for both. The generated Anchor type describes the header only. Use `ORDER_PAGE_BYTES` for rent and `decodeOrderPage` for the entire account. |
| New ID | `(margin.sequence << 6) \| (page * 16 + slot)` in a u64. Valid sequence range 1 through 2⁵⁸−1. Low values 32–63 are unavailable. No wraparound. |
| Mutation | Match the full ID and revision. Placement also authenticates the margin sequence, execution record, signed route and position generation. A committed placement advances the persistent margin sequence, including across markets. |

The page is storage. The position remains authoritative for count and reservations. A slot that becomes vacant is immediately reusable with a fresh ID. Closing and recreating an empty page cannot resurrect an earlier ID. Replacing an active row advances its revision. Neither a bitmap bit nor the address alone identifies an order.

### Integration

1. Read the margin, isolated position, execution record, current market inputs and both possible pages at a consistent slot. Verify owners and reject executable account data before decoding. Use `orderPagePda` and `decodeOrderPage` from `@rivalt/sdk/packed-orders`. Missing pages are unallocated.
2. Call `nextPackedOrder(margin, position, sequence, pages)` with all present pages. It prefers a free slot in an existing page. On `initialize`, prepend `getInitializeOrderPageInstruction` from `@rivalt/sdk/unified` with the returned address, number and sibling witnesses. The owner or a current trading delegate signs and pays the rent. Initialization verifies that existing active rows on the sibling account for every open order and the entire reservation.
3. Call `buildPackedPlacement` with the returned ID, revision zero and the same margin sequence in the route. It appends the individual-order PDA for that ID as a read-only collision witness. A clearing-owned legacy PDA blocks reuse of that ID. If preexisting arbitrary IDs collide, select another free location with `packedOrderId` or refresh after the margin sequence advances. On stale snapshots re-read before signing again.
4. Use the same placement builder with the current revision for replacement. Use `buildPackedCancellation` or `buildPackedExecution` for subsequent actions. Supply the authoritative old and destination risk pages when membership changes. Each instruction is atomic. A partial execution retains its own remaining reservation. The final release may require a destination page even on cancellation. Clearing still checks trigger, generation, authorization, signed prices, all-in limit, fee budget, sibling reservations and fresh financial admission.
5. To reclaim rent, the recorded payer signs `getCloseOrderPageInstruction` on an empty page. This action never moves collateral. A revoked delegate may recover their own rent only when the page is empty. If the payer is unavailable the page remains reusable. Rent is an up-front cost even for one order and varies by bank.
6. Project the existing `RestingOrderChanged` and `AdlOrdersReleased` events. Use the full logical ID for history and [keeper recovery](../application/durability.md#isolated-order-originals-on-the-unified-profile). A slot's successor may have the same revision as its predecessor.

### Emergency closure and rollout

Supply each nonempty page once per position. Clearing authenticates every active row against the margin, position, page, slot and market. It subtracts each live row's count and held amount from independent position totals and requires both to reach zero. Distinct accounts, an authoritative bitmap and one visit per set bit prevent duplicate coverage. Missing pages, insufficient write access and unrelated extra accounts fail. A page containing orders to cancel must be writable. A page containing only protected earlier-generation opposing orders can be read-only. Clearing leaves those rows and reservations intact. The debtor releases all orders backed by exhausted collateral. The opposing party releases the closing generation's orders. Commit occurs with the verified emergency pair, its authorization and financial transitions.

The bounded scan still scales with live rows. The reduction concerns the number of accounts needed for cancellation. There is no new shared writer, risk-directory change or tree dependency. Requalify heap, logs, compute, transaction limits and finalized replay before any further capacity increase.

Only new top-level isolated placements on the new executable use pages. Existing individual isolated orders can execute, cancel, expire or participate in ADL. New individual isolated placement and replacement are disabled. Drain that position's old book before initializing a page. Old and new formats have distinct discriminators and seeds. Keep individual cross execution on `buildUnifiedRestingExecution`. Existing IDs, signed domains, events and funded accounts retain their meanings. The individual IDL's margin relation is now checked in the authenticated reader. Select the API by executable capabilities and position mode, since earlier schema-7 binaries lack these instructions.

Qualification starts from fresh private banks. An in-place funded upgrade, live rollback and production deployment remain unqualified. Before any cutover reconcile old signed originals and open orders. Block old binaries while pages are in use. Drain orders, reconcile reservations and history, and account for every rent payer before considering a downgrade. No automatic migration, new vault authority, live maker CPI or durable binding quotes are enabled.

## Local qualification

Base `ca98156ef43e798de4cf9cbd53ca49efd36d1888`. Clearing v0.3.0. Every signed transaction in the following suites used v1 with inline addresses. Banks used the local fixture oracle, funded accounts and preloaded executables. The startup scripts compared dumped programs with the build.

| Clearing binary | SHA-256 |
|---|---|
| Schema 7, local-unified, platform tools v1.54, SBF v3 | `d1121a2c60956bb53daef1c1fcea2c31fcaa3ecb29414e1bef8d15e51870e549` |
| Schema 6, local-durable-intents, platform tools v1.52 | `d34f4f06b43cfaa0fa1d16e659f71ed09f2a0d7678743f7cceaa3d998e8f2ec3` |

### Full emergency pair

One successfully committed market-6 pair per row. Bytes are serialized signed messages including signatures. CU and account counts come from the landed transaction. Loaded data comes from simulation of the same transaction.

| Local runtime and storage | Live per side | Bytes | Accounts | Writable | CU | Loaded bytes |
|---|---:|---:|---:|---:|---:|---:|
| Surfpool 1.7.0, schema 6 individual | 16 | 2,108 | 59 | 42 | 163,743 | 2,087,033 |
| Surfpool 1.7.0, schema 7 packed | 32 | 1,184 | 31 | 14 | 164,953 | 2,221,629 |
| Agave 4.2.2 c9c6f328, schema 7 packed | 32 | 1,184 | 31 | 14 | 164,953 | 2,221,629 |

Compare the [earlier schema-7 individual control](https://github.com/arnabnandikgp/rivalt/blob/0da6d1faddb81386fd7fe9d52c4b6599069c30d7/research/durable-orders/README.md) at 16 per side on native Agave, with 2,108 bytes, 59 accounts, 42 writable and 156,726 CU. Four pages replace 32 individual order accounts even with twice as many live orders. Different binaries, profiles and row counts make these capacity comparisons. They give no sustained-throughput estimate or universal CU saving.

The native fixture recorded 161 signed actions including 10 expected refusals. It used a 256 KiB heap and a 1.4M CU transaction budget. The harness raises the validator log limit. The successful pair emitted 3,304 bytes of log text. The signed pair included a named, fully occupied backstop, its risk tick, settlement and insurance accounts. It released both sides' reservations, preserved an unrelated order, consumed the permit once and reported each terminal ID and revision. Missing coverage, account substitution, read-only access to required writers, an already consumed permit and a failing later instruction were refused. The failed multi-instruction transaction left the permit, orders and finances intact.

### Order lifecycle

| Surfpool schema 7 sample | CU | Bytes | Accounts | Writable |
|---|---:|---:|---:|---:|
| Initialize page 0 and place first order | 34,468 | 908 | 15 | 6 |
| Place second order | 28,848 | 858 | 14 | 5 |
| Initialize page 1 with sibling proof and place 17th | 47,334 | 941 | 16 | 6 |
| Direct cancellation, first fan-out order | 12,512 | 546 | 10 | 5 |
| Execute a delegated explicit partial fill | 144,777 | 932 | 23 | 10 |
| Return empty page rent | 1,079 | 332 | 4 | 3 |

The native bank charged 45,079,920 lamports per page. Surfpool charged 32,903,160 and returned the whole deposit on successful closure. Query the target bank for current rent. An existing page avoids a fresh allocation, but even one order on a new page pays for all 16 rows.

Signed Surfpool RPC/WS and PostgreSQL 14.25 replay results follow. Counts cover each dedicated suite including fixture setup and intentional refusals. Finalized replay starts before the dedicated workload and is applied twice.

| Suite | Transactions | Expected refusals | Finalized blocks |
|---|---:|---:|---:|
| Schema 7 orders | 165 | 21 | 1,106 |
| Schema 7 emergency | 274 | 18 | 1,230 |
| Schema 6 orders | 96 | 8 | 843 |
| Schema 6 emergency | 229 | 18 | 1,455 |

Placement 33 failed with spare cash. Replacement at capacity, cancellation in the middle, one-hole reuse and a page close/reopen all preserved ID fencing. Reusing the same slot at revision one refused an old cancellation and yielded no expiry witness for the earlier ID. The keeper recovered the original signature after interruption. Missing legacy-ID proof, omitted sibling, unauthorized payer, wrong page, revoked delegate and missing risk destination all failed safely. The delegate's two-lot order filled one lot, the owner cancelled the remaining lot with the required page, and a keeper expired a subsequent order. Cross orders exercised independent price, reservation and admission checks.

The 68 financial reference tests, 13,540 Rust comparisons over 24 seeds and 1,024 fee prefixes cover existing economics. Three bounded Kani harnesses passed all 12 cover checks for partial reserves, terminal release and ADL profit limits. Storage integrity is exercised by signed and codec tests. Those arithmetic proofs do not cover serialization, SVM authorization or account delivery.

## Reproduce

Use the [local setup](../operations/local-development.md) and a clean working directory. Use separate unused run directories on every repeat. The unified script requires local PostgreSQL binaries. For native execution set `RIVALT_AGAVE_VALIDATOR` to the [instrumented validator](../../tests/performance/agave-4.2.2-scheduler.patch).

```bash
source ops/env.sh
export CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0
pnpm idl:check && pnpm generate:check && pnpm typecheck && pnpm test
pnpm test:financial
cargo test --workspace --locked
cargo test --workspace --locked --features local-durable-intents,local-pricing,local-marks
cargo test --locked -p rivalt-v03-core -p rivalt-v03-clearing --features rivalt-v03-clearing/local-unified
cargo kani --manifest-path crates/financial-core/Cargo.toml --features durable-intents \
  --solver minisat --output-format terse \
  --harness k15_terminal_order_releases_only_its_funded_reservation_once \
  --harness k15_partial_reservations_round_from_original_and_ignore_fill_partition \
  --harness k13_full_adl_only_reallocates_available_opposing_profit

pnpm build:programs
RIVALT_V03_ADL=1 RIVALT_RUN_DIR=.local/control-final RIVALT_RPC_PORT=19551 \
  RIVALT_WS_PORT=19552 RIVALT_PG_PORT=19553 pnpm qualify:local

bash ops/build-unified.sh
export RIVALT_V03_ELF="$PWD/target/unified-deploy/rivalt_v03_clearing.so"
export RIVALT_V03_ORACLE_ELF="$PWD/target/unified-deploy/rivalt_v03_test_oracle.so"
export RIVALT_MAKER_A_ELF="$PWD/target/unified-deploy/maker-a.so"
export RIVALT_MAKER_B_ELF="$PWD/target/unified-deploy/maker-b.so"
RIVALT_RUN_DIR=.local/orders-final RIVALT_RPC_PORT=19652 \
  RIVALT_UNIFIED_SCENARIO=orders bash ops/qualify-unified-application.sh
RIVALT_RUN_DIR=.local/adl-final RIVALT_RPC_PORT=19871 \
  RIVALT_UNIFIED_SCENARIO=adl bash ops/qualify-unified-application.sh
RIVALT_RUN_DIR=.local/native-final RIVALT_RPC_PORT=19761 \
  RIVALT_CLEARING_SCHEMA=7 RIVALT_UNIFIED=1 RIVALT_V03_FINE=1 \
  RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1 RIVALT_V03_CROSS_SESSIONS=1 \
  RIVALT_V03_DURABLE_INTENTS=1 RIVALT_V03_FILLS=1 RIVALT_V03_ORACLE=1 \
  RIVALT_V03_ADL=1 RIVALT_PACKED_ADL=1 RIVALT_V03_NATIVE_ORDERS=1 \
  bash ops/v03-native-pages.sh
```

The usual schema-6 command needs the Apple container service. It stopped before launching a bank on the test host. For the measured control, a local copy of the harness substituted the unified script's socket-only `initdb`, `pg_ctl`, `createdb` and connection environment for the container startup and shutdown. All signed fixtures, executable checks and PostgreSQL projectors ran unchanged. The standard container profile remains unverified on this host.

Inspect `durable-orders` and `emergency-pair` under the corresponding run for `summary.json` and `replay.json`. On native Agave use `fills/summary.json`, find the outcome for market 6 and use its index to read `transaction-<index>.json` and `simulation-<index>.json`. Review the [order fixture](../../tests/rpc-contract/v03-durable-orders.ts) and [ADL fixture](../../tests/rpc-contract/v03-adl-rpc.ts) for financial assertions. Keep raw receipts, generated keys and private bank data local.
