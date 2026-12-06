# Reproduce the R02.3 checkpoint

The archive verifier needs Python’s standard library and the tracked R02.0 L17 trace. Run it from the repository root. It reconstructs the full economic state of each accepted Rust survey case, distinguishes exact refusal classes, independently enumerates every L17 small-domain allocation and verifies the signed-run summaries against the public receipts.

```sh
python3 research/r02/phase3/report.py
```

## Source and environment

| Input | Recorded version |
|---|---|
| v0.3 control | `1c42cc8b1b5fc36efa8884b391a8dab21bd8779b`. Financial planner and clearing source identical between the approved R02.2 and this research branch |
| Approved R02.2 parent | `ee23603d490abe7bcf9cc866733e1129eca47037` |
| Signed probe and harness | `a53762bdc53056c52cf503840563d91021c94691`, `research/r02-financial-admission`. Later changes add tests, independent verification, evidence and harness formatting. |
| Financial profile | `r02-admission 0.1.0` → release `rivalt-v03-core/durable-intents` including fine funding index. Quote probe `finance` → `binding` → `gateway`. Separate `canonical` and `contextual` producers. |
| Research ELF SHA-256 | Gateway `8ea955fce84c2f14b41c9779ff1334ab677667881a8c6cd07b53a7a2f0f42388`, canonical `d522a14e0bd851bc1237267edf6357fcc16e3343c8e39e3e85c438700faa0e35`, contextual `6a53220583429aa617cc3d5d8d9597fe88816db71f8bd40ea010eba5b92ad4b7` |
| Toolchain | macOS arm64, Rust/Cargo 1.97.1, Anchor CLI 2.0.0-rc.2, Solana CLI 4.1.2, cargo-build-sbf 4.1.0 with platform-tools v1.52, Node 24.22.0, pnpm 10.23.0, LiteSVM 1.6.1, Surfpool 1.7.0, native Agave 4.2.2 (`c9c6f328`), Kani 0.68.0 / CBMC 6.11.0. |
| Transaction domain | Signed v1 on fresh local banks. SBF build option `--arch v0` selects the ELF instruction set. |
| Timed mode | Default bank features, two signatures, 1,400,000 requested CU, four lots, two registered makers, four requested points each. Randomized order within each group, sequential submission. |

## Host tests and formal bounds

```sh
source ops/env.sh
mkdir -p .local/r023
# Use a new output file for each survey. The property harness appends one line per case.
R023_PARITY_LOG="$PWD/.local/r023/survey.tsv" cargo test --locked --offline --manifest-path research/r02/phase3/Cargo.toml
cargo run --quiet --locked --offline --manifest-path research/r02/phase3/Cargo.toml --bin l17 > .local/r023/l17.tsv
PATH="$PWD/.tools/kani/bin:$PATH" cargo kani --lib --manifest-path research/r02/phase3/Cargo.toml
cargo fmt --manifest-path research/r02/phase3/Cargo.toml --check
cargo fmt --manifest-path research/r02/probe/Cargo.toml --check
pnpm typecheck
pnpm test:financial
pnpm test:makers
pnpm test
pnpm generate:check
git diff --exit-code ee23603d -- programs crates packages apps docs ops
```

Seven Rust tests passed, including 12,000 proposals with proptest seed `0x2026120623`. Release controls passed 68 reference tests, 13,540 Rust comparisons across 24 seeds and 2,880 actions, 3,172 maker vectors in each of Rust and the SDK, and 44 client tests. Type checking and generated-file checks passed. IDL name-disambiguation warnings came from the existing generator. No production code, SDK, account layout, release signature domain or release feature configuration changed.

| Kani harness | Verified domain |
|---|---|
| `exposure_interval_is_necessary_and_sufficient` | All validated signed pre-exposures within ±100 million lots, arbitrary u64 cap, order total up to 200 million and u32 candidate size. Checks interval equivalence, including a positive lower bound, restricted flat close and ordinary reversal. |
| `complement_interval_covers_every_exact_split` | Two arbitrary positive intervals with u32 endpoints, u32 total and split. Checks that exact complementary sizes appear iff both bounds admit them. Covers both endpoints and disjoint intervals. |
| `cached_cross_health_matches_full_rounded_transition` | Two rows, both trade directions, partial close/flat/reversal, fractional cash, mixed sign of a flat claim, nonzero index/checkpoint and rounding. Compares exact target claim and every health field against a full portfolio rewalk. |
| `restricted_and_ordinary_plans_match_authority` | Compares the complete returned trader state or exact refusal with `plan_route` for both directions, 1- and 3-lot fills against 2 prior opposing lots, two gross values, cash 1 or 40, half an atom of backed cash, a nonzero index, an additional reservation and optional restriction. Covers an admitted restricted reduction, a below-IM refusal and an admitted ordinary reversal. |

