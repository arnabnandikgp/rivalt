# Reproduce the R02.4 checkpoint

From the repository root, the archive check needs only Python 3.11+ and tracked files. It reconstructs per-policy completion and regret, verifies unique v1 transaction signatures and finalized receipt sets, checks the measured stages, counts actual scheduler assignments, and rebuilds both Pareto frontiers. The chart requires Matplotlib only when rerendering.

~~~sh
python3 research/r02/phase4/report.py
python3 research/r02/phase4/control.py
python3 research/r02/phase4/charts.py
~~~

## Pins and evidence boundaries

| Item | Pin or boundary |
|---|---|
| Release and parent | Release commit 1c42cc8b1b5fc36efa8884b391a8dab21bd8779b. R02.3 parent 5967c5acc1c2c74fc8f89d69e018165b105753bb. Research branch research/r02-routing-policy. No release source, deployment, IDL or signing domain changed. |
| Release profile | Schema 6, clearing 0.3.0 with local-durable-intents, core durable-intents and fine index. Production economics and explicit route retained. The measured native clearing ELF SHA-256 is 41232215aca8213eeef8079d5d04d65ac57540411084dafd790b34c25732db3d. The native launcher verifies each genesis program against an RPC dump. |
| Research profile | r02-routing and r02-quote-probe 0.1.0. Probe feature routing includes finance, binding and gateway. The distinct refinement build includes routing. All actions use v1, inline keys and fresh local banks. No maker or clearing financial account is written by either research opcode. |
| Programs | Timed gateway ab7f645344b41b66ca71bc88eb3d19b00a33c8c7278607703c237a52cb43a662. Refinement gateway 4bf49a1b9eceb415b4955d3383e7c1874400f8149c995be8651e14f25faa9651. Canonical producer d522a14e0bd851bc1237267edf6357fcc16e3343c8e39e3e85c438700faa0e35. Contextual producer 6a53220583429aa617cc3d5d8d9597fe88816db71f8bd40ea010eba5b92ad4b7. |
| Sources for the observed runs | b81e0dff primary timed probe and ELFs, 01f6bb46 concurrent waves, a862ac1a producer-refusal native run, 62a09b7e SDK menus, 3a5f4ccc experimental refinement ELF, e1424694 point-quota fixture. Per-bank source revisions are in the report. The failure LiteSVM fixture initially ran against local uncommitted harness edits. The separate native run pins the committed fixture. The reported quota observations come from the final four-profile suite. |
| Environment | macOS arm64, Rust/Cargo 1.97.1, Anchor CLI 2.0.0-rc.2, Solana CLI 4.1.2, cargo-build-sbf 4.1.0 with platform-tools v1.52, Node 24.22.0, pnpm 10.23.0, LiteSVM 1.6.1, Surfpool 1.7.0, instrumented native Agave 4.2.2 c9c6f328 with scheduler trace, Kani 0.68.0 / CBMC 6.11.0. Native validator SHA-256 is 58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e. |
| Interpretation | L17 replays the release workload. Host studies cover arbitrary exact-point strategies with synthetic balances. Signed gateway fixtures use authenticated live quote books and fixed, bounded financial snapshots. Only the separate release control commits positions and custody. Native Agave supplies scheduler evidence. Surfpool supplies RPC/finality evidence. LiteSVM supplies in-process and loaded-byte evidence. No PostgreSQL, external markets or sustained-load test was involved in the gateway measurement. |

## Host and financial qualification

Commands assume the locked dependencies and tools in the repository’s [setup guide](../../../docs/operations/local-development.md). The Rust worker and the SDK helper are subprocesses of the deterministic host harness. Leave the phase4 Cargo target at its default path so the harness can locate the worker. Raw sweeps may be regenerated without running a validator.

~~~sh
source ops/env.sh
CI=true pnpm install --frozen-lockfile
mkdir -p .local/r024
cargo build --release --locked --offline --manifest-path research/r02/phase4/Cargo.toml --bin finance
python3 research/r02/phase4/sweep.py development .local/r024/dev.jsonl.gz
python3 research/r02/phase4/sweep.py heldout .local/r024/heldout.jsonl.gz
python3 research/r02/phase4/sweep.py heldout .local/r024/matched.jsonl.gz --matched
python3 research/r02/phase4/qualify.py
python3 research/r02/phase4/nested.py
python3 research/r02/phase4/pages.py
python3 research/r02/phase4/native_menu.py
python3 research/r02/phase4/native_menu.py --density
python3 research/r02/phase4/control.py
~~~

