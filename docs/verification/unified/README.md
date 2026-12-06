# Unified execution qualification

The integration branch starts at `origin/main` commit `1c42cc8b1b5fc36efa8884b391a8dab21bd8779b`. R03 closes at `9048e17b4f302c3894f9e20e98dfc196f65701bd` and R02.6 at `3e06874c0e9c5234aa5d40897c6817bc25a90d99`. Internal commits `c4903beb` and `ee02e1ba` contain the financial and SBF changes. `5f77a383` integrates the versioned clients. The qualification commit contains the final client checks, fixtures and the artifacts in this directory. All signed runs use v1 static-key transactions. [Architecture and activation boundaries](../../unified-execution.md)

## Evidence by runtime

| Gate | Observed result |
|---|---|
| Host Rust | Workspace default, durable schema-6, and unified schema-7 suites passed 91, 93 and 98 tests respectively. A 12,000-case deterministic differential covers portfolio widths 1, 4, 8 and 16, restrictions, reversals and coefficient bounds against the authoritative planner. |
| Independent arithmetic | 68 Python reference tests passed. The seeded ledger exercised 2,880 actions and made 13,540 Rust comparisons with 347 explicit refusals. The independent sharded-fee model checked 1,024 classification prefixes and 19,200 bundles spanning two markets and eight owners. It compares intermediate spendable entitlements and failed-bundle rollback. [Fee results](reference-fees.json) |
| Formal | Five bounded Kani harnesses passed, each satisfying three covers. They cover interleaved fee classification, the custody envelope, the hard exposure interval, rounded cross health and restricted/ordinary plan parity. The bounds live in the harnesses. [Checks and timings](proofs.json) |
| Maker and application code | Rust and SDK canonical parity each exercised 3,172 vectors. The new binding integral was checked against individual marginal lots. TypeScript, Vitest, regeneration of all IDLs/codecs and the trader build passed. The browser signed nine v1 submissions across BTC and ETH, including explicit, strict and menu execution, close, withdrawal and receipt recovery. |
| Signed Surfpool RPC/WS | The durable lifecycle recorded 100 transactions (92 successful). Cross-market liquidation and attribution recorded 178 (165 successful), emergency ADL 189 (179 successful), and insured takeover 52 (49 successful). The remaining transactions are explicitly checked refusals. These runs include genuine token funding. The durable keeper retained its persisted signed original across restart. [Results and receipt digests](application.json) |
| Native Agave | On a separate funded bank, 24 ordinary fill transactions plus two menu fills landed. A ladder/spline fill repriced after signing used 266,882 CU. A canonical/spline fill used 284,932 CU. Missing winning coverage, unauthorized repricing, revoked publication, nonce replay and incomplete fee folding were refused. Participant, counter and depth bytes were compared across rollbacks. The complete four-counter fold and transfer used 18,697 CU. [Signed observations](firm-settlement.json) |
| Finalized PostgreSQL | The production projection replayed 428 complete finalized native blocks, then reconnected and replayed them again. The journal contains 16 explicit fills, eight Strict Best fills, two menu fills and one fold. A finalized read at slot 464 reconciled the 309,309-atom physical vault to 309,282 active, 20 earned fees and seven surplus, with zero pending fees and settlement atoms. Separate application replays exercised the order and cross-session lifecycles. [Bank and effective balances](finalized.json) · [Replay results](replay.json) |
| Local loader | Agave 4.2.2 `c9c6f328` accepted an actual fresh buffer deployment, compatible same-ELF upgrade and permanent authority revocation on a default-feature loopback bank. The program initialized schema-7 state after deployment. The state hash matched after upgrade and revocation. All four SBF artifacts matched a second clean build byte for byte. [Loader receipts](loader.json) · [Artifact hashes](artifacts.sha256) |

## Observed account contention

The native fixture funded eight separate traders. Each row is one eight-transaction burst. An independent pair has neither a write/write nor a write/read intersection in the actual signed key lists. Read/read overlaps are allowed. Nearest-rank p95 and p99 equal the maximum at this sample size. The raw per-pair intersections and observed scheduler assignments are retained. [Native account evidence](native-locks.json)

