# GPR9 verification record

[Decision and financial argument](README.md) · [Comparison script](compare.py) · [Independent results](evidence/reference.json)

## Scope

Release control `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`, [GPR8](../gpr8/EVIDENCE.md) parent `7e298731bc4d67ca4ab22a0e2e59882f2650d581`, experiment `f9efd02740856a68f76b98747c6cc230b837f218`. Scripts assemble only in `target/gpr-bank`. The local schema-7 profile inherits the GPR8 experimental layouts and appends 89 bytes to the case before the prior tail. The tighter variant additionally appends 64 bytes to each risk page. All require new disposable state. No release contract or generated application interfaces changed.

Signed local V1 transactions used an instrumented Agave 4.2.2 test validator (source c9c6f328), genesis-preloaded clearing, maker and oracle programs, `local-unified`, local marks and local freshness. Each JSON links the actual validator and program hashes to the batch distributions, signature samples, signature digests, ordered lifecycle transactions, errors and decoded report. Each program set rebuilt with identical hashes. These are local qualification observations. No third-party loader, public network, production throughput, validator outage or multi-keeper availability claim follows.

## Six independent banks

| Bank | Grouped positions | Batch transactions | Lifecycle transactions | Expected refusals within lifecycle | Result |
|---|---:|---:|---:|---:|---|
| [Exhausted cap](evidence/blocked.json) | 1,500 | 3,000 | 70 | 10 | Pending with funded receiver and 14,667 insurance atoms |
| [Smaller fully funded](evidence/funded.json) | 500 | 1,500 | 83 | 17 | Reopened after transferring 751 lots |
| [Fully funded](evidence/wide.json) | 1,500 | 4,500 | 90 | 18 | Reopened after transferring 2,251 lots |
| [Installments](evidence/live.json) | 1,500 | 4,500 | 102 | 22 | Repriced second group, reopened, resumed trading |
| [Rebound](evidence/rebound.json) | 1,500 | 3,000 | 80 | 18 | Inconclusive at 78, reopened at 96 |
| [Tighter rebound](evidence/tight.json) | 1,500 | 3,000 | 77 | 17 | Reopened at 78, identical financial balances |

The 19,500 finalized batch transactions include initial provisioning, positions and any later member updates. The 502 separate lifecycle transactions include 102 deliberately refused instructions or bundles. None of these counts represents simultaneous users or completed liquidations. The 1,500-position book has 1,126 distressed sources.

### Measured complete transactions

One observation per operation per indicated bank. CU come from transaction metadata. Bytes and account counts are from the actual messages. Loaded bytes come from simulations. The final review inherits writable funding accounts from the shared receipt context even when only the risk entry needs a financial update. That choice adds contention.

| Operation | CU | Bytes | Keys / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| Record G2, transfer variant | 25,094 | 607 | 14 / 3 | 2,436,159 |
| First step, cap exhausted, refused | 41,719 | 1,137 | 28 / 15 | 2,547,550 |
| All three, 500-position bank | 219,745 | 1,547 | 35 / 22 | 2,549,953 |
| All three, 1,500-position bank | 219,970 | 1,547 | 35 / 22 | 2,549,953 |
| Installment 1 | 57,275 | 1,137 | 28 / 15 | 2,547,550 |
| Installment 2 | 69,497 | 1,104 | 27 / 14 | 2,543,093 |
| Installment 3 | 93,194 | 1,126 | 29 / 17 | 2,545,013 |
| Reconcile after transfers | 52,300 | 1,142 | 30 / 8 | 2,556,844 |
| Ordinary fill before catch-up | 158,699 | 1,152 | 24 / 10 | 2,528,907 |
| Finalize both receipts | 28,144 | 754 | 18 / 9 | 2,535,834 |
| Reconcile open book, broad | 59,663 | 1,175 | 31 / 8 | 2,560,306 |
| Reconcile open book, tighter | 59,985 | 1,175 | 31 / 8 | 2,564,354 |

The three separate steps total 219,966 CU. They had a different intervening mark and additional funding operations. Preparation, refreshes, recapitalization, failed attempts, reconciliation and deferred settlement are separate work. Post-transfer updates used 13,324,030 CU for 500 and 40,036,473 for 1,500, median 26,793 each. Grouped takeover transactions contained zero individual group-member margin, position or execution-record accounts. The individual transfer did access the original committed receiver.

| Opening fill sample | Median CU | p95 | p99 | Max | Median keys / writes |
|---|---:|---:|---:|---:|---:|
| Broad, 1,125 longs | 158,712 | 159,738 | 160,420 | 161,443 | 23 / 10 |
| Tighter, 1,125 longs | 159,621 | 160,646 | 161,328 | 162,435 | 23 / 10 |
| Broad, 375 shorts | 160,436 | 161,462 | 162,482 | 162,823 | 22 / 9 |
| Tighter, 375 shorts | 160,492 | 161,518 | 162,536 | 162,879 | 22 / 9 |

### Refusal and rollback evidence

