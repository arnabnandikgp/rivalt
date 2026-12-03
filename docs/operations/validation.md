# Verification and qualification

Use the smallest check that exercises the changed behavior. For a financial transition, derive expected values independently and verify the actual handler. Select the binary and helper expected by each harness. The fresh-demo installer and historical smoke wrappers have distinct artifact formats. For an integrated claim, submit the signed transaction, fetch its finalized RPC result, inspect the account and token changes, and replay the finalized history through PostgreSQL. A local calculation, simulation, submitted signature and wallet receipt establish different facts.

For a funded maker lane, use a local-execution or later ELF. Publish the initial price before opening the lane. The producer registration pins the complete loader ProgramData digest, including its deployment header. A redeployed producer requires a fresh registration ID and re-enrollment after verified retirement.

For schema-6 durable orders, build the clearing program with `local-durable-intents`. Add `RIVALT_V03_DURABLE_INTENTS=1` to the fine-index, exact-lane and cross-session maker/oracle/reserves/fills smoke. Add `RIVALT_V03_COHORT_GOLDEN=1` for the order race with a retired cohort. The signed order tests check direct cancellation, revision races, rollback of one-atom all-in violations, restart after submitting an original signature and finalized PostgreSQL replay. Run `node --import tsx tests/rpc-contract/v03-funding-schedule.ts` with the schema-6 clearing ELF, test-oracle ELF and output directory supplied through `RIVALT_V03_ELF`, `RIVALT_V03_ORACLE_ELF` and `RIVALT_RUN_DIR`. This test measures a serial LiteSVM bank at a 30-second logical reporting cadence.

For the P06 valuation foundation, run `cargo test --locked --offline --manifest-path v03/core/Cargo.toml` with and without `--features fine-index`, `python3 -B -m unittest discover -s v03/reference`, and `cargo kani --manifest-path v03/core/Cargo.toml --features fine-index --harness k20_ --output-format terse --solver minisat`. These verify math, allocation and status evidence on the host. For signed containment, build the SBF with `local-settlement` and add `RIVALT_V03_SETTLEMENT=1` to the fresh fine-profile maker/oracle/reserves/fills runner. It runs the ordinary portfolio regression and its finalized replay before the signed settlement workload, and reconciles both committed and reverted clearing events with PostgreSQL. The same run exercises the SDK’s atomic owner payment and withdrawal, checks a late withdrawal failure against live account bytes, and sweeps BTC and ETH fees into their canonical insurance vaults, checks both SPL balances and independently derives the insurance entitlement from finalized fill events.

Set `RIVALT_V03_GOLDEN=1` on the fine-profile local settlement SBF maker/oracle/reserves/fills runner to exercise T06/E04. Three independent wallets submit three atomic pairs through one funded maker. The finalized replay compares both fees and every financial checkpoint against `python3 -B v03/reference/scenarios.py T06`. The same command also runs the original direct three-account model.

Set `RIVALT_V03_PAYOUT_LIMITS=1` on the same runner for the partial close, pool shortage and fully allocated custody cases. The finalized PostgreSQL replay checks market-specific rows and compares 12 financial states against `python3 -B v03/reference/scenarios.py payout-limits`, including a one-atom rollback at the withdrawal limit.

For P06 funding and multi-market payout preflight, use `RIVALT_V03_FUNDING_CLAIMS=1 RIVALT_V03_CROSS_PAYMENT=1` with the local-settlement SBF and the ordinary fine-profile maker, oracle, reserves and fills fixtures. One signed workload holds 2,000 lots through an attested compressed epoch. PostgreSQL independently integrates the accepted reports, then the rational ledger replays the resulting index with `python3 -B v03/reference/funding.py <index_ticks>`. The other workload retains a flat ETH credit and opens then closes a losing BTC leg. It checks explicit collection in an atomic payment and compares finalized events with `python3 -B v03/reference/scenarios.py cross-payment`.