| Burst | Independent pairs | Workers observed | Median CU | p95/p99/max CU | Transaction bytes | Accounts / writable |
|---|---:|---:|---:|---:|---:|---:|
| Explicit, one maker lane | 0/28 | 1 | 145,659 | 147,707 | 1,056 | 23 / 10 |
| Explicit, three funded lanes | 18/28 | 3 | 158,791.5 | 164,220 | 1,056 | 23 / 10 |
| Strict Best, same three nominees | 0/28 | 1 | 312,200.5 | 316,365 | 1,672 | 39 / 18 |

The global domain cash ledger and posted market fee account are absent from the ordinary fill writer set. Fee-counter collisions, shared maker positions, records, depth consumers and required risk pages still create dependencies. An earlier run on the same executable assigned the three-lane burst to two workers, with the same 18 independent pairs. Worker assignment depends on scheduling. These synthetic bursts establish removal of shared accounting writes. Sustained throughput and live maker economics require other evidence.

## Reproduction

Run from the repository root using `source ops/env.sh`. The test environment used macOS arm64, Anchor 2.0.0-rc.2, Node 24.22.0, pnpm 10.23.0, Surfpool 1.7.0, local PostgreSQL 14, Kani 0.68.0/CBMC 6.11.0, and Agave 4.2.2. Native contention requires the pinned, queue-instrumented Agave executable documented in the [scaling report](../scaling.md). Give every run a fresh ignored directory. The four roles and raw receipt hashes identify each executable independently.

```sh
pnpm install --frozen-lockfile
cargo test --workspace --locked
cargo test --workspace --locked --features local-durable-intents,local-pricing,local-marks
cargo test --workspace --locked --features local-unified,local-pricing,local-marks
pnpm test:financial
pnpm test:makers
pnpm idl:check
pnpm generate:check
pnpm typecheck
pnpm test
pnpm build:trader
for harness in classify_two_interleaved_fees envelope_preserves_external_spending \
  exposure_interval_is_necessary_and_sufficient cached_cross_health_matches_full_rounded_transition \
  restricted_and_ordinary_plans_match_authority; do
  cargo kani -p rivalt-v03-core --features unified --harness "$harness"
done
```

Use Anza platform-tools v1.54 for this ELF target. The macOS arm64 tool archive used for the recorded builds has SHA-256 `1c8b3af5e8614e1c459393a95c5b19bfbcc8ed13822a1cb539fae68471f9bfbb`. `--arch v3` selects the SBF instruction set. RPC transactions use version 1. The build script retains the full compiler log and refuses a reported SBF stack overrun.

```sh
bash ops/build-unified.sh
export RIVALT_UNIFIED_OUT="$PWD/target/unified-deploy"
export RIVALT_UNIFIED_ELF="$RIVALT_UNIFIED_OUT/rivalt_v03_clearing.so"
export RIVALT_V03_ELF="$RIVALT_UNIFIED_ELF" RIVALT_MAKER_A_ELF="$RIVALT_UNIFIED_OUT/maker-a.so"
export RIVALT_MAKER_B_ELF="$RIVALT_UNIFIED_OUT/maker-b.so"
export RIVALT_V03_ORACLE_ELF="$RIVALT_UNIFIED_OUT/rivalt_v03_test_oracle.so"
# Set RIVALT_AGAVE_VALIDATOR to the local Agave executable.
RIVALT_RUN_DIR=.local/verify-loader bash ops/qualify-unified-loader.sh
for scenario in orders cross adl insured; do
  RIVALT_UNIFIED_SCENARIO="$scenario" RIVALT_RUN_DIR=".local/verify-$scenario" bash ops/qualify-unified-application.sh
done
RIVALT_UNIFIED=1 RIVALT_BROWSER_QUALIFICATION=1 bash ops/demo.sh
export RIVALT_UNIFIED=1 RIVALT_V03_NATIVE_ORDERS=1 RIVALT_V03_DURABLE_INTENTS=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_COHORT_PAGES=1 RIVALT_V03_EXACT_LANE=1
RIVALT_RUN_DIR=.local/verify-native bash ops/v03-native-pages.sh
python3 tests/performance/unified-locks.py .local/verify-native/fills/native .local/verify-native/locks.json
RIVALT_RUN_DIR=.local/verify-native bash ops/replay-unified-capture.sh
```

All deployed programs, deposits and authority changes described here belong to private test banks. Raw validator and PostgreSQL data stay in ignored local run directories. Review and activation of a production deployment or any movement of existing funded collateral require separate authorization.
