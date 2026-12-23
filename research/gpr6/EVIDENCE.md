# GPR6 evidence and reproduction

[Decision](README.md) · [Accounting](CONTRACT.md) · [GPR5](../gpr5/EVIDENCE.md)

## Controls and attribution

* Release main `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`, tree `208e9415b716011353d260a4f0b32c288fdf2de6`. GPR5 parent `e12ada45d4bd8626c3e977c97ea05715abcecd69`. Experiment source `be3ceb7f1ee66dafdd6d8698cd9d129c3b96ce80`. No changes to the release program, crates, SDK, IDLs or signing domains. [Assembler](assemble.py) creates a disposable copy in the build directory.
* Pinned local-unified schema 7, with research-only layout extensions on the two pilots. Agave 4.2.2 source c9c6f328 client Agave feature set 21b0d33a, instrumented scheduler. Fresh loopback validators with genesis-loaded programs. Local oracle and funding profile. All signed transactions are inline version 1. The compiler's SBF `--arch v0` is independent of transaction version. No lookup tables or network deployment.
* Reused checksum-verified release and GPR5 binaries. Fresh GPR6 build and repeat build matched byte for byte. Each compact file includes the validator hash, four program hashes, samples, confirmed slot counts, signature digests and worker events. [Release](evidence/release.json) clearing hash starts aa6b6ed0, [GPR5](evidence/previous.json) 83f4991c and [both](evidence/lazy.json) [GPR6 runs](evidence/wide.json) a91b5d4e. Fixture keys are deterministic. The smaller runs used identical entries, trader placements, risk cells, available insurance and custody.
* [Driver](../../tests/rpc-contract/gpr3.ts) and [GPR6 paths](../../tests/rpc-contract/gpr6.ts). Lifecycle tests check confirmed and finalized history, raw transaction bytes, RPC/WS agreement and expected errors. Bursts check signed confirmations, finalized statuses, signature uniqueness, compute and scheduler traces. No per-burst WS assertion. The first 1,500-row pilot timed out awaiting a signature notification at final audit. It was excluded. The fresh run audited separately before the final burst and also checked duplicate-projection rollback. The 4,992 run added two refusal checks. The final 1,500 path has the same executed branches. [Replay](verify.py) recomputes accounting independently from fixtures and checks compact observations. Direct per-row verification takes place in the live harness. Compact summaries do not contain all account bytes.
* Signed burst counts were 6,000 release, 3,000 GPR5, 4,499 GPR6 small and 14,975 GPR6 large. An additional 36, 36, 48 and 54 labeled lifecycle observations respectively include refusals. The extra paid liquidity provider in these books is one funded maker. The diversified matrix below is a different experiment.

## GPR6.1 · Which books still need attention?

[Generator](workloads.py) feeds the [unmodified GPR5 host control](../gpr5/control.rs) and the independent [Python leg arithmetic](../../tests/reference/ledger.py). For each population use three independent BTC/ETH/SOL books, distributing the remainder by market ID, and 8/16/32 funded maker lanes per market respectively. Each set covers rebound, insured, exact pair, crash, short squeeze, either funding direction, exhausted draw cap, unavailable receiver and encumbered borrower. [Inputs and results](evidence/workloads.json) reproduce from [fixed seeds](../gpr5/stress.py). The number of makers varies with population, so the comparisons cannot attribute a change to either one independently.

| Total trader rows per scenario | Cases | Study subset | Other final cash debits | Debits still due after an earlier moving sweep |
|---:|---:|---:|---:|---:|
| 1,500 | 30 | 15 | 4,603 | 3,864 |
| 4,992 | 30 | 9 | 9,109 | 7,352 |
| 10,000 | 30 | 9 | 18,536 | 15,203 |

Across 164,920 trader entries and 90 books the release functions matched the independent outputs. Nine recovered on their own, 15 had full insurance and capacity, 17 had a financial full-pair candidate, seven had no receiver or pair, nine had obligations and 33 had residual debt with a free receiver and no applicable full pair. The screen gives precedence to the obligation gate and checks insured capacity before an eligible full pair. These counts describe constructed cases. A financial pair alone does not demonstrate a signed ADL. No receiver or outstanding reservations remain blockers.

## GPR6.2 · Same cutoff, different collection histories