Build the P06 insurance qualification ELF with `cargo build-sbf --manifest-path v03/program/Cargo.toml --arch v0 --tools-version v1.52 --sbf-out-dir .local/v03/p06-flat-insurance -- --locked --offline --features local-flat-insurance`. Run `RIVALT_V03_FINE=1 RIVALT_V03_MAKERS=1 RIVALT_V03_ORACLE=1 RIVALT_V03_RESERVES=1 RIVALT_V03_FILLS=1 RIVALT_V03_FLAT_INSURANCE=1 RIVALT_V03_ELF=.local/v03/p06-flat-insurance/rivalt_v03_clearing.so bash ops/v03-custody-smoke.sh` with the two maker and oracle ELF paths set. This creates the governed insurance journal, exhausts three actual positions and verifies physical source refunds, whole-transaction rollback and the gross draw limit. Finalized PostgreSQL replay compares token movements, claim changes and independent rational allocations. Run `python3 -B v03/reference/resolution.py` for the fractional and full-coverage examples, and select `--harness k17_` in the fine-profile Kani command for the bounded proofs.

Use the same build and signed runner with `--features local-restricted-reductions`, the matching ELF, and `RIVALT_V03_RESTRICTED_REDUCTIONS=1` to qualify voluntary closes during DefaultPending. It checks both participants, an explicit fully funded close, an unsafe below-IM price, and a below-IM JIT fill. Select `--harness k20_restricted_voluntary_reduction` for the bounded proof. In a dedicated fresh run add `RIVALT_V03_INSURANCE_ROLLOVER=1` to enroll ETH in hourly funding. After the restricted workload it advances the local Surfpool clock through the funding boundary, verifies pre-finalization refusal and rollback, finalizes on-chain and checks the new gross allowance against a third actual draw.

For the P06 native L12/DEF03 smoke, use the instrumented Agave and local clearing, maker and oracle artifacts from the native P05 runner. Set `RIVALT_V03_NATIVE_ORDERS=1`. Run `bash ops/v03-native-pages.sh` separately with `RIVALT_V03_NATIVE_SETTLEMENT=gate` and `RIVALT_V03_NATIVE_SETTLEMENT=payments`, each in a fresh run directory. The output joins finalized transaction order with per-signature worker assignments and landing-slot counters.

For P07 individual takeover arithmetic, run the coarse and fine Rust core suites, `python3 -B -m unittest discover -s v03/reference`, and `cargo kani --manifest-path v03/core/Cargo.toml --features fine-index --harness individual_ --output-format terse --solver minisat`. The Python ledger checks every committed custody and claim transition. It includes separate trader entitlements, the gross insurance cap, notice expiry, a funded loss after a price gap, receiver exhaustion and a flat positive claim retained under DefaultPending. The native and formal tests exercise the host model. The signed capital workload adds `RIVALT_V03_BACKSTOP_CAPITAL=1` to the fine-profile maker, oracle, reserve and fill smoke in `ops/v03-custody-smoke.sh` and requires a clearing ELF built with `--features local-backstop-capital`. It verifies the same exclusive budget across ordinary makers and backstops, signed notice and release, rollback of late failures, SPL balances, and replay of committed events twice in PostgreSQL. Signed E05 uses `RIVALT_V03_INDIVIDUAL_TAKEOVER=1` and `--features local-individual-takeover` with the same prerequisites. Verify the actual lot transfer, exact protected residual, unchanged counterparties, both tick cells and the three finalized PostgreSQL events. On failed transactions, use finalized receipt status and the signature subscription. Surfpool’s logs subscription can report `err: null` for a reverted transaction. To verify the committed-lane fractional cash rule, run both core precisions, the independent Python suite, and the fine-profile Kani harness `individual_funded_lane_fraction`. For A01, A04 and default-cohort retention, use `--features local-insured-takeover` and enable `RIVALT_V03_INSURED_TAKEOVER=1`, `RIVALT_V03_PENDING_TAKEOVER=1`, and `RIVALT_V03_FLAT_INSURANCE=1` in the same smoke. Reconcile both physical token balances, the gross draw, the independently calculated loss, the rollback of a late failure and the retained claim’s epoch. Set `RIVALT_V03_CAPACITY_TAKEOVER=1` for the signed A02/T19 two-receiver workload. Verify the funded 30 BTC and 25 BTC transfers, full rollback at the first lane’s remaining 15 BTC limit and six finalized events in PostgreSQL. For committed victims build `--features local-exact-lane-cash`, enable `RIVALT_V03_EXACT_LANE=1` and `RIVALT_V03_FINE=1`, and use `RIVALT_V03_COMMITTED_TAKEOVER=1` and `RIVALT_V03_MAKER_TAKEOVER=1` with the same custody, makers, oracle, reserves and fills prerequisites. Check both SPL vaults, the three conservation laws, the exact funded risk cells, owner versus lane fractions and the immutable source of any insurance refund. Run `cargo test --manifest-path v03/core/Cargo.toml --features exact-lane-cash` and verify the fine-profile Kani harness `individual_flat_lane_exhausts_only_own_funds_before_insurance`. Run the individual case on schema 3 with `RIVALT_V03_FUNDING_CLAIMS=1` to verify the same signed reduction before and after a forced transfer, then exercise the common fine funding index and the bank’s finalized claim payments.

