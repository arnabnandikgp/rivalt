# GPR15 verification record

Release reference `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`. Unmerged [parent PR 364](https://github.com/arnabnandikgp/rivalt/pull/364) at `7b13c8168e17a3dd4786cfd4c5024353dbb1ecb7`. GPR15 source and final drivers at `427030e24c57dcaa780d794e5214ca94a399a38f`. Cases and comparison code were added throughout the series. Every GPR15 client used the same program image. A final rebuild reproduced it.

[Compact observations](evidence/native.json) · [Run totals](evidence/audit.json) · [Host studies](evidence/study.json) · [Risk](evidence/views.json) · [Deferred reads](evidence/layers.json)

## Native execution

Loopback Agave 4.2.2, source c9c6f328, instrumented central scheduler. SBF tools v1.52 arch v0. Rust 1.97.1, Python 3.15.3, Node 24.22.0, pnpm 10.23.0, Kani 0.68.0 and CBMC 6.11.0.

| Image | SHA-256 |
|---|---|
| Validator | `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e` |
| GPR14 journal | `6c2b7f9332635d5f977660d611ea15de04624ec4fb4d6e17fe1636c00b4c2146` |
| GPR14 core adapter | `b9d659abe3db08fe67c21ec74e2e69613df2c8ec180e4ff7a64ad9b975932bf0` |
| GPR15 with unified core | `9f849115bd208508cf830a25ea09550292acee7682c3ba969898c741ed41fa0b` |

The [launcher](local.py) uses the parent loopback machinery, a temporary validator ledger and fresh test identities. The loaded program dump must match the built image. The [client](../../tests/rpc-contract/gpr15.ts) verifies signed transaction version 1, expected outcome, CU and signature, and waits for finalization. The [extractor](collect.py) joins every signature to admission, assignment and worker events. The evidence stores group metrics as transaction count, total CU, peak CU, peak wire bytes, peak keys and distinct landed slots. Exact monetary integers may exceed JavaScript safe integer range.

* **GPR15** ran 30 trials with 202,500 row instances, 23,593 finalized transactions, 503 expected refusals and 84 successful recoveries. Counts include repetitions. A row instance counts once per trial. These were synthetic positions, with no real user accounts, token balances or public submissions.
* **GPR14 controls** ran five fresh journal trials with 46,000 row instances, 4,290 transactions, 74 expected refusals and 13 commitments. A separate 66-transaction unified-core control reproduced the 242,675 CU catch-up buy and 31,418 CU subsequent buy. These figures are excluded from GPR15 counts.
* **Development runs** included an excluded first pricing attempt. A new reservation and cancellation incremented the expected page sequence twice. The driver was corrected and the cases repeated. During two other launches the outer shell script was extended while running. The clients and inner launchers finished, but the outer commands reported a trailing shell parse error. The complete signed observations for those three books are retained as price15 and shared15. Clean repeat launches verifylive and verifyserial passed. Both sets count in the 30 verified trials. No economic result depends solely on those launches.

## Fully varied native books

| Rows | Transactions | G1 commit CU | G2 commit CU | Whole run CU | Peak CU per transaction |
|---:|---:|---:|---:|---:|---:|
| 500 | 79 | 46,961 | 6,333 | 8,838,245 | 484,320 |
| 1,500 | 134 | 57,209 | 16,546 | 22,288,517 | 498,001 |
| 5,000 | 366 | 134,045 | 52,099 | 73,357,503 | 499,166 |
| 10,000 | 700 | 184,098 | 103,176 | 146,201,226 | 499,734 |
| 25,000 | 1,700 | 337,979 | 256,410 | 364,740,342 | 499,714 |

In these cases the first commitment includes a final page review and the second follows a complete separate scan. The maximum wire size was 906 bytes and the maximum key count seven. The program reused GPR14's storage. At 25,000 positions the directory and pages still occupy 6,032,768 bytes. The table reflects full-prefix variation of a paired generator with bounded quantities and restricted owner groups. It does not establish arbitrary financial coverage.

## Where the work went

| Schedule at 10,000 | Through G1 CU | Through G2 CU | Whole trial CU | Slot distance to G1 |
|---|---:|---:|---:|---:|
| GPR14 quiet rerun | 19,857,328 | 65,242,813 | 172,121,385 | 23 |
| GPR15 pending G1 | 21,030,661 | 67,976,039 | 146,201,226 | 23 |
| GPR15 early G1 application | 21,030,661 | 80,648,684 | 119,267,327 | 23 |
| GPR14 active rerun | 78,143,437 | 123,528,922 | 230,407,494 | 44 |
| GPR15 active | 83,011,210 | 129,956,588 | 208,181,775 | 47 |

[Milestones](../gpr14/timing.py) count from the first snapshot inclusive, excluding registration. Whole trials include initialization, registration, control actions, competing writes, failures, reviews, commitments and all acknowledgements. Slots measure landing distance from that snapshot. Recorded confirmation waits sum one submit-to-confirm wait per burst. They exclude signing, RPC transaction retrieval, other host processing and finalization. Several clients and validators ran concurrently. Single runs do not support general latency claims.

The active GPR14 and GPR15 reruns needed 247 and 250 page repairs respectively after competing writes. Both encountered four late reservations. Timing improvements cannot be inferred from aggregate CU. In the quiet comparison, two normalizations fell from 100,824,596 to 72,169,922 CU. The G2 scan cost 46,735,326 CU when G1 was pending and 19,801,427 when applied early. Early application paid 26,933,899 fewer units overall but brought work forward.

The [wide price sweeps](REPRICING.md) contain additional ordinary reviews, a rejected interval, a funding change and 21 accepted price updates. Their totals were 213,009,921 CU at 10,000 and 528,429,854 CU at 25,000. The [worker](OPERATIONS.md) and [interaction](INTEGRATION.md) trials likewise include different operations. Compare like-for-like phases.

## Separate checks

1. **Native bank.** A double seal was attempted and rolled back before every successful commitment. Expected errors include unsupported price intervals, missing coverage, stale revisions, duplicate updates, open reservations and full history. [The ledger](reconcile.py) checked every projected economic hash, exposure quota, funded allocation, lock and dust total.
2. **LiteSVM.** The client forked the payer, root and any included page into signed in-process execution with signature and blockhash checks. A duplicate seal failed with 14006, restoring tested bytes. The valid transaction matched native account bytes and CU for all 84 candidate commitments. It did not reproduce every client transaction in process.
3. **Host and Kani.** [Six bounded harnesses and six covers](MODELS.md) passed, plus 36,000 effective reads, 40,000 core portfolio evaluations, the GPR14 offline suite and the sensitivity studies. A larger multiplication proof was interrupted before the bounded replacement passed.
4. **Release regressions.** The financial reference passed 68 tests, 13,540 Rust comparisons over 2,880 actions and 19,200 fee bundles. Unified core passed 74 tests. No release build, Surfpool application qualification, PostgreSQL integration or public deployment was attempted for this isolated journal.

## Reproduce

After [workspace setup](../../docs/operations/local-development.md), use the pinned tools and local Kani installation. The first group runs without a validator and uses the committed summaries.

```sh
source ops/env.sh
pnpm test:financial
cargo test --locked -p rivalt-v03-core --features unified
bash research/gpr14/check.sh
bash research/gpr15/check.sh
```

For new native observations use a separate fresh worktree with unused run names, available ports and the instrumented validator above. Set `RIVALT_AGAVE_VALIDATOR` to its absolute path as in [the earlier suite](../gpr9/EVIDENCE.md). Leave GPR-specific mode variables unset except where supplied by the scripts. All validator data directories are disposable. Keys, raw messages, images, validator logs and scheduler traces remain local in ignored directories. The compact evidence alone cannot reverify every wire.

```sh
source ops/env.sh
bash research/gpr15/baseline.sh
bash research/gpr15/build.sh
for suite in scale history variable interaction concurrent control activity early widths keepers rolling rebound sweep orders
do
  bash research/gpr15/matrix.sh "$suite" || exit 1
done
bash research/gpr15/repeat.sh
bash research/gpr15/verify-local.sh --fresh
```

[The local verifier](verify-local.sh) extracts the new runs into target/gpr15 and checks their economics. New signatures, timings and racing page counts can vary. Omitting the flag checks for an exact match to the original ignored run data. Both paths passed on the original material. No earlier research directory is overwritten.