A clean run of the held-out generator reproduced all 29,664 main observations byte for byte after decompression. The three compressed sweep files contain 3,972 development, 29,664 main held-out and 7,648 matched comparisons. Each records seed, side, quantity, maker universe, portfolio rows, families, nominated IDs, economic witnesses, quoted points, financial evaluations, failure counts and resulting allocation. Seeds 0–15 and 1000–1119 are disjoint. Universe comparisons use seeds 7000–7031. Page witnesses use 8100–8163. The study does not assign empirical probabilities to real-world maker behavior. The signed-market comparators share a snapshot. Mean point counts include budgeted hard exposure pruning before quotation. Cached trader counts are distinct gross values per order; cached maker points are scoped to the authenticated state and side.

The held-out financial state is representable in whole quote atoms for gross and fees, in lots for signed size and in 10^-12 atom units for ledgers. The independent ledger consumes the same primitive input snapshot. It reconstructs trading and funding, exact maintenance and integer-rounded admission, then compares all 14 returned participant fields or the first refusal class. The large host DP uses a trader certificate over every whole gross between the extreme observed unit prices times order quantity. Exhaustive allocation remains available for any uncertified trade. Rust checks maker points against both the lightweight classifier and existing authoritative planner. For three or four makers the reference checks the aggregate trader transition independently of each maker transition. 3,200 directed randomized route inputs and 1,200 optimizer comparisons passed. [Host ledger](workload.py) · [Oracle equations](../phase3/oracle.py) · [Optimizer and financial audit](qualify.py)

~~~sh
CARGO_INCREMENTAL=0 CARGO_PROFILE_TEST_DEBUG=0 cargo test --locked --offline --manifest-path programs/clearing/Cargo.toml --features local-durable-intents --test route_quality -- --nocapture
cargo test --offline --locked --manifest-path research/r02/phase3/Cargo.toml
cargo run -q --offline --locked --manifest-path research/r02/phase3/Cargo.toml --bin l17 > .local/r024/recheck-l17.tsv
gzip -dc research/r02/phase3/raw/l17.tsv.gz | cmp - .local/r024/recheck-l17.tsv
python3 research/r02/phase3/report.py
cargo test --offline --locked --manifest-path research/r02/phase4/Cargo.toml
cargo test --offline --locked --manifest-path research/r02/probe/Cargo.toml
cargo test --offline --locked --manifest-path research/r02/probe/Cargo.toml --features routing
cargo test --offline --locked --manifest-path research/r02/probe/Cargo.toml --features refinement
PATH="$PWD/.tools/kani/bin:$PATH" cargo kani --manifest-path research/r02/phase4/Cargo.toml --harness signed_menu_best_at_a_fee_plateau
pnpm typecheck
pnpm test:financial
pnpm test:makers
pnpm test
pnpm generate:check
~~~

L17 returned 228 fills at width two and 212 at width three. The 768-order exact-admission replay matched the R02.3 archive byte for byte. All seven R02.3 integration tests passed. The phase4 unit test checked a fourth-maker refusal, aggregate fee, exact quantity and participant immutability. All three probe unit tests passed in each tested profile. An older negative test had assumed sparse kind 2 was always invalid. It now checks that kind 2 is valid under the routing feature, rejects invalid sparse publications there and rejects the unsupported kind in the older feature profile. The release checks passed 68 financial tests, 13,540 Rust differential comparisons, 3,172 maker vectors in each language and 44 application tests. Generated interfaces and type checking passed. The new Kani harness covers both sides, an empty set, a sell fee tie and a later economic winner with loop unwind 8. [Proof output summary](results/kani.txt)

## Signed banks

Use fresh run directories to preserve original signatures. Acquire the source/binary versions above for byte-identical program hashes. For a functional rerun at the research branch tip, build or reuse the separate R02.1 producer ELFs documented in the [original verification](../README.md). The numeric SBF architecture switch selects the VM instruction set. Transactions are v1 throughout. Set RIVALT_AGAVE_VALIDATOR to the instrumented Agave binary from the [scheduler setup](../../../ops/v03-native-pages.sh).