For the fresh v0.3 custody profile, build the separate program with the pinned SBF tools and the `local-custody` feature. Set `RIVALT_V03_ELF` to that build and run `bash ops/v03-custody-smoke.sh`. The runner creates a fresh loopback validator and PostgreSQL instance, verifies deployed bytes, signs the lifecycle transactions, checks finalized state and reconciles the event history. Set `RIVALT_V03_PAGES=1` with a local-execution artifact for signed radix-path, allocation and rollback coverage. Set `RIVALT_V03_RESERVES=1` to include actual market insurance transfers and their finalized PostgreSQL projection. Use `RIVALT_V03_FILLS=1` with `local-fills`, both local maker binaries, the local price source and reserves for actual v0 lookup-table execution, PostgreSQL route replay and the separate LiteSVM funding-deadline fork. The same run exercises live BTC/ETH/SOL positions, full-portfolio withdrawals, signed isolated deallocation and finalized withdrawal collections, including separate settlement and dust. [Successor evidence](../v03/progress.md)

For fresh fine clearing, select `local-fine-funding` when building the SBF and set `RIVALT_V03_FINE=1` on the full signed runner above. It checks the selected binary and expected clearing/account/event revision. Each run initializes a new empty validator.

Set `RIVALT_V03_CLUSTER=1 RIVALT_V03_RISK_SHARDS=32` on the fine-profile signed fills runner for R08/L01. It provisions the market and makers through Surfpool, then funds distinct wallets in a signed LiteSVM fork and compares a fixed fill at 1, 100 and 1,000 open traders. The result file records each resource dimension separately.

Set `RIVALT_V03_CROSS_CANDIDATES=1` on the fine signed fills runner for the R09/R10 prototype. The signed scenario checks a hedged virtual breach, a whole-portfolio breach on an ETH-only update, and the lifetime of a flat ETH claim dependency. Run `node node_modules/vitest/vitest.mjs run packages/indexer/src/v03-cross-candidates.test.ts` for deterministic cold rebuilds and stale input refusals.

For the native BK16/L04 page workload, set `RIVALT_AGAVE_VALIDATOR` to the instrumented Agave 4.2.2 binary, `RIVALT_V03_ELF` to the pinned fine clearing build and `RIVALT_RUN_DIR` to a new `.local/` path. Run `bash ops/v03-native-pages.sh`. The runner verifies deployed ELF bytes and retains signed transactions, finalized outcomes, per-signature scheduler events and per-slot conflict counters. It uses 32 independent fee payers with fresh layouts of 1, 4, 8, 16 and 32 shards.

