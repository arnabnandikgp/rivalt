# Validation

| Evidence | Command or entry point |
|---|---|
| Rust host behavior and local feature composition | `cargo test --locked --workspace` and `cargo test --locked --workspace --features local-durable-intents,local-pricing,local-marks` |
| Independent ledger and production differential | `pnpm test:financial` and `python3 tests/reference/differential.py --fine` |
| Maker quote and route search | `pnpm test:makers`, `python3 tests/financial/check_maker_curve_parity.py --implementation rust-ladder` and the financial-core route tests |
| Generated contract and app consumers | `pnpm idl:check`, `pnpm generate:check`, `pnpm typecheck`, `pnpm test`, `pnpm build:trader` |
| Bounded symbolic proofs | `python3 ops/v03-proof-inventory.py --run "$RIVALT_RUN_DIR"` with the Kani 0.68.0 toolchain and solvers described in the [proof report](../verification/verification.md) |
| Signed in-process SVM and release guards | `tests/rpc-contract/v03-custody.ts svm` with the default ELF and schema-1 funded control, as documented in the [release verification](../verification/verification.md) |
| Direct cancellation and keeper authority | Build the schema-7 clearing ELF with `bash ops/build-unified.sh`, then run `node --import tsx tests/rpc-contract/cancellation-mandate.ts`. To compare the previous trade-mask rule, pass the candidate and previous clearing ELF paths in that order. |
| Signed RPC, WS and PostgreSQL | `pnpm qualify:local` after `pnpm build:programs`. Set `RIVALT_V03_SETTLEMENT=1` for default containment and `RIVALT_V03_FUNDING=1` for the reporter/restart workloads. |
| Signed BTC/ETH browser lifecycle | `pnpm demo` and, in a second terminal, `pnpm test:browser` |
| Actual writable-account scheduling | `ops/v03-native-pages.sh` with a fresh `RIVALT_RUN_DIR`, `RIVALT_V03_ELF` and the instrumented Agave 4.2.2 validator in `RIVALT_AGAVE_VALIDATOR` |

The [acceptance design](../design/06-test-harness-and-verification.md) assigns matrix cases by phase. The [phase record](../verification/progress.md) gives feature-specific commands, [scaling](../verification/scaling.md) identifies workload and artifact boundaries, and [current status](../STATUS.md) records what ran for the cutover. Retain raw ledgers, receipts, traces and SQL data in ignored local directories.

The scheduler harness uses the [Agave 4.2.2 instrumentation patch](../../tests/performance/agave-4.2.2-scheduler.patch) at source revision c9c6f328. The [native workload report](../verification/scaling.md) documents the validator flags and attribution.

Run the flat-insurance and cross-payment scenarios on separate fresh ledgers. The insurance scenario intentionally leaves ETH in DefaultPending. The cross-payment fixture begins with an ordinary ETH fill and requires an active market. Each flag can be passed individually to `pnpm qualify:local`.

The signed fill fixtures use the validator Clock. Starting setup immediately before a UTC hour can make funding due before a negative signature test reaches its intended assertion. A 6019 refusal at that boundary is the clearing funding gate. Run the fill fixture on a fresh ledger in the new epoch to exercise its signed-order cases.

## Transaction transport

Use the [v1 qualification report](../verification/transaction-v1.md) for packet bytes, account counts, transaction fees and native scheduling observations. The signed harness saves the submitted wire, compares it with the finalized binary receipt, and checks v1 and zero lookup-loaded addresses. Raw historic evidence retains the format used in its original run.
### Implementation stack

See [the qualification record](../verification/implementation-stack.md) for pinned scopes and the cross-run verification command. Use `RIVALT_ENDURANCE_MINUTES=1 bash ops/qualify-endurance.sh` to rehearse. Use `bash ops/qualify-endurance.sh` for the 24-hour signed custody run. Keep the tree fixed and reserve the local ports for the whole interval. Avoid regenerating SDK files during a signed run. A rolling static comparison cannot establish elapsed time.
