# C13 custody with direct account references

This is a test of two new schema-7 pilots on the [C12 compiler](https://github.com/arnabnandikgp/lean-svm/tree/0f55135e7beb120ce36c2745a7c93186315c5569). The [original C12 comparison](../COMPILER.md#c12-custody-and-the-port-decision) still describes those original binaries. The production compiler pin, Rust programs, signed instructions and write gate are unchanged.

## Scope of the result

**Both revised binaries passed the [kernel replay](c13.txt) for the supplied ELF and successful outputs.** A fresh Lean module imported the event certificate and applied the admission theorem to the same bytes. Both runs used only `propext`, `Classical.choice` and `Quot.sound`. The 117 and 131 generated modules include the final checks. The names in the log vary on each replay.

| File | Bytes | Compiler frame | Successful custody cases | Binary logs |
|---|---:|---:|---:|---|
| Custody | 12,888 | 256 B | 7 | All seven successes lack logs |
| EventCustody | 14,864 | 288 B | 7 | 36 committed, 31 from reverted attempts |

Both [digests](elf.sha256) reproduced in a fresh directory. All 14 signed cases on each build agreed with Rust on the checked state, success or exact error and token calls. Only EventCustody met the ordered event and CPI comparison. Neither build obtained the automatic read-bounds certificate. The compiler frame and the source stack budget measure different things.

## Changes to the pilots

* [Custody.patch](Custody.patch) inlines the market record checks and cursor step. A helper now receives key bytes from fixed offsets in the caller's context. The program and domain keys occupy offsets 80 and 112. [EventCustody.patch](EventCustody.patch) and [Events.patch](Events.patch) put the margin key at offset 144 for the event copy. The event variant keeps the planning and collection passes separate. It can encounter the missing final shard after writing 15 logs.
* [Transfer](Pilot/Transfer.lean) passes the actual parsed accounts to the two transfer calls. Deposit uses the transaction signer. Withdrawal stages the four signer slices in 128 bytes and constructs the checked transfer in a separate 344 bytes. The signer payload is `vault_auth`, the two little-endian domain bytes, two zero shard bytes and the bump. The proof uses a nonzero signer-group address.
* The pilots snapshot the token program, wallet, mint, vault and authority lengths before the operation and check them again before the relevant call. A changed length now causes an explicit refusal. Deposit repeats the classic token program check. This is a change in how the pilots reject inputs. The signed comparison covers the fixed bank. It gives no universal equivalence result for the earlier pilots, arbitrary inputs or Rust.

## Proof map

| Question | Checked statement | Boundary |
|---|---|---|
| Did inlining change the operations? | [Rewrite](Rewrite.lean) checks definitional equality of record, cursor and key-copy operations, both length outcomes and all domain ID and bump encodings. | No general claim that every header remains unchanged. |
| Where do the caller accounts come from? | [ParseNine](ParseNine.lean) derives the nine pointers and the instruction offset from valid serialized input. The six required nonduplicate checks supply the records for the two branches. | The model supplies serialization and caller-slot facts. |
| How much source stack do the walks use? | [Before](Before.lean) and [Visits](Visits.lean) bound each successful prefix. Each event walk can allocate at most 16 × 264 bytes. The 9,000-byte budget covers two walks and the 176-byte context before the call. | The call has its own 472-byte allowance. This is a source-model bound. |
| Can a transfer observe hidden caller memory? | [CallStage](CallStage.lean), [CallGuard](CallGuard.lean), [Route](Route.lean) and [EntryProofs](EntryProofs.lean) discharge the guarded call obligations for both complete entries. The arguments include failed checks and failed calls. | These theorems concern the modeled handler observation. They assume neither transfer success nor general SPL correctness. |
| Which amounts are admissible? | [Admission](Admission.lean) applies to successful EventCustody executions. It ties the 16-byte instruction and owner signer check to the parsed accounts, then measures amounts at the state after the clock read. | It checks necessary conditions. It does not prove that every request meeting them succeeds. |

On success, the active allocation covers the user's cash. The active, settlement and other allocations sum to at most the physical vault balance. The amount is positive and at most the pilot cap. At most 16 slots participate. The inequalities are over natural numbers, with checked word arithmetic in the program.

* A deposit must leave the allocation sum plus the amount within the cap.
* A withdrawal requires the actual first pass to return a planned margin. The reserve read immediately after that pass, the planned margin, one atom per slot and the requested amount must fit within cash. The statement records the exact inputs and writes leading into that pass. It does not rederive the planned margin independently.

[Admission.machine](Admission.lean) rules out an erroneous source execution for a successful modeled machine run. It uses determinism to identify the same run for the successful-output theorem, including account memory, CPI history, return data, producer and ordered logs. This implication requires the modeled Solana facts and both certificates for the same file.

These proofs leave the correspondence between the pilot's simplified risk calculation and the real risk engine open. They assume the fixed account layout, prepared PDAs and bank clock. There is no automatic proof of all reads, generalized post-state accounting, real validator rollback, production loader behavior or runtime feature compatibility. The [C12 collector theorem](../fork/CustodyCollect.lean) belongs to a different source file.

## Signed LiteSVM comparisons

The [driver](../../../tests/rpc-contract/lean-pilots.ts) checks the original Rust digests and the selected pilot digests. Each pair receives the same signed v1 bytes in fresh banks. The following CU are observed per transaction in the local test profile. The pilot performs less validation than Rust. These numbers cannot establish a venue speedup.

| Case | Rust CU | EventCustody CU | Result | Binary logs |
|---|---:|---:|---|---:|
| Deposit | 12,576 | 2,771 | Commit | 1 |
| Deposit with occupied slot | 13,647 | 2,771 | Commit | 1 |
| Withdraw | 12,648 | 3,062 | Commit | 1 |
| One flat slot | 27,719 | 4,239 | Commit | 2 |
| Four longs | 87,754 | 7,764 | Commit | 5 |
| Eight mixed | 135,742 | 12,466 | Commit | 9 |
| Sixteen mixed | 264,130 | 21,870 | Commit | 17 |
| One atom over | 221,186 | 5,286 | 6012 | 0 |
| Reserved | 221,167 | 5,286 | 6012 | 0 |
| Active session | 4,602 | 1,643 | 6042 | 0 |
| Stale market | 80,372 | 5,218 | 6018 | 0 |
| Missing final shard | 253,556 | 19,307 | 6027 | 15 |
| Token refusal | 11,387 | 2,333 | 1 | 0 |
| Late rollback | 262,651 | 21,368 | 6010 | 16 |

The sixteen-market transaction uses 59 keys and 2,155 bytes with the separate payer. The two rollback cases with logs account for 31 attempted records. A reverted record is never credited as committed. The unchanged 4,032 selector comparisons and 14 quote cases remain projections. They do not settle an order.

## Reproduce

Prepare the [baseline artifacts](../README.md#reproduce) and the separate compiler checkout at the revision above. Put Lean 4.36.0 and Lake on PATH. Run from the Rivalt root with the locked dependencies and the matching local-unified Rust build.

```sh
source ops/env.sh
export LEAN_NUM_THREADS=1
bash onchain-lean/pilots/c13/check-c13.sh ../lean-svm \
  onchain-lean/.lake/build/rivalt-pilots target/unified-deploy
```

The [gate](check-c13.sh) builds dependencies first. Keep the compiler checkout and its build directory stable throughout replay. In particular, a concurrent Lake rebuild can replace modules while workers are reading them. The script prints the temporary evidence path and checks each supplied ELF independently. One worker is the default on a memory-constrained laptop. Set `C13_JOBS` to adjust the worker count. A missing proof, changed digest, unexpected signed result or failed import fails the gate.
