# Local development

Run commands from the repository root. The verified bootstrap is macOS arm64 with Python 3.12+, rustup, Apple Command Line Tools and Apple Containers for the digest-pinned PostgreSQL image. Surfpool, the application and the database run locally with test assets.

## Pinned toolchain

| Component | Version used |
|---|---|
| Host Rust / Cargo | 1.97.1 |
| Anchor framework / isolated CLI | 2.0.0-rc.2 |
| Agave CLI / cargo-build-sbf | 4.1.2 / 4.1.0 |
| Explicit SBF build | platform-tools v1.52, SBPF v0 |
| Surfpool / PostgreSQL | 1.7.0 / 18.6 |
| Node / pnpm | 24.22.0 / 10.23.0 |

The [tool download manifest](../../ops/toolchain-downloads.json), [Rust toolchain](../../rust-toolchain.toml), workspace lockfiles and isolated conformance lockfiles pin the dependencies. Legacy Anchor conformance lives in [its own client](../../tests/anchor-conformance/).

```sh
python3 ops/bootstrap.py
source ops/env.sh
npm install --prefix .tools/pnpm --ignore-scripts pnpm@10.23.0
rustup toolchain install 1.97.1 --profile minimal --component rustfmt,clippy
pnpm install --frozen-lockfile
```

For source builds that invoke the Anchor CLI, install the isolated CLI with `bash ops/install-anchor-rc2.sh`. The fresh demo installer reads the pinned source revisions directly from Git and verifies all four program binaries against the [SDK deployment table](../../packages/sdk/src/account-deployment.ts).

## Run the demo

```sh
source ops/env.sh
export RIVALT_DEMO_ROOT=.local/successor-demo
bash ops/build-demo-programs.sh
bash ops/demo.sh start
```

Open **http://127.0.0.1:18083**, select **Rivalt Local Demo**, and get test funds. Create a portfolio and margin account, deposit, review and sign a BTC or ETH trade. The receipt identifies the selected makers. The tab-scoped test wallet survives reload and loses its key when the tab closes.

Use the same `RIVALT_DEMO_ROOT` for `bash ops/demo.sh status` and `bash ops/demo.sh stop`. A fresh session selects `bounded-entry` and installs its programs at `.local/demo-programs/bounded-entry-settlement/`. Clearing and the two identical-to-prior maker binaries build from `b7e4458b`. The oracle fixture has its own pin. Alternative artifact directories must pass the same byte-length and hash checks.

Only one interactive demo can use the fixed ports. The supervisor limits a session to 60 minutes and stops on low disk. After stopping, `bash ops/demo.sh reset` stops the owned supervisor, removes that workspace’s disposable runtime and starts a fresh test venue. Choose a new root to preserve the previous runtime. Keep keys, logs, receipts and existing demo workspaces at their ignored paths. The qualification wrappers use separately owned PostgreSQL instances.

## Wallet load comparison

