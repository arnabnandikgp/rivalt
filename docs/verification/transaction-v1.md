# V1 transaction transport qualification

Application transport `72247d90e4993bd1974b4eb993e502d2fe99d3be`, local fee-wallet fixtures `173611b635e0c9305958d429f0fcb26c90421ddd`, based on `main` at `a668ef5805b64a94f58233d11e1d2d04a8502ef1`. This change covers transactions produced, signed, sent and retried by Rivalt. The SDK uses v1 for every size, lists each account inline, sets its budget in the header, and rejects signed packets over 4,096 bytes. The SDK also rejects lookup-table management instructions. On a network or wallet without v1 support, the operation fails. The public clearing program continues to verify instruction accounts, signed economic intent and atomic admission.

The local schema-6 clearing binary has SHA-256 `41232215aca8213eeef8079d5d04d65ac57540411084dafd790b34c25732db3d`, identical to the pre-cutover control. The local profiles enable fine pricing, exact lane accounting, cohort pages, cross sessions and durable intents. Host tools were Node 24.22.0 and pnpm 10.23.0 on macOS 27.2.1 arm64. [Machine-readable evidence](../../tests/performance/baselines/v03-transport-v1.json)

## Signed execution

On Surfpool 1.7.0 with WebSocket subscriptions and PostgreSQL 18.6 replay, the signed harness recorded 725 finalized v1 receipts. Of these, 621 succeeded and 104 landed with the expected instruction errors. The harness compared submitted and finalized bytes and decoded both the transaction and its message. Every audited receipt had zero lookup-loaded addresses. The count covers the fixture harness. The separate keeper-restart check recovered one persisted original and observed one committed funding event after the worker exited immediately after broadcast.

| Surfpool action | Bytes including signatures | CU | Accounts | Writable | Loaded data bytes |
|---|---:|---:|---:|---:|---:|
| JIT after a live reprice | 1,801 | 317,956 | 41 | 19 | 2,174,098 |
| Explicit close, signed exact legs | 1,801 | 291,776 | 41 | 19 | 2,174,098 |
| Emergency ADL with 16 live orders on each side | 2,108 | 159,539 | 59 | 42 | 1,994,705 |

The prior root-cutover run recorded 703 bytes for each of the two route examples, 318,556 CU for JIT and 292,376 CU for the explicit close. The v1 run inlines the account keys and encodes resource limits in its header. The exact template, number of signatures and account set determine the size.

Chrome completed deposits, opens, closes and withdrawals in BTC and ETH. The test observed nine outgoing wallet submissions, each with the v1 wire prefix, and recovered the original receipt after an interrupted confirmation. Regression tests also cover the 1,232/1,233 and 4,096/4,097 byte boundaries, older keeper/browser originals, and rejection of lookup-table instructions. The SDK and client suite passed 44 tests and the trader production bundle built.

The funding-boundary replay, hourly funding checks and cross-session sweep used LiteSVM. The cross-session probes with 1, 2, 4, 8 and 16 legs serialized to 409, 475, 607, 871 and 1,399 bytes. These measurements cover synthetic portfolio session starts.

On a separate funding-only bank, the LiteSVM population fixture passed at one and 100 funded traders. At both populations, mark refresh used 5,856 CU and 400 bytes, premium sampling used 8,942 CU and 690 bytes, and finalization used 7,469 CU and 375 bytes. The fixture assumes the tested settlement shard accounts for the ledger’s settlement allocation. Reusing the combined settlement-and-ADL bank trips that precondition.

## Native scheduling

Instrumented Agave 4.2.2 (`c9c6f328`, feature set `21b0d33a`) finalized 184 audited v1 harness receipts, including 24 measured orders. Each row is one eight-trader wave on the local greedy scheduler with 32 risk shards. Throughput covers confirmation for that wave.

| Workload | Confirmed | Bytes / tx | CU range | Accounts / writable | Common writable keys across all eight | Confirmed/s |
|---|---:|---:|---:|---:|---:|---:|
| Explicit, one maker lane | 8/8 | 1,089 | 137,723–156,783 | 24 / 11 | 6 | 19.72 |
| Explicit, three lanes distributed across traders | 8/8 | 1,089 | 151,756–175,343 | 24 / 11 | 2 | 19.65 |
| JIT, three signed candidates | 8/8 | 1,705 | 289,101–294,619 | 40 / 19 | 14 | 19.61 |

All 28 pairs in each wave intersected on writable accounts. Each wave used one worker and recorded zero reassignments. Each JIT fill still had six unused writable maker lane, position and record accounts. Historical P12 sweeps and maker economics retain their original measured wire format. These short waves provide no sustained TPS estimate or full scale rerun. Production network and third-party hardware wallet qualification are outside this local run.

## Reproduction

From the repository root with the pinned tooling, local SBF artifacts, instrumented Agave binary and the PostgreSQL runtime available, choose new run directories for each invocation. Native and Surfpool require separate ports.

```sh
source ops/env.sh
pnpm typecheck
pnpm test
pnpm build:trader
export RIVALT_V03_ELF=.local/v03/orders/rivalt_v03_clearing.so
export RIVALT_V03_ORACLE_ELF=.local/v03/oracle/rivalt_v03_test_oracle.so
export RIVALT_MAKER_A_ELF=.local/v03/maker-a/rivalt_v03_maker.so
export RIVALT_MAKER_B_ELF=.local/v03/maker-b/rivalt_v03_maker.so
export RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1

RIVALT_RUN_DIR=.local/v03/transport-v1-c RIVALT_RPC_PORT=21651 \
  RIVALT_WS_PORT=21652 RIVALT_PG_PORT=21653 RIVALT_V03_FUNDING=1 \
  RIVALT_V03_SETTLEMENT=1 RIVALT_V03_ADL=1 pnpm qualify:local

RIVALT_AGAVE_VALIDATOR=.local/agave-contention/instrumented/solana-test-validator \
  RIVALT_V03_NATIVE_ORDERS=1 RIVALT_RUN_DIR=.local/transport-v1/agave-a \
  RIVALT_RPC_PORT=21541 bash ops/v03-native-pages.sh

node --import tsx tests/rpc-contract/v03-cross-session-svm.ts
python3 tests/performance/v03-transport-report.py \
  .local/v03/transport-v1-c .local/transport-v1/agave-a
```

For browser evidence, start `pnpm demo` and run `pnpm test:browser` from a second shell. Each local validator loads programs and the SOL fee payer at genesis. Surfpool startup airdrops are disabled. LiteSVM provisions fee and rent balances directly on ordinary system wallets. SPL collateral operations still require their signed instructions. The harness verifies the selected on-chain ELF against the supplied artifact before executing financial instructions.

To reproduce the funding population, use the exported profile and ELF variables above. Supply a fresh directory to the first command. Both commands use the same bank snapshot.

```sh
export RIVALT_RUN_DIR=.local/v03/transport-v1-funding-only
RIVALT_V03_FINE=1 RIVALT_V03_MAKERS=1 RIVALT_V03_ORACLE=1 RIVALT_V03_RESERVES=1 \
  RIVALT_V03_FUNDING=1 RIVALT_RPC_PORT=21651 RIVALT_WS_PORT=21652 RIVALT_PG_PORT=21653 \
  bash ops/v03-custody-smoke.sh
node --import tsx tests/rpc-contract/v03-funding-population.ts 100
```
