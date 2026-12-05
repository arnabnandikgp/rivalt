# Local development

The workspace pins Rust 1.97.1, Anchor 2.0.0-rc.2, Agave CLI 4.1.2, SBF tools v1.52, Node 24.22.0, pnpm 10.23.0 and Surfpool 1.7.0. The verified bootstrap installs the macOS arm64 binaries listed in `ops/toolchain-downloads.json`. With rustup, Python 3.12+ and npm available, run

```sh
python3 ops/bootstrap.py
source ops/env.sh
rustup toolchain install 1.97.1 --profile minimal
npm install --prefix .tools/pnpm pnpm@10.23.0
bash ops/install-anchor-rc2.sh
pnpm install --frozen-lockfile
pnpm build:programs
pnpm demo
```

The build writes gated default and local qualification binaries to `.local/v03/`. The demo verifies the deployed binary bytes, creates a fresh mint and insurance vaults, funds three maker lanes per market and prepares risk pages. It listens on loopback ports 18083 (UI), 18121 (RPC), 18122 (WS) and 18124 (fixture service). Test funds, wallet keys and market prices are local fixtures. To run the browser lifecycle, install Chrome and run `pnpm test:browser` while the demo is up.

For signed database qualification install Apple Container, start its system service and make the pinned PostgreSQL 18.6 image in `ops/postgres.sh` available. Run `pnpm qualify:local`. Each invocation uses a new ledger and PostgreSQL data directory under `.local/`. Existing raw evidence, keys and user research are private local inputs.

Surfpool starts from a fresh local genesis snapshot containing the upgradeable-loader program and program-data accounts. The local payer receives its fee and rent balance in genesis and retains upgrade authority. Surfpool startup airdrops are disabled. Startup dumps each executable through RPC and compares it with the selected SBF artifact. Native Agave uses its genesis program-loading option. Once the bank starts, Rivalt submits v1 transactions for setup and financial actions.
