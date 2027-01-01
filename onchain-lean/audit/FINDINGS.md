# Verification findings

Two source-level details matter for the pilots.

* The [clearing vault](../../programs/clearing/src/lib.rs) uses four signer seeds, `vault_auth`, the little-endian two-byte domain, two zero bytes and the bump. The [pinned helper](https://github.com/aeyakovenko/lean-svm/blob/dca7379d/LeanSVM/CPI.lean#L96-L123) for signed checked transfers assumes three seeds with a different layout. Test a dedicated wrapper using the generic [four-seed writer](https://github.com/aeyakovenko/lean-svm/blob/dca7379d/LeanSVM/CPI.lean#L370-L384). Prove the invocation and signer match. Do not change the vault address to fit the helper.
* [Quote confirmation](../../programs/clearing/src/execution/nominees.rs) passes only read-only book and price accounts to each maker. The return must match the producer, entire request, gross, depth, sequence and anchor. The compiler's return-data setter example alone cannot establish the behavior of a caller reading two sequential responses.

A failed proof remains unresolved until we understand why it failed. A counterexample to a universal promise must meet its premises. Claims about the running program additionally require a reachable program state. Preserve the original proposition, evidence and scope when a narrower claim replaces it.

| ID | Status | Category | Effect |
|---|---|---|---|
| F001 | Open | Compiler | No complete binary verification claim for clearing |
| F002 | Resolved in model | False generalization | A bounded search may refuse a feasible trade |
| F003 | Open at program level | Economic limit | Full payment requires available backing |
| F004 | Open | Runtime assumption | Prior native measurements use a different validator version |
| F005 | Open on original | Observable behavior | Separate adapter matches signed event fixtures. General replay is open. |
| F006 | Resolved on fork | Compiler | Quote replay passes. CPI certification remains under F001. |
| F007 | Resolved on fork | Compiler | Exact selector and output statements checked. Read bounds remain open. |
| F008 | Open on originals | Compiler | Both C13 revisions reached binary verification. |
| F009 | Resolved on pilot | Execution | First risk-page projection omitted funded cash. Admission also missed the reservation witness rule. |
| F010 | Open in automation | Compiler | Two generated source comparisons and the recursion limit require explicit proof support. |
| F011 | Resolved in Lean writer | Custody | The first cross adapter omitted the settlement write. |

## F001 · Calls to other programs

**Question.** Can the pinned compiler carry every executable Lean theorem to the exact sBPF bytes?

[Upstream audit](https://github.com/aeyakovenko/lean-svm/blob/dca7379d/AUDIT.md#not-covered) excludes cross-program calls from automatic kernel certification. The [compiler check](compiler.sh) exercises a supported example, alternate bytes and the upstream unsupported call. This is a compiler limitation. No Rivalt execution is tested by these fixtures.

Keep the pin for source development. The [fork review](../pilots/COMPILER.md) covers the transfer fixtures at C08 and C09, the original Quotes artifact at C10 and the isolated event sender at C11. Each proof has its own compiler revision and host premises. Require exact artifact proofs and discharged assumptions for the full handlers and final binaries before extending any public guarantee to compiled code.

## F002 · Feasibility does not imply execution

**Rejected claim.** If the allowed plans include a feasible winner with all required pages, Strict Best always fills.

[The five-check witness](../Venue/Witnesses.lean) fixes two sell lots, cash 501, maker funds 275/275/555, prices 2499/2500/2501 and minimum proceeds 4995. The supplied list requires five admission checks against a budget of four. The unrestricted model finds the first/third split with proceeds 4999. This is also a [previous host comparison](../../formal/README.md#fv07e--selection-through-financial-admission). It does not estimate live fill frequency.

Retain the bounded search, distinguish budget exhaustion from infeasibility and preserve missing-page refusal. The alternative of widening the budget requires measurement and a separate routing decision. PR 4 must connect the model to actual enumeration, pruning, ties and atomic writes.

## F003 · No new capital

**Rejected claim.** Every debt can always be discharged in full without additional funds.

[Without capital](../Venue/Witnesses.lean) leaves 46 and 70 after spending 24 once on debts of 70 and 70. Even the one-atom case with zero available refutes unconditional full payment under conservation. The [earlier native case](../../docs/verification/venue-followup.md) includes an additional deposit of 116. It cannot establish progress without that deposit.

Preserve unpaid obligations, unrelated backing and the existing source order. Show what can be released or reduced without a refill and what remains blocked in PRs 5–6. Establish which states actually permit a complete exit. Recapitalization, permanent impairment and changed priority have distinct consequences. No new policy is selected.

## F004 · Runtime model

The [compiler assumptions](https://github.com/aeyakovenko/lean-svm/blob/dca7379d/AUDIT.md#then-what-is-assumed) and the [native harness](../../docs/operations/validation.md) use different Agave baselines. Compare the active features, loader, account access, runtime checks and call behavior. Select one target and replay both builds there before drawing comparative conclusions in PR 2.

## F005 · Committed events

At the [pilot revision](../pilots/README.md), a deposit of 20 on an empty portfolio with 200 trader cash, 250 active and 260 in the vault gives the same resulting accounts and SPL transfer on both banks. Rust logs one Anchor event. Lean logs zero. The 16-collection withdrawal misses all 17 events. This affects the application and replay contract even if balances match. The pin models some costs for `sol_log_data` but we found no corresponding Lean source intrinsic and lowering. Require byte-identical ordered events and replay on the successful instruction. Failed transactions can log before rollback. Do not derive commits from those logs.

The [C11 sender](../pilots/COMPILER.md#c11-ordered-binary-events) proves the exact input slices and order of two emitted records under the modeled host. The complete event adapter passes strict lowering at C11. Its frame and host memory checks still fail. Keep the original program and seven failures as controls.

## F006 · Sequential calls

For the [quote program](../Pilot/Quotes.lean) the compatibility check including static spills succeeds. Strict replay reports `Strict lowering certification failed for Pilot.Quotes.entry: replayed lowering certificate rejected`. The selector alone passes strict validation. The failure precedes kernel proof generation. It does not identify a particular syscall as the cause. A synthetic one-lot buy at 2,500 plus one at 2,501 returns 5,003 including fee in LiteSVM. Preserve those effects, reduce the failing source, then seek an upstream fix or a verified formulation. Kernel support for CPI and reading return data is an independent requirement under F001. Keep the production handler and the original acceptance conditions.

In the [compiler fork](../pilots/COMPILER.md), a two-input comparison reproduces this boundary. The failed node in the full caller is `sol_memcmp_` at node 931. C03 admits the comparison through the checked stack ABI. The same binary passes strict validation. F001 and the reply and comparison host witnesses remain open.

## F007 · Selector buffers

The [first pilot CI run](https://github.com/arnabnandikgp/rivalt/actions/runs/52018175870/job/160836053559) at `3b539510` validated strict lowering for [Select](../Pilot/Select.lean) and then rejected the exact 4,040-byte ELF. The kernel driver reports `a load or store of a buffer is not shown to stay off the stack cell`. This applies even without CPI. It is a program-level proof gap. There is no failing trade input implied by this message.

The [certificate generator](https://github.com/aeyakovenko/lean-svm/blob/dca7379d/LeanSVM/Compiler/CertDump.lean#L960-L984) groups layout, frame, spill, arity and allocation checks behind this diagnostic. It does not localize a single failed check. A separate [restriction on stack allocations](https://github.com/aeyakovenko/lean-svm/blob/dca7379d/LeanSVM/Compiler/AllocHostSafe.lean#L18-L30) excludes setting return data with that allocation path. Select allocates an 88-byte workspace and returns 72 bytes. Retain the result contract. Isolate the failing check and establish both the frame proof and support for the returned buffer. A version discarding the result would not settle this finding.

The same run obtained no automatic read-bounds certificate for either Select or Custody. Quote replay stopped earlier. [The observation job](../pilots/check.sh) records the three distinct refusals. The certification gate still requires three checked theorems. Account bounds and the runtime assumptions remain separate obligations.

At [fc45e97](../pilots/COMPILER.md), the fork checks both the ELF and successful output statements against the same 4,040-byte program. The exact 72-byte return is included under the modeled host. The general source algorithm, input bounds and full execution contract remain separate. The original pin and its expected refusals remain unchanged.

## F008 · Custody helper boundaries

The [C12 replay](../pilots/COMPILER.md#c12-custody-and-the-port-decision) checked the same four supplied files on one revision. The original and event-bearing custody programs both failed the frame preflight. The [diagnostics](../pilots/fork/c12.txt) identify unresolved loads and nested calls. The event variant also lacks a checked 32-byte source for the copied margin key. Both log descriptor checks pass there.

The [collector proof](../pilots/fork/CustodyCollect.lean) derives the correct serialized indices and preservation of headers on successful calls under the fixed pilot layout. The compiler needs evidence at the point of each instruction, including prefixes of calls that ultimately fail. Carry pointer contents through writes and helper calls, tie the dynamic cursor to the serialized walk, and discharge both invocation sites. Recheck the exact files and the signed cases. Keep the broader handler obligations open.

### C13 disposition

[Two revised sources](../pilots/c13/README.md) passed the frame and invocation gates with the same C12 compiler. For example, the event sender copies the margin key from 32 bytes at a fixed offset in the caller's context. It no longer reloads a pointer from a mutable scratch word. The transfer checks the participating lengths against their parsed values. This preserves the original control and adds a rejection if a length has changed. The pilot handles both calls without assuming a particular SPL response. Only the event-bearing file passed the log comparison. Both exact-file checks passed, including a separate application of the successful-output theorem to the event entry's admission conditions.

Keep the original refusal, automatic read bounds, general pointer recovery, full financial postconditions and complete signed execution open. The local evidence establishes a workable layout for the pilot. It does not certify arbitrary helper graphs or either release program.

## F009 · Signed fill effects

**Observation.** The first C14 implementation matched two maker calls and eight binary records, yet the three changed risk pages differed. The cell contains scaled funded cash. Schema 7 also carries a separate whole-atom word for each offset. The initial pilot wrote only the scaled value.

The first reservation comparison also surfaced a discrepancy. A flat trader with 1,000 cash, 978 reserved, a fee of one, initial margin of 20 and adverse mark difference of one meets the numerical limit exactly. A synthetic reservation without a live order still fails [movement planning](../../programs/clearing/src/execution/membership.rs) with 6012. At 979, routing already fails with 6026. The analogous maker boundary is 588 and 589 at 600 cash. These synthetic rows do not establish reachability through the production handlers.

**Resolution.** [C14](../pilots/c14/README.md) updates both cash representations. On the flat no-order path it checks for unsupported reserves on selected positions after testing admission and before any maker call. The [harness](../../tests/rpc-contract/lean-execution.ts) checks whole pages, the separate cash field, exact errors and ordering. The Rust logic and economic rules are unchanged. Live order state and general membership updates remain open.

## F010 · Source comparison for generated trade blocks

**Observation.** On C12 the exact 20,000-byte C14 file passed strict diagnostics. The automatic kernel run built 170 support modules. The final module failed while comparing the selector and the risk-page insert with their generated blocks. Three deeply nested applications also hit the default recursion limit. Neither successful execution nor a failed comparison establishes that the generated programs agree or disagree.

**Disposition.** [Two proof steps](../pilots/c14/complete.py) supply subtraction by zero and split long from short before comparing page addresses. Two applications still exceeded the recursion limit at 65,536. Marking `liftStep` locally irreducible for the event proofs let Lean compare its arguments without expanding the full action. The separate final module passed with the same declarations, definitions and program bytes. The [check](../pilots/c14/check-c14.sh) retains the original refusal. Automatic generation remains open until the same file passes without pilot-specific proof edits. Reproduce both comparisons against upstream's changed join tactic before proposing a compiler change.

## F011 · Settlement balance on withdrawal

The first cross withdrawal on top of `a5db1d77` reused the nine-account writer. The arithmetic plan included the collection but the writer left the settlement field unchanged. In the signed `cross-1` case a 200-atom margin pays a one-atom debt and withdraws 199. Active moves from 250 to 50, fees stay at 3, settlement must go from 2 to 3 and the vault from 260 to 61. Rust wrote 3. The original Lean writer would leave 2 at offset 60 and overstate unallocated backing by one.

Write the whole planned settlement balance once. [ledgerReadback](../Venue/CashWire.lean) proves that all three written words read back correctly and that the header, length and fees are preserved for every 76-byte ledger. The [signed replay](../../tests/rpc-contract/lean-cash.ts) retains the case. Rust and the economic contract were unchanged. The writer proof assumes the correct input projection and planned balances.

## F012 · Owner program bounds

**Claim tested.** The [owner comparison](../program/check-engine.sh) could produce an exact binary certificate on the C12 merge at `bfc8ff5a`. The five-instruction build at SHA-256 prefix `200e86665c9c` passed 86 signed cases. The kernel generator could not establish separation of a buffer from a stack cell. Adding sorted membership insertion with a memory-set call hit an unsupported syscall instead. Explicit stores for the new slot remove that dependency.

**Still open.** Rebuild the [current six-instruction version](../program/owner.sha256) with `--kernel`. The supplied ELF and strict diagnostics pass. The first spill rejection is the eight-byte store at block 59 step 1 of the entry function. The checker tracks the account cursor but cannot discharge the frame condition. The host and emitted checks also fail. Automatic read bounds are absent. The separate signed replay includes the single transfer of 37 from 200 to 4. Successful execution does not establish the universal memory property. Preserve the failure and require a checked derivation before claiming the executable is verified. No production change or compiler relaxation.

## F013 · Membership event on a flat release

The first isolated release model on top of `6a9a0af2` expected no membership event when both page endpoints were absent. In the signed [release-flat fixture](../../tests/rpc-contract/lean-admin.ts), the child has 50 funded atoms and no exposure. A release of five leaves 45, takes the parent from seven to 12 and increments its sequence from one to two. Rust also emits a membership event with both endpoints empty before the cash event. Skipping this event broke the ordered event comparison even though the balances agreed.

[changeLog](../Venue/Release.lean) now emits both endpoints. `noPageEvent` checks the empty fields. A separate one-tick debt case with the ledger sequence exhausted reaches the collection and membership logs before failing with 6010. The fixture checks their attempted discriminators, the restored account images and the absence of committed effects. Treating all failed transactions as log-free would lose this distinction. Full attempted event encoding and error order remain open. No changes to Rust or payment priority.

## F014 · Governance program bounds

The [governance build](../program/Govern.lean) on top of `51a95ae1` with compiler `bfc8ff5a` tests whether the second program can produce a kernel certificate. The original 9,720-byte file passes supplied-file, translation and strict diagnostics. The signed comparison includes the change from 500 to 501 maintenance basis points at revision five. The source writes two bytes at market offset 81. The compiler cannot discharge frame separation for this store at function 7, block 21, step 0. The emitted buffer check also flags a 36-byte copy. The separate kernel run fails at the stack-cell check. No read-bound certificate was obtained.

[Rebuild](../program/check-engine.sh) with `--kernel` to retain both diagnostics and both kernel attempts even when one fails. Preserve the exact file and the failure. A successful signed replay or a lowering certificate does not establish the memory property. No compiler or clearing changes.

The prefix and refusal fixes in [GovernWire](../program/GovernWire.lean) produced [a new digest](../program/govern.sha256). The 12,008-byte ELF `01729514` passes lowering, 70 optimization steps and refinement. The separate kernel proof still fails at `renderCursorCertModule` on stack cell separation. Read bounds are uncertified.

## F015 · Rent remaining after a successful call sequence

The first rent model on top of `a8aa538c` accepted domain creation when a funded System payer could cover all three creates and the handler accepted. The smallest positive remainder exposed a missing runtime condition. With the local rent schedule the domain costs 1,066,800 lamports, the token vault 1,488,440 and the ledger 1,036,320. The [signed comparison](../../tests/rpc-contract/lean-admin.ts) commits at 3,591,560 lamports, leaving zero. With one more lamport, all four calls execute and the instruction succeeds, but the bank reports `TransactionErrorInsufficientFundsForRent` on the governance payer. No created account survives. The first exempt positive remainder is 650,240 lamports.

[Rent.finalize](../Venue/Rent.lean) checks the empty System payer after calls and retains the attempted trace on rollback. The regression compares exact debit, zero, one, the last nonexempt and first exempt positive remainders, plus a one-lamport shortfall at each debit. Checking just the instruction result would miss this distinction. The rule assumes a previously exempt, distinct creation payer, fresh destinations and a separate fee payer. Other transaction contexts remain open. No Rust or economic rule changed.

## F016 · Governance version errors

At `04039faa`, the two signed programs agreed on primary governance cases. A new [fixture](../../tests/rpc-contract/lean-admin.ts) called `maintenance-version-protocol` changes only the protocol version byte from 7 to 6 before requesting maintenance of 600 bps at revision 5. Rust returned `Fault::Version` (6004). The Lean program returned `Fault::Domain` (6002). Both refused. The theorem for refusal before a valid context established absence of a commit and left the precise diagnostic open.

The [Rust constraints](../../programs/clearing/src/inputs.rs) also group the maintenance state version with live status under `Fault::Market` (6007). The two other market mutations use 6004 on that same record. The [Lean program](../program/Govern.lean) now selects the code by instruction and uses 6004 for the snapshot market ID check. No Rust behavior, authority or economic rule changed. Comparing only the final account images would have hidden this difference.

The [version result](../program/GovernInput.lean) covers a properly headed record with an incorrect version. The independent [receipt calculation](../../tests/reference/governance.py) and both signed banks agree on all 89 governance cases, including the nine new context checks. Multiple concurrent account faults and general framework error ordering remain open. The rebuilt 9,744-byte program has [a new digest](../program/govern.sha256). Repeating the binary proof on compiler `bfc8ff5a` still failed at frame separation, including the two-byte store at market offset 81 from [F014](#f014--governance-program-bounds). Read bounds remain open.

## F017 · Creation rent schedule

The first creation build on `2326be18` assumed a rate of 3,480 with a threshold of 2.0 or a rate of 6,960 with a threshold of 1.0. The signed `initialize_protocol` case refused with invalid account data while Rust created a 42-byte record with 863,600 lamports. The local bank exposed a rate of 5,080 and a threshold of 1.0. The debit is (42 + 128) × 5,080. A second hardcoded rate would bind replay to one bank.

[Create](../program/Create.lean) reads the sysvar and restricts the supported threshold, rate and space. [CreateRent](../program/CreateRent.lean) proves exact agreement with both rent calculations in this range and refusal outside it. All 66 original signed comparisons matched after that change. The expanded [creation replay](../PHASE2.md#account-creation-program) now covers 1,119 cases. Other rent schedules remain unqualified. No clearing or economic change.

## F018 · Creation binary bounds

The [creation program](../program/create.sha256) on compiler `bfc8ff5a` passed lowering and refinement. The separate kernel run stopped at the check for separation between buffer accesses and stack cells or the placement of CPI account information in a stack buffer. Diagnostics accepted `emitted.buffers` and rejected `cell.spill` and `emitted.host`. There was no read-bounds certificate. The diagnostic alone does not identify which memory premise failed.

Reproduce with [the engine check](../program/check-engine.sh) and `--kernel`. Preserve the failed attempt alongside the signed comparisons. The debit theorem establishes neither binary memory bounds nor the effect of the invoked programs. No change to the compiler pin.

## F019 · Registry binary bounds

The original registry binary `a05e1558` on compiler `bfc8ff5a` passed lowering and refinement. The [kernel run](../program/check-engine.sh) with `--kernel` stopped at the buffer and stack cell check. Diagnostics rejected `cell.spill`, `emitted.spill`, `emitted.host` and `emitted.buffers`. The first reported spill was a byte store in function 10, block 15, step 7. The diagnostics also report 32-byte copies. No read-bounds certificate was available.

The [signed entry](../program/register.sha256) at `5ea21581` passed lowering and refinement with the same compiler. The kernel again stopped at stack cell separation. Diagnostics rejected spill, host, log field and buffer checks, including two emitted memory copies. Read bounds remain uncertified.

The [source scan](../program/RegisterFlat.lean) and [directory update](../program/RegisterProof.lean) require specified input images. Neither establishes the emitted program's buffer bounds. Keep the binary claim open pending evidence for the same file. No change to the compiler pin or clearing.

## F020 · Funding buffer checks

In the first observation build on `4653eba7`, compiler `bfc8ff5a` could not establish a known destination for a 16-byte copy to the boundary price at offset 67 + 4 × maker count. The [local program](../program/Observe.lean) checks the 32-maker ceiling at the point of use and stores the fixed fields by word. [The offset proof](../program/ObserveProof.lean) bounds the 88-byte suffix by the 283-byte record. Replaying funded marks with one, two and 32 makers covers deadlines before and at acceptance. No change to the compiler or the Rust layout.

The [rebuilt program](../program/observe.sha256) passes lowering and refinement. The separate [kernel check](../program/check-engine.sh) still stops at buffer or stack cell separation. Diagnostics reject `cell.spill`, `emitted.spill`, `emitted.host` and `emitted.buffers`. One reported copy length ranges from 25 to 17,179,869,205 even though the source parameter check limits the count to 32 and the maximum length to 153. There is no read-bounds certificate. The arithmetic result alone cannot establish that the emitted code respects the same bound.

## F021 · Activation binary bounds

The [activation program](../program/activate.sha256) on compiler `bfc8ff5a` passed lowering and refinement. The [kernel check](../program/check-engine.sh) stopped at separation of a buffer access from a stack cell. Diagnostics accepted `emitted.buffers`, rejected `cell.spill` and `emitted.host`, and reported eight-byte loads at offsets 0, 8, 16 and 24. There is no read-bounds certificate. The 57 signed matches and conditional transition proof leave the binary claim open. No change to clearing or the compiler pin.

## F022 · Funding depth at the price limit

The first wide [fixture](../../tests/rpc-contract/lean-admin.ts) on `0da236b9` expected a positive 12.34% premium near the maximum price to succeed under a 25% deviation cap. At a price of 999,999,999,999,999 and a target of 10¹⁵ atoms, the minimum 1,000,001 lots were quoted at 1,123,401,123,399,999 atoms. The average price exceeded 10¹⁵ subatoms per lot. Rust correctly returned 6029. Even one lot priced a unit above the absolute ceiling must fail independently of the deviation limit.

Retain the refusal and use 800,000,000,000,001 for successful wide premiums of both signs. The 12 additional cases assert a scaled numerator of at least 2¹²⁸ and include one excess lot with adequate reported depth. The [fractional reference](../../tests/reference/funding_receipts.py), host and signed programs agree. This corrected a test expectation. No economic rule changed.

## F023 · Funding program certification

The first finalization build on `0da236b9` failed strict replay in `decideEpoch` when the compiler encountered `UInt8.decEq` on the returned outcome. [Fund](../program/Fund.lean) uses a 64-bit internal value for the three reasons and narrows only for the one-byte event field. Exact event comparisons cover all three. No compiler or wire change.

The earlier `98007534` build passed lowering and refinement. The [current entry](#f045--funding-selector-and-prefixes) retains the kernel limitation. The [kernel check](../program/check-engine.sh) on `bfc8ff5a` failed buffer and stack cell separation. Diagnostics rejected spill, host, log fields and buffers. No read-bounds certificate was available. Retain this limitation separately from the arithmetic proofs and signed evidence.

## F024 · Portfolio cursor and cash binary

On the local working tree over `de963c0b`, a shard address loaded from a temporary pointer table could not justify a two-word pool credit. The C12 fork at `bfc8ff5a` rejected that destination in the spill check. One expanded table variant consumed 13 GiB in the compiler and was stopped. [Collect](../program/Collect.lean) instead scans for the PDA, replays the cursor walk by index and bounds the returned address for the largest record (88 bytes of header plus 243 bytes). This keeps unordered lookup and the checks on the full input. The reversed 16-market case and missing last shard remain in the [driver](../../tests/rpc-contract/lean-cash.ts).

The [29,064-byte program](../program/cash.sha256) passed lowering and refinement and matched 48 signed messages against Rust, the host and the reference ledger. Its entry frame is 184 bytes with zero heap allocation. The separate `--kernel` run on the same file failed the cursor certificate check for stack-cell separation or CPI account-info placement. Both intermediate and emitted diagnostics rejected spill, host, log fields and buffers. Read bounds are uncertified. The address guard alone does not establish valid reads. Keep the certificate and runtime obligations open.

## F025 · Isolated release binary

On the local tree over `b37b6fc4`, the C12 compiler at `bfc8ff5a` could not bound the whole-atom page store after an offset reload or the second event member after a variable-length first member. [Tick](../program/Tick.lean) checks the reloaded offset before the store. [Release](../program/Release.lean) checks matching membership presence. Release preserves quantity and order state, so the two supported event lengths are 89 and 237 bytes. Both sizes are checked against Rust and an independent ledger. No wire or economic change.

The [35,600-byte program](../program/release.sha256) passed lowering, optimization and refinement with a 136-byte entry frame and zero heap allocation. All 52 signed cases matched. The separate `--kernel` check failed buffer and stack-cell separation. Diagnostics rejected spill, host, log fields and buffers at both stages. No read-bounds certificate was available. The signed matches and arithmetic lemmas leave those obligations open.

## F026 · Extra accounts on cash instructions

At `7f849931` the signed suite covered canonical deposits and clear withdrawals. Rust applies `local_only!` to both and requires exactly nine accounts. The Lean host also refused unused accounts. The compiled Lean adapter admitted a one-atom deposit with a tenth unused account and invoked Token. Rust refused with 6000 before the call. A one-atom withdrawal from an empty portfolio with the same extra account reached the Lean portfolio path and returned 6028. Rust returned 6000.

The [cash entry](../program/Cash.lean) now selects the withdrawal path from the session, reservation and up to 16 slots. Deposits and clear withdrawals require nine accounts. [CashWitness.extra](../program/CashWitness.lean) proves the exact 6000 result after common admission for matching selectors and 10 to 73 serialized accounts. [Signed cases](../../tests/rpc-contract/lean-cash.ts) also include a full 16-slot clear withdrawal with and without the extra account. The former refuses before Token and the latter commits. Rust and its policy are unchanged.

On C12 at `bfc8ff5a` an intermediate boolean result failed the strict lowering replay at a fallible return. The [word flag](../program/CashFlat.lean) agrees with the owner emptiness predicate after the session check. The revised 28,968-byte file passed strict lowering, optimization and refinement. Its entry frame is 184 bytes and heap allocation is zero. The separate kernel run on digest `33f37443` still failed at stack-cell separation or CPI buffer placement. Both sets of diagnostics rejected spill, host, log fields and buffers. Read bounds remain open.

## F027 · Canonical risk records in the withdrawal reader

**Open assumption at `90dba79b`.** The [reference loader](../Venue/RiskWire.lean) requires the final byte of the 243-byte risk record to encode a Boolean. This is the [Rust field](../../programs/clearing/src/inputs.rs) `isolated_default`. The [withdrawal snapshot reader](../program/Collect.lean) checks identity, revision, freshness, settlement status and rate bounds. It does not inspect byte 242.

For a single selected risk image, the two valid encodings are 0 and 1. A value of 2 is outside the reference decoder's domain. [The reader equivalence](../program/CollectDirectory.lean) keeps this exact condition visible alongside the source checks. The result does not establish that any noncanonical image can be produced by a valid protocol transition. The signed cases on ordinary accounts also cannot establish that invariant.

Keep the stronger reference check. To discharge this condition, prove canonical initialization and preservation across all allowed writers, or add a matching decode check to the experimental reader and requalify the changed executable against Rust and the independent reference. No change to the financial rule or executable is part of this checkpoint.

## F028 · Cancellation mandate

**Rule decided, implementation difference open at `9dcb58b7`, local-unified.** The [instruction contract](../../docs/design/03-instructions-and-transactions.md) assigns separate trade and cancellation permissions, masks 1 and 2. The claim that a successful grant enforces that separation at cancellation does not follow from the stored bytes. Both [cancellation entries](../../programs/clearing/src/lib.rs) call [the same routine](../../programs/clearing/src/execution/resting.rs). Its direct authority check uses the same trade mask as order initialization. Expiry and proven breach have separate rules.

Consider a healthy, live order with one funded atom reserved. Take a current delegate distinct from the owner and hold the rest of the order checks fixed. At the direct authority check the two policies disagree for single-purpose grants.

| Granted mask | Written cancellation rule | Current shared Rust check |
|---|---|---|
| 1 | No | Yes |
| 2 | Yes | No |
| 3 | Yes | Yes |

The [independent accounting test](../../tests/reference/test_durable_intents.py) creates a healthy one-lot position and a live reduce-only order. The owner’s cancellation releases exactly one atom once. Cash remains 39, the position remains one lot and eligible collateral rises from 38 to 39. The independent ledger also reads grants from trader margin bytes for all eight trader masks and checks cancellation, expiry, replacement, revocation and rollback. This is model evidence. The table compares source rules. Signed grant fixtures check what gets stored and do not exercise later cancellation.

The [owner chose separate flags](../../docs/DECISIONS.md#29-december-2026--separate-direct-cancellation-from-trade-delegation). The [Lean cancellation predicate](../program/BankCancellation.lean) uses the actual grant readback for the direct path. The [other readers](../program/BankCurrent.lean) still check their own scopes. This proof does not change Rust. Keep parity open on the original Rust pin.

[PR #429](https://github.com/arnabnandikgp/rivalt/pull/429) isolates the approved correction at `9958e4c0`. The [signed fixture](https://github.com/arnabnandikgp/rivalt/blob/9958e4c0/tests/rpc-contract/cancellation-mandate.ts) checks all eight masks, replacement, revocation, expiry, keeper cancellation, tick membership and revision rollback for individual cross and packed isolated orders. The corrected local-unified Rust bank accepted 42 grant changes and 18 cancellations or expirations. It refused 18 initial requests and 18 repeated revisions. Four identical signed messages against the previous Rust bank confirmed the differences for masks 1 and 2. [All six checks](https://github.com/arnabnandikgp/rivalt/actions/runs/52781917638) passed. These are separate Rust controls. The original comparison ELF remains pinned here. The two Lean cancellation entries and signed replay against the corrected Rust remain open.

## F029 · Maintenance refusal priority

At `7c12c2cc`, [the error specification](../program/BankSchemaRevision.lean) and the Python model tested risk version before live status. Start with the [maintenance fixture](../../tests/rpc-contract/lean-admin.ts) at revision 5, request 600 bps and change just the status from 2 to 1 and risk version from 7 to 6. In a signed comparison (`inactive-before-version`), [Rust](../../programs/clearing/src/inputs.rs) returned 6007 for the non-live market. Lean binary `7b65df17` returned 6004 for the risk version. Both refused. The previous 89 single and combined governance cases missed this ordering. Agreement between a proof and the reference had not established agreement with the Rust account checks.

The [Lean entry](../program/Govern.lean) now checks live status after the state constraints and before risk, as does the [independent model](../../tests/reference/governance.py). Changing the shared market reader would also restrict instructions that legitimately use inactive markets. The check is specific to maintenance. [GovernRisk.inactive](../program/GovernRisk.lean) proves 6007 from the serialized image after authority and market checks without requiring a valid snapshot. [GovernCommit](../program/GovernCommit.lean) still covers the earlier authorized refusal domain.

The focused `--governance` run with rebuilt Lean binary `d457f426` and unchanged local-unified Rust matched the original 89 cases and six supplemental refusals, including a non-live market paired with either a bad version or a wrong risk market ID. Both banks used identical signed messages. The host matched decisions and effects. Python and both banks also matched exact errors. These results cover initialized accounts with the fixture ownership, privileges, address witnesses and clock. General framework errors remain open. Lowering and refinement passed. The [F014](#f014--governance-program-bounds) stack separation failure and missing read bounds persist.

## F030 · Coverage in the closing fixture

During development of `--closing` on `250d02c3`, the new fixture expected error 6032 one second before grace with a valid mark and 47 stored seconds of a 60-second period. Its accumulator had a nonzero sequence and an acceptance time one second before close. Rust committed. The claim that this input had insufficient coverage was wrong. [Integration](../Venue/Epoch.lean) adds the last held second even at zero rate. The result has 48 covered seconds and meets the exact 80% cutoff. The same mistake would affect the hourly case.

Keep the hold rule and the expected economic result at each cutoff. The [fixture](../../tests/rpc-contract/lean-admin.ts) stores one second less than the desired closing total and sets the integral to match that prefix. A held rate of one quarter of the rate scale supplies the final second. At 46 stored seconds the close has 47 and must wait. At 47 it has 48 and can use the timely mark. The independent ledger computes the duration separately. The corrected 24 sequences matched both banks, host and ledger on 112 messages. This is a test construction correction. No protocol change or economic decision was needed. The initial accumulator and address witnesses are still supplied inputs.

## F031 · Signed grace deadline in the funding reference

The independent Python receipt at `dde10cb0` predicted a wait (6032) whenever a missed close preceded the grace deadline. With the 60-second schedule, an empty accumulator, matching epoch 1, a valid index, deadline `2^63 - 10` and clock `2^63 - 1`, the ten seconds of grace would end at `2^63`. [Rust](../../crates/financial-core/src/funding.rs) performs checked addition first. The clearing instruction and compiled Lean both returned arithmetic error 6010, with no event and full rollback. The Python calculation used an unbounded integer and returned 6032. The [source proof](../program/BankDecisionCode.lean) distinguishes the same cases.

Correct the [reference](../../tests/reference/funding_receipts.py) to check signed range before comparing the clock. Changing the protocol to saturate the addition or to wait forever would alter behavior. The [signed regression](../../tests/rpc-contract/lean-admin.ts) uses exact integer timestamps at both grace and rollover limits. When grace ends exactly at the signed maximum, a clock one second earlier still gives 6032. At equality grace passes and the *next epoch* overflows (6010). If the next epoch ends exactly at the maximum, the empty close succeeds. Both schedules matched the corrected model. The test uses supplied local accounts and synthetic clocks. It makes no claim that such a clock occurs in deployment.

## Review rule

For each new finding record the exact statement, assumptions, revision, smallest example, affected guarantees, alternatives, decision and reason, proof or regression and remaining dependencies. Keep unresolved work visible. A proof difficulty may need a lemma. A code discrepancy needs independent ledger evidence. A wrong specification needs review. An architectural change that affects payout, liquidation or collateral requires an explicit owner decision and a record in [Decisions](../../docs/DECISIONS.md). Continue independent work while the affected claim stays open.

## F032 · Two-account argument length

**Implementation difference.** On the working tree over `d34b2f07`, the local-unified Rust bank accepted a signed empty-margin close with one extra zero byte. The margin had zero cash, zero slots and revision zero. Rust set closed to one and revision to one. The strict Lean owner binary `e643e786` returned `InvalidAccountData` and left both fields zero. An otherwise valid signed delegate grant plus a zero byte also committed in Rust and refused in Lean. The former claim of agreement applied to canonical tuples only.

Anchor 2.0.0-rc.2 dispatches by discriminator. The zero-argument handler consumes no argument bytes, and the observed fixed-size grant decoder accepts a suffix. [OwnerWire](../program/OwnerWire.lean) now reads the two prefixes by tag. It keeps the full signed length for the receiver pointer and rejects short requests. [The host](../Venue/OwnerEnvelope.lean) and [Python](../../tests/reference/owner.py) decode the original inputs independently. No Rust, IDL, signing or client policy changed.

Reproduce with the signed `--retirements` suite in [check-engine.sh](../program/check-engine.sh). Prefix cases include total length 49 for the retirement selector, plus a nonempty margin and an expired grant. All 179 cases matched on the revised `ae95b2de` binary and unchanged Rust, including the exact whole account on success or refusal. The 4,118 baseline outcomes also matched. The six owner CU maxima rose by 10–23 CU. C12 at `bfc8ff5a` verified lowering, optimization and refinement for 13,944 bytes with a 112-byte entry frame and zero allocated heap. The separate kernel check still failed to establish buffer separation from stack cells. Diagnostics rejected spill, host, log fields and buffers before and after emission. Read bounds remain uncertified.

## F033 · Extra owner accounts

**Implementation difference.** At `f5b4976c`, give the signed empty-margin close one extra read-only key and a live trader margin with one cash atom. The local-unified Rust bank returned 6000 and the experimental Lean binary `ae95b2de` returned 6006. Both refused without changing the account. The earlier arbitrary-count proof established refusal and rollback only. Its exact error claim covered initialized pairs.

[OwnerWire](../program/OwnerWire.lean) now checks the first two accounts before refusing the extra key. [The proof](../program/BankWireWrongCode.lean) gives 6005 on inactive margins and 6000 on active margins even when the close would fail for cash or the grant has expired. This holds for initialized original leading slots, the retirement selector or a complete grant prefix and any positive number of additional slots. The host and independent reference record the same order. Production is unchanged.

Reproduce with `--owner-counts` in [check-engine.sh](../program/check-engine.sh). All 32 signed cases agreed across the banks, host and reference, including exact original bytes on refusal. The 4,118 baseline, 17 pair and 179 retirement cases still matched on `e1c2a8ec`. Owner baseline maxima rose by 9–73 CU. C12 at `bfc8ff5a` passed lowering, optimization and refinement for 14,640 bytes, a 112-byte entry frame and zero allocated heap. The separate kernel check still failed at stack-cell separation. Read bounds remain uncertified.

## F034 · Owner framework errors

**Implementation difference.** At `311c0d5c` send the retirement discriminator with no accounts. Local-unified Rust reports `NotEnoughAccountKeys`, whereas the experimental `e1c2a8ec` returned `InvalidAccountData`. With a signed owner and read-only margin Rust returned 2000 instead. The previous decision proof established refusal but did not identify every framework code.

[OwnerWire](../program/OwnerWire.lean) now preserves the errors for missing accounts, a duplicate second slot (2040), writability (2000), another program, a wrong record, missing signature and a different signer. The proof [derives the first error](../program/BankWireFramework.lean) from serialized fields. The [header lemma](../program/BankWireHeader.lean) proves equivalence of successful authorization to the prior source check. The signer comparison assumes a valid initialized margin whose stored owner seeded its address. This does not claim arbitrary corrupt records decode like Anchor.

A short grant with valid accounts reported `InvalidInstructionData` in Rust, even with an extra account. Inactivity and framework errors came first. The adapter uses internal width zero for incomplete grants and preserves the full wire length to locate the program ID. Run `--owner-layouts` in [check-engine.sh](../program/check-engine.sh). Both banks, Python and the host agreed on 80 refusals, including every length 8–48, competing errors and suffixes on both selectors. Maxima were 405 bytes, five keys, 1,794 Rust CU and 1,810 Lean CU. The 4,118 baseline, 17 pair, 179 retirement and 32 count comparisons also passed. No production code changed.

The strict compiler rejected earlier control flows with inconsistent inline return locations. The single width decision passed lowering, optimization and refinement at C12 for `5751fc09` (15,624 bytes, 112-byte entry frame, zero allocated heap). The separate kernel certificate still fails on stack-cell separation and read bounds remain uncertified.

## F035 · Source audit checklist depth

**Tooling limit.** [Run 52546004190](https://github.com/arnabnandikgp/rivalt/actions/runs/52546004190) built 865 modules at `f5b4976c`. The code generator hit maximum recursion depth in the single `CheckOwner.lean` command before replay. Split the required theorem names into independent commands of at most 160 source lines each, preserving name order and membership. The module scan and allowed axiom list are unchanged. Run the same `--proofs-only` gate and require both the statement comparison and fresh replay. A successful module build alone is insufficient.

## F036 · Isolated retirement layouts

**Implementation difference reproduced and repaired in the experimental owner program.** On the schema-7 `local-unified` banks at `d07c54d2` (Rust `7a650df2`, experimental owner `5751fc09`), sign `close_isolated_position` for an empty, active child with one child on the parent and room for one generation and revision increment. Both banks commit the eight-byte form. Extend the same instruction by one zero byte. Rust still commits while the Lean program returns `InvalidAccountData`. Instead, keep the eight bytes and append one read-only account. Both refuse, with Rust returning 6000 and Lean returning `InvalidAccountData`. With one atom of child cash, the Rust outcomes on the extended forms are 6012 and 6000 respectively. The Lean bank returns `InvalidAccountData` on both.

Reproduce on `853223de` with `node --import tsx tests/rpc-contract/lean-cash.ts RUST_SO OWNER_SO --child-suffix`, then use `--child-extra`. Each comparison checked the control first and stopped on the empty-child mismatch. The funded outcomes were measured separately on the signed banks.

With `4fe4cea6` the receipt uses the instruction prefix, while the receiver still uses the full signed length. [The adapter](../program/OwnerWire.lean) checks both supplied records before reporting an extra account. [The shared header proof](../program/BankWireFramework.lean) specializes to both record formats. The adapter also matches the observed missing-account, privilege, duplicate, record, program and authority errors on these cases. Both original suites now pass including their funded cases. They run alongside `--child-layouts` in [the standard driver](../program/check-engine.sh).

The latter suite checks 171 signed comparisons across retirement, allocation and release. For each operation it checks fourteen account arrangements with zero and one trailing byte, four extra-account counts with two lengths and three financial states, and five valid argument lengths. The largest lists have 59 extra accounts. Both banks, Python and the host agree on all 171. See [retirement](../PHASE2.md#isolated-position-retirement) for proof assumptions and exact measurements. These comparisons do not close the cash-movement review or certify either binary.

## F037 · Isolated cash argument order

**Implementation difference repaired in the experimental program and reference models.** At `adb476f7` with owner `4fe4cea6`, an owner signing for an active, clear margin and isolated position with a one-atom amount and direction byte 2 received `InvalidInstructionData` on Rust and `InvalidAccountData` on Lean. With one lot on the child, Lean returned 6012. With a fourth account it returned 6000. A truncated tuple also diverged. In a preliminary 56-message bank comparison 35 error codes differed. Every differing message refused on both banks.

The earlier three-account receipt required a complete tuple and a Boolean direction. That premise excluded these inputs. Rust validates the accounts, decodes the tuple and only then tests the account tail and obligations. [The experimental entry](../program/Owner.lean) now uses the same order, including [surplus accounts](../program/OwnerWire.lean). [The decoding proof](../program/BankMoveArgs.lean) uses the signed bytes after both address checks and covers every direction byte, length and suffix. Production code and who can move funds are unchanged.

Run `node --import tsx tests/rpc-contract/lean-cash.ts RUST_SO OWNER_SO --movement-arguments`. With owner `bb3a9892`, all 120 cases passed on the Rust and Lean banks, Lean host and Python reference. The suite crosses lengths 8 through 16 and lengths 17 and 18 with directions 1, 2 and 255 against eight account and amount variants. Two controls committed and 118 refused. The other child suites include direction 0.

## F038 · Internal transfer argument length

**Implementation difference repaired in the experimental program and both references.** With two clear, distinct active margins under the same owner and domain, sign a one-atom transfer from 200 to 4 and append one zero byte. Rust `7a650df2` returned 199 and 5 and advanced both sequences. Owner `bb3a9892` at `efbbde9f` refused with `InvalidAccountData`. The fixed-size receipt covered exactly sixteen bytes. Rust takes the first sixteen after validating both margins. It also checks surplus keys after decoding. On 92 preliminary signed pairs one commit and 51 refusal codes differed.

The [experimental entry](../program/Owner.lean) checks both margin records and domains before the amount and uses the signed length to locate the program ID. [The adapter](../program/OwnerWire.lean) now performs those checks before refusing surplus keys. [The receipt](../program/BankSendReceipt.lean) relates the original signed image to the first sixteen bytes used in the decision. Rust, account layouts and the payment rule are unchanged.

Reproduce using `node --import tsx tests/rpc-contract/lean-cash.ts RUST_SO OWNER_SO --transfer-layouts`. The corrected owner `3b4e595b` agreed on all 92 preliminary pairs. In the permanent 154-case suite the signed banks, host and Python agreed on ten commits and 144 refusals including mixed failures. The 24 baseline transfers are reported separately.

## F039 · Cross-market attachment layouts

**Implementation difference repaired in the experimental owner and references.** The original [attachment proof](../program/BankAttachReceipt.lean) used the exact eight-byte selector, three separate, initialized accounts and a sorted existing portfolio. The 146 baseline cases match. With one existing slot for market 1, no active session and room for the sequence increment, sign an attachment of eligible market 0 with one extra zero byte. Rust `7a650df2` inserts the fresh slot. Experimental owner `3b4e595b` at `dbf7c688` rejects the length with `InvalidAccountData`. Both programs preserve the account for an extra key but Rust returns 6000 instead of the adapter's `InvalidAccountData`.

Run `node --import tsx tests/rpc-contract/lean-cash.ts RUST_SO OWNER_SO --attachment-layouts`. On `cd3c516f` the strict comparison passes `insert-0` and fails at `insert-1` before the host and Python checks. A separate bank-only comparison of all 82 messages observed six accepted Rust transactions refused by Lean and 45 different refusal codes, including surplus keys, market ownership, duplicates, eligibility, session, capacity and exhausted sequence. These are synthetic layouts including repeated controls. The suite is separate from the 4,118 baseline messages.

The [signed entry](../program/BankAttachOrder.lean) now uses the eight-byte selector and the full signed length for the program ID. It validates the cross margin and the market before rejecting surplus accounts. With owner `23fe25d3`, Rust, compiled Lean, the Lean host and Python matched on all 82 messages (8 commits, 74 refusals) and the original 146. The [source result](../program/BankAttachCanonical.lean) relates the signed layout to the exact sorted membership change or a silent refusal. The finding concerns the experimental decoder. Production code, economic rules and compiler pin are unchanged.

## F040 · Governance argument prefixes

**Resolved in the experimental entry, host and reference.** For an initialized role, renew to one second after the supplied local clock and append a single zero byte to the 16-byte instruction. The Rust bank (`7a650df2`) committed. The earlier governance binary (`d457f426`) returned `InvalidAccountData`. The old program and the host contract required exact lengths. The strict comparison at `42223536` stopped at `prefix-renew-1`. A diagnostic pass on the same 54 bank pairs found 25 Rust commits refused by Lean and 20 differences in refusal codes. All nine unsuffixed controls agreed.

[GovernArgs](../Venue/GovernArgs.lean) takes the fixed tuple identified by the first eight signed bytes. The [entry](../program/GovernWire.lean) still locates the program ID after the full message. A 17-byte status request with 35 trailing bytes has the size of a configuration request and still selects status. [BankGovSpec](../program/BankGovSpec.lean) proves the tag, count and width relation independently for all four selectors. Run `node --import tsx tests/rpc-contract/lean-admin.ts RUST_SO GOVERN_SO --governance-prefixes`. All 54 cases now agree on the signed banks, host and reference, including suffixes of up to 1,024 bytes.

## F041 · Governance refusal order

**Resolved for the tested contexts.** With four valid role accounts, send the renewal selector alone. Rust returns `InvalidInstructionData`. The first prefix-aware Lean binary (`6b7a50d8`) returned `InvalidAccountData`. In a diagnostic comparison all 103 malformed messages refused on both banks with different errors. Four valid controls matched. Checking argument width and surplus accounts before validating the declared records fixed those examples but still gave 12 different errors in 16 mixed cases. In particular, a version-six protocol and a short renewal with all four accounts must return 6004.

[GovernWire](../program/GovernWire.lean) checks that enough accounts exist, validates the declared accounts, reports a short argument tuple and then rejects extra accounts with 6000. The body performs the account checks on the normal path. [BankGovReject](../program/BankGovReject.lean) proves that the other path can only fail and leaves the attempted trace unchanged. The [host adapter](AdminBank.lean) now carries the actual governance report through a zero-account fixture without inventing a rent payer.

Run `node --import tsx tests/rpc-contract/lean-admin.ts RUST_SO GOVERN_SO --governance-layouts`. All 143 comparisons agree, including eight combined length and count cases, the 16 mixed cases and 12 updates over the three role tags. The banks compare exact errors. The reference checks the declared fixture contexts. The host compares the decision and effects. These results do not imply equality of Rust and Lean errors for arbitrary account contents. Production code and economics are unchanged.

## F042 · Activation argument and witness checks

**Resolved for the tested layouts in the experimental programs and reference.** Append one byte to an otherwise valid 16-byte activation. Rust at `7a650df2` committed and the old Lean binary `4a9a961f` returned `InvalidAccountData`. With just the selector and the complete account list, Rust returned `InvalidInstructionData` and Lean returned `InvalidAccountData`. Across 58 signed layout cases the earlier binary missed four commits and differed on the error code in 44 refusals.

[ActivateWire](../program/ActivateWire.lean) distinguishes ten declared accounts from the four counters. Fewer than ten accounts fail before parsing the revision. With valid declared accounts a short tuple fails before the remaining witness checks. Duplicating a counter and supplying a declared key in place of a missing counter exercise distinct refusal paths. The [host](../Venue/Activation.lean) and [Python](../../tests/reference/activation.py) now parse the revision at offset eight without requiring end of input. No production code or economics changed.

All [58 layout comparisons](../PHASE2.md#activation-across-the-signed-input) matched with `16940f79`. The proof covers acceptance, state and trace under the bank premises. Exact Rust precedence for arbitrary combinations of malformed accounts is unproved. The pinned compiler accepted the terminal short-path branch and the separate witness reader. [F021](#f021--activation-binary-bounds) still applies.

## F043 · Refresh selectors and account counts

**Resolved for the compared layouts in the experimental programs and reference.** A signed ordinary refresh with five correct accounts and one byte following the selector committed on Rust `7a650df2`. The old Lean binary `efd68ed8` required exactly eight bytes and returned `InvalidAccountData`. On the same accounts, adding one surplus account instead made Rust return 6000. The Lean program selected the six-account branch and refused with a different code. Across 85 layout cases the old binary missed eight commits and differed on the error for 55 short and 20 surplus lists.

[ObserveWire](../program/ObserveWire.lean) reads the selector before routing by count and uses the receiver after all signed bytes. The experimental host uses the same argument prefix. The [reference](../../tests/reference/observation.py) checks the profile and configured feed in the surplus fixtures. Four additional cases combine a surplus key with the wrong profile or feed. The two banks returned 6004 or 6016 respectively.

All [89 comparisons](../PHASE2.md#refresh-across-the-signed-input) agreed with `c2341644`. The bank proof derives the decision, exact successful images, publication and rollback. It requires valid serialization and service assumptions. Error classification starts after record and feed admission. It leaves simultaneous malformed record errors and [binary bounds](#f020--funding-buffer-checks) open.

## F044 · Setup prefixes and creation order

**Resolved for the tested layouts in the experimental program and reference.** With seven correct risk accounts, confidence 1 and a single suffix byte, Rust `7a650df2` committed and Lean `c2341644` refused. Removing both confidence bytes instead produced one attempted System call and `InvalidInstructionData` on Rust. Lean returned `InvalidAccountData` before any call. Funding likewise created two accounts provisionally before rejecting a truncated tuple. A missing declared account failed before either call. In 72 diagnostic comparisons including a repeated nine-byte case, four committed on both banks, six Rust commits were missed and 62 refusals had different codes.

[ObserveSetup](../program/ObserveSetup.lean) defers argument errors until the declared record checks and calls, retains exact valid prefixes and reads the receiver after the full signed input. The [host](../Venue/Observation.lean) consumes the same prefixes. [Python](../../tests/reference/observation.py) independently projects creation attempts, tuple validity and rollback. All [111 layout comparisons](../PHASE2.md#signed-setup-layouts) matched with `3003fd8e`.

The extra-account diagnosis distinguishes a single repeated mandatory writable key (2040) from a different surplus account (6000). It inspects the first extra marker. Exact error priority on multiple extras, additional writable privileges or other simultaneous malformed records remains open. The source proves refusal irrespective of that priority. [Binary certification](#f020--funding-buffer-checks) remains open.

## F045 · Funding selector and prefixes

**Resolved for the tested signed layouts.** With eight correct reporting accounts and a valid 168-byte report followed by one byte, Rust `7a650df2` committed and Lean `98007534` returned `InvalidAccountData`. A valid five-account close followed by one byte had the same outcome. A selector alone with its complete account list gave `InvalidInstructionData` on Rust. The Lean entry selected the operation by account count and insisted on an exact width. Of 244 comparisons, four controls committed on both banks, six Rust commits were missed and 234 refusals had different codes.

[FundWire](../program/FundWire.lean) selects by discriminator, checks the minimum count before the tuple width and locates the receiver after the full message. [The host](../Venue/FundingWire.lean) reads the declared prefix. The [independent calculation](../../tests/reference/funding_receipts.py) checks missing accounts, truncation and surplus accounts on these fixtures. All [244 comparisons](../PHASE2.md#funding-reports-and-finalization-across-the-signed-input) agreed with `0124a0e1`. The 676 baseline funding messages also agreed. Sample and finalization peak costs on the Lean bank rose by 140 and 104 CU respectively.

Surplus records always refuse. The experimental entry inspects the first extra marker for repeated writable destinations. Exact priority across multiple extras or simultaneous account faults remains open. On this revision the [separate binary check](#f023--funding-program-certification) still refused stack separation. Diagnostics rejected spill, host and log fields. Emitted buffers passed diagnostics. Read bounds remain uncertified.

## F046 · Registry argument width and surplus accounts

**Resolved for the tested layouts.** On the schema-7 local-unified bank, append one byte to a valid eight-byte cross-record request with four declared accounts. Rust `7a650df2` committed. Lean `a05e1558` selected by count and exact length and returned `InvalidAccountData`. The first 158 comparisons had 12 matching commits, 18 missed commits and 128 refusal code differences. The first revision `2444d3fb` matched all 158. Extending the comparison to a fresh extra followed by a repeated payer or a read-only repeat followed by a repeated destination caught 12 more differences. Rust returned 2040 after one attempted System call. The first revision checked only the first extra and returned 6000.

[RegisterWire](../program/RegisterWire.lean) reads the prefix for each selector, rejects a short context before allocation and checks all surplus markers after allocation. A repeated required writable slot differs from a duplicate confined to the surplus list. The [185 comparisons](../PHASE2.md#registry-across-the-signed-input) with `5ea21581` all matched, as did the 473 original signed registry fixtures. Exact priority under simultaneous malformed account faults, general runtime equivalence and [binary certification](#f019--registry-binary-bounds) remain open. Neither production nor financial rules changed.

## F047 · Creation prefixes and provisional calls

**Resolved for the compared layouts.** On the local schema-7 bank, append one byte to a valid eight-byte protocol initialization with its three accounts. Rust `7a650df2` created the protocol. The fixed-width Lean program `a472577c` refused with `InvalidAccountData`. Of 408 initial signed comparisons, 16 controls matched, 24 Rust commits were missed and 368 refusals differed in code. A single full-width check before allocation would still give the wrong attempted calls. With all five signing-domain accounts but only the discriminator, Rust attempts one System create before returning `InvalidInstructionData`. A complete six-account listing with just its four-byte market ID after the discriminator attempts two.

[CreateWire](../program/CreateWire.lean) selects by discriminator and checks the account context fields before the first call. It checks the handler width and scans surplus slots after provisional allocation. The [446 signed comparisons](../PHASE2.md#account-creation-across-the-signed-input) with `2adad17b` include 38 more controls at the grant and listing context boundaries. All matched on the banks, host and Python at the scopes described there. The 1,119 baseline creation comparisons also matched. Only the eight peak Lean CU values changed in the 4,118-message table, increasing by 65 to 153 CU.

The 33,312-byte binary still failed [F018](#f018--creation-binary-bounds) on compiler `bfc8ff5a`. Diagnostics rejected emitted spill and host checks, accepted logs and buffers and provided no read-bounds certificate. General simultaneous error priority, actual CPI semantics and binary equivalence remain open. The production code and economics are unchanged.

## F048 · Role grant clock read

**Different source order outside the receipt projection.** Take an otherwise valid six-account grant with tag zero, a nonzero holder, a matching fresh role address, sufficient rent and a complete expiry. After System creation, [Rust](../../programs/clearing/src/lib.rs) evaluates the tag first. The short-circuit expression skips the clock when the tag or holder is invalid. [Lean](../program/CreateGrantClock.lean) reads the clock before the combined predicate. Under the local clock contract both refuse with 6001 and the bank rolls back. The [signed comparisons](../PHASE2.md#role-grant-across-the-signed-input) include tag zero and compare attempted program calls and receipts. They do not observe each clock syscall. This difference follows from the source, without a new runtime trace. Keep exact syscall order and behavior without a valid clock outside the correspondence claim.

## F049 · Cash prefixes and remaining accounts

**Resolved for the compared layouts.** Add a single zero byte to a valid one-atom deposit with the nine original accounts. Schema-7 local-unified Rust `7a650df2` accepted the amount prefix. The former fixed-width Lean binary `33f37443` returned `InvalidAccountData`. In 147 signed probes of the original programs, eight Rust commits were missed, 122 refusals differed in code and 17 outcomes agreed. Missing slots, short instructions, closed accounts and surplus writable duplicates were among the differences.

A second distinction matters even within the key limit. Add 65 copies of the read-only domain after the nine accounts. Rust reports 6000, while an intermediate build `8ab320e9` rejected any count above 73 with 6011. Repetition of the writable margin instead gives 2040 in Rust. A v1 list in this harness holds up to 255 account indices. The 64-entry collection mask applies inside occupied withdrawal. It does not bound the length of a signed deposit account list.

[CashSigned](../program/CashSigned.lean) checks missing accounts before the handler amount, keeps the program ID after the complete signed instruction and reads the amount from the prefix. It checks for a live withdrawal session before testing the writable markers in remaining accounts. [All 159 comparisons](../PHASE2.md#deposit-across-the-signed-input) matched with `0736bb0c`, including repeated controls and a final writable duplicate at entry 255. General simultaneous error priority and occupied withdrawal closure remain open. Rust and the financial rules are unchanged.

Compiler `bfc8ff5a` produced 29,584 bytes with a 192-byte frame and no heap allocation. Lowering, 224 optimizer steps and refinement checked. The exact ELF kernel proof still refused at stack cell separation or CPI buffer placement. Diagnostics rejected spill, host, log field and buffer checks. There was no read-bounds certificate. This is not a verified binary.

## F050 · Signed expiry in the creation reference

**Corrected reference model.** Use a valid role grant with expiry 10,001 at slot 50,000 and Unix time 10,000. Both signed banks accept. The original [Python reference](../../tests/reference/create_receipts.py) incorrectly used the slot and returned 6001. The 300 baseline grants and the original 102 layout comparisons had equal clock fields, so those inputs could not distinguish the two rules. Rust and [Lean](../program/CreateGrantClock.lean) already use the signed Unix timestamp.

The reference now reads `unixTime`. The [expanded suite](../PHASE2.md#role-grant-across-the-signed-input) adds four signed grants with expiry fixed at 10,001. Slot 50,000 with Unix time 10,000 or −1 commits. Slot 9,000 with Unix time 10,001 or 10,002 refuses after one System call. All four comparisons matched with the corrected reference. The syscall-order difference in [F048](#f048--role-grant-clock-read) remains outside the projection.

## F051 · Occupied withdrawal witness uniqueness

**Corrected source decision order.** Use an idle margin with one position owing one atom and sufficient funded cash. Append the first of three required state, risk and settlement accounts again. [Rust](../../programs/clearing/src/execution/accounts.rs) refuses the repeated key with 6008 before any credit. Cash `0736bb0c` reached the unused account check and returned 6028 after one provisional credit. Both rolled back. Of 34 new signed layouts for one and two positions, 11 differed on errors and attempted events.

[CashSigned](../program/CashSigned.lean) now checks writable aliases first, then witness uniqueness for an occupied margin with at most 64 remaining accounts. Two appearances of the same prefix key in the tail fail even if both markers point to the prefix. One extra read-only domain at the end still yields 6028 after credit. An oversized tail gives 6011 before the uniqueness check. [Python](../../tests/reference/cash_receipts.py) now applies that bound before building its key map. All 193 [cash layouts](../PHASE2.md#deposit-across-the-signed-input) matched on both banks, the host and Python with cash `3f849b9a`, as did all 4,118 baseline messages. Rust is unchanged.

The 30,208-byte ELF has a 192-byte frame, zero heap and 228 certified optimizer steps. Lowering and refinement passed. Kernel certification still refused on stack-cell separation or CPI buffer placement and read bounds remain open.

**Single read-only prefix key.** Insert the single extra read-only domain *before* the required accounts. Rust still gives 6028 after one credit. Cash `3f849b9a` gives 6008 before credit. Moving each of five read-only prefix accounts through every gap in the one and two position fixtures produced 45 such error or event differences in 55 comparisons. The other ten put the extra last. All refused. The uniqueness theorem alone cannot establish the order of attempted events.

[The shared cursor](../program/Collect.lean) now advances past a duplicate stub without reading a key or marking a witness as used. [Cash](../program/CashSigned.lean) also carries the prefix marker flag through collection. A set flag prevents payout even if collection returns successfully. [The proof](../program/BankWitnessOriginal.lean) shows that successful occupied withdrawal requires distinct keys across the entire account list. [The expanded suite](../PHASE2.md#withdrawal-across-the-signed-input) matched all 238 cash layouts, including the 45 earlier interleaved differences and ten end positions. All 4,118 baseline messages matched. Only the deposit and withdrawal Lean CU peaks changed.

The shared cursor affects two binaries. Compiler `bfc8ff5a` produced cash `f68973b4` (30,240 bytes, 200-byte frame, 229 optimizer steps) and release `e88ff93d` (35,544 bytes, 136-byte frame, 181 steps). Both use zero heap. Lowering, optimization and refinement passed. Neither has a read-bounds certificate. The exact kernel checks refused on stack-cell separation or CPI placement for cash and stack-cell separation for release. Release matched its 52 baseline messages. Its own alias behavior still requires separate review at that revision.

## F052 · Isolated release instruction length and remaining accounts

**Corrected Lean entry and independent reference.** The earlier [component](../program/Release.lean) required exactly 16 bytes. Append one byte to a valid flat release with the two risk witnesses. Rust commits and emits membership and movement. Release `e88ff93d` instead returned `InvalidAccountData`. For a one-atom debt, repeat the settlement account. Rust refuses with 6008 before credit. The earlier release returned 6028 after a provisional credit. Both failures rolled back.

Among 219 signed layouts on three positions, the old comparison differed on 174. Nine were successful Rust requests with trailing bytes. The remaining differences concerned 63 missing-prefix cases, 24 short arguments, 48 writable aliases and 30 repeated witnesses. The [signed entry](../program/ReleaseSigned.lean) now locates the program ID after all instruction bytes and reads the amount from the first 16. It checks remaining writable aliases before the 64-account bound and checks repeated remaining keys before collection. A single extra read-only prefix key still allows attempted collection and prevents payout. [Python](../../tests/reference/release_receipts.py) restricts risk and settlement searches to the remaining accounts and checks those cases independently. No Rust change.

Release `4d34e504` matched all [219 layouts](../PHASE2.md#signed-isolated-release-prefix) and all 52 baseline releases. The full 4,118-message comparison passed. Compiler `bfc8ff5a` produced a 36,488-byte ELF, a 136-byte frame, zero heap and 188 optimizer steps. Lowering and refinement passed. The exact binary check still refused because it could not establish separation of a buffer access from a stack cell. Read bounds remain uncertified. The signed cases do not settle the priority of every combination of malformed records and arguments.

## F053 · Settlement slot identity in the release proof

**Narrowed proof premise.** The earlier [collection proof](../program/ReleasePool.lean) required every memory image matching a witness record to follow the ledger. That property does not follow from a unique list of account keys. For example, copying a settlement header and its 88 data bytes to a separate buffer could give two matching images even with one serialized settlement slot. The program follows a cursor through the serialized accounts.

The updated [row receipt](../program/ReleaseCollectRow.lean) retains the actual shard call. [The locator](../program/BankReleaseLocator.lean) maps the key to its unique original slot after the seven fixed accounts. The [settlement write](../program/BankReleasePoolWrite.lean) and [unchanged bytes](../program/BankReleaseFixed.lean) use that slot. Positive debt requires separation from live pages at the selected address. Zero debt requires no shard call. This is a change to the proof and its assumptions. It adds no signed cases or executable change.

## F054 · Publication account widths

**Corrected the comparison program.** The initial Lean maker publication `56a57f77` required exactly 619 book bytes and 82 price bytes. Append a single 0xa5 byte to either record on an otherwise valid publication. Rust accepts and preserves it. The initial Lean entry returned invalid account data. With one and eight trailing bytes on each account, both maker identities disagreed on eight of 114 messages. A one-byte truncation refused on both banks.

[MakerPublish.record](../program/MakerPublish.lean) now checks a lower bound for each decoded prefix. [The write rule](../program/MakerRule.lean) keeps bytes before offset 42 and after offset 81 in the price record. The corrected ELF `d570eaf2` matched all 114 messages, including the eight longer records. This is specific to the maker Borsh records. No account layout or production behavior changed.

## F055 · Maker publication binary

**Open.** For [publication](../program/publish.sha256), compiler `bfc8ff5a` emitted 4,008 bytes with a 32-byte frame and no heap allocation. Lowering, 19 optimizer steps and refinement passed. The kernel certificate stopped because separation of a buffer access from the compiler stack cell was not shown. Data-length read bounds are uncertified. [Signed comparison](../PHASE2.md#maker-publication) is finite evidence.

## F056 · Publication inherits book validity

**Corrected the premise.** The [publication obligation](handlers.tsv) asks for a valid curve with bounded depth and lifetime. A publication changes only price data. For a preloaded book with only the lifetime changed from 100 to zero slots, a valid owner publishing anchor 1,000 at the current epoch and sequence can still advance the sequence. The book keeps the zero lifetime. Such a book does not satisfy the creation and management contract.

The [signed driver](../../tests/rpc-contract/lean-maker.ts) adds six cases per maker ID to the original 114. Disabled mode, lifetimes 0, 800 and 801, and final bid depths of 100,000,000 and 100,000,001 all preserve the supplied book on commit. Both Rust and Lean banks and both references agreed. These fixtures characterize publication in isolation. They make no claim that a normal writer can initialize the out-of-range examples.

[The source theorem](../program/MakerLifetime.lean) proves preservation and conditional bounds. [Book writers](../../programs/maker/src/lib.rs) validate the shape with an 800-slot limit. The quote handler checks both elapsed slots and elapsed seconds. The writer and quote proofs remain separate obligations. No production rule changed.

## F057 · Maker creation address errors

**Corrected the comparison program.** With four accounts and valid arguments, supply a book address different from the derived key. Rust refuses with `InvalidSeeds` before the first allocation. The first Lean build `ae006f1c` used the shared initialization helper and returned `InvalidAccountData`. The [maker-specific lookup](../program/MakerInit.lean) now returns `InvalidSeeds` for a key mismatch. A price address mismatch refuses after one attempted allocation. Both cases preserve the original bank on each identity. The original financial creation helper remains unchanged.

## F058 · Maker creation binary

**Open.** The [maker creation binary](../program/book.sha256) at `891e3195` used 8,944 bytes, a 56-byte frame and no heap under compiler `bfc8ff5a`. Lowering, 52 optimization steps and refinement passed. The kernel certificate refused the combined check for separation from the stack cell or placement of CPI account information. Data-length read bounds remain uncertified. The [signed results](../PHASE2.md#maker-book-creation) cover the exercised programs and messages only.

## F059 · A rolled-back creation can emit an event

**Corrected the scope of the reference.** With an ordinary empty System wallet as owner, a separate transaction fee payer and 4,861,561 lamports, the program can pay both rents and emit the book configuration. The resulting one lamport fails the bank's rent check. Both [signed banks](../../tests/rpc-contract/lean-maker.ts) report `InsufficientFundsForRent` for the owner on both maker identities. They preserve both attempted calls and the event in transaction metadata, while restoring the initial balances, owners and data. A remainder of 650,239 also fails. Exactly 650,240 or zero commits.

The previous Python fixture excluded a positive remainder below the base rent. The Lean host reported committed events only. [The reference](../../tests/reference/maker_receipts.py) now predicts the attempted event and bank failure separately. [MakerInitPlan.finalization](../program/MakerInitPlan.lean) relates program submission and the final payer check to the original four-account commitment rule. The host comparison tests both the observed trace and the committed event list. This distinction affects the evidence and leaves the executable and production rules unchanged.

## F060 · Maker address service refusals

**Corrected the comparison programs.** In the [signed fixture](../../tests/rpc-contract/lean-maker.ts) derive the book key and bump using a zero capital key, but keep the original capital bytes in the book. On maker B, the address call using the stored fields failed. Rust reported `InvalidSeeds` and the first quote binary `236fec94` reported `InvalidAccountData`. This differs from a valid book with different capital in the request, which returns 6001.

The [shared reader](../program/MakerPublish.lean) and [proof](../program/MakerAddress.lean) now use `InvalidSeeds` for address service failure as well as key mismatch for both account types. Rebuilt publication and quote, included the seed case on both identities in both suites and checked all 510 maker comparisons. Rust and the financial readers are unchanged. The original [publication replay](https://github.com/arnabnandikgp/rivalt/actions/runs/52643359657) at `80dc1ed4` predates this change. Review the revised source separately.

## F061 · Maker quote binary

**Open.** For [quote](../program/quote.sha256) at `dc858fd4`, compiler `bfc8ff5a` produced 9,616 bytes with a 72-byte frame and no heap. Lowering, 117 optimization steps and refinement passed. For the updated [publication](../program/publish.sha256) at `3f5faa12` the corresponding figures are 4,008 bytes, a 32-byte frame, no heap and 19 steps. Neither kernel check established separation of the buffer access from the stack cell. Data-length read bounds remain uncertified. The signed comparisons apply only to the tested messages and binaries.

## F062 · Maker retirement binary

**Open.** The [retirement entry](../program/MakerExit.lean) produced a [5,016-byte ELF](../program/exit.sha256) on compiler `bfc8ff5a` with a 16-byte frame, no heap and 28 checked optimization steps. The lowering certificate and program refinement passed. The binary claim that all accesses are certified remains open. Run `lean-svm certify MakerExit Program.MakerExit.entry --so OUTPUT_DIR/exit.so --kernel-proof --jobs 1` on the proof build path. The kernel check could not establish stack cell separation for a buffer load or store. Data-length read bounds were also uncertified. The source receipt and 188 local signed comparisons have separate scopes.

## F063 · Firm change binary

**Open.** The [repricing and revocation entry](../program/FirmChange.lean) on compiler `bfc8ff5a` produced a [3,208-byte ELF](../program/firm.sha256) with a 32-byte frame and no heap. Lowering, 18 optimization steps and refinement passed. Run `lean-svm certify FirmChange Program.FirmChange.entry --so OUTPUT_DIR/firm.so --kernel-proof --jobs 1` on the proof build path. The kernel check could not establish separation of a buffer access from the stack cell. Data-length read bounds were also uncertified. The two conditional source receipts and the 178 local signed comparisons do not certify the binary.

## F064 · Maker management binary

**Open.** Compiler `bfc8ff5a` produced a [6,184-byte management ELF](../program/manage.sha256) with a 40-byte frame and no heap. Lowering, 35 optimization steps and refinement passed. Run `lean-svm certify MakerManage Program.MakerManage.entry --so OUTPUT_DIR/manage.so --kernel-proof --jobs 1` on the proof build path. The kernel check could not separate a buffer access from the stack cell. Data-length read bounds were also uncertified. The pinned 3,344-byte [test caller](ManageFixture.lean) is a fixture only. Its lowering, 10 optimization steps and refinement passed. Its read bounds remain uncertified and it has no kernel claim. Neither result establishes clearing authorization or general CPI equivalence.

## F065 · Firm initialization order and shorter replacements

**Corrected in the experimental programs.** Enroll an otherwise valid two-sided ladder with the registration version byte at offset 8 changed from 7 to 6. Rust and the first [enrollment](../program/FirmEnroll.lean) implementation both refused with 6014. Only Rust recorded a System CreateAccount call. The runtime rolled the account back. The experimental entry now checks typed headers, attempts the allocation, then checks the address and field constraints. A read-only destination previously returned InvalidAccountData in Lean instead of the runtime's PrivilegeEscalation. A signed read-only payer now returns MissingRequiredSignature as in the pinned Rust build. The [driver](../../tests/rpc-contract/lean-capital.ts) checks exact errors, CPI bytes and keys, rollback and both full account images. These are single-fault comparisons on a fresh destination. General competing error priority and prefunded addresses remain outside the result.

A [replacement](../program/FirmPublish.lean) with one old region per side and one new ask committed on both banks. In the first Lean writer, bytes 226 through 237 retained the old final region. Anchor 2.0.0-rc.2 clears the difference between the previous and new serialized lengths in `SerializedAccount::serialize_mutable_borrow`. Padding after the old value stays unchanged. The [writer](../program/FirmInstall.lean) and [Python](../../tests/reference/capital_receipts.py) now account for both boundaries. The cases include replacing 128 regions with one, nonzero padding and a signed suffix. All 454 structural comparisons passed on the recorded hashes. No production change.

## F066 · Structural publication binaries

**Open.** Compiler `bfc8ff5a` rejected an earlier recursive region scan and a clearing loop when the TraceSpillSafe partition budget ran out. The strict check also rejected the memset syscall. An earlier length expression failed forward optimization validation and an earlier conditional write failed join replay. The final [implementation](../program/FirmInstall.lean) scans eight blocks of eight per side and clears up to 128 vacated 12-byte regions with bounded helpers. No change to compiler settings or book capacity.

The [replacement](../program/replace.sha256) and [enrollment](../program/enroll.sha256) ELFs occupy 9,480 and 11,856 bytes. Stack frames are 56 and 64 bytes, both with no heap. Lowering, 61 and 70 optimization steps respectively, and refinement passed. Run `lean-svm certify FirmPublish Program.FirmPublish.entry --so OUTPUT_DIR/replace.so --kernel-proof --jobs 1` and the corresponding `FirmEnroll` check on `enroll.so`. Neither established the required buffer separation from the stack cell. Enrollment's diagnostic also allows a call with account infos outside a stack buffer as a cause. Neither program has a read-bounds certificate. The successful signed runs do not discharge either limitation.

## F067 · Lane exit binary

**Open.** The experimental [lane exit program](../program/lane.sha256) built with the pinned research toolchain. Its 15,648-byte ELF has 1,914 instructions, a 72-byte frame and no heap allocation. Lowering, 69 optimizer steps and program refinement passed. The read-bounds check produced no certificate. The separate kernel run could not show that a buffer access stays clear of the stack cell. Diagnostics reject spill, host and log-field obligations. The [signed comparisons](capital.tsv) cover particular executions. They do not discharge these obligations or qualify this ELF for release.

## F068 · Maker registration

**Source selector corrected. Binary obligations open.** The first local registration message with correct authority and maker A's complete ProgramData committed in Rust and returned `InvalidAccountData` in the experimental entry before the first allocation. Its selector literal had the wrong low bytes. The reviewed [selector](handlers.tsv) is `94fd38ea1f21e10b` in instruction order. The [entry](../program/ProducerEnroll.lean) now loads the corresponding little-endian word. [Both producer suites](../PHASE2.md#maker-registration) matched after the correction.

The pinned compiler rejected the inlined identity comparisons for reuse of the machine state. Splitting those operations into non-inlined helpers preserved the [source statements](../program/ProducerVerified.lean). The resulting [9,144-byte ELF](../program/producer.sha256) has 1,101 instructions, an 88-byte stack frame and no heap allocation. Lowering, 46 optimization steps and refinement passed. The kernel certificate still lacks the stack separation or CPI account buffer evidence required by `renderCursorCertModule`. The read-bound checker also returned no certificate.

## F069 · Registration with a shared signer

**Resolved for the six tested repeated-account layouts.** Give the same key both the governance and owner roles in a nine-account registration, sign once for that key, use maker ID 7 and a 46-byte ProgramData record. The message carries the owner as a duplicate of slot 0. With both producer IDs, the local-unified Rust bank returned 2040 and experimental Lean ELF `3c98f163` returned `MissingRequiredSignature`. Both refused before System and preserved the original accounts. The baseline of 106 distinct-account comparisons did not include this form. The original-slot proof excludes it.

Repeating the margin as the registration produced 2040 before either call in Rust. The first Lean ELF attempted the first allocation and returned `InvalidAccountData` on the second destination. Repeating protocol as domain or System and repeating a loader identity also gave different errors.

The [updated experimental entry](../program/ProducerEnroll.lean) reads original markers for the signers, setup rows, both destinations and System before allocating. It delays the loader checks until after both calls. The [shared-signer theorem](../program/ProducerShared.lean) proves error 2040 with the initial state, and [successful registration](../program/ProducerKeys.lean) implies every account was original. The [signed driver](../../tests/rpc-contract/lean-capital.ts) now includes these six layouts on each producer. The two banks and the independent model agreed on all 118 comparisons. Competing error priority for other malformed layouts remains outside the source claim.

The replacement [9,392-byte ELF](../program/producer.sha256) has 1,132 instructions and an 88-byte frame. Lowering, 46 optimization steps and refinement passed. Kernel and read-bound certification remain open for the reasons described under F068.

## F070 · Lane opening call order

**Corrected in the experimental program.** Start with the signed opening control (maker 7, market 2, 10 funded atoms at the root, 21 of 30 lots assigned, request 6 atoms and 7 lots). Change only the margin to read-only. Rust refused with error 2000 before calling System. The first Lean ELF (`e54cd998`) refused with the same error and final bytes, but it first requested both allocations. Changing only the budget to read-only had the same effect for both producer IDs.

[LaneStart.headers](../program/LaneStart.lean) now checks writability of both existing records before creation. [The comparison](capital.py) requires the early refusals and zero calls per producer. All 258 messages matched, including the two refusals at final rent settlement that retained attempted logs.

The revised [18,464-byte ELF](../program/opening.sha256) uses 2,266 instructions, a 144-byte frame, 69 spills and no heap. Lowering, 79 optimization steps and refinement passed. The separate kernel certificate for this ELF stopped at the stack separation or account-info buffer check in `renderCursorCertModule`. Diagnostics marked the spill checks at the digest syscall and two memory copies. The compiler did not certify account read bounds. No production code, compiler pin or admission policy changed.

## F071 · Lane management repeated accounts

**Corrected in the experimental program.** With maker 7, market 2, depth 14 and book epoch 5, repeat the owner in the controller slot. Both programs refused before CPI. Rust reported `InvalidSeeds` and the first Lean ELF (`31edc37b`) returned 2040. Repeating the lane as the book instead gave 2040 in Rust and 2001 in the next Lean build (`56d9d1a8`). The [entry](../program/LaneControl.lean) now assigns these two marker errors separately. Both identities matched all 198 messages. The source claim concerns the decision and projected effects. It does not order competing malformed-input errors.

The final [8,544-byte ELF](../program/control.sha256) uses 1,026 instructions, a 128-byte frame, 23 spills and no heap. Lowering, 46 optimization steps and refinement passed. The separate kernel certificate stopped at the stack separation or account-info buffer check in `renderCursorCertModule`. Diagnostics flagged the comparison and copy buffers. Data read bounds also remain uncertified. The compiler pin, production code and economics are unchanged.

## F072 · Maker adjustment owner error

**Corrected in the experimental entry.** The top-level owner check originally reused an account reader whose default error differs from Anchor's error for an account owned by another program. In the flat release control, change only the program owner of the domain. Rust returned `IllegalOwner`. The first adjustment ELF (`04442d44`) returned `InvalidAccountData`. Both refused silently.

[The guard](../program/LaneCashGuard.lean) now checks the domain, layout and execution record program owners explicitly. The signed comparison includes a separate wrong-program case for each of the eight fixed data records. All 197 messages agreed after recompilation. The comparisons do not establish priority between simultaneous unrelated errors.

The [45,776-byte ELF](../program/adjust.sha256) has 5,680 instructions, a 176-byte stack frame, 161 spills and no heap allocation. Lowering, 222 optimization steps and refinement passed. The separate kernel certificate stopped at the stack separation check in `renderCursorCertModule`. Diagnostics also flagged spill, host, log and copy buffer obligations. Read bounds remain uncertified.

## F073 · Withdrawal address premise

**Corrected a proof premise.** At b3d2a66a, `LaneCashWithdraw.Addresses` quantified over every state with provisional balances, bill and witness table. The premise required each state to supply valid program and domain pointers. Those pointers were absent from the quantified preconditions. For example, take a positive bill and vary only the word at offset 0 of the scratch context to zero. The provisional data start elsewhere. [The provider](../program/LaneCashPointers.lean) requires that word to point at or above the account region. This obligation was too broad to justify from a real entry. A successful kernel check alone could not resolve it.

[The revised decision](../program/LaneCashWithdraw.lean) passes the actual check and debit results into the address premise. [The source proof](../program/LaneCashServices.lean) now supplies the links from the original pointers, disjoint regions, lookup effects and provisional writes. It requires external agreement on the two address computations for positive debt. This narrows the caller obligation and leaves the conclusion and financial rules unchanged. The earlier component replay cannot stand in for replay of the corrected proof.

## F074 · Invocation height

**Open compiler limit.** The claim that one pinned Lean image can enforce the same top-level rule as [Rust](../../programs/clearing/src/execution/resting.rs#L221) is unproved. With a valid drained page, call once directly and once through the [test caller](OrderCaller.lean). Rust credits the payer only in the first case and returns 6025 on the second. The pinned compiler has no source primitive for the stack-height syscall. [OrderRuntime](OrderRuntime.lean) checks the unbound entry with strict lowering, tries to supply the second argument from `sol_get_stack_height` and reproduces the static spill checker's unsupported-syscall refusal. The probe emits no linked image. The unbound entry itself passes zero and cannot commit.

For local comparison only, [OrderDepth](OrderDepth.lean) passes height 1 or 2 to the same executable rule. [The driver](../../tests/rpc-contract/lean-orders.ts) chooses the fixture from the signed outer program ID and checks actual invocation logs, forwarded accounts and bytes in both banks. Substituting the direct image at other depths would invalidate the evidence. These images cannot be used as a clearing program. A single runtime-bound image remains a separate requirement.

Both [specializations](order-depth.sha256) passed strict compilation. Each uses 348 instructions, a 32-byte stack frame, four spills, no heap allocation and 3,120 ELF bytes. Exact-byte kernel certification refuses `sol_memset_` and diagnostics also report unresolved stack separation. The 2,200-byte caller fails stack separation. Read bounds remain uncertified. These results leave all three binaries unverified.

## F075 · Order page retirement errors

**Corrected in the Lean entry.** On a drained page, making the signed payer read-only returned 2000 in the first model. Rust returned `MissingRequiredSignature`. Appending the payer as a third account returned 6028 in Lean and 2040 in Rust. A zero-byte page owned by clearing returned `InvalidAccountData` in Lean and `AccountDataTooSmall` in Rust. Both banks refused all five initial mismatches, including the one- and seven-byte variants.

[OrderClose](../program/OrderClose.lean) now groups the writable signer requirement, separates the short discriminator case, and walks surplus accounts for aliases of either mutable slot. An alias confined to unrelated tail keys still yields 6028. The first unbounded cursor walk exhausted the compiler's partition budget. The revised walk computes an error code with a bounded counter only after rejecting counts above 255. No surplus path can write. All [69 comparisons](orders.tsv) matched after the changes. Exact error priority for every combination of malformed inputs is outside the theorem.

## F076 · Repeated keys during individual order initialization

**Corrected in the experimental entry and reference.** Start with four accounts for an ordinary owner creating a vacant order. Repeat the payer in slot 3, where the System program belongs. Both banks refused without a call, but the first Lean result was 2007 and the pinned Rust result was 2040. The same mutable overlap occurs when slot 3 repeats the destination. Repeating the read-only margin there instead produces 2007.

[The entry](../program/OrderStart.lean) now distinguishes these markers. [The signed comparison](orders.tsv) includes all six pairs of repeated fixed slots. [The source proof](../program/StartInput.lean) derives the distinctness requirement independently of the precise framework error. Error priority across arbitrary combinations of bad inputs remains outside that claim.

## F077 · When an order acquires a position identity

**Clarified the initialization obligation.** The [register](handlers.tsv) calls for valid owner and position identity. An owner with a live cross margin, no slots and no position can initialize order ID zero. The [Rust initializer](../../programs/clearing/src/execution/resting.rs#L225) stores the margin key and ID. The financial key, generation, terms and status are zero. The [receipt](../program/StartRights.lean) proves this separation for every successful creation. It would be incorrect to infer a live position from successful initialization. The placement and execution reviews must still establish the position and generation before taking a reservation or filling an order. This is a claim boundary, with no change to the release rules.

## F078 · Read-only overlap in page creation

**Corrected in the Lean entry.** With a valid payer and margin, repeat the margin as the position in slot 2. The first Lean header returned 2040. Rust returned `InvalidAccountData` because a margin cannot decode as the isolated position. Both refused before the System call. [The header](../program/PackedStart.lean) now distinguishes this read-only pair from overlaps with a mutable account. All ten repeated pairs in the five fixed slots matched on rerun. This is fixture-level error agreement. First-error priority across combinations remains open.

## F079 · Generations in a packed header

**Clarified the claim boundary.** The [page header](../../programs/clearing/src/execution/resting/page.rs#L18) stores the position address, payer, margin, page number, format, bump and active mask. It has no generation field. Two drained instances of the same position with generations 6 and 7 would produce identical empty pages for the same payer and page number. The sibling reconciliation checks the count and total hold of live rows. Neither equality establishes a generation. The placement and execution reviews must prove which live generation can reserve and consume those rows. The original generation requirement stays open for the lifecycle.

## F080 · A failed packed placement can leave a membership log

**Corrected in the reference.** The first flat placement comparison assumed an empty event list for every refusal. In the [nonce end fixture](../../tests/rpc-contract/lean-placement.ts), a flat isolated position has no prior orders, a mark of 100 and 100 atoms of cash. Posting one lot at 100 would hold 11 atoms. The execution sequence is 4 and the nonce is already at the unsigned maximum. Rust emits `TickMembershipChanged` with sequence 5 and both memberships absent before the nonce advance returns 6010. The transaction writes nothing and emits no order event. An extra witness can also refuse at account completion after that membership log. In contrast, an exhausted execution sequence fails before movement. The [reference](../../tests/reference/flat_placements.py) now preserves the ordered attempt log separately from the bank outcome. The production instruction is unchanged. The placement reviews still require the corresponding Lean execution and rollback evidence.

## F081 · Reusing a terminal row opens a new order

**Corrected a host-model assumption.** The initial posting driver used the physical row status to decide whether to increase the open-order count. On a packed page a retired ID 64 can have status 2 and revision 2. With margin sequence 2 and zero live orders, placing ID 128 at the same location and revision zero creates a new logical order. The resulting count must be one. The earlier model would either reject on the old revision or leave the count at zero. The page format byte is 1 while each nonempty order has version 7.

[PackedPick](../program/PackedPick.lean) already distinguishes creation from lookup. The [posting driver](FlatCommit.lean) now uses the creation decision for an approved packed request. The [reference](../../tests/reference/flat_placements.py) checks the retired row independently. Signed fixtures with synthetic prior statuses 2, 3 and 4 each match through count, aggregate, page, membership and order event. They do not establish reachability of the prior terminal states. Production behavior is unchanged.

## F082 · Flat placement binary

**Compiler limit, open.** The [local comparison](../program/PlacementLocal.lean) uses a direct invocation and the existing schema-7 deployment restrictions. The first compiler attempts rejected a dynamic position callback, helpers taking over seven words, dynamic write pointers and replay of the one-byte bump comparison across a call boundary. The test entry uses the same inlined checks, derives the addresses locally and guards the variable row, balance and position destinations. [PlacementOutputEq.same](../program/PlacementOutputEq.lean) proves that the extra writer guards and the order of reads produce the same result under the source layout and candidate policy.

With compiler `bfc8ff5a`, build `PlacementLocal Program.PlacementLocal.direct --certify` emits the [pinned binary](flat-direct.sha256). Translation, 261 optimization steps and refinement pass. There is no data-length read certificate. Running `certify PlacementLocal Program.PlacementLocal.direct --so flat-direct.so --kernel-proof --jobs 1` refuses an unsupported syscall. Diagnostics identify the two `sol_memset_` sites (26 location bytes and the 390-byte packed row) and also report spill and buffer obligations. A single packed creation uses both clears. The diagnostic report does not establish that adding syscall support alone would finish certification. The signed flat comparison passes independently. No binary verification or release claim follows.

## F083 · Placement preview compilation

**Compiler limit, open.** With compiler `bfc8ff5a`, the first single-market preview called the eight-argument realized-value helper across a seven-word boundary. Inlining the entire check next failed strict optimization replay in `forwardOpt`. A separate pricing function isolated the pass, but lowering still refused jumps to join points in the realized-value computation and draft check. A partial close of a three-lot long with basis 300 plus one external price quantum exercises the division path. The compilation issue occurs before any input runs.

The [pricing wrapper](../program/PlacementFlat.lean) passes five words. The [draft](../program/PlacementDraft.lean) calls a six-argument helper that derives the addresses and side, inlines realization and leaves the multiplication and division helpers separate. [PlacementDraftTrade.run](../program/PlacementDraftTrade.lean) covers this call. Building `PlacementLocal Program.PlacementLocal.active --certify` now passes translation, 300 optimization steps and refinement for [42,088 bytes](active-direct.sha256). No read-bounds certificate was produced. The separate `--kernel-proof` run still refuses an unsupported syscall. Diagnostics report two `sol_memset_` sites and additional spill and buffer obligations. The compiler pin, Rust behavior and release restrictions are unchanged.

## F084 · Indexed packed placement

**Compiler limit, open.** The [indexed program](indexed.sha256) builds from `PlacementLocal Program.PlacementLocal.indexed --certify` with the unchanged experimental compiler. The 53,592-byte program passes translation, 349 optimization steps and refinement. There is no read-bounds certificate. The separate kernel proof refuses an unsupported syscall and the diagnostic reports the same two `sol_memset_` sites as [F083](#f083--placement-preview-compilation), with spill and buffer obligations. The [first-order comparison](../PHASE2.md#indexed-packed-placement) includes removal of the only member in a cell, its event and the subsequent packed row clear. Its success on the two banks gives no binary-equivalence guarantee.

The first local prototype checked membership after route authentication. The Rust adapter loads the old position and membership before the route guard. The [shared page reader](../program/PageOrderRequest.lean) now allows the indexed entry to perform this check in the position lookup. Combining a wrong nonce with a missing page returns 6022. Combining it with a stale generation returns 6023. This ordering was corrected in the experimental entry. Rust was unchanged. The comparison does not cover arbitrary malformed cells or competing errors.

## F085 · Cross-market placement

**Compiler limit, open.** The [portfolio program](portfolio.sha256) builds with `PlacementLocal Program.PlacementLocal.portfolio --certify` on the unchanged experimental compiler. The 62,856-byte program passes lowering, 377 checked optimization steps and refinement. The compiler reports 7,815 instructions, a 400-byte frame and zero heap allocation. It supplies no read-bounds certificate. The separate kernel proof refuses an unsupported syscall. Diagnostics identify three `sol_memset_` sites, plus outstanding spill and copy buffer obligations. Successful [signed replay](../PHASE2.md#cross-market-placement) on two local banks leaves equivalence to these exact bytes unproved.

An early implementation using a recursive sibling traversal exceeded the compiler's stack budget. The executable reader now uses four bounded groups of four. Sharing the final posting step also changed the previously pinned indexed program. Keeping its existing path intact and specializing the cross writer allowed all three earlier binaries to rebuild byte-for-byte. The [individual receipt](../PHASE2.md#individual-placement-across-the-signed-input) now composes the cross writer at source level. The compiler limitation remains.

## F086 · Placement mode and invocation

**Scope clarified and test dispatch corrected.** The [register](handlers.tsv) previously listed legacy isolated and cross placement together. On [the pinned Rust profile](../../programs/clearing/src/execution/resting.rs#L346), passing an isolated margin to the individual selector must refuse. The packed selector must refuse a cross margin. For either selector, start from a funded single order that would hold 11 atoms with the correct mode. Supplying the other mode and a matching execution-record flag returns 6006 before any reservation. This also precedes a competing session, revision, short destination or extra witness in the [signed controls](place-cases.tsv). No economic rule changed.

Earlier direct test entries checked the destination before mode. The [new entry](../program/PlacementEntry.lean) checks the signer, fixed headers and destination writability, then invocation height, account count and margin mode before reading the destination owner and size. Both [packed](../program/PlacementPackedSigned.lean) and [individual](../program/PlacementIndividualSigned.lean) entry proofs now derive distinctness on success from canonical serialization and witness coverage. At depth two Rust returns 6025 even for the wrong mode. The Lean driver selects a separate depth specialization as in [F074](#f074--invocation-height). This gives no runtime-bound binary claim.

**Compiler limit, open.** The [two test images](place-depth.sha256) each have 63,208 bytes and pass 379 optimization steps, lowering and refinement. The compiler reports 7,859 instructions, a 424-byte frame and zero heap allocation. Both kernel proofs reject an unsupported syscall. The first test caller used a variable account count that the compiler could not certify. The caller now uses the fixture's two fixed counts, ten and twelve. Its 3,376-byte image passes strict compilation with ten optimization steps. Its kernel proof cannot establish the stack or account-information buffer condition. None has a read-bounds certificate.

## F087 · Cancelling after a generation change

**The generation claim needs qualification.** The [packed cancellation obligation](handlers.tsv) mentions consuming the current slot generation. The pinned [cancellation path](../../programs/clearing/src/execution/resting.rs) calls [order cancellation](../../crates/financial-core/src/intents.rs) with the expected order revision, aggregate and expiry flag. This operation does not compare the order generation with the current position generation. The [release arithmetic](../program/CancelFundsRead.lean) reflects this fact. Order execution still has its own generation obligation.

In the [signed old-generation control](../../tests/rpc-contract/lean-cancellation.ts) the position is at generation 2. Its one open order has generation 1, ID 64, revision 5, no remaining risk hold and one atom of unspent fee. An owner cancellation at revision 5 leaves generation 2 on the position and generation 1 on the terminal order, increments its revision to 6 and releases exactly one atom. A second attempt at revision 5 refuses with 6025. This matched cross individual, isolated individual and packed isolated Rust on both builds. Neither generation is advanced. The initial bank is synthetic. Reachability from an arbitrary sequence of instructions is still a separate question.

A proof that release requires equal generations would be false on these inputs. Keep the original review obligation visible. Prove which revision and hold are consumed, that the active bit or status is cleared, that the position generation is preserved, and that the terminal row cannot execute. [Packed cancellation](../program/CancelOncePacked.lean) now derives this qualified result through final position readback. No change to eligibility or economics is made here.

## F088 · Late cancellation refusal and tick logs

**Rollback and attempted events differ.** In an isolated position with one open order, cancelling the last order can return the position to the risk index. Add a single surplus witness to the [owner control](../../tests/rpc-contract/lean-cancellation.ts). Rust emits the membership change before the coverage check returns 6028. With full coverage but the margin sequence at its maximum, it emits that event before returning 6010. Neither failure emits a terminal order event. Exhausting the execution sequence instead returns 6010 before the membership event.

Both isolated encodings on both Rust builds matched the [independent projection](../../tests/reference/cancellations.py). The instruction accounts and balances rolled back. Consumers must consider transaction status, as in [F080](#f080--a-failed-packed-placement-can-leave-a-membership-log). [The packed source receipt](../PHASE2.md#packed-cancellation-across-the-signed-input) proves committed events and rollback. The signed comparisons separately check the attempted trace on failure.

## F089 · Cancellation executable and compiler checks

**Open compiler limit.** The two [entry points](../program/CancelEntry.lean) model a direct invocation. Neither obtains the live invocation height from sBPF. The same restriction as [F074](#f074--invocation-height) applies to both. A signed direct attempt cannot discharge a nested invocation claim.

At compiler `bfc8ff5a`, cross booking exceeded the seven-word helper boundary. The spill check also required an explicit span for a computed destination and a bounded width for the packed fill. The new [slot](../program/CancelEntrySlot.lean) and [terms](../program/CancelEntryBounds.lean) checks hold after successful selection. [Padding](../program/CancelImage.lean) proves the 511 mask preserves the exact suffix size after the width check. Lowering first rejected a step argument, a word comparison and a replay jump. Inlining the top-level call, keeping the selector and keeper tests out of line and spelling out the cross path passed strict lowering. The expanded path agrees with the earlier continuation in `CancelEntrySlot.expanded`.

With that unchanged compiler, the two [pinned ELFs](cancel.sha256) each have 5,506 instructions, 44,384 bytes, a 256-byte frame, 161 spills and no heap allocation. Lowering, 329 optimization steps and program refinement passed. The compiler produced no data-length read certificate. Both separate `certify CancelEntry Program.CancelEntry.<entry> --so <image> --kernel-proof --jobs 1` attempts stopped at an unsupported syscall. Neither ELF is qualified for deployment.

## F090 · Prefunded creation and payer rent

**Model corrected.** The first fee comparison predicted CreateAccount on a fresh destination only. With one existing lamport and a 949,960-lamport rent requirement the pinned Rust instruction tops up 949,959, then allocates and assigns. The [five original controls](fee_open_boundary.tsv) preserve that discrepancy, including an occupied destination. [The combined path](../program/Prefund.lean) covers both starting states. Signed evidence for all three initializers includes refused calls and rollback after a provisional transfer.

A separate initial projection treated rent exemption as mandatory on every nonzero payer output. With a fully funded empty destination a one-lamport payer stays at one and the transaction succeeds. With a one-lamport deficit, 1 → 0 succeeds while 2 → 1 fails the bank rent check. The shared rule accepts the unchanged balance in addition to zero and exempt outputs. These are account-creation lamports, separate from financial collateral. No production rule changed.

## F091 · Journal and insurance vault

**Premise required.** The original register asks whether the insurance journal is bound to the actual vault and market. The [instruction](../../programs/clearing/src/execution/insurance.rs) receives MarketInsurance without the token vault. Changing only the stored vault key at offset 42 or its bump at offset 74 can leave journal initialization successful. The [signed fixture](../../tests/rpc-contract/lean-journal-open.ts) checks both cases.

The stable claim is that the journal names the checked insurance record for its market. [The vault link](../program/JournalOpenRights.lean) also follows if that record already satisfies the Reserve relation. Proving its establishment at reserve creation and preservation across subsequent handlers is separate. The unconditional vault check is not claimed.

## F092 · Recovery initialization binaries

**Compiler limit, open.** With pinned compiler `bfc8ff5a`, the [budget](budget_open.sha256), [combined counter](prefund.sha256) and [journal](journal_open.sha256) images are 9,320, 8,080 and 10,736 bytes. All passed strict lowering, optimization and program refinement. Separate exact-byte kernel certificates stopped in `renderCursorCertModule` at stack separation or account-info buffer checks. The journal diagnostic identified a spill at function 18, block 2, step 0. The [fresh-only control](fee_open.sha256) stopped at the same certificate stage. The depth-two fixture lacked the CPI memory-read proof. None has a read-bounds certificate. The signed samples and source receipts do not close these compiler gates.

## F093 · Budget revision and exit notice binaries

**Compiler limit, open.** At `bfc8ff5a`, [BudgetChange](budget_change.sha256) and [BackstopExit](backstop_exit.sha256) produced 4,704 and 4,688 bytes respectively. Both passed lowering, optimization and program refinement. Both exact-byte kernel attempts stopped at the stack separation check in `renderCursorCertModule`. Neither has a certificate for data-length read bounds. The checked source decisions and matched signed transactions leave those requirements open.

## F094 · Market reserve binaries

**Compiler limit, open.** At `bfc8ff5a`, the [pinned images](market_reserves.sha256) for reserve initialization and its depth-two caller were 14,304 and 3,136 bytes. Both exact-byte kernel checks stopped at `renderCursorCertModule` on stack separation or account-info buffers. Neither has a data-length read-bounds certificate. The 184 signed samples include both invocation depths. They do not certify either image.

## F095 · Isolated reopening read bounds

**Compiler limit, open.** For the 896-byte [unified refusal image](resume_isolated.sha256) built at `bfc8ff5a`, lowering, optimization, refinement, kernel outputs and exact ELF checks passed. The 70-instruction entry uses eight bytes of stack. The data-length read-bounds checker produced no certificate. A proof of refusal on valid serialized inputs leaves that binary obligation open.

## F096 · Backstop registration binary

**Compiler limit, open.** For the [17,208-byte image](backstop_register.sha256) at `bfc8ff5a`, lowering, all 99 optimization steps and refinement passed. The exact ELF kernel proof stopped at `renderCursorCertModule` on stack separation or CPI account-info buffers. Read bounds remain uncertified. The source receipt and 273 signed comparisons do not close these obligations.

## F097 · Backstop release and order counts

**Prior-state condition.** The claim that release always checks for zero open orders is too strong. The [signed comparison](../../tests/rpc-contract/lean-backstop-release.ts) includes a synthetic record with empty membership, a flat position, one recorded order, no reserved cash and 45 whole atoms. With zero fraction, the `orders-only` case committed and emitted two events on both banks. A nonzero fraction requires a cleared position. The `orders-fraction` case refused with 6012. These are comparisons of supplied states. They say nothing about reachability of an inconsistent record.

[BackstopRetirement](../program/BackstopRetirement.lean) proves that an accepted release has no outstanding order given the ordinary agreement between deferred membership and a positive order count. A nonzero fraction implies that conclusion independently. The budget address uses the capacity market. No conclusion about a separate market field follows just from the address check. Reconciliation of the input assignment to all live commitments remains a prior-state premise. No release rule changed.

## F098 · Backstop release binary

**Compiler limit, open.** At `bfc8ff5a`, the [17,736-byte image](backstop_release.sha256) passed lowering, 94 optimization steps and refinement. The exact ELF kernel proof stopped at `renderCursorCertModule` on stack separation. Data-length read bounds remain open.

## F099 · Insurance funding binary

**Compiler limit, open.** The [9,808-byte image](top_up_insurance.sha256) at `bfc8ff5a` passed lowering, 53 optimization steps and refinement. The exact ELF check stopped at `renderCursorCertModule` on stack separation or CPI account-info buffers. Data-length read bounds remain open. The signed comparisons cover the actual Token invocation under the local fixture profile.

## F100 · Fee sweep binary

**Compiler limit, open.** At `bfc8ff5a`, the [17,272-byte image](sweep_fees.sha256) passed the strict build. The exact ELF kernel check stopped at `renderCursorCertModule` on stack-cell separation or account-info buffer placement. There is no data-length read-bounds certificate. The signed comparisons and source proofs leave both obligations open.

## F101 · Emergency authorization binary

**Compiler limit, open.** The [33,744-byte permit image](adl_permit.sha256) passed the strict build at `bfc8ff5a`. The exact kernel certificate stopped at `renderCursorCertModule` on stack-cell separation or CPI account-info buffer placement. The compiler also reported no data-length read-bounds certificate. The signed local comparisons cover this image. Neither those comparisons nor the Lean source receipt discharges these compiler obligations.

## F102 · Flat default insurance binary

**Compiler limit, open.** The [30,440-byte image](flat_default.sha256) built at `bfc8ff5a` passed lowering, 166 optimization steps and ELF refinement. Its exact kernel check stopped at `renderCursorCertModule` on stack-cell separation or CPI account-info buffer placement. Data-length read bounds also lack a certificate. The local bank comparisons and source-level insurance accounting leave these binary obligations open.

## F103 · Isolated default evidence binary

**Compiler limit, open.** The [31,000-byte evidence image](default_pending.sha256) passed the strict build and 169 optimization steps at `bfc8ff5a`. The first exact kernel run hit its 75-second CPU limit. With a 180-second limit, the single-worker check stopped at `renderCursorCertModule` on stack-cell separation or CPI account-info buffer placement. The compiler found no data-length read-bounds certificate. The source and signed comparisons establish neither binary obligation.

## F104 · Entering recovery binary

**Compiler limit, open.** The [27,120-byte image](default_recovery.sha256) at `bfc8ff5a` passed lowering, 147 optimization steps and ELF refinement with 3,348 instructions, 51 helpers, a 192-byte frame, 96 spills and no heap. The exact kernel run stopped at `renderCursorCertModule` because it could not establish that a buffer access stays off the stack cell. The compiler also found no data-length read-bounds certificate. The source receipt and signed comparisons remain separate evidence.

## F105 · Receipt finalization and initial insurance backing

**Initial-state premise.** Successful finalization does not establish unconditional insurance backing. In the synthetic [lowPhysical case](../../tests/rpc-contract/lean-receipt-final.ts), insurance records 99 atoms while its token account has zero. A refund of four atoms changes those balances to 103 and four, preserving the 99-atom shortfall. The clearing vault falls from 300 to 296. Both signed banks and both reference projections agree.

[The gap theorem](../program/ReceiptFinalGap.lean) shows that a refund preserves the signed difference between physical and recorded insurance, including when that difference is negative. One missing atom remains one missing atom. The source receipt separately requires the clearing allocation to be covered. This example starts outside the insurance backing invariant. No valid history leading to the example has been established. No payout or eligibility rule changed.

## F106 · Receipt finalization binary

**Compiler limit, open.** The [32,896-byte image](receipt_final.sha256) at `bfc8ff5a` passed lowering, 132 optimization steps and ELF refinement with 4,070 instructions, 43 helpers, a 352-byte frame, 219 spills and no heap. The exact kernel attempt stopped at `renderCursorCertModule` on stack-cell separation or CPI account-info buffer placement. The compiler found no data-length read-bounds certificate.

## F107 · Receipt member validation order

**Model error corrected.** The first Lean adapter applied the trader fraction check before checking the funded amount. With two atoms of cash and a fraction of 10¹² subatoms (`badFraction`), the first version returned 6006. Rust and the independent rule return 6013 because a fraction must be smaller than one atom. The same distinction occurs at 10¹⁵ cash atoms plus one subatom (`highFunded`). [The adapter](../program/ReceiptMaterialAccounts.lean) now checks the leg first. A valid funded amount with a one-subatom trader fraction still refuses with 6006. The signed cases cover these individual codes. General precedence with competing invalid fields remains outside the decision theorem.

## F108 · Receipt membership premises

**Initial-state and identity limits.** In [the signed controls](../../tests/rpc-contract/lean-receipt-material.ts), `openOrderCount` has one recorded open order and zero reserved atoms. Both banks allow materialization and preserve the count. Clearing the marker prevents a second settlement of this incarnation. A claim that no order is outstanding requires separate agreement with the order records. In `bump-8` the trader residual is at the canonical derived address but its stored bump differs. The address is checked by derivation. The stored bump is not used in this step. These synthetic inputs establish neither reachability nor a change in eligibility.

## F109 · Receipt member binary

**Compiler limit, open.** The [38,056-byte image](receipt_material.sha256) at `bfc8ff5a` passed lowering, 140 optimization steps and ELF refinement with 4,715 instructions, 41 helpers, a 352-byte frame, 279 spills and no heap. The separate exact kernel attempt reached the local 75 CPU-second limit without a verdict. The compiler found no data-length read-bounds certificate. The signed replays do not discharge either obligation.

## F110 · Cohort liquidation binary

**Compiler limit, open.** The [84,960-byte image](cohort_close.sha256) at `bfc8ff5a` passed lowering, 394 optimization steps and ELF refinement with 10,578 instructions, 121 helpers, a 552-byte frame, 484 spills and no heap. The separate exact kernel attempt reached the local 75 CPU-second limit without a verdict. The compiler found no data-length read-bounds certificate. The [signed suite](cohort_close.tsv) covers the observed inputs only.

## F111 · Cross deficit compiler trials

**Open compilation and comparison.** [The source and Rust comparison](../PHASE2.md#cross-deficit-recording) cover different parts of the obligation. To reproduce the compiler target on a suitably provisioned runner with the existing pin, use `lean-svm build CrossDeficit Program.CrossDeficit.entry --certify -o "$OUT/cross_deficit.so"` with the compiled imports available. The local watchdog stopped two grouped-walk builds at sampled peaks of 1,855,808 and 2,382,832 KiB, the latter after 13.5 seconds. Neither identified the compiler pass consuming the memory. The final duplicate-domain check was added after those trials. A bounded held-vector helper alone emitted 1,512 bytes with refinement, without certified read bounds. With stub visits the instruction count dropped from 138 instructions in four groups of four to 51 with structural recursion, but the full recursive variant reached the compiler's allocation-on-loop refusal (lean-svm#258). The real visits allocate seed, lookup, position and event scratch. Moving scratch to a single 400-byte allocation hit a stack provenance refusal between parse and AccountView.nextCursor. A smaller trial with a separate 144-byte seed buffer, only snapshot authentication and no holds or financial calculation, reached an unbounded-offset refusal on argument 1 of visitPortfolio. Inlining lookup did not remove it. An inlined probe stopped at 1,879,088 KiB. These isolated scratch variants neither establish the full program cost nor certify the full program.

The default comparison command takes a Lean fixture directory as its second argument and requires a pinned `cross_deficit.so`, `cross_deficit.sha256` and paired `cross_deficit.tsv`. Those three artifacts do not yet exist. Keep the instruction open for paired signed evidence, terminal compiler checks and the normal Phase 2 review gates.
