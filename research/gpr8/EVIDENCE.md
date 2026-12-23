# GPR8 evidence and reproduction

[Decision and accounting](README.md) · [Verifier](compare.py) · [Signed local harness](../../tests/rpc-contract/gpr8.ts)

Release control `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`, GPR7 parent `e1a84b1f6ebad8469c587ada540698b6a670c5fd`, experiment `74efd4fb4ffe4e8fe20ec85d5c77aafc8c1842e8`. Only the bank assembled under target changes clearing. The schema 7 local-unified build uses research-only extensions inherited from GPR7 and a new 36-byte group witness. All three runs used the same genesis-preloaded image. The two build passes produced identical SHA-256 hashes for clearing, both makers and test oracle. Each linked JSON includes validator and program hashes.

## Signed loopback Agave

Instrumented Agave 4.2.2 c9c6f328, feature set 21b0d33a. Inline V1 messages, local mint and marks. A burst count includes preparation and fills. Lifecycle observations include deliberately refused transactions. On-chain CU comes from transaction metadata. Loaded bytes are simulation estimates.

| Run | Grouped rows | Finalized burst transactions | Labeled transactions | Second shock | CU | Bytes | Keys / writable | Loaded bytes |
|---|---:|---:|---:|---|---:|---:|---:|---:|
| [Scarce](evidence/scarce.json) | 1,500 | 4,498 | 67 | Record and witness | 25,032 | 607 | 14 / 3 | 2,395,271 |
| [Funded](evidence/funded.json) | 500 | 1,500 | 68 | Transfer 751 lots | 213,136 | 1,512 | 34 / 21 | 2,508,493 |
| [Wide funded](evidence/wide.json) | 1,500 | 4,500 | 71 | Transfer 2,251 lots | 213,361 | 1,512 | 34 / 21 | 2,508,493 |

One successful urgent observation per fixture. Receiver creation, insurance funding, advance page preparation, G1 processing and later member work are separate. Three instructions in the funded transfer access no individual group member margin, record or position. They do write the explicit source and receiver.

* Funded runs drew 2,034 + 1,750 + 1,125 and 5,774 + 5,510 + 3,375 atoms respectively. Shorting insurance by one failed at instruction index 2 with 6037 after 178,368 / 178,597 CU. Both receipts, progress accounts and individual closure remained absent. Page, insurance, custody and position snapshots were unchanged. The last atom cost 11,841 CU to top up. An earlier development run used the wrong risk-account privilege and stopped with 2000. The client now matches the parent research context and both runs were repeated from fresh banks.
* Missing the G1 receipt during deferred processing refused with 6034. At mark 96 all grouped accounts were read back. Both receipts then finalized together for 28,144 CU. The 500 / 1,500 delayed transactions combined debtor materialization and G1 short assignment. Their total was 13,301,070 / 39,967,869 CU, medians 26,753 each, p95 27,794 each, p99 28,488 each and maxima 29,182 / 29,529. These totals exclude the separately projected first long. All delayed assignments went to one scheduler worker per funded run. No sustained throughput inference.
* In the scarce bank, omitting one shard refused with 6022. The 3-atom G1 payout during the G2 hold cost 31,406 CU. The later 1,498 projections cost 35,327,198 CU. These assign G1 state and leave G2 pending. The verifier checks all observed errors, cell contents, old rights, signatures, worker counts and financial outcomes against the eager model.

## Host comparisons

[Population matrix](evidence/population.csv) · [Generator](population.py) · [Rust release comparison](cells.rs). Each of 500, 1,500, 5,000 and 10,000 trader rows is assigned to one of three independent market fixtures, with insolvency shares of 1, 10, 25, 50 and 75 percent. The three books have marks 55, 75, 95 and funding indices −1, 0, 1. The middle book liquidates shorts. Integer positions of one to three lots face 8, 16 or 32 funded maker lanes per market. Changing maker count repartitions the opposite side only. It does not independently change debtor coverage. This matrix has no shared wallet or RPC workload.

Without counting duplicate debtor inputs across lane counts, the 60 market books contained 452 nonempty cells and 27,370 distressed accounts. The release Rust planner matched exact insurance, receiver lots and final write-offs and refused one atom or one lot short on each cell. Each retained member was processed once, then a duplicate was refused. The independent calculation below packs whole cells in shard order. It assumes available authority, no prior hold and room for the transfers. It gives a conditional capacity estimate, without claiming an optimal packing or atomic transaction fit.