* One insurance atom short in the full 1,500-position bundle failed at instruction index 2 after 183,351 CU. The snapshots, both receipt pairs and R closure proved rollback. The 500-position equivalent took 183,122 CU.
* In the installment case the first shortfall refused the first transfer. A stale receiver sequence refused continuation. After each of the first two commitments the reopening attempt still failed. A stale review appended to the last step rolled the step back. The confirmed case cursor then identified the same remaining task.
* A mark of 40 after the last transfer put the replacement receiver 11,255 atoms underwater in the constant-price case and 11,806 underwater in the repriced case. Current review refused. At 96 missing counter, peer market input or page still refused. A double review failed at index 1 and rolled back the policy update. One valid review advanced policy 4 to 5 and replay failed. Earlier funded claims and the independent BTC operation were checked in each bank.
* The rebound variants require the original R account. On the tighter book the stored bytes were 193 and 43. The independent ledger computed the same buckets. Reopening changed none of the compared ledger, vault, receiver, record, risk page, journal, insurance, settlement, case or cross wallet bytes.

## Host results and proof limits

[Independent ledger](live.py) replays the [P01 leg arithmetic](../../tests/reference/ledger.py) with the [GPR7 book](../gpr7/book.py). It reconstructs actual group ownership, signed claims, custody, draw caps and exposure, checks the three conservation laws, and tracks a separate deferred receipt journal. The books use integral atom losses. It does not model every instruction of the bank.

* The adverse path applies 55 and 54 to the two groups. R needs 4,500 with only 2,824 of allowance left. More cash alone cannot complete the task. A modeled finalized epoch resets the allowance. Raising the index one unit increases R's cost to 5,625. This epoch change was exercised only on the host.
* [Activity](activity.py) compares signed-coefficient summaries with full recomputation after marks, funding changes, deposits, funding checkpoints, paired risk reductions and eight cache evictions per book. The 1,500 case had 257 checks, 167 changed-block invalidations, 7 reductions, 53 checks with newly distressed sources, 18,898 rebuilt rows and 41,056 boundary reads versus 387,042 full reads. Counts exclude summary traversal and the independent oracle. The smaller book ran 259 checks and 9 reductions. The BTC context stays solvent. An independent outstanding cross hold still prevents release.
* The scheduling model allows one block per turn over 48 blocks and changes the market input for 192 turns. Fixed-snapshot restart first completes on turn 239. Market-independent coefficients finish on turn 48 with only mark changes. Repeatedly revisiting the lowest dirty block also takes 239 with a single hot block. Rotating service completes on turn 49. Refreshing that hot block on every write completes on turn 47 at 192 writer updates. Rotating edits across the set instead gave 193 and 31 for lazy and eager maintenance. These are logical turns until a complete review is available, with no guarantee of a favorable solvency decision.
* Across 4,096 bounded edge updates including 77 clears, the stored ceiling always covered the live maximum. On 283 observations it exceeded the current maximum by more than one bucket plus one subatom. Departures can matter. A refresh or exact fallback still needs a complete current witness.
* [Five Kani harnesses](proofs.rs) passed with 10 reachable covers. They check additive census under disjointness, gross-cap draw composition, cursor progress, opposite-side solvency on two unit lots each, and the two-size long edge at half-atom coefficients. They do not prove completeness of all writers, general market liveness, arbitrary account layouts or production SVM behavior.

The parent GPR checks, six-bank comparison, strict TypeScript check, 68 financial reference tests and 74 unified Rust tests passed. The reference differential compared 13,540 outputs across 2,880 actions from 24 seeds, including 347 explicit refusals. These regressions cover existing finance separately from the new signed experiments.

## Reproduction

Node 24.22.0, pnpm 10.23.0, Rust 1.97.1, SBF tools v1.52, Python 3.15.3, Kani 0.68.0, CBMC 6.11.0. Start with [local tools](../../docs/operations/local-development.md). Use a dedicated checkout and empty run directories. All transactions use the V1 profile.

```sh
source ops/env.sh
export CARGO_NET_OFFLINE=true CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0
pnpm test:financial
CARGO_TARGET_DIR="$PWD/target/controls" cargo test --locked -p rivalt-v03-core --features unified
bash research/gpr9/check.sh
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext --moduleResolution bundler --types node tests/rpc-contract/gpr{3,7,8,9}.ts
mkdir -p target/lemmas9
cp research/gpr9/proofs.rs target/lemmas9/
export PATH="$PWD/.tools/kani/bin:$PATH"
(cd target/lemmas9 && kani proofs.rs)
bash research/gpr9/build.sh
bash research/gpr9/build.sh rebound
bash research/gpr9/build.sh tight
# Set RIVALT_AGAVE_VALIDATOR to the instrumented local test validator.
bash research/gpr9/native.sh blocked 1500 a9 27900
bash research/gpr9/native.sh funded 500 b9 28020
bash research/gpr9/native.sh funded 1500 f9 28500
bash research/gpr9/native.sh live 1500 g9 28620
bash research/gpr9/native.sh rebound 1500 e9 28380
bash research/gpr9/native.sh tight 1500 h9 28740
python3 -B research/gpr3/summarize.py .local/g9 >target/live.json
```

Repeat the last command with the other five run directories. Compare the compact transcripts in [evidence](evidence/) using [compare.py](compare.py). The checker pins binary hashes and compares all refusal labels, instruction indices, error codes, memberships, cash flows and relevant success ordering. To regenerate reference results after reviewing new transcripts use `python3 -B research/gpr9/compare.py --write`. Native signatures, scheduling, timing and slots vary. Preliminary full and installment launches finalized their transactions but the shell returned an error after the launcher was edited during execution. Both were rerun from fresh banks. Only clean exits are included.
