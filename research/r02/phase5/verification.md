# R02.5 reproducibility and evidence boundaries

The research branch is `research/r02-stateful-execution` above the approved R02.4 checkpoint `368a6b4d1582b750cf29d48feea557c8b963c340`. Final SBF inputs and primary signed fixture sources are pinned by `14446c1fa6b9bf37082d01f5452a310ae048a6ef`. The supplemental overlap and owner-exit fixtures are pinned by `5beccd0afae888f7cef8db87e839a515cfb33091`. The earlier unmetered prototype is pinned by `81bb0a5d`. The release control uses the original clearing 0.3.0 schema-6 ELF. Generated sources live under `.local/r025/source`. The root financial program, SDK routing and IDL continue to describe the release. [Overlay input hashes](overlay.sha256)

| Item | Qualified configuration |
|---|---|
| Release clearing ELF | `41232215aca8213eeef8079d5d04d65ac57540411084dafd790b34c25732db3d` |
| Final research clearing ELF | `5df97715e471cf768be15d19c53847276cee945559167aeee8d8311b11571ea1` |
| Earlier unmetered menu ELF | `c9f09fa7a93b951bbbca8e7837214d32afaffa6f5dc4fb00f2ad641fa955869e` |
| Live R02 canonical producer ELF | `d522a14e0bd851bc1237267edf6357fcc16e3343c8e39e3e85c438700faa0e35` |
| Native scheduling runtime | Instrumented Agave 4.2.2, source `c9c6f328`, feature set `21b0d33a`, central greedy scheduler, default loader feature set. Validator SHA-256 `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e`. Genesis-preloaded programs. |
| On-chain build | Anchor 2.0.0-rc.2. `cargo-build-sbf` 4.1.0, explicitly selected platform-tools v1.52 and SBF architecture v0. This architecture flag describes the executable. Every transaction was v1 with inline account keys. |
| Financial profile | `local-durable-intents` and transitive fine-index, exact-lane-cash, cohort and cross-session features. Loader ID, context accounts, signature schema 6 and genesis guard match the local release domain. No public deployment. |
| Host | Darwin 27.2.0 arm64, Rust and Cargo 1.97.1, Node 24.22.0, pnpm 10.23.0. Signed in-process comparison uses LiteSVM 1.6.1. Kani 0.68.0 and CBMC 6.11.0. |
| Evidence | Native CU, fees and errors come from finalized transaction metadata. Loaded bytes come from the signed simulation against that bank. Writable keys come from the actual v1 header. Worker assignments come from the instrumented scheduler trace. Times and bank-specific signatures are observations. |

## Reproduce

Use the worktree’s pinned tools and run from its root. Restore local release artifacts using the repository’s schema-6 program build and the R02.1 canonical producer build if the ignored inputs are absent. The validator is the instrumented binary described by the earlier qualification. The native launcher expects release clearing under `.local/v03/orders`, the two maker ELFs under `.local/v03/maker-{a,b}`, the oracle under `.local/v03/oracle` and the live fixture under `.local/r024/canonical`. [R02 native setup](../phase4/verification.md) · [Release profiles](../../../docs/operations/validation.md)

~~~sh
source ops/env.sh
bash research/r02/phase5/build.sh
cargo build --release --locked --offline --manifest-path research/r02/phase4/Cargo.toml --bin finance
python3 -B research/r02/phase5/discovery.py
cargo test --release --locked --offline --manifest-path research/r02/phase3/Cargo.toml
CARGO_TARGET_DIR="$PWD/.local/r025/host" CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0 cargo test \
  --manifest-path .local/r025/source/programs/clearing/Cargo.toml --locked --offline \
  --features local-durable-intents --test route_quality -- --nocapture
PATH="$PWD/.tools/kani/bin:$PATH" CARGO_TARGET_DIR="$PWD/.local/r025/proofs" cargo kani \
  --lib --manifest-path research/r02/phase3/Cargo.toml
pnpm generate:check
pnpm typecheck
pnpm test
pnpm test:makers
pnpm test:financial
pnpm exec tsc --noEmit --strict --skipLibCheck --target ES2022 --module ESNext \
  --moduleResolution Bundler research/r02/phase5/discovery.ts
~~~

The overlay builder verifies the modified source bytes, then the SBF build checks compiler diagnostics as well as the exit code. An earlier inlined strict selector exceeded the SBF stack frame. The final build fixes the call boundary and produced zero stack-offset diagnostics.

Run native banks **sequentially** with fresh output directories and enough space for ledger growth. The course of this qualification included a schema-2 client pointed at a schema-6 binary, an expiry fixture using the finalized clock while a transaction landed at a newer slot, and validator runs interrupted by a full local volume. The successful runs used explicitly matching schema flags, confirmed-slot expiry construction, fresh banks and additional space from lossless archival of inactive research ledgers. Incomplete runs are excluded from the comparison.

~~~sh
export RIVALT_AGAVE_VALIDATOR=/path/to/instrumented/solana-test-validator
R02_PAIRED=1 RIVALT_RUN_DIR=.local/r025/replay-candidate RIVALT_RPC_PORT=31021 \
  bash research/r02/phase5/native.sh research
R02_PAIRED=1 RIVALT_RUN_DIR=.local/r025/control-final RIVALT_RPC_PORT=30821 \
  bash research/r02/phase5/native.sh control
