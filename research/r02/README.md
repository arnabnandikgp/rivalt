# R02 programmable liquidity and execution research

Start with the [final R01–R02 decision checkpoint](phase6/README.md) for the recommended maker interfaces, execution guarantees, integration roadmap and open gates. Production integration awaits review.

## R02.0–R02.1 · Independent maker quotes

Can a maker supply its own pricing function while clearing keeps custody and admission authority? This checkpoint compares repeated scalar queries with one batched query over the same quantities. It contains a release control, a separately deployed research gateway, two producer implementations and signed runtime evidence. Start with the [architectural decision and measured results](decision.md), then the [ABI and producer contract](adr/001-quote-only.md).

The subsequent [R02.2 decision checkpoint](phase2/README.md) compares these live quote interfaces with maker-authorized ladders and piecewise-affine curves on the same inputs.

The [R02.3 financial admission checkpoint](phase3/README.md) compares cached financial checks against the release planner for all four quote interfaces, with independently replayable Rust, mathematical and signed runtime evidence.

The [R02.4 routing checkpoint](phase4/README.md) measures nomination width, leg count and quote budgets against exact economic optima, follows promising policies onto native Agave, and identifies which limits have full-fill evidence.

The [R02.5 stateful execution checkpoint](phase5/README.md) compares funded release and research fills, SDK discovery across 4–64 makers, signed rollback, destination pages and native scheduler locks.

## What was measured

| Experiment | Evidence |
|---|---|
| Release routing under the actual clearing work budget | [768 traced books and allocations](raw/release-l17.jsonl.gz), [host R01 output](results/r01.json), [trace / mathematical oracle](scripts/read_sweep.py) |
| Signed release execution and price-only update | [Surfpool v1 receipts, account counts, CU and program meter lines](results/control.json) |
| Quote-only scalar and batched execution | [Distribution by strategy, width and runtime](results/quotes.json), [ELF manifest](results/probe-elf.json), [per-attempt and failure evidence](raw/) |
| Identity, program upgrades, permissions, malformed replies and rollback | [Fixture](../../tests/rpc-contract/r02-quote.ts), [bounded parser verification](proofs/README.md) |

## Revision and baseline

The handoff pinned `a668ef5805b64a94f58233d11e1d2d04a8502ef1`. The research worktree branched from merged `origin/main` at `1c42cc8b1b5fc36efa8884b391a8dab21bd8779b`. The [source hash comparison](results/source-pins.json) checks each cited file at both Git pins. All 25 entries of the supplied handoff checksum manifest passed. At kickoff the original checkout was on `transport/v1-only` at `61ec6f9c` with a modified `.gitignore` and untracked GoonFi, Phoenix, GPR, maker and R02 research folders. The newly created research worktree was clean. The experiment lives on `research/r02-maker-interface`. Research binaries and measurements pin `5e74b6786f2f8c700d263d4b8e39824112eeb884`. The signed upgrade and default/compatibility loader fixtures are pinned at `39a341a3`. The third-firm control uses separate owner and updater identities at `6927ac25`. All changes relative to the control are under `research/r02` and `tests/rpc-contract/r02-quote.ts`.

The clearing, maker, financial-core and IDL trees matched the handoff commit byte for byte. The intervening main changes included v1 transaction signing, dispatch, RPC fixtures and evidence. All signed measurements here use v1 with inline accounts. The two-maker release controls used 1,801-byte transactions. The preserved historical measurements used other transport or workload conditions. The GPR research branch contributes no logic to this experiment.

The signed control uses the existing **schema-6** `rivalt-v03-clearing 0.3.0` local `local-durable-intents` profile. Its dependency chain includes custody, execution, oracle, fills, fine funding, reporter, settlement, flat insurance, restricted reductions, backstop capital, individual and insured takeover, exact lane cash, cohort pages and collective receipts, emergency ADL, cross sessions and durable intents. The corresponding core feature flags are `fine-index`, `exact-lane-cash`, `collective-pages`, `cross-sessions` and `durable-intents`. Default clearing builds have no financial-write profile enabled. The signed fixture loaded both approved maker variants and the timed oracle. The qualified local ELFs were reused and compared with live dumps. Clearing SHA-256 was `41232215aca8213eeef8079d5d04d65ac57540411084dafd790b34c25732db3d`, matching the handoff. The research crate is outside the release workspace and builds in three separate profiles, `gateway`, `canonical` and `contextual`.

## Release path traced at the pin

