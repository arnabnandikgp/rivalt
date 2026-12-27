# What to offer lean-svm

Compare the [fork](https://github.com/arnabnandikgp/lean-svm/tree/bfc8ff5) with [upstream at 0c4cb8e](https://github.com/aeyakovenko/lean-svm/tree/0c4cb8e9b719f86d23055e8948f108a41560ebf9) on 28 December 2026 IST. C13 and C14 use the C12 compiler without changing it. They supply applications, proof patterns and regression cases. The compiler improvements live in the earlier fork commits.

## Start with reusable source proofs

The first PR I would offer is [ReplyCheck](https://github.com/arnabnandikgp/lean-svm/blob/bfc8ff5/LeanSVM/Verify/ReplyCheck.lean) with its [six examples](https://github.com/arnabnandikgp/lean-svm/blob/bfc8ff5/Tests/ReplyCheck.lean). The result concerns a caller reusing buffers across program calls. Under explicit size and separation premises, checking the length, producer and full comparison ties the accepted bytes to the reply. The tests include the case where the buffer still contains the last good answer. It needs no exchange code or compiler feature change.

### Compatibility check

I exported upstream source with `git archive` into a fresh directory on the SSD. From the fork I added only the three new source files and the two test files named below. All five were absent on upstream and compared byte for byte with the fork. I used Lean 4.36.0, the upstream Lake configuration and an empty build directory.

| Source or test target | Observation | Scope |
|---|---|---|
| `lake build Tests.ReplyCheck` | Passed unchanged | The source lemmas and six examples compile using upstream dependencies. |
| `lake build LeanSVM.Verify.CheckedTransfer` | Passed unchanged | Distinct-account checked transfer. Debit plus credit is conserved in unbounded arithmetic under the token policy, stack and layout premises. |
| `lake build Tests.FourSeedTable` | Passed unchanged | Layout and readback of four signer slices, with preservation outside the table. The application still supplies and justifies the seed bytes. |

These are focused source builds. A first contribution should register its tests with upstream's normal targets and run the full upstream checks on the rebased revision. No upstream branch, issue, PR or compiler pin changed.

To repeat the comparison, use a clone of the fork that also has the upstream commit locally. Select Lean 4.36.0 and run in Bash from its root.

```bash
set -euo pipefail
unset LEAN_PATH LEAN_SRC_PATH
export LEAN_NUM_THREADS=1
base=0c4cb8e9b719f86d23055e8948f108a41560ebf9
fork=0f55135e7beb120ce36c2745a7c93186315c5569
trial=$(mktemp -d)
mkdir "$trial/Tests"
git archive "$base" LeanSVM Tests.lean LeanSVM.lean lakefile.toml lake-manifest.json lean-toolchain LICENSE |
  tar -xf - -C "$trial"
for file in LeanSVM/Verify/{ReplyCheck,CheckedTransfer,FourSeedTable}.lean Tests/{ReplyCheck,FourSeedTable}.lean; do
  test ! -e "$trial/$file"
  git show "$fork:$file" > "$trial/$file"
done
cd "$trial"
lake build Tests.ReplyCheck
lake build LeanSVM.Verify.CheckedTransfer
lake build Tests.FourSeedTable
```

## Compiler work in reviewable pieces

| Order | Candidate | Evidence and work left |
|---|---|---|
| 1 | [Certificate diagnostics](https://github.com/arnabnandikgp/lean-svm/commit/5f12cd3) | Report supplied-file mismatch, lowering, external calls, spill and host-buffer checks separately. Adapt to the current diagnostic interfaces. Keep the report outside the proof and check that rejected examples remain rejected. |
| 2 | [Successful outputs](https://github.com/arnabnandikgp/lean-svm/commit/a3de7a6) | Retain the exact-ELF statement. Add a second checked statement binding the same successful modeled execution to account memory, CPI records, return bytes, producer and ordered logs. Start with the fork's empty-read-only-data restriction. C13 applies both statements to the event-bearing custody file. |
| 3 | [Return and comparison witnesses](https://github.com/arnabnandikgp/lean-svm/commit/de24ed7) | Port the allocated-buffer range proofs for return data and comparison from C02, C03 and C10. Include positive and refused layouts and two consecutive replies. The compiler needs both lowering and host-safety evidence. |
| 4 | [Copies and binary events](https://github.com/arnabnandikgp/lean-svm/commit/fbc80cb) | Split the syscall model, lowering, field descriptor and range checks, then the end-to-end event example. Preserve field order, boundaries and contents. Test committed and reverted traces separately at runtime. |
| 5 | [Helper ranges](https://github.com/arnabnandikgp/lean-svm/commit/0f55135) | Reproduce remaining refusals first. Upstream [already tracks more offsets](https://github.com/aeyakovenko/lean-svm/commit/5b178fb). Keep a minimal example showing what remains for helper arguments, caller scratch or copied fields. |
| 6 | Small integration examples | Adapt the [checked deposit](https://github.com/arnabnandikgp/lean-svm/commit/4fa33dc) and [signed vault transfer](https://github.com/arnabnandikgp/lean-svm/commit/534afae) to current CPI premises. Add examples below only when their dependencies are available. |

Upstream already models return-data reads and comparisons. Its [certificate dispatcher at the reviewed revision](https://github.com/aeyakovenko/lean-svm/blob/0c4cb8e9b719f86d23055e8948f108a41560ebf9/LeanSVM/Compiler/ReturnDataDischarge.lean#L20-L27) does not list `sol_get_return_data`, `sol_memcmp_`, `sol_memcpy_` or `sol_log_data`. The [existing ELF bridge](https://github.com/aeyakovenko/lean-svm/blob/0c4cb8e9b719f86d23055e8948f108a41560ebf9/LeanSVM/Svm/ElfStepBridge.lean#L125-L139) already covers memory and CPI calls. The proposed extension concerns the remaining observable outputs.

## What C13 and C14 add

* **C13** gives a deposit with an outer signer and a withdrawal with a four-slice signer, both using real checked token calls. Extract a small two-direction example with a bounded walk and optional binary events. Include the earlier pointer-table refusal alongside direct account references. Keep the actual settlement equations and events in Rivalt.
* **C14** provides an example of validating fixed-length serialized records before a subset of accounts is passed to another program. [FillWalk](FillWalk.lean) isolates the cursor argument. [FillCall](FillCall.lean) connects request scratch in the calling frame to a nested CPI and its reply. [FillLocal](FillLocal.lean) proves preservation of the account inputs. Generalize these into cursor, caller-buffer and sequential-call lemmas using two tiny read-only producers. Include a test where the first answer cannot be reused as the second. The exchange's exact offsets are particular to the chosen fixtures.
* Keep Rivalt's financial policy, program identities, signed domains, maker ranking, tick placement, account layouts, Rust binaries, bank snapshots and venue qualification in this repository. A fork result is evidence for a proposed test. The adapted test must be rerun against the upstream revision.

C14 also supplies two regression candidates for the source comparison tactic. The generated selector needed `UInt64.sub_zero` for the expression that subtracts a zero second leg from the remaining budget. Comparing the risk-page addresses needed an explicit long/short split before the joins were shared. The [pilot proof steps](complete.py) illustrate both. The event soundness proofs also reached the recursion limit when elaborating applications of `liftStep`. The test case should compare the action before expanding its implementation. Reproduce on upstream's revised join code before recommending changes to its automation.

## Why to split the work

From common base `e25460d`, the fork changes 65 paths and upstream advanced 154 commits. Eighteen paths changed on both sides. An isolated three-way text comparison reported 12 conflicts across `CertDump`, `CertKernel`, `Meaning`, `MeaningGen`, `MeaningNodes` and `MeaningSame`. Changes to imported theorems can also break a patch that applies cleanly.

Defer the replay batching and grouped optimizer patches until a matched benchmark. Upstream already splits [certificate data](https://github.com/aeyakovenko/lean-svm/commit/115f901), [facts](https://github.com/aeyakovenko/lean-svm/commit/8bd0025) and [instruction arrays](https://github.com/aeyakovenko/lean-svm/commit/509ff2d). Compare cold wall time, peak memory, generated module count, checked statements and refusal parity on the same inputs. Changing worker count alone can increase memory pressure. The local pilot times do not establish an upstream CI speedup.
