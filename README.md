# Rivalt

Rivalt is a local Solana perpetuals clearinghouse with competing, independently funded maker programs. A trader signs prices, fees and a shortlist of up to three makers. Clearing reads the current quotes, checks both sides’ collateral and commits up to two maker legs atomically. The same clearing program supports explicit-leg execution. The local BTC and ETH demo uses one test collateral mint.

## Run locally

Install the pinned tools using the [local development guide](docs/operations/local-development.md). From the repository root run

```sh
source ops/env.sh
pnpm install --frozen-lockfile
pnpm build:programs
pnpm demo
```

Open http://127.0.0.1:18083. Get test funds, deposit into a market, set a signed limit and open or close a position. The demo uses a disposable browser-tab wallet and a fresh loopback ledger. Ctrl-C stops the session.

## Repository

| Directory | Contents |
|---|---|
| `programs/clearing`, `programs/maker` | Anchor clearing and maker programs |
| `crates/financial-core`, `crates/maker-interface` | Checked Rust financial transitions, quote arithmetic and bounded route search |
| `idl/`, `packages/sdk` | Published program contracts, generated clients, order preparation and signing |
| `packages/indexer`, `packages/services`, `packages/maker-kit` | Finalized projections, durable keepers and maker operations |
| `apps/trader`, `packages/local-demo` | Browser and local market setup |
| `tests/` | Independent mathematical ledger, SVM and signed RPC scenarios, browser and native performance cases |
| `ops/`, `docs/` | Build and qualification commands, financial design and measured results |

See the [documentation map](docs/README.md) for design authority, [status](docs/STATUS.md) for qualified limits and [history](docs/HISTORY.md) for reproducible comparisons.
