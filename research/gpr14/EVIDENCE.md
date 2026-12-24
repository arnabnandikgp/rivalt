# GPR14 verification record

Release reference `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`. Unmerged parent [GPR13, PR 363](https://github.com/arnabnandikgp/rivalt/pull/363) at `71f5a30fd2f40232439c6495020c5a7124814dcb`. GPR14 source and final drivers at `919df6fa5f9e1376e1e81920750e26a9dfa08e0a`. Optional modes, extraction and client scheduling evolved during the trials. Every main observation used the same primary program image. The separate integration control has its own image.

## Runtime and artifacts

Disposable loopback Agave 4.2.2, source c9c6f328, central scheduler with queue instrumentation. SBF tools v1.52, arch v0. Host Rust 1.97.1, Python 3.15.3, Node 24.22.0, pnpm 10.23.0, Kani 0.68.0 and CBMC 6.11.0.

| Component | SHA-256 |
|---|---|
| Validator | `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e` |
| GPR13 | `c0493d2c484a5b303b9c1d165ee4d05b6bfe6770ee41fe688c4132994f04b8ce` |
| GPR14 | `6c2b7f9332635d5f977660d611ea15de04624ec4fb4d6e17fe1636c00b4c2146` |
| GPR14 with unified core | `b9d659abe3db08fe67c21ec74e2e69613df2c8ec180e4ff7a64ad9b975932bf0` |

The [native launcher](native.sh) checked each loaded program against its local bytes. The [client](../../tests/rpc-contract/gpr14.ts) signed V1 messages with fresh synthetic identities, checked version, signatures, CU and expected instruction outcomes at confirmation, and required finalization. [Extraction](observe.py) checked signature membership in admission, assignment and worker events. Repeated scheduler events are possible. They do not count as additional commits.

## Accounting for runs

* The [primary set](evidence/native.json) contains 36 trials, 176,000 cumulative row instances, 15,031 finalized transactions including 508 expected refusals, and 75 distinct successful commitments. Each book has a fresh root. Rows count once per trial, irrespective of how often they were revalued.
* The ordinary matrix varies 0, one row, 1%, 5%, 25%, 50% and 100% of each 500, 1,500, 5,000 and 10,000-row fixture. It adds a fully varied 25,000-row book. Seven variants cover activity, a combined cancellation, early application, partial catch-up with prior payment, three cuts, a fifth cut at the history limit and a willing receiver. Zero classes were used in native recovery. “Fully varied” means the generator varied the entire prefix. The resulting books still share paired construction and bounded financial inputs.
* A separate 120-row control added 18 finalized transactions. Four expected refusals tested missing capacity (14011), weak survivor (14012), maker deficit (14014) and recovered market (14010). The [core adapter](evidence/route.json) added 66 transactions on a different build. Neither is included in the primary counts.
* [Parent repeats](evidence/controls.json) are separate. Two early development runs of the prior-credit and three-cut cases finished client execution while the launcher was being edited and reported a shell error at exit. Both were excluded and repeated with the completed launcher. The two large matrix batches used up to three simultaneous independent clients per validator. Timings reflect local competition and execution order.

## Fully varied, quiet cases

| Rows | Transactions | G1 commit CU | G2 commit CU | Both normalizations CU | Whole run CU | Peak transaction CU |
|---:|---:|---:|---:|---:|---:|---:|
| 500 | 79 | 44,659 | 6,322 | 5,038,863 | 10,049,564 | 645,497 |
| 1,500 | 134 | 54,895 | 16,535 | 15,124,865 | 26,156,013 | 652,255 |
| 5,000 | 366 | 129,442 | 52,088 | 50,439,116 | 86,301,510 | 652,762 |
| 10,000 | 700 | 179,484 | 103,165 | 100,824,596 | 172,121,385 | 652,804 |
| 25,000 | 1,700 | 333,388 | 256,399 | 252,054,804 | 429,577,841 | 652,804 |

G1 includes the final page review in that transaction. G2 commits after a separate complete review. Commit cost grows with page count. Whole runs include initialization, registrations, signed controls, edits, failed attempts, all scans and applications. Across these five runs, the maximum key count was seven and the maximum wire size was 906 bytes. No release opening trade, external token transfer or ordinary final payout is included.

At 25,000 rows the 625 pages of 9,600 bytes plus a 32,768-byte root used 6,032,768 bytes. The validator's local rent query implied 42,545,756,160 synthetic lamports for those accounts, compared with 17,155,676,160 at 10,000 rows. The shared root is writable. These observations establish no public network throughput or contention bound.

## The two cuts at 25,000 rows

| Measure | G1 | G2 |
|---|---:|---:|
| Mark and funding index | 70, +1 | 24, −0.5 |
| Opposing lots closed | 18,002 | 6,003 |
| Gross positive face, atoms | 853,932.888 | 434,562 |
| Collections, atoms | 523,310.854 | 333,472.835 |
| Shortfall before insurance, atoms | 330,622.034 | 101,089.165 |
| Insurance draw, atoms | 7 | 0 |
| Reserved budget, atoms | 523,317.854 | 333,472.835 |
| Extra units from owner aggregation | 994 | 633 |
| Final dust, internal units | 5,127 | 1,235 |

An internal unit is 10⁻¹² quote atom. Neither decision required the previous page population to be physically updated. Both budgets were reserved before any owner award calculation in the bank. [Independent replay](MODELS.md) checked the quota digest, exact balances at commitment, eventual awards, locks, residue and row digests. The [prior payment control](ENTITLEMENTS.md) explicitly accounts for a one-atom change in its comparison.

## Same-size comparison at 10,000 rows

[Timing](timing.py) starts with the first snapshot transaction inclusive and ends through the named milestone. It includes deliberate controls, restarts, failed transactions and intervening work. It excludes earlier registration. Slot distance is the furthest observed landing slot less the initial snapshot slot. Waiting time sums each burst from submission through confirmed status once, excluding signing, subsequent transaction retrieval, other client work and finalization. These individual observations give no latency guarantee.

| Schedule | Through first commit CU | Slot distance | Confirmed waits, ms | Through second commit CU | Whole run CU |
|---|---:|---:|---:|---:|---:|
| GPR13 quiet repeat | 55,119,295 | 27 | 13,075 | 110,177,728 | 123,007,869 |
| GPR14 quiet, G1 pending | 19,857,328 | 23 | 11,991 | 65,242,813 | 172,121,385 |
| GPR14 quiet, G1 applied early | 19,857,328 | 23 | 11,322 | 92,237,022 | 145,577,055 |
| GPR13 competing writes | 260,895,361 | 56 | 25,345 | 315,953,794 | 328,783,935 |
| GPR14 competing writes | 78,069,979 | 50 | 23,615 | 123,455,464 | 230,334,036 |
| GPR14 combined cancellation | 78,300,434 | 43 | 20,144 | 123,685,919 | 230,564,491 |

The fresh GPR13 active and GPR14 active trials both required 246 of 250 pages to be reviewed again after the burst. The historical parent trial required 248 and used 328,892,174 CU overall. All three encountered four late reservations. The parent repeats lost 164,540,588 CU of award preparation. The [GPR14 activity runs](LIVENESS.md) needed no such preparation, but did incur failed commitments and page repairs. The combined cancellation run had 249 dirty pages. Even in the cheaper early schedule, the quiet total exceeded GPR13 by 18.3%. Faster commitment does not imply the same improvement in time to payment.

## Verification levels

1. **Native Agave.** The [compact observations](evidence/native.json) store transaction groups as count, total CU, peak transaction CU, peak wire bytes, peak keys and distinct landed slots. Monetary fields require exact integers. Raw transactions, images, keypairs, logs and traces stay in ignored local directories. Public summaries cannot reconstruct every signed wire or scheduler ordering.
2. **LiteSVM.** For every main commit, the client forked the root, payer and any included page into a signed in-process execution. A repeated seal in the same transaction failed with 14006 and restored the tested account bytes. A single invocation matched native CU and account bytes. Native double invocations also refused and the root was checked. This test covers commitment transactions only.
3. **Independent ledger and proofs.** [Audit](evidence/audit.json) matched 75 decisions. The [model report](MODELS.md) describes five passed bounded Kani harnesses and six reached covers, owner schedules and 144 broader valuations. The release reference passed 68 tests with 13,540 Rust comparisons over 2,880 actions and 19,200 fee bundles. Unified core passed 74 tests. The parent offline checks passed. None of these results qualifies a release change.

## Reproduction

Use [local setup](../../docs/operations/local-development.md) with the workspace dependencies, pinned tools and Kani installed. The first group uses the committed compact evidence and needs no validator. It does not regenerate signatures.

```sh
source ops/env.sh
pnpm test:financial
cargo test --locked -p rivalt-v03-core --features unified
bash research/gpr13/check.sh
bash research/gpr14/check.sh
```

For a fresh run use a separate clean worktree with unused run names and ports. Set `RIVALT_AGAVE_VALIDATOR` to the absolute path of the instrumented local validator used by the [native research suite](../gpr9/EVIDENCE.md). The extractor pins the validator and program hashes above. Each launcher creates a disposable local identity and refuses to overwrite an existing run directory.

```sh
mkdir -p .local
bash research/gpr13/build.sh
bash research/gpr14/build.sh
bash research/gpr14/bridge.sh
bash research/gpr13/native.sh base14 33200 10000-10000 500-500
GPR13_CHURN=1 bash research/gpr13/native.sh basehot14 33300 10000-10000
bash research/gpr14/native.sh pilot14 33400 120-0 500-500
GPR14_MODE=active bash research/gpr14/native.sh hot14 33500 10000-10000
GPR14_MODE=window bash research/gpr14/native.sh rotate14 33600 500-0
GPR14_MODE=waterfall bash research/gpr14/native.sh supply14 33700 500-0
bash research/gpr14/native.sh wide14 34000 10000-10000 25000-25000
GPR14_WORKERS=3 bash research/gpr14/native.sh matrix14a 34100 1500-1 5000-250 500-250 10000-100 1500-1500 5000-1 500-0 10000-0 1500-15 5000-1250 500-125 10000-5000 1500-750
GPR14_WORKERS=3 bash research/gpr14/native.sh matrix14b 34200 5000-5000 1500-0 10000-1 500-1 5000-0 10000-2500 5000-50 1500-75 10000-500 500-5 1500-375 5000-2500 500-25
GPR14_MODE=touch bash research/gpr14/native.sh again14t 34300 500-500
GPR14_MODE=triple bash research/gpr14/native.sh again14g 34400 500-500
GPR14_MODE=bridge bash research/gpr14/native.sh route14 34500 500-500
GPR14_MODE=fused bash research/gpr14/native.sh fused14 34600 10000-10000
GPR14_MODE=early bash research/gpr14/native.sh early14 34700 10000-10000
bash research/gpr14/verify-local.sh --fresh
```

The last command re-extracts this new run into `target/gpr14` and checks it against the financial replay. Fresh signatures, scheduler counters, timings and dirty sets can differ. Without `--fresh`, [the local verifier](verify-local.sh) requires exact agreement with the original local summaries, including [timing](evidence/timing.json). The original run passed both paths.