[Release collection oracle](oracle.rs) matched 29,227 distinct whole-atom inputs including one and two steps, pre-existing reservations and the rebound witness. Checked cash, pool, signed basis, funding checkpoint, trading and funding balances, W and the operation journal. The ordinary-source counts below include maker lanes and exclude the distressed borrower. The final step always uses the current mark and funding.

| Schedule across 33 books | Earlier debits | Final debits | Paid twice | Atoms left to collect | Books with changed positive face |
|---|---:|---:|---:|---:|---:|
| Direct cutoff | 0 | 32,248 | 0 | 1,420,578 | 0 |
| Sweep at same mark and index | 32,248 | 0 | 0 | 0 | 0 |
| Sweep at observation mark with final funding | 32,248 | 26,419 | 26,419 | 147,131 | 0 |
| Eight staggered chunks with index initially zero | 26,419 | 27,543 | 21,714 | 153,852 | 7 |
| Four atoms worse, then rebound | 32,248 | 0 | 0 | 0 | 33 |

For a one-lot long from 100 with cash 30, collecting at 80 before a rebound to 100 leaves cash 10 and a gain of 20. Waiting leaves 30 cash and no gain. Both have surplus 25 at 5% maintenance. The first cannot support another withdrawal, the second has 20 of room at 10% IM. Now include an independent 100 face claim against 80 of resources and 20 unbacked. Without the early sweep the old claimant receives 80 in the rational GPR comparison. With it the claimant would receive 100 × 100/120 = 83⅓ and the rebounding trader 16⅔ locked against their open exposure. A collection decision shifts 3⅓ of the original loss. No collection policy change was applied.

[Cross tests](cross.rs) also exercise two longs from 120 with 60 shared cash, both at 70. Current market-ID collection gives BTC/ETH 50/10. Changing only BTC to 100 gives 20/40. Adding three of BTC funding debt gives 23/37. Reserving ten then gives 23/27. Each comparison starts from the original book. A second collection at unchanged inputs pays zero. This uses release host functions. No signed cross recovery is claimed.

## GPR6.3 · Can review finish while the market moves?

[Partition experiment](partitions.py) and [results](evidence/partitions.json) cover the 33 residual books. A separate risk-cell upper bound using the 20.5 width, both directions, all cells and zero funding covers 19,662 ordinary losing traders in 92 cells. Narrowing to width four covered the same rows in 413 cells. Only 4,248 meet the signed side, location and mark subset before the full census and other gates. These are potential counts, never instructions.

A broader host certificate splits by source identity, with 24 rows per group, and tests integral P in 86–92 or 148–154 and F in −2…2. All 1,155 complete price/index points matched eager review of ordinary traders. At the final inputs the aggregate plus explicit borrower and lanes reconciled against the full book. Of 52,444 ordinary rows, 26,292 would have awards below internal precision **in part**. This counts a nonintegral internal-unit result, even if most of its value is representable. The rational comparison leaves actual release of dust out of scope. A separate [full-ledger replay](../gpr3/temporal.py) covered 15 histories with 120 accepted changes and 90 revisited rows, including unrelated withdrawals, reductions, deposits, current funding and an insurance sweep.

The scheduler model uses 499, 1,663 or 3,333 ordinary sources, up to four groups per round, 90 runs and a horizon of three rounds per group. Completed review must match direct evaluation. A missing, stale, exchanged or out-of-band proof cannot contribute. For 3,333 ordinary rows the horizon was 417 rounds over 139 groups. The moving flow changes price and index each round with repeated one-atom deposits in the same hot partitions.

| Review strategy | Quiet | Moving market | Moving + 1 hot | Moving + 4 hot | Moving + 5 hot |
|---|---:|---:|---:|---:|---:|
| Restart everything | 35 | stalled | stalled | stalled | stalled |
| Revisit only changed sources but invalidate all at new mark | 35 | stalled | stalled | stalled | stalled |
| Reuse valid band, fixed order | 35 | 35 | 46 | stalled | stalled |
| Reuse band, least recently modified first | 35 | 35 | 35 | 36 | stalled |
| Reuse band, update covered cash on deposit | 35 | 35 | 35 | 35 | 35 |

These are simulated rounds. With five hot groups the quiet-first rule had one group left at the horizon. The deposit update used 169 synchronous proof edits plus 3,333 initial reads. This establishes progress for that narrow writer class only. Actual SVM account limits, shared write costs, movements between risk pages and ownership of each partition remain open.