| Draw capacity | Receiver capacity | Accounts covered | Lots still distressed | Gap still open |
|---:|---:|---:|---:|---:|
| Either zero | | 0 | 54,729 | 546,811 |
| 50% | 50% | 11,886 | 30,956 | 309,815 |
| 50% | 100% | 12,461 | 29,804 | 298,699 |
| 100% | 50% | 12,093 | 30,537 | 305,503 |
| 100% | 100% | 27,370 | 0 | 0 |

[Overlapping generations](history.py) · [Results](evidence/histories.json). Fifteen exact paths cover one through five cuts, gross draw caps 0, 60 or 240 in a single epoch and a funded receiver. Each shock drops price by 32 with four new longs and a 48-atom gap. With the 60 cap, the five draws are 48, 12, 0, 0, 0. A lazy per-lot history with owner cursors matches eager awards and locks over 885 audits, including partial closes, additions, cold holders, replayed assignment, earlier flat payment and copying persistent state before resuming. It assumes equal per-lot gains within each cut and trades exactly at the prior cutoff, with no additional funding. Copying state tests reconstruction in memory. No signed five-event or real process-crash claim. The signed test exercises one impaired generation and a second hold or insured closure.

[Risk comparison](index.py) · [Rows](evidence/index.csv). For a clean winner with attributable new face G and haircut fraction h, the new key is K + hG/q. Signed q matters. Extrema of both terms give a conservative interval. Same-destination bounds allow merging counts, Q, W and cash. In 34 matched repeated and dispersed price books, 60,400 winning row observations produced 120 moved keys. Ordered subtrees visited 328 nodes and inspected 24 individual rows. Stopping at blocks of 16 visited 224 nodes and inspected 280 rows. One envelope per source cell inspected 1,312 rows. A lazy envelope needed 120,800 individual comparisons across five directed thresholds per cell. These thresholds deliberately intersect disputed intervals. The 512-row alternating tie case required all 512 individual reads with each method. Node visits exclude sorting and construction. The ancestor counters model one balanced descent per source group.

[Mutable block comparison](writers.py) tested five block sizes and 1,024 point edits each, including 128 edits undone before review. Every old version refused and every refreshed result matched full reindexing. Blocks of 16 read 18,432 members to refresh over 1,152 edits and 524,288 rows for ambiguous queries on this boundary-heavy book. The one-row version needed 512 summaries. None of these host counts establishes SVM write cost, safe migration of a live directory or a general bound on recovery work.

## Checks

Node 24.22.0, pnpm 10.23.0, Rust 1.97.1, Python 3.15.3, Kani 0.68.0 with CBMC 6.11.0. Run from this branch with [local tools](../../docs/operations/local-development.md) and the instrumented validator from the [prior setup](../gpr7/EVIDENCE.md).

```sh
source ops/env.sh
export CARGO_NET_OFFLINE=true CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0
pnpm test:financial
CARGO_TARGET_DIR="$PWD/target/controls" cargo test --locked -p rivalt-v03-core --features unified
bash research/gpr8/check.sh
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext --moduleResolution bundler --types node tests/rpc-contract/gpr{3,7,8}.ts
mkdir -p target/verified8
cp research/gpr8/proofs.rs target/verified8/
export PATH="$PWD/.tools/kani/bin:$PATH"
(cd target/verified8 && kani proofs.rs)
bash research/gpr8/build.sh
# Set RIVALT_AGAVE_VALIDATOR to the local instrumented solana-test-validator.
bash research/gpr8/native.sh scarce 1500 a8 27380
bash research/gpr8/native.sh funded 500 c8 27620
bash research/gpr8/native.sh funded 1500 d8 27740
python3 -B research/gpr3/summarize.py .local/a8 >target/scarce.json
python3 -B research/gpr3/summarize.py .local/c8 >target/funded.json
python3 -B research/gpr3/summarize.py .local/d8 >target/wide.json
```

Use fresh run names. The summaries retain signature samples and digests. Slots, signatures, worker events and timings vary. Compare outcomes via [compare.py](compare.py), which checks the committed evidence. Regenerate the host files with `python3 -B research/gpr8/population.py`, `python3 -B research/gpr8/index.py` and `python3 -B research/gpr8/compare.py --write`.

The 68 financial reference tests, 74 unified Rust tests, parent controls, strict TypeScript check and signed comparisons passed. [Four Kani harnesses](proofs.rs) passed with seven reachable covers. The slowest checked signed mark 55 and two 16-bit lot counts with 32-bit half-atom aggregate coefficients in the specified band. Other harnesses cover the single-lot debit, interval containment with loss in sixteenths and reserve arithmetic. An earlier variable-mark nonlinear proof was stopped after more than an hour without a result. No general proof of arbitrary prices, population completeness, live concurrent recovery or keeper authority is claimed.