~~~sh
source ops/env.sh
export R02_PHASE=4 R02_REPS=30
mkdir -p .local/r024/gateway .local/r024-refine/gateway
for d in r024 r024-refine; do
  for role in canonical contextual; do ln -s "../r02/$role" ".local/$d/$role"; done
done
cargo build-sbf --manifest-path research/r02/probe/Cargo.toml --features routing --tools-version v1.52 --arch v0 --sbf-out-dir .local/r024/gateway -- --locked --offline
cargo build-sbf --manifest-path research/r02/probe/Cargo.toml --features refinement --tools-version v1.52 --arch v0 --sbf-out-dir .local/r024-refine/gateway -- --locked --offline
for d in r024-sdk r024-waves r024-fault r024-density-final; do
  mkdir -p ".local/$d"
  for role in gateway canonical contextual; do ln -s "../r024/$role" ".local/$d/$role"; done
done

# Example ports. Run sequentially; allow native RPC to verify finality before reuse.
bank () {
  export R02_RUN_DIR=".local/$1"
  node --import tsx tests/rpc-contract/r02-quote.ts litesvm
  R02_PORT=30221 bash research/r02/scripts/run-rpc.sh surfpool
  R02_PORT=30321 bash research/r02/scripts/run-rpc.sh native-agave
}
bank r024
R02_SDK_MENUS=1 bank r024-sdk
R02_REFINEMENT=1 bank r024-refine
R02_DENSITY=1 R02_REPS=10 bank r024-density-final
export R02_RUN_DIR=.local/r024-fault
R02_FAILURES=1 node --import tsx tests/rpc-contract/r02-quote.ts litesvm
R02_FAILURES=1 R02_PORT=30321 bash research/r02/scripts/run-rpc.sh native-agave
export R02_RUN_DIR=.local/r024-waves
RIVALT_AGAVE_QUEUE_TRACE="$PWD/$R02_RUN_DIR/scheduler.trace" R02_WAVES=1 R02_PORT=30321 bash research/r02/scripts/run-rpc.sh native-agave
~~~

The primary bank has 687 originals per runtime, including 30 setup actions, three intentionally rejected setup authorities and three negative route cases. Each of seven profiles ran 30 observations plus a warmup on all three stages. Three one-shot row-count probes complete the total. The supplementary SDK bank has 402 originals per runtime across four profiles. The refinement bank has 92 (62 paired observations including warmup, 30 setup). The quota bank has 162 (132 stage observations including warmup, 30 setup). The isolated failure bank has 38 originals. The scheduler bank contains 96 measured actions plus 34 setup. Each RPC suite matched every original signature to a finalized receipt. Costs, public signatures, error labels, account addresses and loaded data where available are in the compressed records. Blockhashes, wall-clock latency and scheduler timings vary on replay.

The end-to-end release control uses a separate fresh native validator and the qualified program set. From the standard local build locations:

~~~sh
RIVALT_V03_NATIVE_ORDERS=1 RIVALT_V03_ELF=.local/v03/orders/rivalt_v03_clearing.so \
RIVALT_MAKER_A_ELF=.local/v03/maker-a/rivalt_v03_maker.so RIVALT_MAKER_B_ELF=.local/v03/maker-b/rivalt_v03_maker.so \
RIVALT_V03_ORACLE_ELF=.local/v03/oracle/rivalt_v03_test_oracle.so \
RIVALT_RUN_DIR=.local/r024/release-native RIVALT_RPC_PORT=30421 bash ops/v03-native-pages.sh
python3 research/r02/phase4/report.py --capture .local --write
python3 research/r02/phase4/report.py
~~~

Archive capture exports public measured records and verifies the release transaction signatures against their v1 RPC metadata. The benchmark JSON contains SHA-256 digests for the raw archives. Arithmetic and selection checks can be repeated independently of RPC availability. Per-profile medians use the mean of the two middle observations when appropriate. Percentiles use nearest rank. Relative regret measures the adverse change in all-in atoms against the named feasible benchmark. A refusal is counted in completion and joint coverage, and has no price percentile. The host and timed frontiers explicitly preserve ties and use common cohorts. [Archive verifier](report.py)