## GPR6.4 · Signed native books

Every participant has real funded test accounts. Half the continuing traders buy at 118, half at 122, alternating one and two lots, retaining 41 cash per lot after a one-atom fee. Their keys 77 and 81 share one cell on each of two risk shards. Let n be the sum of their lots. The separately distressed trader A bought n at 120. The maker holds −2n at average 120. The receiver starts flat with 30n cash. The book has no exact full-pair opposite for A. The isolated default is recorded at 90, an ordinary payment is refused, an unrelated BTC order still fills, earned whole insurance is swept, and the final recovery uses 88.

**Release control.** The funded collection at 90 brought 67,500 to ordinary settlement and a second sweep at 88 brought another 4,500. The second collection revisited every source. Cash in the two cells fell from 92,250 to 20,250. Neither sweep cured A's 36,389 deficit. Insured takeover refused with 6037 and the hold remained. **GPR5** lacked evidence about these debtors and refused with 6012. **GPR6** started from the same pre-sweep book, collected at 88 once and matched the release final cell quantities, cash and W. Its cell generation advanced.

| GPR6 amounts in atoms except quantities | Small | Large |
|---|---:|---:|
| Continuing members per shard | 771 + 729 | 2,546 + 2,446 |
| Lots n transferred from A to R | 2,250 | 7,488 |
| A's available cash after entry fee | 35,611 | 118,514 |
| Other members' cash collected | 72,000 | 239,616 |
| Gap before insurance | 36,389 | 121,102 |
| Actual insurance drawn | 389 | 1,294 |
| Uncovered loss | 36,000 | 119,808 |
| Maker claim before loss sharing | 144,000 | 479,232 |
| Reserved and ultimately paid to maker | 108,000 | 359,424 |

The signed maker's 75% recovery is by fixture construction. A new trader B sells 2n at 88, flattening the maker. The exclusive payment lands while the member rows remain unconverted. The mark advances to 96. One member projects first and the others project in reverse order at basis 88. The live harness reads back every individual position and both cells and confirms unchanged post-seal aggregates, ledger, reserve and vault during projection.

| Operation | n observations | CU | Bytes | Keys / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|---:|
| Release refusal, insufficient insurance | 1 | 44,576 | 1,093 | 28 / 16 | 2,389,564 |
| GPR5 refusal, missing coverage | 1 | 67,773 | 1,423 | 38 / 22 | 2,481,298 |
| GPR6 seal, small | 1 | 128,309 | 1,423 | 38 / 22 | 2,485,562 |
| GPR6 seal, large | 1 | 128,798 | 1,423 | 38 / 22 | 2,485,562 |
| Maker close, small and large respectively | 2 | 152,348 / 152,338 | 1,152 | 24 / 10 | 2,459,427 |
| Reserved payment | 2 | 27,625 each | 678 | 14 / 7 | 2,358,499 |
| First projection | 2 | 22,623 each | 566 | 13 / 6 | 2,362,635 |

| Signed burst | Samples | Median CU | p95 | p99 | Max | Total CU | Common writes | Slots |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Release collect at 90 | 1,500 | 49,591 | 50,630 | 51,312 | 52,337 | 73,580,402 | 3 | 3 |
| Release collect at 88 | 1,500 | 49,587 | 50,626 | 51,308 | 52,333 | 73,574,402 | 3 | 4 |
| GPR6 remaining projections, small | 1,499 | 23,311 | 24,336 | 25,018 | 26,041 | 34,910,222 | 2 | 2 |
| GPR6 remaining projections, large | 4,991 | 23,313 | 24,336 | 25,359 | 27,405 | 116,338,915 | 2 | 4 |

Each ordinary collect was 566 bytes with 13 keys, seven writable. Projection retains the same bytes and keys but six writable. The common writes in projection are the payer and the still-mutable custody ledger. Release additionally writes settlement. Projection uses the case read-only. All these bursts were assigned to worker 0 in the scheduler trace. Retries can result in multiple assignments per signature. The replay does not imply sustained throughput or conflict-free projection. The release controls paid actual different debts at two marks. They are not two mandatory passes at a common fixed price.

