# Evidence index and reproducibility

The comparison baseline is `1c42cc8b1b5fc36efa8884b391a8dab21bd8779b`. The earlier source handoff used `a668ef5805b64a94f58233d11e1d2d04a8502ef1`. The research stack retained an independent release control and compared cited sources at both revisions. All reported signed R02 transactions use v1 with inline accounts. SBF v0 in a compiler command refers to the ELF instruction set. [Source correspondence](../results/source-pins.json) · [Transport contract](../../../docs/verification/transaction-v1.md)

## Find or reproduce a finding

| Evidence and source revision | Inputs, measured output and interpretation |
|---|---|
| R01 host solver, archived in `5e74b678` | [Solver](../fixtures/r01_solver_experiment.py), [curve reference](../fixtures/maker_curve_reference.py), [results](../results/r01.json). Capacity-aware search and specialized hybrid matched the 672 feasible flat cases. The 2,400-case random workload included 211 feasible orders. The broader hybrid added 1,200 cases with 277 feasible. The rounding case at 99,999 lots had no route. At 100,000 the solver admitted 60,000/40,000. These bounded host experiments motivate pruning and the differential oracle. They omit release states and measure no SVM work. |
| R02.0 release controls, final archive `1cbe7c4c` | [Per-order L17 trace](../raw/release-l17.jsonl.gz), [independent replay](../scripts/read_sweep.py), [signed Surfpool control](../results/control.json), [commands and context](../README.md). On the matched profile release JIT with a live reprice took 317,956 CU for a two-lot fill, and the delegated reprice alone took 2,455. Historical packet formats and earlier banks use other conditions. |
| R02.1 live ABI, measured sources `5e74b678`, `39a341a3`, `6927ac25` | [Quote distributions](../results/quotes.json), [fresh native repeat](../results/native-repeat.json), [RPC and LiteSVM observations](../raw), [owner/updater fixture](../results/independent-firm.json), [loader lifecycle](../results/upgrade.json), [ELFs](../results/probe-elf.json), [parser proof](../proofs/README.md). Eight-point native quote costs fell 26.13% on the canonical producer and 60.07% on the contextual producer under batching. Each width/mode/producer cell had 30 observations after warmup. Results concern one maker and zero executed legs. |
| R02.2 binding surfaces, checkpoint `ee23603d`, ramp `e4cfe421`, steps `ad209c8b`, cap edge `97571109` | [Quote/update results](../phase2/results/runtime.json), [representation limits](../phase2/results/expressiveness.json), [inventory edge](../phase2/results/cap-edge.json), [six runtime/book archives](../phase2/raw), [binaries](../phase2/results/elf.json), [commands](../phase2/README.md). The 64-lot ramp and four-level step book allow atom-exact comparison across representations. These were quote/update transactions and synthetic inventory. |
| R02.3 admission, checkpoint `5967c5ac`, timed source `a53762bd` | [Classifications and CU](../phase3/results/checkpoint.json), [survey and L17 raw](../phase3/raw), [independent oracle](../phase3/oracle.py), [proof and bank recipes](../phase3/verification.md). 530 accepts, 9,471 margin, 1,968 bounds and 31 debt refusals. Reference poststates include 341 cross routes and 196 reversals among acceptances. Major CU savings on repeated checks were measured on read-only planning. |
| R02.4 search and widening, checkpoint `368a6b4d`, primary probe `b81e0dff` | [Host policy results](../phase4/results/host.csv), [nested shortlist and leg effects](../phase4/results/nested.json), [multi-leg independent comparison](../phase4/results/independent.json), [signed menus](../phase4/results/native-menus.json), [page analysis](../phase4/results/pages.json), [density](../phase4/results/density-menus.json), [native planning costs and frontier](../phase4/results/benchmark.json), [separate refinement and per-bank pins](../phase4/verification.md). Exact enumeration agreed on 1,200 generated books. 4/3 and wider native research rows end at a plan. |
| R02.5 stateful, checkpoint `3493a499`, final program source `14446c1f`, supplemental fixtures `5beccd0a` | [Release control bank](../phase5/results/control-final.json.gz), [research bank](../phase5/results/research-final.json.gz), [partial nominee overlap](../phase5/results/overlap.json.gz), [exits after producer failure](../phase5/results/exits.json.gz), [distribution and accounts](../phase5/measurements.md), [per-order SDK observations](../phase5/results/discovery.jsonl.gz). Full native financial writes versus release, with real funded parties, synthetic books and short local bursts. Genuinely different market windows and professional behavior remain unmeasured. |
| R02.5 independent and formal evidence | [Signed fork inputs](../phase5/results/fork-input.json.gz), [18 paired outcomes](../phase5/results/fork-results.json.gz), [Kani harness results](../phase5/results/kani.txt), [financial differential](../phase5/results/financial-reference.json), [PostgreSQL replay](../phase5/results/postgres.json), [build and runtime details](../phase5/verification.md). Kani covered the stated pure financial helpers. LiteSVM established same-input byte parity including three rejected restricted reversals. PostgreSQL projected 286 event records twice and excluded 11 reverted diagnostics. None is a throughput test. |