R02_OVERLAP=1 RIVALT_RUN_DIR=.local/r025/partial-final RIVALT_RPC_PORT=31021 \
  bash research/r02/phase5/native.sh research
R02_EXITS=1 RIVALT_RUN_DIR=.local/r025/exits-final RIVALT_RPC_PORT=31221 \
  bash research/r02/phase5/native.sh research

node --import tsx tests/rpc-contract/r02-stateful-fork.ts .local/r025/replay-candidate/fills/fork-input.json
node --import tsx tests/rpc-contract/r02-stateful-replay.ts .local/r025/replay-candidate
node --import tsx tests/rpc-contract/r02-stateful-replay.ts .local/r025/control-final
python3 -B research/r02/phase5/evidence.py --capture .local/r025/replay-candidate .local/r025/control-final .local/r025/partial-final .local/r025/exits-final
python3 research/r02/phase5/postgres.py
~~~

For an offline review, `python3 -B research/r02/phase5/evidence.py` audits the committed observations and regenerates the summary. The 18 signed differential outcomes are also checked against the independent integer position equations. To rerun just the signed fork, decompress [its public inputs](results/fork-input.json.gz) to a file named `fork-input.json` and pass the file path to `r02-stateful-fork.ts` with the release and research ELFs available. Run `python3 -B research/r02/phase5/tables.py` to regenerate the tables. `python3 research/r02/phase5/chart.py` uses Matplotlib to regenerate the figure. The archive contains public signatures, account locks, program-scoped event projections, worker trace entries, unit distributions and decoded before/after financial accounts. Signed wire originals, local keys and validator ledgers stay in ignored local paths.

## What each check establishes

- **Repository regression checks.** Generated release clients matched the checked-in code. The TypeScript project and standalone discovery adapter typechecked. Vitest passed 44 tests. The maker parity command matched 3,172 vectors in each of Rust and the SDK. The financial suite passed 68 reference tests and 13,540 Rust differential comparisons across 2,880 actions and 24 seeds.
- **Rust and independent integer arithmetic.** Seven participant/admission tests passed, including the property survey and directed cases for exact funded fractions, fee rounding, default reductions, durable reservations and interior feasibility holes. The independent Python verifier replayed all 12,000 archived proposals. It agreed on 530 admissions, 9,471 margin refusals, 1,968 bounds refusals and 31 funded-debt refusals. The accepted group includes 341 cross routes, 193 restricted reductions and 196 reversals. These counts overlap. The native state audit independently recalculates each executed participant’s complete position from its own historical state. [Financial results](results/financial-reference.json) · [Independent formulas](../phase3/oracle.py)
- **Strict Best parity.** The overlay’s Rust selector ran the 768-case exhaustive L17 check against the original financial objective. It filled 228 orders at width two and 212 at width three. It preserved the original 232 feasible refusals among 672 independently feasible cases. Caching the evaluator preserves the existing bounded search limitation.
- **Bounded formal checks.** All four Kani harnesses passed and all 12 cover properties were reachable. The harnesses cover necessary and sufficient hard exposure bounds, exact split intervals, cached cross health, and ordinary/restricted transition parity in their declared bounds. The earlier bounded response-parser and finite-menu ranking checks apply to their respective pure helpers. The integrated research instruction was exercised with signed inputs and differential replay. The four financial harnesses do not prove its Anchor account deserializer, arbitrary CPI liveness, or a stateful transition at every portfolio size. [Parser scope](../proofs/README.md) · [Earlier ranking proof and bounds](../phase4/verification.md) [Proof results](results/kani.txt)
- **Signed in-process differential.** A single RPC snapshot after a real two-maker opening supplies both interpreters with identical funded accounts and risk memberships. The fixture varies the market index over −7, 0 and +11 internal units and sets normal or restricted policy. An existing long of two sells one, two or three lots. It runs release explicit and the research binding menu at the same notional for each of 18 cases. All writable instruction accounts match byte for byte. The three restricted reversals refuse and roll back in each interpreter. Successful cases explicitly check signed funding accrual and new checkpoints. The index and policy changes are fixture inputs to this test. Native performance and default creation are separate evidence. [Fork test](../../../tests/rpc-contract/r02-stateful-fork.ts)
- **Native signed state and rollback.** The matched workload checks all prepared tick cells against the current funded accounts after each commit. Independent banks perform the same buys and sells, with the same aggregate fees and position economics. Directed cases also compare original bytes after failed financial transactions. Real producer CPI errors and malformed return data abort the entire transaction. The signer’s network fee is external to venue custody.
- **Finalized event projection.** Replay checks program-frame ownership using the existing indexer parser and release IDL codecs. Failed receipts retain diagnostics and contribute zero committed financial events. The isolated PostgreSQL test inserts finalized projections twice and compares every stored payload. This qualifies decoder and idempotent replay compatibility. Continuous production ingestion of the new policy and source events is an integration gate. [Replay code](../../../tests/rpc-contract/r02-stateful-replay.ts) · [Database check](postgres.py)
- **Controlled SDK workload.** Reference DP and independent signed-domain enumeration use live inputs for the optimum. SDK selection receives preview inputs only. All selected synthetic fills are cross-checked by the Rust financial worker against independent Python participant transitions. The measured latency covers the in-memory discovery call and Rust-worker IPC. It excludes RPC transport, market-data publication and acquiring a consistent snapshot.

No part of this qualification changes the funding reporter, establishes a production upgrade policy or claims sustained TPS.