Add `RIVALT_V03_NATIVE_ORDERS=1`, the two local maker ELF paths and `RIVALT_V03_ORACLE_ELF` to the native runner for the P05 financial contention smoke. It submits eight independent signed purchases simultaneously in each burst, checks the fee, collateral and positions, and matches every finalized signature to scheduler trace events. Both report modes retain the actual landing-slot counters.

With the native order runner, set `RIVALT_V03_NATIVE_SETTLEMENT=gate` to submit two owner-authorized ordinary profit payments and a default detector together, or `RIVALT_V03_NATIVE_SETTLEMENT=payments` to contest the same pool with the two owners and record default afterward. Each workload funds and trades all three accounts from a fresh ledger. Compare the finalized block order, exact account and SPL balances, policy revision and per-signature scheduler assignments with all six legal orderings in the independent ledger. Use separate fresh run directories and record each measured outcome.

Set `RIVALT_V03_RISK_REPLAY=1` with the fine-profile signed fills runner to reconstruct primary risk cells from complete finalized blocks in PostgreSQL. The fixture compares every cell of every allocated page against finalized account bytes at two checkpoints, repeats ingestion and checks excluded reverted membership logs.

Set `RIVALT_V03_PAGE_ROUTE=1` with the fine signed fills and risk replay options for JIT06–09/11. The fixture signs repricing between simulation and broadcast, checks the exact shared-cell and reversal balances, and runs the stale-generation refusal separately in a forked LiteSVM bank.

Add `RIVALT_V03_CHECK_MAINTENANCE=1` to the fine signed page-route fixture for R06 and the sparse price sweep. The signed run changes maintenance, compares individual equity against off-chain cell classification, and verifies the full directory and page inventory over the BTC mark move from $60,000 to $120,000.

For the host funding profile, run `cargo test --manifest-path v03/core/Cargo.toml --features fine-index` and `python3 -B v03/reference/differential.py --seeds 48 --steps 160 --fine`. Omit the feature and the Python `--fine` flag to reproduce the coarse comparator.

For signed v0.3 impact reports, build `v03/program` with `--features local-funding-reporter`. Run `bash ops/v03-custody-smoke.sh` with `RIVALT_V03_FINE=1 RIVALT_V03_ORACLE=1 RIVALT_V03_MAKERS=1 RIVALT_V03_FUNDING=1` and the clearing, maker and oracle artifact paths. This uses fresh signed local RPC/WS, PostgreSQL and separate LiteSVM forks of captured banks. The funding restart scenario stages a signed report, interrupts another process after RPC acceptance and reopens the queue to reconcile its original signature and replay its retained pricing inputs. To check the disabled feature supply `RIVALT_V03_DISABLED_REPORTER_ELF` built with `local-fine-funding`. To reproduce FU07/L02, retain the same `RIVALT_RUN_DIR`, clearing, oracle and maker A ELF paths and run `node --import tsx tests/rpc-contract/v03-funding-population.ts 10000`. The serial SVM workload signs each funded position and compares all traders at each size. A separate full `RIVALT_V03_FILLS=1` run covers the stale-ETH gate on a signed three-market portfolio.

For P05 primary-cell math, run `python3 -B v03/reference/risk_cells.py --seed 503 --cases 4096` and repeat with `--fine`. Compare the direct per-member health and sparse membership with the Rust transition. Select the `k08_` and `k09_` harnesses with Kani against `v03/core/Cargo.toml`. The signed fill suite records page bytes and the surviving generation for the isolated cash release.

## Checks by change