**Evidence boundaries.** Native Agave provides actual transaction charges, signatures, state and scheduling observations. R02.5 loaded bytes are from a signed simulation on that bank. Surfpool gives RPC/WS integration evidence and LiteSVM provides in-process SBF evidence. R02.5 economic inputs were synthetic. The same seed controls side, portfolio width and some maker families. Quantiles of 4, 6 or 12 fills describe small samples. Historical targets are a 400k **median complete fill**, 99% feasible completion and 5 bps p95 regret. Planning-only CU cannot satisfy a complete-fill target, and a signed-domain comparison omits market-wide candidate loss. No study here establishes networked discovery latency, sustained TPS or live maker profitability.

## R02.6 verification on the approved parent

From the repository root with Python 3.11 or later, run the following. The first command checks 145 frozen evidence files against the [checksum manifest](evidence.sha256). The last two R02.5 scripts regenerate tracked summaries. The final diff verifies that they match the committed versions.

~~~sh
shasum -a 256 -c research/r02/phase6/evidence.sha256
python3 -B research/r02/phase2/report.py --verify-archives
python3 -B research/r02/phase3/report.py
python3 -B research/r02/phase4/report.py
python3 -B research/r02/phase5/evidence.py
python3 -B research/r02/phase5/tables.py
git diff --exit-code -- research/r02/phase5/results research/r02/phase5/measurements.md
python3 -B research/r02/phase6/verify.py
~~~

The R02.2 verifier passed eight archive groups. R02.3 reproduced 12,000 proposals, 768 L17 orders and 532 signed transactions per runtime. R02.4 reproduced its published frontiers and signed-bank/host comparisons. The R02.5 summary and tables regenerated without differences. The [targeted archive check](verify.py) verified full quantities by maker and direction in the 16 matched transitions and checked the research bank’s 42 menu fills, 20 strict/explicit fills, 12 refusals and two quote updates. All 42 menu receipts contained a companion event whose gross and lots matched the route. The failed two-instruction transaction recorded its error at instruction **1** (zero-based) with provisional logs from a successful first instruction. The archived projection omits source publication addresses. A final integration needs the signed instruction and raw event decoder tests specified in G10.

## Targeted clean SBF rebuild

The approved R02.5 input hashes and ELF hashes describe different steps of the build. R02.6 verified every entry of [the overlay manifest](../phase5/overlay.sha256) in a separate source copy with a fresh target. Host `cargo metadata --locked --offline --format-version 1` failed on the as-prepared lockfile. The pinned SBF launcher then rebuilt the **identical** research ELF in that copy and normalized the lockfile. A second host locked metadata check passed. The lockfile change adds clearing’s existing `solana-msg` dependency edge and canonicalizes the position and formatting of `r02-admission`. Integration must check in the resolved lockfile and run both locked checks. The R02.5 archives remain tied to the originally measured ELF.

| Measured artifact | SHA-256 |
|---|---|
| Generated lockfile before SBF launcher | `1242dd30fbcc5d187623b508444d4f66c06f699059a644ca830953cdcb17d86a` |
| Lockfile after launcher | `f995a6c7f7f2b5178886c1424071e016c3c2244c8bab85d4fd4d236fe3c9cc12` |
| Rebuilt research clearing ELF | `5df97715e471cf768be15d19c53847276cee945559167aeee8d8311b11571ea1` |
| Measured release clearing ELF | `41232215aca8213eeef8079d5d04d65ac57540411084dafd790b34c25732db3d` |
| Instrumented Agave 4.2.2, source `c9c6f328`, feature set `21b0d33a` | `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e` |

Use the repository-pinned environment, Anchor 2.0.0-rc.2, cargo-build-sbf 4.1.0 and platform tools v1.52. The following uses a fresh directory for each rebuild. No validator, loader deployment or new economic sweep is needed.

~~~sh
source ops/env.sh
python3 -B research/r02/phase5/prepare.py
mkdir -p .local/r026
rebuild_dir=$(mktemp -d "$PWD/.local/r026/check.XXXXXX")
cp -R .local/r025/source "$rebuild_dir/source"
root_dir="$PWD"
cd "$rebuild_dir/source"
shasum -a 256 -c "$root_dir/research/r02/phase5/overlay.sha256"
# Verify the expected as-prepared metadata failure before running the SBF launcher.
metadata_rc=0
cargo metadata --locked --offline --format-version 1 >/dev/null || metadata_rc=$?
test "$metadata_rc" -eq 101
CARGO_TARGET_DIR="$rebuild_dir/target" cargo build-sbf \
  --manifest-path programs/clearing/Cargo.toml --tools-version v1.52 --arch v0 \
  --features local-durable-intents --sbf-out-dir "$rebuild_dir/elf" -- --locked --offline
shasum -a 256 Cargo.lock "$rebuild_dir/elf/rivalt_v03_clearing.so"
cargo metadata --locked --offline --format-version 1 >/dev/null
~~~

The fresh rebuild verifies compiler reproducibility on this toolchain. The intended default-bank fresh-deployment gate is still open. Native failure and upgrade evidence, including the v3 ELF verifier diagnostic, remains available for that separate decision. [Loader evidence](../proofs/loader-verifier.txt)
