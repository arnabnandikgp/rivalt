# Compiler fork review

The [original pilots](README.md) remain the control. The fork started at [dbe7e3a](https://github.com/aeyakovenko/lean-svm/commit/dbe7e3a82948fb6245202be6925c14ca8b327b8f), a later upstream revision than the project's pinned [dca7379d](https://github.com/aeyakovenko/lean-svm/commit/dca7379d). Use the same Lean 4.36.0 toolchain and the original [three signed pilot binaries](elf.sha256). Keep the Lake manifest unchanged. No public deployment, migration or change to the Rust financial rules is proposed.

## Decision

**[C12](#c12-custody-and-the-port-decision) checked Select and Quotes together. Custody still blocks the port. Keep Rust in place.** At [fc45e97](https://github.com/arnabnandikgp/lean-svm/commit/fc45e971facfa365a2c2be5929f74a7597952189) the full probe completed with exit 3. All three matched the original bytes and passed strict validation. The [recorded results](fork/checkpoint.txt) include the separately printed theorem types and axiom sets. The generated selector proof has linter warnings about unused names and simplification arguments.

| Pilot | Bytes | Kernel result at C07 |
|---|---:|---|
| Select | 4,040 | Both theorems passed for the signed program, including its 72-byte result. |
| Quotes | 7,664 | Missing invocation, return-slot read and memory comparison witnesses. |
| Custody | 11,392 | Missing invocation witnesses at two sites. |

The selector result links the Lean entry to the machine model. It does not establish that the projected plan is optimal or that its inputs are authenticated. The compiler reported no automatic read-bounds certificate for any pilot. Quotes and Custody also fail independent spill and host checks. Adding syscall names to an acceptance list would leave those obligations open.

The [C11 event sender](#c11-ordered-binary-events) and the [C12 collector](#what-the-collector-proves) establish different parts of the custody path. The [C08 transfer](#c08-checked-transfer) and [C09 signer](#c09-four-seed-signer) cover separate fixtures. Full trade execution, general financial states, input validation, application replay and matched native qualification remain prerequisites to reconsidering a port.

## C08 checked transfer

The [C08 fork](https://github.com/arnabnandikgp/lean-svm/tree/4fa33dc8166c9d3514970bed02fa04f645f1c76e) integrates upstream `e25460d` and preserves the exact return and output checks. The [transfer theorem](https://github.com/arnabnandikgp/lean-svm/blob/4fa33dc8166c9d3514970bed02fa04f645f1c76e/Examples/CheckedDepositEffect.lean) applies to a new five-account fixture. It uses a transaction signer with no PDA seeds. It does not change the three original pilot results.

The checker lost the account address when the shared transfer helper loaded it back from a temporary table. The new caller keeps the four pointers directly. Lean proved its complete state and result equal to the shared helper's with sufficient stack space. The call-visibility proof derives all five slots from the serialized input. Both kernel statements passed on the 2,280-byte artifact. A separate Lean module applies the payment theorem to those exact bytes. Under modeled platform rules, SPL policy, stack room and distinct canonical transfer accounts, every successful execution moves exactly the positive amount decoded from the eight instruction bytes. A source refusal precludes machine success. Automatic read bounds remain uncertified.

The [signed comparison](../../tests/rpc-contract/lean-transfer.ts) uses a fresh LiteSVM 1.6.1 bank per case. From 20 and 260 atoms, transfers of 1, 13 and 20 produced the expected balances and one classic SPL TransferChecked each. All three used 431 wire bytes and 1,442 CU. The twelve failures cover insufficient funds, maximum amount, zero, wrong precision, another authority, missing signature, duplicate slot, short and long data, an extra account, wrong program and a read-only destination. The harness checks typed errors, exact inner calls and complete account snapshots, excluding the fee payer. These checks give no venue credit, vault authority or scheduling guarantee.

Use a separate compiler checkout at `4fa33dc8166c9d3514970bed02fa04f645f1c76e` with Lean 4.36.0. Supply the path printed in the transfer evidence line.

```sh
source ops/env.sh
compiler=../lean-svm
(cd "$compiler" && bash scripts/check-checked-deposit.sh)
# Set evidence to the path printed relative to the compiler root.
node --import tsx tests/rpc-contract/lean-transfer.ts "$compiler/$evidence/deposit.so" \
  d73097b1b5a31240f75b9c4912ccdf8eeb3bac91ed0717bf90b3e80ed091d86d
```

## C09 four-seed signer

The [C09 fork](https://github.com/arnabnandikgp/lean-svm/tree/534afaeee844b2d971195f509e2e92e2079fc20c) certifies a separate 2,928-byte fixture. It uses the four-slice layout of the vault signer. The fixture takes the domain, shard and bump from the instruction and fixes a synthetic destination. The custody pilot instead reads the domain and bump from state and uses shard zero. This fixture has no customer ledger, canonical bump check or withdrawal entitlement. Its account set and authority assumptions should never be used as a venue instruction.

The [signer theorem](https://github.com/arnabnandikgp/lean-svm/blob/534afaeee844b2d971195f509e2e92e2079fc20c/Examples/VaultTransferSigner.lean) decodes the group after the inner call frame has been prepared. The [payment theorem](https://github.com/arnabnandikgp/lean-svm/blob/534afaeee844b2d971195f509e2e92e2079fc20c/Examples/VaultTransferEffect.lean) proves that every successful execution has the derived vault owner, a fixed destination and an exact, nonwrapping debit and credit. It assumes the modeled platform, SPL policy, 472 bytes of stack room, distinct canonical transfer accounts, no outer signature on the four token slots and no source delegate. Both ELF statements passed. A source refusal precludes successful machine execution. Automatic read bounds remain open.

Five of 22 signed LiteSVM 1.6.1 transactions succeeded. Each used 375 bytes, 1,501 CU and one checked transfer, with only the fee payer signing. The comparison covers zero and maximum shard IDs, maximum domain ID, changes to each seed field, the fixed recipient, a substituted signer, invalid lengths, amount, precision, program, owner, account count, duplicate and writable privileges. All 17 refusals left the checked accounts unchanged. The invalid bump produced a general program failure with a specific signer-seed diagnostic. The harness checks both. These failure classes and rollback are observations on this runtime.

Use the compiler at `534afaeee844b2d971195f509e2e92e2079fc20c` and the printed evidence directory.

```sh
source ops/env.sh
compiler=../lean-svm
(cd "$compiler" && bash scripts/check-checked-deposit.sh vault)
node --import tsx tests/rpc-contract/lean-transfer.ts "$compiler/$evidence/vault.so" \
  24014ba536cda12df49fac2943c26c127b69e0dae8363aacb7187d46ad1b2650 --vault
```

## C10 two-maker confirmation

The [C10 compiler](https://github.com/arnabnandikgp/lean-svm/tree/de24ed7e5da09d768911327839d64e679324f0a7) checked both kernel statements for the original 7,664-byte `Quotes.so` at SHA-256 `88151614eb39fc7e5b178dd405fa97467cd5f977beb90dd8e602f194113abf62`. The earlier witness-free run stopped at the invocation guard. The [caller proof](fork/QuoteProof.lean) derives that guard from the six serialized slots and the 452-byte instruction. It covers the scratch regions and the two 142-byte request spans, including paths that refuse.

The [machine theorem](fork/QuoteEntry.lean) specializes both statements to the same successful run. Under the compiler's `ElfRan` premises it recovers a successful strict parse, both ordered confirmations and the [final checks](fork/QuotePair.lean). The maker amounts match the words read at offsets 40 and 48 in the final state before returning. The fee is within its cap. The sum fits the limit without wrapping. The program returns the eight little-endian bytes of that sum and the modeled caller identity.

The [call trace](fork/QuoteTrace.lean) exposes both zero-result invocations and their decoders. For each return slot whose byte count fits a u64, the [decoder proof](fork/QuoteEffect.lean) establishes that this very invocation supplied the reply, its padded producer matches the 32-byte account key, and all 166 bytes equal the expected bytes in that leg immediately after the call, before the reply copy. The amount comes from offset 142 of those bytes. The host remains a model. No result attributes arbitrary handler behavior to a verified maker implementation, or establishes an automatic read-bounds certificate, signed-order authorization, input authenticity, optimality, a portfolio update or a trade.

In a separate LiteSVM run against the pinned Rust makers the three successful cases each returned 5,003. Best and exact-reserve used 15,249 CU and Explicit used 14,837 CU. All 14 signed messages used eight keys and 844 bytes. Five refusals preceded both calls, one followed the first call and five followed the second. The harness checks the exact inner requests, order and unchanged maker accounts. These counts are observations on the signed fixtures.

Reproduce from the Rivalt root with the C10 checkout, Lean 4.36.0, and the [control artifacts](README.md#reproduce). The [gate](fork/check-quotes.sh) checks the supplied digest, compiles the proofs separately from the pinned project, requires both kernel statements and applies them in a fresh Lean module. `QUOTE_JOBS` sets the number of parallel proof workers. The separate signed command here uses the original control set. The [event comparison](#signed-event-comparison) exercises the same maker cases with the event variant.

```sh
source ops/env.sh
compiler=../lean-svm
pilots=onchain-lean/.lake/build/rivalt-pilots
LEAN_NUM_THREADS=2 QUOTE_JOBS=2 bash onchain-lean/pilots/fork/check-quotes.sh "$compiler" "$pilots"
node --import tsx tests/rpc-contract/lean-pilots.ts target/unified-deploy "$pilots" --observe
```

## C11 ordered binary events

The [C11 compiler](https://github.com/arnabnandikgp/lean-svm/tree/fbc80cb16720ad6a95ea061ddf38a9dd25d2f127) can certify a fixed-size copy and a binary log. The proof checks the destination, all source bytes, the address and length words of each descriptor and the memory those words name. The new tests include an exact fit, a one-byte shortfall, a clobbered descriptor and an unknown source.

The [sender](fork/EventOrder.lean) copies two pre-encoded slices from the start of the modeled input. It uses the same [send function](fork/Events.lean), allocation sizes and payload lengths as the collection and movement records. The [proof](fork/EventProof.lean) establishes that on success the modeled host appends exactly two lines to its old log. The first is the encoded original 245 bytes. The second is the encoded next 178 bytes. It proves the first operation preserves the input used by the second.

The [replay](fork/check-event-order.sh) checked both kernel statements for all 704 bytes at SHA-256 `db1dd517caec7f4558f0cf965cf16f560c716d62d99f9e45198f9b7eec5e2191`. A fresh Lean module applied both to the same successful machine run. The source and application audits passed. The theorem assumes the compiler's host and input contract. The two ranges need not represent valid events. The statement does not establish financial authorization, an automatic read-bounds certificate, validator log retention or reverted execution.

For the **complete event pilot**, the original 13,208 bytes now pass strict lowering, including all 14 copies and both binary logs. The frame checks and host memory checks fail before a kernel certificate is produced. The signed [event comparison](#signed-event-comparison) remains separate evidence. Keep the C07 refusal as a historical control.

Run from the Rivalt root after preparing the [control artifacts](README.md#reproduce). Use a clean C11 compiler checkout and Lean 4.36.0. The shorter command checks the sender only. The extended observation also requires the pinned event artifact, its precise refusal and signed comparison. A successful observation still leaves custody open.

```sh
source ops/env.sh
compiler=../lean-svm
pilots=onchain-lean/.lake/build/rivalt-pilots
bash onchain-lean/pilots/fork/check-event-order.sh "$compiler"
bash onchain-lean/pilots/fork/check-event-order.sh "$compiler" --observe-custody "$pilots" target/unified-deploy
```

## C12 custody and the port decision

**Keep Rust for clearing and both makers. The port gate failed.** The [C12 compiler](https://github.com/arnabnandikgp/lean-svm/tree/0f55135e7beb120ce36c2745a7c93186315c5569) checked the [three original files](elf.sha256) and the [event variant](fork/event.sha256) in one checkout. All four matched the supplied bytes and passed strict lowering. The independent [binary comparison](fork/check-c12.sh) finished with exit 3.

| Program | Bytes | Exact binary and successful outputs | Remaining limit |
|---|---:|---|---|
| Select | 4,040 | Both passed | Projected selector over supplied data |
| Quotes | 7,664 | Both passed with the C10 call proofs | Two confirmations and the bounded result |
| Custody | 11,392 | No certificate | Frame preflight, missing events on seven successes |
| EventCustody | 13,208 | No certificate | Frame preflight and an unproved copy source |

The [selected diagnostic lines](fork/c12.txt) distinguish a rejected preflight from a rejected Lean theorem. Neither custody file reached certificate generation. No file obtained automatic read bounds. The successful certificates use the modeled platform and host premises. The generated Lean files emit linter warnings. The fresh Quotes application imports both statements from the same certificate.

### What the collector proves

The [source check](fork/check-custody-collect.sh) builds the unchanged original [Custody](../Pilot/Custody.lean) separately. [CustodyCollect.result](fork/CustodyCollect.lean) requires a valid serialized input with a 16-byte instruction, the correct margin and portfolio addresses, a full 1,698-byte margin account, the token cursor check, a scratch write below the input, at most 16 markets and exactly nine fixed accounts plus three per market.

* On success the actual four batches run one settlement per occupied market in order. The three cursors correspond to serialized indices `9 + 3i`, `10 + 3i` and `11 + 3i`. The final computed boundary is exactly the end of the account list, also when the portfolio is empty.
* [CustodyWalk.settleWrites](fork/CustodyWalk.lean) derives the exact state after clearing both debt words, writing one atom in subatoms into the shard and incrementing its sequence without wraparound. The three record reads determine their strides.
* [CustodyFrame.preserved](fork/CustodyFrame.lean) checks the four writes against the two payload lengths and the intervening scratch write against the input boundary. It derives header validity after each step from the initial state.

The result is conditional on a successful collector invocation. It does not establish that the entry point supplies the premises, that every well-formed request succeeds, that the computed margin or payment is correct, or that the compiled code follows the walk. It covers the original fixed bank. The event variant has a different helper and requires its own argument.

### Why the port stops

The compiler preserves a known non-duplicate account offset across helpers, reconstructs block-entry facts for logs and admits read-only copies from bounded clean caller memory. In the before and after diagnostics on the same files, the number of reported failing instructions fell from 43 to 10 in each custody program. These are diagnostic counts. Multiple sites can depend on one fact.

* Four loads through the second pointer in `pubkeyEq` and one account-info load at offset 80 remain unresolved. The checker also loses the evidence needed for the three record calls and two next-cursor calls inside settlement.
* Both forms of the event program pass descriptor checks. One 32-byte copy still has an unknown source in each form. The [collection log](fork/Events.lean) loads the margin key through a temporary word at offset 48. The compiler needs to know what a helper may reload after intervening writes and calls. A source-level success implication alone cannot establish safety at every earlier instruction, including refusal paths.

The signed LiteSVM comparison again found the original seven event gaps. The event variant matched the [14 cases](#signed-event-comparison) including 36 committed and 31 reverted records. The 4,032 selector comparisons and 14 quote cases exercise projections. They contain no complete signed Explicit or Strict Best financial transition with both sides' writes, fees, reservations, risk pages and rollback. No native scheduling, indexer replay or release result follows.

Before opening implementation PRs 3–5, require a checked compiler argument for the missing memory and invocation facts on the actual files and a complete signed financial path against Rust. Reconcile the runtime and measure the complete operations under the original [pilot conditions](README.md#acceptance-conditions-fixed-before-execution). Histories, exits and release proofs in PRs 6–7 still require the actual handlers. The project compiler pin and default write gate stay in place.

### Reproduce C12

Use Lean 4.36.0 and a clean C12 checkout. Prepare the [original files](README.md#reproduce) and keep the directory containing the event file from the [extended C11 run](#c11-ordered-binary-events) separately. The latter also contains the original Select and Quotes files. Use the schema-7 local-unified Rust controls. Run the final comparison independently. An exit of 3 indicates a completed comparison with a missing certificate. A script error or interrupted run is inconclusive.

```sh
source ops/env.sh
compiler=../lean-svm
pilots=onchain-lean/.lake/build/rivalt-pilots
rust=target/unified-deploy
# Set event to the directory printed by the extended C11 run.
export LEAN_NUM_THREADS=2
(cd "$compiler" && bash scripts/check-cert-diagnostics.sh)
bash onchain-lean/pilots/fork/check-custody-collect.sh "$compiler"
node --import tsx tests/rpc-contract/lean-pilots.ts "$rust" "$pilots" --observe
node --import tsx tests/rpc-contract/lean-pilots.ts "$rust" "$event" --require-event-parity
bash onchain-lean/pilots/fork/check-c12.sh "$compiler" "$pilots" "$event"
```

## What changed

| Review | Evidence | Limit |
|---|---|---|
| [C01](https://github.com/arnabnandikgp/lean-svm/pull/1) | Recompile, compare the supplied bytes, report the rejected nodes and run the kernel driver separately. All three baseline certificates were blocked. | Diagnostic predicates can locate a failure. Passing them alone proves no theorem about a file. |
| [C02](https://github.com/arnabnandikgp/lean-svm/pull/2) | The stack proof covers a fixed-length return buffer inside a known allocation, separated from the compiler stack cell. Small direct and helper-written returns certify. | The proof needs the actual pointer and length facts. Unknown lengths and overruns still fail. |
| [C03](https://github.com/arnabnandikgp/lean-svm/pull/4) | Strict replay now checks the comparison ABI. The exact quote binary passes strict validation. Large proofs can use one worker with at most four lowering chunks per module. | Replay still needs a comparison witness for kernel certification. |
| [C04](https://github.com/arnabnandikgp/lean-svm/pull/5) | The actual four-slice writer stages ten words. The decoder reconstructs the signer group when those words survive. A separate theorem derives unsigned checked-transfer balance conservation and privileges. | Assumes appropriate account geometry, distinct keys, successful transfer and the existing runtime policy. Signed transfer effects remain open. |
| [C05](https://github.com/arnabnandikgp/lean-svm/pull/6) | The full count, program ID and all compared bytes are tied to the current return slot. The tests cover shorter and longer replies, a different producer and a changed last byte. | The source of that slot and the sequencing of two real calls still need proof. |
| [C06](https://github.com/arnabnandikgp/lean-svm/pull/7) | Lower binary log fields and execute a separate event adapter. Test base64, multiple fields and no memory writes in the model. | Assumes valid readable slices. The compiler refuses to certify this call. |
| [C07](https://github.com/arnabnandikgp/lean-svm/pull/8) | For the no-rodata path the driver checks a second theorem against the exact entry and supplied bytes. Its negative control uses the right theorem name with the wrong proposition. | This concerns successful runs under the modeled host. Validator conformance, read bounds and resource ceilings remain separate. |

The original `CertifiedElf` success clause gives a halting machine run with zero return code and the same account memory and CPI calls. A selector could satisfy that statement without a theorem about the selected plan it returns. The fork also checks `CertifiedOutputs`, retaining the exact return bytes, producer and ordered host log on the same run. The original failure clause excludes zero status on a halting error path. It does not equate exact error codes or error logs. Both proofs must pass the driver's independent statement and axiom checks.

The first large replay exceeded the laptop's practical memory budget. Separating the lowering modules from the worker count was insufficient. One forward optimization step in `Pilot.Select.consider` still contained 82 blocks. C07 checks its header, groups of four block pairs and the remaining tail with separate kernel declarations. A generic theorem recombines them into the compiler's existing `validateOptStepWithCert` proposition. A five-block regression changes only the last return. The header and first four blocks pass and the tail fails. An isolated run of the 82-block proof passed with `lean -M4200 -DElab.async=false`. This limit applies to that run only. Earlier interrupted replays are excluded from the result.

[Two local lemmas](fork/Boundaries.lean) specialize the components to Rivalt. The vault lemma uses the original ten-byte tag, two domain bytes, two zero bytes and the bump. It assumes the authority and the invocation-time descriptor and slice contents. The quote lemma derives the required buffer separation for the 392-byte layout, with displacement 184 for data and 352 for the producer. It requires the 166-byte return count, a 32-byte producer and the indicated successful runtime operations. It compares the producer against the key visible after the copy. The caller must establish these premises and the identity of that key.

## Signed event comparison

The control's seven successful calls omit 36 events. An early 12,728-byte development build matched all committed events, but produced different pre-rollback traces in four failed calls. It collected while reading each market. Rust [plans across all snapshots first](../../programs/clearing/src/execution/withdrawal.rs) and looks up each shard during collection. The revised [patch](fork/Custody.patch) checks the fixed layout and snapshots, computes availability, then collects and logs in order. The [encoder](fork/Events.lean) uses the two schema-7 discriminators, account identities, quantities, sequences and little-endian fields. The fixed scenario has zero funding, empty initial pools and a one-atom debt per occupied slot.

The final [13,208-byte file](fork/event.sha256) was compared with the [Rust control](rust.sha256) on fresh LiteSVM 1.6.1 banks. All 14 signed custody cases matched on the full compared account state, expected outcome, checked transfer inputs, exact ordered binary logs and their position relative to SPL invocation. This includes **36 committed events** and **31 events on failed calls**. Only the former belong in the committed ledger. Unrelated text logs, timings and compute use are outside this comparison.

| Successful fixture | Rust CU | Event pilot CU | Matching events |
|---|---:|---:|---:|
| Deposit | 12,576 | 2,714 | 1 |
| Deposit with 16 slots | 13,647 | 2,714 | 1 |
| Withdraw without slots | 12,648 | 2,982 | 1 |
| One flat slot | 27,719 | 4,243 | 2 |
| Four longs | 87,754 | 8,044 | 5 |
| Eight mixed | 135,742 | 13,106 | 9 |
| Sixteen mixed | 264,130 | 23,230 | 17 |

The one-atom overshoot, reserve, active session, stale last market and token refusal produced no binary logs. The missing final shard logged 15 collections. Late sequence overflow logged 16 and rolled back the token transfer. The pilot assumes canonical accounts in a fixed order, the specified sizes and a restricted slot shape. It is smaller than the Rust handler and performs less validation. These measurements give no production speedup estimate. The 4,032 selector and 14 maker cases also passed their original projections. Neither projection implements a full trade.

At C07 a second compiler invocation reproduced all 13,208 bytes. Strict replay rejected the 14 memory-copy and two binary-log nodes at the ABI check. The kernel witness scan also rejected both invocation sites. The [C11 comparison](#c11-ordered-binary-events) revisits this file and certifies a separate two-event sender. The experiment does not cover actual indexer replay, Surfpool, Agave, production features or other instructions.

## Reproduce the review

Use a separate checkout of [the compiler fork](https://github.com/arnabnandikgp/lean-svm) at `fc45e971facfa365a2c2be5929f74a7597952189`. Put Lean 4.36.0 and Lake on PATH. Start at the Rivalt root with the locked JS dependencies and the [control artifacts](README.md#reproduce). Adjust these three paths for the local checkouts. Keeping the controls elsewhere avoids replacing the files under test.

```sh
source ops/env.sh
compiler=../lean-svm
pilots=onchain-lean/.lake/build/rivalt-pilots
rust=target/unified-deploy
export LEAN_NUM_THREADS=1
(cd "$compiler" && bash scripts/check-cert-diagnostics.sh)
bash onchain-lean/pilots/probe-fork.sh "$compiler" "$pilots"
```

Run the event experiment separately.

```sh
bash onchain-lean/pilots/fork/check-events.sh "$compiler" "$pilots" "$rust"
```

The [probe](probe-fork.sh) checks the original digests, rebuilds the pilot sources and checks the arithmetic and [call premises](fork/Boundaries.lean) with the fork. It stores separate diagnostic and kernel logs per pilot in a fresh directory. Exit 0 requires three pairs of exact-byte and output certificates. Exit 3 means all three comparisons finished with at least one recognized compiler refusal. A tool error, unexpected proof failure or mismatch is an error even when there are also expected refusals.

The [event experiment](fork/check-events.sh) checks the baseline source digest before applying a zero-context patch to a temporary copy. It requires the reviewed event digest, independent recompilation, the recorded strict and host-call refusals, then the signed comparison. A change to any verdict requires review. The baseline's two acceptance commands remain available independently. Never count a matching refusal as a certificate.
