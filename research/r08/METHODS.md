# Running the R05–R08 comparisons

[Decision record](../../docs/RESEARCH.md) · [Plan](../r05/PLAN.md) · [R05](../r05/README.md) · [R06](../r06/README.md) · [R07](../r07/README.md) · [R08](README.md)

## Recheck the published results

Run from the repository root in the research checkout. Have [local dependencies](../../docs/operations/local-development.md) and locked Rust crates cached. The source under comparison is [64f0fd00](https://github.com/arnabnandikgp/rivalt/tree/64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a). The initial questions were recorded in [ffe0de1e](https://github.com/arnabnandikgp/rivalt/commit/ffe0de1ed751554f6658fba260011231ac32a777). The post-hoc sweeps, queue alternative and extra native cases are marked separately. All inputs are local synthetic fixtures. No model frequencies are market forecasts.

```sh
source ops/env.sh
export CARGO_NET_OFFLINE=true CARGO_INCREMENTAL=0
export CARGO_PROFILE_TEST_DEBUG=0 CARGO_PROFILE_DEV_DEBUG=0
python3 -B research/r08/verify.py
```

The verifier checks the pinned financial, program and fixture sources, replays the host studies and compares every published field. It checks the archived transaction summaries, their digests, expected refusal indices, ledger equality, program identities and v1 envelopes. It does not start a validator. The R06/R07 Cargo packages are independent workspaces. R08 installs one host test into a temporary archive of the baseline. Its compiler log is ignored in `.local/r08-cargo.log`. To generate both offer traces with per-policy fills, refusal reasons and prices, choose a new output directory.

```sh
python3 -B research/r08/execution.py --trace .local/offers > .local/offers.json
shasum -a 256 .local/offers/*.jsonl
```

Compare the two digests with `trace_sha256` in [execution.json](evidence/execution.json). Each JSONL line corresponds to one preview, including misses. Cost figures are after trading fees, with no network cost. The raw order of depth tuples is anchor, marginal slope, lane limit, live flag. Only the first three are eligible.

## Signed local R05 rerun

Use the [native setup](../../docs/verification/maker-capital.md) with v1.54 platform tools in `RIVALT_PLATFORM_TOOLS`, the instrumented Agave validator in `RIVALT_AGAVE_VALIDATOR` and the three pinned [maker and oracle binaries](../../docs/verification/unified/artifacts.sha256) in `RIVALT_UNIFIED_OUT`. The two clearing binaries are specific to this study. Use fresh names and free loopback ports. Keep each run away from an hourly funding boundary or finalize funding before continuing in a separately qualified fixture. The fixture stops if funding becomes due.

```sh
python3 -B research/r05/prepare.py baseline
python3 -B research/r05/prepare.py candidate --candidate
bash research/r05/build.sh baseline
bash research/r05/build.sh candidate
RIVALT_RPC_PORT=22881 bash research/r05/native.sh baseline base2
RIVALT_RPC_PORT=23081 bash research/r05/native.sh candidate cand2
R05_RESCUE=1 RIVALT_RPC_PORT=23381 bash research/r05/native.sh candidate rescue3
R05_REPEAT=1 RIVALT_RPC_PORT=23581 bash research/r05/native.sh candidate repeat1
python3 -B research/r05/receipts.py \
  .local/r05-baseline/.local/base2 .local/r05-candidate/.local/cand2 \
  .local/r05-candidate/.local/rescue3 .local/r05-candidate/.local/repeat1
```

[Preparation](../r05/prepare.py) uses a fresh `git archive` under `.local`. The candidate adds an incompatible counter to the risk layout and a market-8-only instruction in that disposable tree. Both arms adapt the multi-market bootstrap to exclude 8 from cross and check refusal. The candidate harness supplies the extra writable layout at registration. The release program, SDK and generated IDL remain unchanged.

The measured control reused the clean R04 baseline build. The measured candidate came from `build.sh live` on an identical program tree before the bootstrap adjustment. We compared the program trees and used the same candidate ELF for all its runs. Compare program dumps and validator identity with [native.json](../r05/evidence/native.json). The harness verifies finalized history and wire identity, WS signature outcome, token balances and failure rollback. [Receipt extraction](../r05/receipts.py) separately checks the selected finalized metadata against the sanitized summaries. Times, signatures and compute can vary with the bank and account derivations. Compare the new `fills/r05.json` financial rows and errors separately. Raw wires, private fixture material and full bank logs stay ignored.

Pilot exclusions are material. Two bootstrap trials attempted the generic cross attachment to an isolated-only market. The first rescue crossed an hourly boundary and refused with funding due. The next lacked the prepared tick page for the chosen price and cash. The completed rescue instead used 200 → 250, keeping the 50-atom move. The repeated case extends the original pair fixture. There is no claim of repeatability or tail latency from a handful of runs.

## Separate gates

macOS arm64, Rust 1.97.1, Python 3.15.3, Node 24.22.0, pnpm 10.23.0, Agave 4.2.2 at c9c6f328, SBPFv3 `local-unified`, Kani 0.68.0 / CBMC 6.11.0. With the repository tools on the path, run the following in addition to the verifier.

```sh
pnpm test:financial
pnpm test:makers
pnpm test
export CARGO_TARGET_DIR="$PWD/target/r05-host"
cargo test --locked --offline -p rivalt-v03-core -p rivalt-v03-clearing --features rivalt-v03-clearing/local-unified
(cd .local/r05-candidate && cargo test --locked --offline -p rivalt-v03-core -p rivalt-v03-clearing --features rivalt-v03-clearing/local-unified)
mkdir -p .local/proof
cp research/r05/bounds.rs .local/proof/
(cd .local/proof && kani bounds.rs --output-format terse)
```

- **Reference and Rust** — 68 reference tests, 13,540 Rust comparisons including 347 explicit refusals, 1,024 distributed fee prefixes and 19,200 bundles. 87 Rust tests passed in each program tree. These regression counts exclude the R08 adapter.
- **Clients and maker interface** — 56 client tests. Rust and SDK each matched 3,172 quote vectors, including 1,625 expected refusals.
- **Kani** — two small mathematical harnesses, separately from the program logic. No claim of full program verification.
- **Native** — signed R05 only. Four banks, 60 selected finalized transactions including 19 expected refusals and 39 financial snapshots. The fourth bank repeats the first nine candidate checkpoints before exercising new cases. No new LiteSVM, Surfpool/PostgreSQL integration, sustained Agave scheduling, independent participant trial, live liquidity, external hedge or endurance run. R06–R08 use host comparisons. Prior results are linked where relevant.
