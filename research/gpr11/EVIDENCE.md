# GPR11 verification record

[Decision](README.md) · [Model evidence](MODELS.md) · [Checked result rows](evidence/results.json) · [Audit](audit.py)

Release control `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`. Research parent [GPR10 #360](https://github.com/arnabnandikgp/rivalt/pull/360) at `1b458bc619a6036296aef4616c4b08004570cf91`. GPR11 experiment sources `e5f5c7ca5a82ba3332b586d026561051e1198ac8`. Every bank uses a disposable genesis, signed V1 messages, local marks, local freshness, experimental schema 7 and the instrumented Agave 4.2.2 build from c9c6f328. These are separate genesis-preloaded test images. None is a deployed upgrade. The application codec, account sizes and research-only instruction are incompatible with existing funded accounts.

## Control, successful path and refusal

* [Control at 500](evidence/control-500.json) uses the rebuilt GPR10 clearing executable. After the first ten rows the older holder page also contains B. B releases one atom from 22,488 to 22,487. The next batch, fresh retry and zero-cursor restart all refuse with 6023. The cursor account remains byte-identical.
* [Direct at 500](evidence/direct-500.json), [1,500](evidence/direct-1500.json) and [5,000](evidence/direct-5000.json) check the exact same emitted recovery event bytes against the [parent banks](../gpr10/EVIDENCE.md). The instruction is prepared before three separate live releases of one atom each. B's reduced isolated cash and increased free cash survive. This is a transfer within one owner's funded balance. The eager reference uses the owner's combined balance and checks the awards independently.
* [Direct at 10,000](evidence/direct-10000.json) checks the same economic fields against the independent ledger. GPR10 has no signed 10,000-position comparison. Its 7,500 older long accounts and 2,500 older short accounts are joined by a receiver, a newer short and a cross wallet. The 15,001 matched lots close at 55. The gross G2 gain of 495,066 is backed by 397,532 collected atoms. The shortfall is 97,534. Protected G1 resources of 60,000 remain separate. Crediting 456,259 whole atoms leaves 1,273 atoms across the locked amount, user fractions and dust.
* [Other root at 500](evidence/other-500.json) uses a real margin root 34 for the last short instead of 33. The ordinary position can trade. Its identity is outside the proved set. The direct close refuses with 6027, the evidence remains unchanged and the market stays pending. There is no automatic fallback in this prototype.
* [Fused at 500](evidence/fused-500.json) takes the authenticated participant destination directly from the movement. Its event matches both the parent and direct banks. The wider results below use direct checks throughout.

### Time-critical work

One successful G2 offset per trial. Each uses 1,638 transaction bytes, 41 static accounts and 20 writable accounts. Simulated loaded data is 2,642,944 bytes for direct and 2,643,456 for fused at 500. The original GPR10 500 trial used 2,639,744. This includes program data. Physical page data grows by 256 bytes per page. The message requires Rivalt's V1 local profile.

| Grouped positions | Image | Review batches | Seal CU | Confirmed ms | Burst transactions | Expected refusals |
|---:|---|---:|---:|---:|---:|---:|
| [500](evidence/direct-500.json) | direct | 0 | 152,416 | 506 | 1,623 | 20 |
| [1,500](evidence/direct-1500.json) | direct | 0 | 151,060 | 637 | 4,873 | 21 |
| [5,000](evidence/direct-5000.json) | direct | 0 | 151,551 | 406 | 16,248 | 21 |
| [10,000](evidence/direct-10000.json) | direct | 0 | 151,552 | 408 | 32,498 | 21 |
| [500](evidence/fused-500.json) | fused | 0 | 152,416 | 412 | 1,623 | 20 |

The GPR10 review wall times for the first three sizes were 25.604, 76.145 and 239.332 seconds. GPR11 sends zero such transactions. This is time removed from a sequential verification step. The single signed-to-confirmed observation per seal excludes all setup, the first shock and cut, preparing pages, earlier insurance and cash actions, retries, opening fills and later claims. Neither the numbers nor the overlapping local runs establish production latency or sustained throughput.

### Cost paid by ordinary activity

| Rows and image | Median long CU | Median short CU | Extra CU across all opening fills vs GPR10 | GPR10 review CU removed |
|---|---:|---:|---:|---:|
| 500 direct | 169,181 | 171,880 | 5,346,253 | 6,304,434 |
| 500 fused | 161,310 | 163,596 | 1,311,388 | 6,304,434 |
| 1,500 direct | 169,371 | 171,882 | 16,083,680 | 18,923,487 |
| 5,000 direct | 169,373 | 171,883 | 53,653,711 | 63,213,739 |
| 10,000 direct | 169,373 | 171,883 | No matched bank | No matched bank |

At 500 the GPR10 opening medians were 158,559 and 160,470 CU. Fused adds 2,751 and 3,126 respectively. The change in total opening cost is the difference of observed CU sums over the long and short bursts. This excludes any other lifecycle transactions. Frequent re-trading with few defaults could cost much more than occasional review. There is no observed break-even frequency for a real venue.

At matched sizes, opening, member and claim bursts have the same distributions of bytes, static keys and writable counts and the same all-burst writable intersections as GPR10. No new account meta was introduced. Every fill still touches its actual risk page. Worker assignments, retries and samples are in each file's `waves` field. Worker assignment counts can exceed distinct transaction counts. These comparisons do not establish identical scheduling on arbitrary markets.

### Deferred work and rights

| Grouped positions | Matched lots | Gap in atoms | Protected G1 | Credited atoms | Dust in internal units | Member CU | Payment CU |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 500 | 751 | 4,909 | 3,000 | 22,821 | 14 | 9,418,475 | 1,827,661 |
| 1,500 | 2,251 | 14,659 | 9,000 | 68,446 | 10 | 28,316,469 | 5,450,980 |
| 5,000 | 7,501 | 48,784 | 30,000 | 228,134 | 761 | 94,515,491 | 18,102,500 |
| 10,000 | 15,001 | 97,534 | 60,000 | 456,259 | 1,953 | 188,896,079 | 36,150,335 |

Member CU sums the first older short and all remaining projections. Payment CU includes both individually measured payments and the remaining owner redemptions. Credited atoms include protected G1 amounts and unlocked G2 amounts. Quantities are signed exposure matched on each side, counted once. The source count excludes the individually authenticated receiver, late short, cross wallet and other supporting accounts. The largest book is an extension of the same constructed distribution.

The guard tests cover a stale market sequence, solvent receiver at 60, missing fee counter, missing BTC valuation, missing destination, repeated seal including second-instruction rollback, duplicate projection, missing claimant authority, rounding, protected residual and repeat payment. One historical position stays byte-identical at the G2 cut. The harness checks every projected position and index record, both generation budgets and the physical vault. Amounts in the signed event are independently reconstructed with [P01 positions](../../tests/reference/ledger.py) through the [GPR10 eager ledger](../gpr10/reference.py). Matched quantities cancel. Collected cash is reclassified into the settlement reserve. Claims reconcile with the operation-derived adjustments for write-off, claimant reductions and market dust. 1 atom = 10¹² internal units.

## Reproduction

Use [local setup](../../docs/operations/local-development.md) and the [instrumented validator](../gpr9/EVIDENCE.md). The runs used Node 24.22.0, pnpm 10.23.0, Python 3.15.3, Rust 1.97.1, SBF tools v1.52 and Kani 0.68.0 with CBMC 6.11.0. Clearing uses local-unified and the research generator, makers use local-pricing and the oracle uses local-marks. SBF architecture v0 in the build script is an executable target. Every transaction uses V1. Full SHA-256 pins are in each summary and [audit.py](audit.py).

```bash
source ops/env.sh
export CARGO_NET_OFFLINE=true CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0
bash research/gpr10/check.sh
pnpm test:financial
CARGO_TARGET_DIR="$PWD/target/controls" cargo test --locked -p rivalt-v03-core --features unified
bash research/gpr11/check.sh

bash research/gpr10/build.sh
bash research/gpr11/build.sh
GPR11_FUSED=1 bash research/gpr11/build.sh
# Set RIVALT_AGAVE_VALIDATOR to the instrumented local executable.
bash research/gpr11/native.sh control 500 ctrl11 27200
bash research/gpr11/native.sh direct 500 a11 27500
bash research/gpr11/native.sh other 500 other11b 27800
bash research/gpr11/native.sh direct 1500 b11 28100
bash research/gpr11/native.sh direct 5000 c11 28400
bash research/gpr11/native.sh direct 10000 d11b 28700
bash research/gpr11/native.sh fused 500 f11 29000
python3 -B research/gpr3/summarize.py .local/ctrl11 >target/control-500.json
python3 -B research/gpr3/summarize.py .local/other11b >target/other-500.json
python3 -B research/gpr10/extract.py .local/a11 >target/direct-500.json
python3 -B research/gpr10/extract.py .local/b11 >target/direct-1500.json
python3 -B research/gpr10/extract.py .local/c11 >target/direct-5000.json
python3 -B research/gpr10/extract.py .local/d11b >target/direct-10000.json
python3 -B research/gpr10/extract.py .local/f11 >target/fused-500.json
```

The check script replays the committed summaries, host calculations, TypeScript checks and proofs. For fresh runs use new run names, preserve the path mapping, then use the extracted files in a scratch copy of the evidence directory. Run `python3 -B research/gpr11/audit.py` there to regenerate results. Signatures, times, assignments and slots vary. The validator trace, raw messages and local keys remain untracked. Run sequentially with ample disk for the ledger and avoid spanning an unfinalized funding boundary.

**Run notes.** An earlier other-root attempt hit FundingDue on unrelated BTC before the intended test. A fresh bank completed the intended refusal. The first 10,000 attempt stopped during account funding when the validator exhausted storage. It contributes no measurement. During three earlier runs the wrapper was edited to add the fused mode. Bash reported a quoting error when it resumed after the validator child exited. The 1,500, 5,000 and other-root child processes had already finalized all signatures and saved complete reports. The remaining file-existence check was repeated separately, shell syntax checked, and the signed outputs extracted and independently verified. These are completed child runs with a wrapper error. The largest opening side uses two batches of 3,750. At 5,000 and above the harness checks opening finality before proceeding and retains extra ledger history.

The GPR10 replay passed along with 68 financial unit tests, 13,540 Rust comparisons over 2,880 actions and 24 seeds, and 74 unified core tests. The [proof scope](MODELS.md) is limited to four arithmetic and progress lemmas.