At entry 118 the 750-transaction small book had median fill CU of 156,142 release, 158,621 GPR5, 158,890 GPR6. At 122 the medians were 156,133, 158,612 and 158,880. Each used 1,056 bytes, 23 keys and ten writable, with four common writes. The difference includes the inherited research machinery. No attempt was made to attribute it to one extra counter.

**Atomicity.** On both successful banks an intentional failure of the instruction after the seal returned 6009 at index one. The snapshots of financial, market, page, receipt, ledger, reserve and token accounts matched the pre-transaction state. Stale trading and duplicate projection returned 6023. A pair of projections also refused at index one and left the individual position, record and cells unchanged. In the large run a missing page returned 6022 and the out-of-range mark 87 returned 6012 with no financial commit. A mark of 87 is a refusal of this sufficient certificate, even if particular members could still pay.

## Reproduce

Run from a clean research checkout with main control objects available locally and [workspace dependencies](../../docs/operations/local-development.md). Toolchain used here was Cargo 1.97.1, SBF tools v1.52, Python 3.15.3, Node 24.22.0 and pnpm 10.23.0. The research worktree linked the main checkout's installed tools and JS dependencies for these checks. The disposable overlay directory is shared by the build scripts. Build serially.

```sh
source ops/env.sh
export CARGO_INCREMENTAL=0 CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0
pnpm test:financial
CARGO_TARGET_DIR="$PWD/target/controls" cargo test --locked -p rivalt-v03-core --features unified
python3 -B research/gpr3/verify.py
python3 -B research/gpr4/verify.py
bash research/gpr6/check.sh
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext --moduleResolution bundler --types node tests/rpc-contract/gpr{3,6}.ts
rustfmt --edition 2021 --check research/gpr6/*.rs
for file in research/gpr6/*.sh; do bash -n "$file"; done
mkdir -p target/lemmas
cp research/gpr6/proofs.rs target/lemmas/
export PATH="$PWD/.tools/kani/bin:$PATH"
(cd target/lemmas && kani proofs.rs)
```

* Release reference suite passed 68 tests, 13,540 Rust comparisons over 2,880 actions, and 19,200 fee bundles. The unified core passed 74 Rust tests. GPR3 and GPR4 replays, inherited GPR5 checks, both new cross/timing tests, strict TypeScript, Prettier, Rust formatting and shell parsing passed. [check.sh](check.sh) recompiles the host oracles, checks the native summaries and regenerates the full host comparisons for exact equality.
* [Three bounded Kani lemmas](proofs.rs) passed, all five covers reached with Kani 0.68.0 and CBMC 6.11.0. An initial combined symbolic multiplication and aggregation run was stopped after several minutes. The final composition proof accepts already priced unsigned 32-bit subtree notionals, unsigned 32-bit cash and signed 32-bit W. It proves additive accounting after pricing. Individual affordability checks 16-bit basis and cash and q = 1 or 2 at every integral mark 88–99. Projection checks later signed funding and price changes over byte-sized inputs. No proof of the entire instruction, concurrent progress or unchecked multiplication is claimed.

For native reproduction point `RIVALT_AGAVE_VALIDATOR` at the [instrumented local validator](../gpr3/EVIDENCE.md). Use unused ports and fresh run directories. Keep signed local data in ignored paths. Stopped test validator ledgers were discarded after summarizing to reclaim space.

```sh
bash research/gpr3/build.sh control
bash research/gpr5/build.sh
bash research/gpr6/build.sh
bash research/gpr6/native.sh release 1500 collect 26110
bash research/gpr6/native.sh previous 1500 winners 26220
bash research/gpr6/native.sh lazy 1500 frozen 26440
bash research/gpr6/native.sh lazy 4992 wide 26550
python3 -B research/gpr3/summarize.py .local/collect >target/release.json
python3 -B research/gpr3/summarize.py .local/winners >target/previous.json
python3 -B research/gpr3/summarize.py .local/frozen >target/lazy.json
python3 -B research/gpr3/summarize.py .local/wide >target/wide.json
python3 -B research/gpr6/workloads.py >target/workloads.json
python3 -B research/gpr6/partitions.py >target/partitions.json
```

In a disposable checkout substitute the four fresh bank summaries under `research/gpr6/evidence` and repeat `bash research/gpr6/check.sh`. New signatures, slots, scheduler attempts and latencies will differ. If hashes change, identify the source or toolchain difference before comparing. The console logs and full bank ledgers are not PR artifacts.