The first three harnesses passed all nine reachability covers, with zero failed checks across 81, 275 and 745 properties respectively. The fourth passed all three reachability covers and all assertions. [Kani output summaries](results/kani.txt)

The two exposure-domain proofs cover all protocol lot sizes. Cross-health proof and differential samples qualify their stated fixtures. Arithmetic parity for every combination of 16 arbitrary markets is not formally established. Financial envelope and malformed-input checks remain active, and the existing planner is authoritative for the winner.

## Signed runs

Use the qualified R02.1 control producer ELFs under `.local/r02` (build with `bash research/r02/scripts/build.sh` if needed). Export `RIVALT_AGAVE_VALIDATOR` pointing at the v1-capable Agave 4.2.2 test validator. These commands assume fresh output directories so previous samples cannot be counted twice. Run each command to completion before reusing its port. Replays get new signatures and blockhashes.

```sh
source ops/env.sh
R02_RUN_DIR=.local/r023-meter bash research/r02/phase3/build.sh
mkdir -p .local/r023-final
for role in gateway canonical contextual; do
  ln -s "../r023-meter/$role" ".local/r023-final/$role"
done

export R02_REPS=30
export R02_RUN_DIR=.local/r023-final R02_PHASE=3
node --import tsx tests/rpc-contract/r02-quote.ts litesvm
R02_PORT=27921 bash research/r02/scripts/run-rpc.sh surfpool
R02_PORT=28021 bash research/r02/scripts/run-rpc.sh native-agave

export R02_RUN_DIR=.local/r023-meter R02_PHASE=3-classify
node --import tsx tests/rpc-contract/r02-quote.ts litesvm
R02_PORT=27521 bash research/r02/scripts/run-rpc.sh surfpool
R02_PORT=27621 bash research/r02/scripts/run-rpc.sh native-agave

python3 research/r02/phase3/report.py --capture .local
python3 research/r02/phase3/report.py
```

The primary suite uses 34 groups (one warmup, 30 replications at eight rows and one diagnostic each at 1/4/16), 13 actions per group, plus eight heterogeneous CPI cases. The paired meter uses 31 groups times two actions. Each RPC harness matched original signature and receipt digest against finalized block history, including the three expected registration authority refusals. LiteSVM has in-process execution only. No application indexer or PostgreSQL was involved. The archive verifier checks unique signatures per bank, receipt-set membership, exact quote vectors and economic winners, invocation counts, full-plan counts and the only writable account count on measured actions.

## Public data formats

- `raw/survey.tsv.gz` contains the Rust seed inputs followed by the observed class. Accepted rows contain funded cash, signed lots, basis, checkpoint, realized trading, funding, and all four pre/post health fields per executed participant. Field order and integer reconstruction are in [oracle.py](oracle.py).
- `raw/l17.tsv.gz` contains the 768 per-order Rust outcomes and work counters. The [release trace](../raw/release-l17.jsonl.gz) supplies the independent book inputs and observed release result.
- `raw/{final,meter}-<runtime>-attempts.jsonl.gz` contains one record per signed observation. Returned words 0–7 encode gross for sizes 1–4 from each maker. Subsequent words give first-leg lots, gross, fee, net, feasible count, pruned count, trader checks/hits, maker checks/hits and full plans. The five stages in numerical order are quote only (0), prequoted planning through the winner (1), quotes plus cached planning (2), quotes plus a full plan per candidate (3), and prequoted classification (4). Classification reports zero winner fields by construction.
- Per-runtime setup and RPC finalized files retain public signatures and receipt digests. [checkpoint.json](results/checkpoint.json) records raw SHA-256 digests, distributions and one-shot sensitivity runs. The median averages the two middle samples for even n. The p95 and p99 use nearest rank. Raw transactions and keys are excluded.