| Responsibility | Actual code and consequence |
|---|---|
| Discovery and preparation | `packages/sdk/src/v03-execution.ts::{shortlistV03,buildV03MarketOrder}` shortlists at most three makers, orders the IDs and checks prepared accounts. The trader signs the nominees and limits. Clearing decides who actually fills, subject to at most two legs. Explicit-leg execution retains signed allocations. |
| Registration and repricing | `programs/clearing/src/makers.rs::{enroll,code_digest,open,read_book}` validates one of two approved program addresses and linked ProgramData. `programs/maker/src/lib.rs::{create_book,publish,manage,quote}` manages a structural book and separate price publication. A price update need not write margin. |
| Pricing and selection | `crates/maker-interface/src/{canonical,routing}.rs` supplies the canonical discrete curve and bounded search. `programs/clearing/src/selection.rs::select_chunk` evaluates proposed allocations through the authoritative financial plan. The clearing work limits are 24 intervals, 512 quote evaluations and four full admissions. Priced depth alone does not establish available margin. |
| Confirmation | `programs/clearing/src/execution/nominees.rs::{load,offer,confirm}` binds the registration, lane, position and publication, amortizes program identity across equal producers and prices all nominees locally. Winning legs receive a read-only CPI on book and price. Clearing compares returned program, request, gross, remaining depth, sequence and anchor with its canonical calculation. A custom nonlinear function cannot override that check on release. |
| Financial commit | `programs/clearing/src/execution/mod.rs::apply` validates prepared pages, confirms winners, applies tick membership movements, commits trader and winning makers and accrues one aggregate fee to the fee lane and ledger. `nominees.rs::commit` advances the maker position, risk record, consumed depth and lane sequence. `crates/financial-core` owns position and admission arithmetic. A missing winning destination page or failure later in the transaction rolls the fill back. Declared writable accounts for unused nominees still lock. |
| Funding, maintenance and exits | `packages/sdk/src/v03-funding.ts::{readV03FundingReport,fundingTargetLots}` checks the approved set, public canonical shapes, freshness and two-sided depth. The trusted keeper reports impact. `programs/clearing/src/ticks.rs` and the execution modules handle maintenance and liquidation. None calls a research producer. A trader-dependent quote would require a separately specified neutral funding context before it could enter the funding surface. |

## Reproduce

Run at the repository root. The measurements used macOS 27.2.1 arm64, Rust/Cargo 1.97.1, Anchor CLI 2.0.0-rc.2, Solana CLI 4.1.2, cargo-build-sbf 4.1.0, platform-tools v1.52 explicitly selected, Node 24.22.0, pnpm 10.23.0, LiteSVM 1.6.1, Surfpool 1.7.0, PostgreSQL 18.6, Kani 0.68.0 and native Agave 4.2.2 (`c9c6f328`). `--arch v0` in the SBF build selects a VM instruction set. All transaction encodings here are v1. Existing toolchain setup and release build instructions are in [local development](../../docs/operations/local-development.md).

```sh
source ops/env.sh
CI=true pnpm install --frozen-lockfile
pnpm typecheck
pnpm test
pnpm test:makers
CARGO_INCREMENTAL=0 CARGO_PROFILE_TEST_DEBUG=0 cargo test --locked --offline --manifest-path programs/clearing/Cargo.toml --features local-durable-intents --test route_quality -- --nocapture
CARGO_TARGET_DIR="$PWD/target" bash research/r02/scripts/run-controls.sh
# Supply the qualified local release ELFs via the usual build:programs paths.
RIVALT_RUN_DIR=.local/r02/control RIVALT_RPC_PORT=23121 RIVALT_WS_PORT=23122 RIVALT_PG_PORT=23123 pnpm qualify:local

bash research/r02/scripts/build.sh
cargo test --locked --offline --manifest-path research/r02/probe/Cargo.toml
PATH="$PWD/.tools/kani/bin:$PATH" cargo kani --manifest-path research/r02/probe/Cargo.toml --harness single_point_binding
node --import tsx tests/rpc-contract/r02-quote.ts litesvm
mkdir -p .local/r02/replicated
for profile in gateway canonical contextual; do ln -sfn "../$profile" ".local/r02/replicated/$profile"; done
R02_RUN_DIR=.local/r02/replicated R02_REPS=30 R02_PORT=24121 bash research/r02/scripts/run-rpc.sh surfpool
# Export RIVALT_AGAVE_VALIDATOR pointing to the v1-capable native binary above.
R02_RUN_DIR=.local/r02/replicated R02_REPS=30 R02_PORT=24221 bash research/r02/scripts/run-rpc.sh native-agave
R02_PORT=24721 bash research/r02/scripts/run-upgrade.sh default
R02_PORT=24821 bash research/r02/scripts/run-upgrade.sh compatible
for run in native-repeat firm; do
  mkdir -p ".local/r02/$run"
  for profile in gateway canonical contextual; do ln -sfn "../$profile" ".local/r02/$run/$profile"; done
done
R02_RUN_DIR=.local/r02/native-repeat R02_REPS=30 R02_PORT=24921 bash research/r02/scripts/run-rpc.sh native-agave
R02_RUN_DIR=.local/r02/firm R02_REPS=0 R02_PORT=25021 bash research/r02/scripts/run-rpc.sh surfpool
R02_RUN_DIR=.local/r02/firm R02_REPS=0 R02_PORT=25221 R02_THIRD_OWNS_PROGRAM=1 bash research/r02/scripts/run-rpc.sh native-agave
python3 research/r02/scripts/report.py
```

The trace script builds an expendable copy of the pinned selector, records every admission and compares the independent Python replay against the supplied R01 result. It also writes the verified trace to `.local/r02/sweep.jsonl` for the report exporter. Every startup allocates a fresh loopback bank. Deterministic test identities derive from public fixture labels. Only receipt metrics, public addresses, signatures and hashes are archived. Source changes can be inspected with `git diff 1c42cc8b...research/r02-maker-interface`.

The long native measurement finalized every original signature and wrote the complete statistics before its launcher reported a shell parse error during teardown. The launcher file had been edited while that process was running. The finalized receipts were independently matched to the submitted cases. Both fresh-bank lifecycle runs exited successfully with the revised launcher. The complete native benchmark was then repeated on a fresh default bank at `39a341a3` with the revised launcher. See [the independent repeat](results/native-repeat.json).

For byte-for-byte harness provenance use the source revisions above. Replaying the entire command list at the branch tip includes the later independent-owner assertions and additional setup receipts. Deployment timestamps, blockhashes, signatures and confirmation times vary across new banks.