| Change | Focused checks |
|---|---|
| Documentation | Check local links and heading anchors, referenced files and commands, `git diff --check` and `python3 ops/check-evidence-policy.py`. |
| Accounts, wire or SDK | `python3 ops/wire_contract.py`, `pnpm generate:check`, `pnpm typecheck`, affected instruction/IDL conformance and signed rollback cases. [Isolated legacy client](../../tests/anchor-conformance/) |
| Prices, margin, cash or default | [Independent financial models](../../tests/financial/) and the affected Rust crate. Exercise boundary, fee, funding, fractional ownership and conservation through the appropriate [RPC harness](../../tests/rpc-contract/). |
| Maker quote or router | `python3 tests/financial/test_maker_curve_contract.py`, `python3 tests/financial/check_liquidity_allocation.py`, affected SDK tests, and a signed fill/refusal using the intended deployment profile. |
| Funding or services | `bash ops/funding-publisher-smoke.sh` or `bash ops/liquidity-services-smoke.sh` with their pinned artifacts. Verify actual report expiry or restart/replay for the affected path. |
| User-facing trade and payout | Verify wallet review and guards, actual fills, fees, inventory, funded and unpaid balances, vault movement and fresh SQL replay. [Wallet workload](local-development.md#wallet-load-comparison) |
| CI scope | [Workflow](../../.github/workflows/pr-checks.yml) and [scope selector](../../ops/ci-scope.py). Broad regression belongs in the relevant CI jobs. |

### Local qualification and PR checks

Before opening a PR, exercise the changed behavior. Record the command, program
and harness revisions, deployment profile and result for a signed qualification.
Reuse that result across the stack while its source, inputs and dependencies are
unchanged. If a later layer changes them, rerun the affected scenario on the
combined revision. Program builds, IDL generation from Rust, Surfpool transactions
and PostgreSQL reconciliation run locally.

GitHub selects checks from the PR's delta against its parent. Documentation-only
PRs run repository guards. Trader changes run the trader and demo tests and build
the UI. Indexer changes run indexer and consumer tests. Shared SDK or event format
changes run the full client suite. CI owns the broad client regression so a local
pre-PR run can focus on the specific change.

Shared financial crates and Rust dependencies select the broader reference tests.
Indexed default changes select the settlement verifier, funded-book and Python
rounding and allocation regressions. Rust fixture changes select the corresponding
native crate. CI checks the generated SDK against the committed IDLs on shared
client changes. A clean CI run covers the selected host checks. Signed financial
acceptance uses the separately recorded deployment and wallet results.

## Funded venue default and creditor wallet exits

Use this check for a change to venue freeze, insurance, complete-book settlement
or owner exits. The reviewed comparison used two clean checkouts. Build the
`listed-venue-default` profile on clearing `69c2f5d559221309107055ace615d35cff7d115b`.
Use harness `49623912407acd0f124d6038ff230cdcf3e55dfd` to run two fresh
BTC/ETH/SOL venues. Follow the [artifact setup](local-development.md#reproducing-a-qualification)
in both checkouts.

In the program checkout, choose an unused build directory under `.local/`.
The build script records the source revision, selected profile and binary hashes.

```sh
source ops/env.sh
export RIVALT_SETTLEMENT_ARTIFACT_DIR="$PWD/.local/profit-attribution/listed-default-$(date -u +%Y%m%dT%H%M%SZ)"
RIVALT_ATTRIBUTION_DIR="$RIVALT_SETTLEMENT_ARTIFACT_DIR" \
  RIVALT_ATTRIBUTION_PROFILE=listed-venue-default bash ops/build-profit-attribution.sh
```

Switch to the harness checkout in the same shell to reuse the exported path.
If using a separate shell, set `RIVALT_SETTLEMENT_ARTIFACT_DIR` there to the
absolute directory printed by the build. Each wrapper invocation uses a fresh
run directory by default.

```sh
source ops/env.sh
export RIVALT_ROUTER_REVISION=69c2f5d559221309107055ace615d35cff7d115b
export RIVALT_SETTLEMENT_ARTIFACT_DIR="${RIVALT_SETTLEMENT_ARTIFACT_DIR:?set this to the absolute program build directory}"
export RIVALT_SETTLEMENT_PROBE=execution-router-funded-listed-default
RIVALT_LISTED_DEFAULT_CASE=insured bash ops/scalable-settlement-smoke.sh
RIVALT_LISTED_DEFAULT_CASE=residual bash ops/scalable-settlement-smoke.sh
```

Compare the proposed allocation with the independent whole-book reference.
For the insured case, verify that the frozen shortfall is covered, the charge
to winning positions is zero and creditors can withdraw in full. For the
residual case, check each market's insurance spend and each winner's charge.
In both cases reconcile all funded entitlements and retained fees to the vault,
each signed withdrawal to its SPL wallet, and the finalized events to a fresh
PostgreSQL replay. Check atomic refusal on omitted members, incorrect plans
and replay of a settled episode. [Measured outcomes](performance.md#default-and-wallet-exits) · [Funded harness](../../tests/rpc-contract/funded-listed-default.ts)

## Choosing a comparison workload

| Change under test | Acceptance |
|---|---|
| Margin width or cash access | Compare the maximum cash withdrawal against independently enumerated funding endpoints. Exercise one atom above the maximum, missing markets and live reservations. Check both sides of internal transfers and verify the wallet token delta on withdrawals. [Native and signed width recipes](https://github.com/arnabnandikgp/rivalt/blob/ef9ba31aac8fed71c917eafa50f3d29ae5762e77/docs/operations/validation.md#local-qualification-and-pr-checks) |
| Closed-profit eligibility or backing | Compare open, partially closed and flat claims. On an open book, shock an idle debtor, change membership and restart the worker. Check rejection while underfunded and the owner's withdrawal after recovery. Count individual debtor checks and competing fills. [Grouped workload recipe](local-development.md#reproducing-a-qualification) |
| Wallet flow, quoting or funding | Compare the same offered trace and funded books across arms. Count offered, eligible, signed, refused and finalized orders, with fees, filled notional, funding coverage and time to wallet. Verify the actual filled legs, source times, wallet balances and finalized journal. [Wallet controls](local-development.md#wallet-load-comparison) |
| Liquidation or default under load | Verify receiver consent and capital, deficit reduction after fees, preservation of foreign creditors, progress through restart and final owner exits. Vary debt concentration separately from participant count. Findings 5 and 8 track the deferred combined exercise. [Scorecard](qualification-scorecard.md#findings-to-revisit) |

Report program and harness commits, workload denominator, result and remaining
limits in the PR. Raw logs, transactions and evidence stay in their ignored
local paths. Historical devnet observations and earlier fixture acceptance are
available through the [history index](../HISTORY.md).

For P08 run `cargo test --manifest-path v03/core/Cargo.toml --features collective-pages` and `python3 -B -m unittest discover -s v03/reference`. Run Kani in the same core manifest with `--features collective-pages --solver minisat` and each of `--harness k10_collective_single_sign_bounds_are_exact`, `--harness k11_collective_only_transfers_with_a_funded_receiver_and_full_reserves`, `--harness k11_collective_custody_is_split_per_position`, `--harness k12_frozen_member_generation_is_consumed_once` and `--harness k19_receipt_signed_mixed_reserves_and_source_refund`. For signed whole-atom page qualification, build clearing with `--features local-cohort-pages` and use `RIVALT_V03_COHORT_PAGES=1`, `RIVALT_V03_EXACT_LANE=1` and `RIVALT_V03_RISK_REPLAY=1` with the existing fine-profile signed fill prerequisites. Replay finalized member records and compare the independently reconstructed per-member whole sum with all 64 cells of each captured page.

Build with `--features local-collective-receipts` and set `RIVALT_V03_COHORT_RECEIPTS=1` to run the signed mixed-cohort case and finalized PostgreSQL replay. Set `RIVALT_V03_COHORT_GOLDEN=1` for the signed 200-atom CONS07 case. Set `RIVALT_V03_COHORT_POPULATION=1` for the fixed-100-lot population sweep at 1, 10 and 100 members. Set `RIVALT_V03_COHORT_MAKER=1` to check an existing backstop position, a frozen maker across funding finalization, stale maker depth, cross-shard refusal and a source-owned fractional insurance refund. These workloads use the schema-4 page profile, the normal signed fills prerequisites and a fresh bank.

For P09 run `cargo test --manifest-path v03/core/Cargo.toml --features collective-pages`, `python3 -B -m unittest discover -s v03/reference` and the Kani harnesses `k13_full_adl_only_reallocates_available_opposing_profit` and `k20_default_valuation_keeps_negative_obligations_and_normal_health` under the same exact profile. The Rust example consumed by Python is a transition adapter. Python computes its own bankruptcy price and both settlements using rational arithmetic.

For P09 build the fresh schema-4 clearing program with `--features local-emergency-adl`. With the same local deployment inputs as P08, run `RIVALT_V03_ADL=1 RIVALT_V03_ADL_FLAT=1 RIVALT_V03_FLAT_INSURANCE=1 ops/v03-custody-smoke.sh`. The signed scenarios validate live holdings, role revocation, draw capacity, current profit, failed-transaction rollback and an explicit transition to market recovery. The indexer replays finalized blocks into PostgreSQL twice and verifies exact quantities, notionals, permits and failed signatures. The reference tests and Rust command used in P08 also exercise P09. Run Kani on the core manifest for K13 and K20 with the same profile. Per-action measurements and verified proof scopes are in the [successor progress record](../v03/progress.md).

Use `RIVALT_V03_DEFAULT_VALUATION=1` with the schema-4 fill workload to reproduce DEF06 on two newly provisioned markets. The signed transactions create the cross portfolio, post current marks, verify an isolated default and refuse a withdrawal. A read-only projection compares the face, 60% and zero valuations using all financial accounts from one finalized bank per snapshot.

K20 combines `k20_default_valuation_keeps_negative_obligations_and_normal_health`, `k20_def06_entire_recovery_range_retains_open_profit_and_debt` and `k20_ordered_rates_on_signed_surplus`. To reproduce the independent exact-integer proof run `z3 v03/reference/recovery-valuation.smt2`. The expected results are `unsat`, `sat`, `sat` for the counterexample query and two witnesses. Z3 is an optional verification executable, and the financial program has no dependency on it.

The general bounded composition runs `k20_recovery_valuation_interpolates_only_withheld_claims` and `k20_recovery_product_is_monotone` with Kani's `--solver z3`. These two checks prove recovery credit for arbitrary bounded signed offsets and the adjacent-rate step across all 256 bounded gain sizes.

For P10 use the pinned SBF builder with `--features local-cross-sessions` and the fresh schema-5 signed profile with `RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_COHORT_PAGES=1 RIVALT_V03_EXACT_LANE=1`. `cargo test --offline --locked --manifest-path v03/core/Cargo.toml --features cross-sessions` exercises the exact financial planner. `python3 -B -m unittest discover -s v03/reference` checks the independent reference transitions. Signed session acceptance uses `ops/v03-custody-smoke.sh` with the local maker, oracle, fill and reserve fixtures, followed by two finalized PostgreSQL replays.

The P10 signed session workload passed at `8c3bb319`. It recorded 185 transactions and replayed 1,290 finalized blocks twice. For the separate L07 LiteSVM budget and R12 host comparison, run `RIVALT_V03_ELF=.local/v03/p10-cross/rivalt_v03_clearing.so node --import tsx tests/rpc-contract/v03-cross-session-svm.ts`. The executable clearing profile reads individual risk entries.

For P12 use the [scaling report](../v03/scaling.md) and its checked-in numerical baseline. With the schema-6 local profile, run `RIVALT_V03_RISK_REPLAY=1 RIVALT_V03_PAGE_ROUTE=1 RIVALT_V03_CHECK_MAINTENANCE=1 ops/v03-custody-smoke.sh` for JIT drift and finalized PostgreSQL reconstruction. Use `tests/performance/v03-scaling-report.py collect --help` for the raw evidence inputs.

P13 uses the [release and verification guide](../v03/verification.md). Run `python3 -B ops/v03-proof-inventory.py --run "$RIVALT_RUN_DIR"` with the pinned Kani installation. Use `RIVALT_V03_DEFAULT_GUARD_ELF` for the signed default-release guard comparison in the ordinary custody LiteSVM runner, supplying the enabled schema-1 local-custody ELF as its control.