The signed load harness uses its own verified build manifest. It requires the P56 baseline artifacts for the oracle fixture and an execution-router test build from exactly `986b3cd3287ff0e99ae777a98c192792f8a91883`. For a new machine, use the [pinned baseline build recipe](https://github.com/arnabnandikgp/rivalt/blob/9c4825830842b6cd316ebd6c8458ecc9d34e28a9/docs/operations/local-development.md#pinned-toolchain). Build the router test artifacts with `ops/build-profit-attribution.sh` in a clean checkout at the router revision with `RIVALT_ATTRIBUTION_PROFILE=execution-router-qualification`. The [manifest check](../../tests/rpc-contract/execution-router-build.ts) validates the three binaries before the wrapper starts the chain.

From the workload checkout, set `RIVALT_SETTLEMENT_ARTIFACT_DIR` to the absolute path of that candidate build. The other artifact directory below contains the baseline. Use a new run directory for each arm.

```sh
source ops/env.sh
export RIVALT_ARTIFACT_DIR=.local/anchor-rc2/current
export RIVALT_SETTLEMENT_ARTIFACT_DIR="${RIVALT_SETTLEMENT_ARTIFACT_DIR:?set this to the verified candidate build}"
export RIVALT_ROUTER_REVISION=986b3cd3287ff0e99ae777a98c192792f8a91883
export RIVALT_SETTLEMENT_PROBE=execution-router-load
export RIVALT_LOAD_TRADERS=16 RIVALT_LOAD_OFFERS=72 RIVALT_LOAD_GAP_MS=100
export RIVALT_LOAD_BTC_PERCENT=90 RIVALT_LOAD_MAX_LOTS=8 RIVALT_LOAD_FIRST_MAKER_LOTS=1
export RIVALT_LOAD_REFRESH_MS=2800 RIVALT_LOAD_SEED=117
RIVALT_SETTLEMENT_ARM=offered-only RIVALT_RUN_DIR=.local/load-control bash ops/scalable-settlement-smoke.sh
RIVALT_SETTLEMENT_ARM=active RIVALT_RUN_DIR=.local/load-active bash ops/scalable-settlement-smoke.sh
python3 tests/performance/compare-router-load.py .local/load-control .local/load-active
```

The control waits for the trader originals to drain before starting settlement. The active arm overlaps settlement with the scheduled offers. To reproduce the 24-wallet comparison, use 120 offers, 35 ms gaps, 100% BTC, rotating asks, one shallow maker lot, a three-lot order maximum, 2,100 ms refresh and seed 117. Compare independent wallet preparation with confirmed predecessors, then repeat the confirmed arm with maker 1 storage sponsorship. The [harness](../../tests/rpc-contract/router-load-rpc.ts) defines the environment knobs. [Observed results](performance.md) · [Exact comparison commands](https://github.com/arnabnandikgp/rivalt/blob/9c4825830842b6cd316ebd6c8458ecc9d34e28a9/docs/operations/local-development.md#match-trading-load-with-and-without-profit-settlement)

## Wallet count and market contention

Use the `wide-atomic-routes` build at `b0e1a43f22699bb67335011ef7acfb2edf48b0d2` and its verified artifact directory. Set `RIVALT_SETTLEMENT_ARTIFACT_DIR` to that directory before running the comparison. Leave all three runs on the same host and run them sequentially. Each run provisions a fresh local venue and PostgreSQL database. Each window schedules 48 matched requests at 40 ms intervals. Twelve logical streams specify side and dollar size. One window sends every stream through one funded wallet. The other uses twelve independently funded wallets, each waiting only for its previous transaction to confirm.

```bash
source ops/env.sh
export RIVALT_ROUTER_REVISION=b0e1a43f22699bb67335011ef7acfb2edf48b0d2
export RIVALT_SETTLEMENT_PROBE=execution-router-wallet-contention
export RIVALT_SETTLEMENT_ARTIFACT_DIR="${RIVALT_SETTLEMENT_ARTIFACT_DIR:?set this to the verified wide-atomic-routes build}"
comparison_dir=".local/wallet-contention/run-$(date -u +%Y%m%dT%H%M%SZ)"
for market in btc split eth; do
  RIVALT_CONTENTION_MARKETS="$market" RIVALT_RUN_DIR="$comparison_dir/$market" \
    bash ops/scalable-settlement-smoke.sh || exit 1
done
python3 tests/performance/wallet-contention-report.py "$comparison_dir"/{btc,split,eth}
```

The report matches timetables across venues, audits fee payers, signatures, loaded account permissions and outcomes from finalized receipts, and checks consumed maker depth against the replayed journal. It counts all distinct-wallet transaction pairs and separately counts pairs whose observed broadcast-to-confirmation intervals overlapped. Timing includes the SDK snapshot, simulation, signing, RPC and local scheduling.

### Using the controls for Findings 6 and 7

Keep the wallet arrival trace and initial trader and maker funding identical
between arms. Record the seed, per-wallet sequence, order size, side, market,
published maker depth and source-update schedule. The controls above supply
the scripted comparison. For the mixed trace, use the same wide-atomic artifact and wrapper as the
wallet contention example, with `RIVALT_CONTENTION_MARKETS=split`,
`RIVALT_CONTENTION_MODE=mixed` and `RIVALT_LOAD_SEED=117`. Repeat on a fresh
venue with a different seed. Each run records the schedule and its SHA-256
before provisioning. One returning trader holds an ETH limit order throughout
the measured requests. The report counts position changes from finalized fills. [Acceptance criteria](qualification-scorecard.md#findings-to-revisit)

For the matched clock and cost report, keep the artifact, router revision and
settlement probe exports from the wallet contention recipe. Use a clean checkout
and one new output directory per arm.

```bash
comparison_dir=".local/mixed-clocks/run-$(date -u +%Y%m%dT%H%M%SZ)"
for arm in coordinated independent; do
  RIVALT_CONTENTION_MARKETS=split RIVALT_CONTENTION_MODE=mixed RIVALT_LOAD_SEED=117 \
    RIVALT_MIXED_CLOCKS="$arm" RIVALT_RUN_DIR="$comparison_dir/$arm" \
    bash ops/scalable-settlement-smoke.sh || exit 1
done
python3 tests/performance/mixed-wallet-comparison.py "$comparison_dir/coordinated" "$comparison_dir/independent"
```

The audit reconstructs the book at each finalized fill, checks the signed
limit and every maker leg, and reconciles changes in maker value against
trades and funding. It reports actual lamports by role and payer, with a separate
section for fees outside the window and hypothetical priority fees and hedging.
[Measured comparison](performance.md#matched-maker-update-clocks)

## Reproducing a qualification

The demo installer and qualification harness use different artifact manifests.
For a pinned program build, prepare the [baseline oracle and toolchain](https://github.com/arnabnandikgp/rivalt/blob/9c4825830842b6cd316ebd6c8458ecc9d34e28a9/docs/operations/local-development.md#pinned-toolchain)
and the candidate binaries in the program checkout. Run the matching harness
from its own checkout with those verified artifact directories available.
Each signed run needs its own output directory and local test keys.

| Question | Recipe |
|---|---|
| Can a funded three-market venue settle and return the money? | [Funded default and wallet exits](validation.md#funded-venue-default-and-creditor-wallet-exits) |
| Does a payout remain backed when an idle debtor or group fails its bound? | [Grouped payout, shock, full-capacity and worker commands](https://github.com/arnabnandikgp/rivalt/blob/ef9ba31aac8fed71c917eafa50f3d29ae5762e77/docs/operations/local-development.md#incremental-debtor-groups-on-open-markets) |
| What did the wallet fill at different order sizes? | [Matched dollar-order and explicit-leg controls](https://github.com/arnabnandikgp/rivalt/blob/ef9ba31aac8fed71c917eafa50f3d29ae5762e77/docs/operations/local-development.md#matched-btc-fill-benchmark) |
| How much did the trader, maker and upkeep roles pay? | [Operator report and exit](deployment.md#reconciliation-economics-and-exit) |
| How were native queue timing and wallet preparation isolated? | [Agave scheduler and wallet replay commands](https://github.com/arnabnandikgp/rivalt/blob/ef9ba31aac8fed71c917eafa50f3d29ae5762e77/docs/operations/local-development.md#native-validator-scheduler-replay) |

Use the [history index](../HISTORY.md) for predecessor storage formats and other retired recipes.
