# Phase 2 · Executable financial rules

The goal is to show which instructions can commit, which must refuse and exactly what each commit changes. Work in the Rivalt repository from the schema-7 `local-unified` contract in the [scope manifest](audit/scope.json). Keep the Rust implementation, compiler pin, signed domains, account layouts and default financial write restrictions. The [pilots](pilots/README.md) are evidence about specific programs. They do not discharge any of the [92 handler obligations](audit/handlers.tsv).

## Progress

The [signed replay](audit/engine.tsv) covers all 34 financial instructions on the Lean host and two LiteSVM banks. The host receives the original inputs to each signed Rust transaction. The second bank runs the identical signed message using one of nine compiled Lean programs. Each instruction has both commits and refusals. Independent Python models compare receipts for all 2,913 messages using the supplied bank inputs. These models share fixture assumptions about addresses, clock and external programs as detailed below.

**18 of 34 financial instructions have a conditional receipt proof.** A receipt proof connects the serialized Lean entry to the predicted decision and output under stated input and runtime assumptions. The other 16 have signed tests and varying degrees of component proof. All eight creation entries have receipts.

| Lean program | Instructions | Conditional receipts | Signed commits | Signed refusals |
|---|---:|---:|---:|---:|
| Owner | 6 | 6 | 201 | 1,031 |
| Governance | 4 | 4 | 25 | 64 |
| Account creation | 8 | 8 | 196 | 923 |
| Registry | 6 | 0 | 39 | 35 |
| Observations | 4 | 0 | 60 | 97 |
| Activation | 1 | 0 | 32 | 25 |
| Funding | 2 | 0 | 38 | 47 |
| Deposit and withdrawal | 2 | 0 | 28 | 20 |
| Isolated release | 1 | 0 | 34 | 18 |
| Total | 34 | 18 | 653 | 2,260 |

Owner proofs cover [attachment](#signed-cross-attachment-entry), [margin retirement and delegation](#two-account-owner-instructions), [isolated position retirement](#isolated-position-retirement) and [both cash movements](#cash-movement-receipts). The other proofs cover [governance](#governance-program), [protocol initialization](#protocol-initialization), [signing-domain initialization](#signing-domain-initialization), [margin creation](#margin-creation), [risk layout](#risk-layout-creation), [role grants](#role-grants), [isolated position creation](#isolated-position-creation), [market listing](#market-listing) and [collateral domain initialization](#collateral-domain-initialization).

All 92 whole-handler obligations remain open. The remaining 58 selectors belong to makers and execution (28) and insolvency and recovery (30). The replay count measures tested cases. For example, 1,035 cases exercise just one instruction, `set_delegate`. Case counts cannot estimate how much proof work remains.

## Order and acceptance

The three review groups follow the PR column in the register. A component can have a source proof while its parent instruction is still open. Track such results by function and theorem. Count a handler only after all its branches meet the requirements below.

| Group | Work in dependency order | Required result |
|---|---|---|
| 3 · Financial engine (34) | Begin with cash. Bind decoded accounts to identities, authority, configuration and lifecycle. Establish complete membership and registry reads. Derive price, funding, debt collection, reservations, margin and atomic tick updates. | Every authorized transition accounts for each unit once. Show backing, funded admission, freshness and complete affected sets. Include disallowed operations, full portfolios and exhausted sequence numbers. |
| 4 · Makers and execution (28) | Cover both maker identities, capital, publications and reservations. Authenticate quotes and replies. Derive each explicit and packed fill from signed terms. Verify selection, ties, pages, budget and atomic two-sided commit. | Bound quantity, gross, fees and all-in amounts. Compare only the candidates allowed by the signed policy. BestOfMenu ranges over at most 16 submitted splits. Distinguish budget refusal from infeasibility. A missing winning page must never cause a worse fill. |
| 5 · Insolvency and recovery (30) | Derive exact maintenance and eligibility. Trace exposure resolution, backstops, insurance, ADL, settlement, session holds and resumption. Include the private-only reopening refusal on unified. | Derive each journal entry, preserve source priority, protect unrelated funds and carry unpaid claims forward. Show what progress is possible with no new capital. Never assume an empty settlement pool establishes insolvency. |

For each handler, keep the following evidence together.

1. Pin the profile, wire form and state projection. Specify admission and refusal independently of the executable guard. Identify valid initial states, untrusted inputs, required signers, aliases, generations and all static and dynamic account reads.
2. Prove both directions of acceptance, checked arithmetic, exact outputs, ordered events and unchanged state outside the write set. Model refusal before and after calls, including rollback. Derive the applicable [invariants](../formal/COVERAGE.md) from the operation. Record external program and runtime assumptions separately.
3. Check the Lean kernel, transitive dependencies and statement diff. Exercise successes and refusals against the independent reference and Rust. For complete instructions compare identical signed v1 messages on identical initial banks, including balances, bytes, transfers, errors, events and rollback. Report resource measurements against the [pilot limits](pilots/README.md#acceptance-conditions-fixed-before-execution).
4. Record any discrepancy in [findings](audit/FINDINGS.md) with the smallest reproducer and the original claim. Distinguish an invalid premise, a model error, an implementation difference and a tooling limit. Keep the affected claim open. Escalate economic changes with a numerical example before adopting them.

Phase 3 requires an explicit account of all remaining premises. Compose the source transitions into histories from initialization and prove conditional exits. Separately require independent builds, exact binary and output certificates, discharged read and write bounds, runtime feature alignment and matched native qualification. A blocked certificate leaves that binary unverified. Upstream adoption of a patch is independent of this work.

## First result · Deposit and withdrawal cash arithmetic

[Venue.Custody.plan](Venue/Custody.lean) takes decoded, unsigned 64-bit balances. For withdrawals the input cash is the balance **after** required collections and portfolio admission. Active includes unposted trading fees under schema 7. Posted fees and settlement allocations remain distinct. A move can spend only the participant's own cash. The allocation ceiling is 10¹⁵ atoms. Vault surplus may take the physical balance above that ceiling up to the unsigned word limit.

* `plan_refines` proves equality of the optional result with [Cash.move](../formal/Rivalt/Cash.lean) after widening. This covers every input in both directions, including refusals. It compares no error codes.
* `plan_iff` strengthens that result by fixing each of the two allocations the model combines. `roundTrip` proves backing and arithmetic reversibility. A fresh withdrawal still requires full admission.
* `journal` yields a one-market journal step given matching active and vault balances. It does not establish the completeness of the projection across accounts or markets.

[Replay](audit/cash.py) compares the common cash, active and expected vault outputs or refusal. It uses 3,000 [FV07B inputs](../formal/cases/custody.py) and 13 explicit boundary cases. The [Rust adapter](../crates/financial-core/examples/support/fv07/custody.rs) calls [external_cash](../crates/financial-core/src/settlement.rs) and mirrors the surrounding allocation checks in wider arithmetic. This is sampled correspondence with Rust. The universal result concerns the Lean function and the integer model.

## Cash entry and cross withdrawals

The [entry](Venue/CashEntry.lean) checks [decoded relationships](Venue/CashAccounts.lean) and separates attempted calls from committed results. The runtime supplies PDA derivation, transaction privileges, a revalidated classic SPL response and clock. `finish_iff` specifies the exact vault readback and both sequence increments. `execute_iff` uses a successful classic token model to derive the wallet and vault changes. [Wire](Venue/Wire.lean) checks little-endian round trips and disjoint writes. The [ledger writer](Venue/CashWire.lean) includes a direct [regression proof](audit/FINDINGS.md#f011--settlement-balance-on-withdrawal).

[Portfolio](Venue/Portfolio.lean) computes the maximum withdrawal after collecting realized debt, funding and same-market offsets. The aggregate payment covers exact credits plus less than one atom of dust. The initial requirement rounds once across all rows. Positive claims cannot increase eligibility. [RiskWire](Venue/RiskWire.lean) checks snapshot identity, revision, publication times and funding boundary. [Cross](Venue/Cross.lean) ties the successful walk to every occupied slot in order, the funded capacity, the settlement allocation and the final movement. A failed dispatch preserves the input images and publishes no committed events.

Run after the [source checks](README.md#audit-and-reproduce), using the [reviewed local-unified Rust artifact](pilots/rust.sha256) for the signed comparison.

```sh
python3 -B onchain-lean/audit/portfolio.py
node --import tsx tests/rpc-contract/lean-cash.ts "$RUST_DIR/rivalt_v03_clearing.so"
```

* The host comparison matched 692 cases. Of these, 680 use the independent Python ledger for widths zero through 16 and 12 use explicit expectations for fine ticks, malformed rows or bounds. There were 341 accepts and 351 refusals.
* The signed run checked 48 synthetic v1 transactions, 28 commits and 20 refusals. The Lean host adapter consumed the original instruction bytes, privileges and account data. All input account data after execution, attempted token payloads and keys, and committed event bytes matched Rust. The [reference ledger](../tests/reference/cash_receipts.py) separately reconstructs exact fees, balances, debits, event prefixes, calls and rollback using rational entries and the original accounts. It assumes ordinary initialized SPL accounts, known PDA results and a shared fixture slot and timestamp.

## External cash program

The [cash program](program/Cash.lean) signs withdrawals with the four vault seeds and uses the original owner for deposits. In the combined driver below, LiteSVM executes the same message in two banks. Compare every non-program account including balances and absence, all inner instruction keys and payloads in order, exact errors and the entire attempted event prefix. The 13 deposits and 35 withdrawals all matched. Maxima were 2,155 bytes, 59 keys, 264,584 Rust CU and 269,488 Lean CU. The 16-debt commit reached the Lean maximum, versus 215,527 Rust CU on that same message.

[Collection](program/Collect.lean) looks up each market and settlement shard by address regardless of witness order. It computes pending funding, nets realized amounts and applies the initial margin ceiling to the aggregate. Positive claims cannot offset other markets' losses. A second pass reclassifies cash and emits each collection, including positive pool credits with no additional whole-atom debit. Tests include reversed witnesses, a missing final shard, a late sequence failure after the token call and a 128-bit pool overflow after the first event.

In the wide two-market case the starting balance is 50,000,000 atoms. Debt of 20,000,000 atoms plus one tick costs 20,000,001. Initial margin costs another 20,000,001. The short loses one atom and the long gains one. The permitted withdrawal is 9,999,997. One more atom returns 6012. Both messages use the reversed account order.

[CashProof](program/CashProof.lean) proves that the program's pre-transfer arithmetic succeeds exactly when the unbounded cash transition is defined for the input words. [CollectProof](program/CollectProof.lean) proves the four-digit quotient and remainder model, guarded subtractions and agreement with portfolio admission for valid ordered rows given the three correct rounded charges. It links those guards to the source under explicit division results. Computing those results from raw memory, the full account walk, CPI, event encoding, rollback and all error priorities remain open. The clear shortcut assumes no remaining witnesses. Extra accounts on an otherwise clear portfolio and arbitrary SPL extensions are outside this evidence. C13 certified a different restricted program. The new [29,064-byte file](program/cash.sha256) passed lowering and refinement. The [binary certificate](audit/FINDINGS.md#f024--portfolio-cursor-and-cash-binary) failed, and read bounds remain open.

## Owner changes and cross membership

[Owner](Venue/Owner.lean) models five operations on the decoded, initialized margin and optional child or destination. The source checks the owner signature, addresses, PDA witnesses, state and privileges. The exact movement results specify which balances change, which sequences advance and which event is written. The position must be clear in both directions. The close conditions preserve claims by refusing retirement with a nonzero trading or funding claim. The delegate mask result covers all 256 flag values for each account kind and the writeback result preserves the slot vector. A zero flag revokes only with an empty key and zero expiry.

[Membership](Venue/Membership.lean) inserts a fresh generation-one slot into a strictly ordered portfolio. The proofs keep every old slot, require a new market, limit the output to 16 unique entries and preserve the account outside the sequence and new vector including its trailing session word. This assumes a valid initial ordering. The reader and writer use schema-7 images. [SlotWire](Venue/SlotWire.lean) proves that decoding the output recovers the updated length, every slot and the relocated zero session. This covers any initially sorted valid vector, including opaque bytes in the old slots and arbitrary padding.

[OwnerContract](Venue/OwnerContract.lean) specifies the six owner instructions as a relation over received bytes and accounts. `dispatch_iff` covers arbitrary instruction bytes and list lengths. The host adapter uses `receipt`. On success, `committed` specifies the entire output list and ordered events. On refusal, `refused` relates the unchanged input images and empty log to the absence of any permitted result. [OwnerFault](Venue/OwnerFault.lean) derives the ordered custom checks. Its first failed check determines the diagnostic. The dispatcher accepts exactly when all checks pass. Any failed check entails full rollback. These are local codes after canonical account validation. A malformed layout can raise a framework error before these checks. This contract requires the canonical instruction lengths and account counts. It assumes runtime privileges, clock, program identity and PDA derivation. The result is about Lean source. Anchor can have different framing and failure behavior.

[OwnerFrame](Venue/OwnerFrame.lean) expands the zero-byte tests to quantity, basis, checkpoint, both claims, reservations and live order count for each slot. Closing a child increments its generation and the parent sequence, reduces the child count once, leaves surviving bytes including any funded remainder unchanged and makes the old position ineligible. Closing a margin invalidates its active state. These readback results do not establish that an input state is reachable.

[OwnerBook.conserved](Venue/OwnerBook.lean) combines the six decisions. Under initially sorted portfolios, recalculate the total funded atoms of the affected accounts, the child fraction, the parent reservations and hold, and the bytes of every live leg including its address and generation. These values are identical after each accepted dispatch. For an isolated child, the projection omits the generation so it may advance on retirement. The separate closing proof requires a flat child. For a new market, the projection filters only slots with zero lots, basis, checkpoint, trading, funding, reservations and live orders. This local result assumes the initial accounts are disjoint and counted correctly when used in a venue-wide journal.

```sh
source ops/env.sh
bash onchain-lean/program/check-engine.sh "$C12_MERGE_DIR" "$RUST_DIR"
```

Use a clean checkout of the [compiler fork](https://github.com/arnabnandikgp/lean-svm/commit/bfc8ff5a86e70d213cff3ab14616caa3e2f3a825) and the same reviewed clearing build. The combined driver prints an output directory, verifies nine program hashes and runs the engine comparison. Each TypeScript driver reports the case name, Rust outcome, calls, Rust CU, bytes, keys, Lean CU and selector. The combined driver rejects a missing second bank on any case.

* 1,280 signed messages matched the Lean host projection, including the 48 external cash cases above. For the other 1,232 (201 commits and 1,031 refusals), LiteSVM also ran the identical signed transaction on a second bank with the [owner program](program/Owner.lean). The comparison covered full non-program accounts including payer and balances, exact custom errors, no inner calls, event data in order and rollback. The 136 successful attachment cases cover every insertion index for each initial width from zero to 15. The existing slots now carry a mixture of signed exposure, claims, reservations and open orders. Unused padding starts at 0xa5. The [Python owner reference](../tests/reference/owner.py) decodes the initial wire and images independently for all 1,232 cases. It reassembles positions by sorted market ID and computes custody movements, event bytes, refusal codes and rollback without reading any program output. It uses the fixture's typed addresses, signed privileges and equal slot and timestamp, and requires canonical initialized records. The signed matrix includes all 256 flag bytes for both margin modes and both account kinds. These synthetic inputs include combinations that might not be reachable from initialization. Checks with multiple simultaneous refusals include active session before capacity, capacity before duplicate, obligations before payment and amount before exhausted sequence.
* On those 1,232 fixtures the Rust CU minimum, median, nearest-rank p95 and maximum were 1,386 / 1,423 / 3,383 / 6,159. Lean used 1,764 / 1,930 / 3,804 / 4,793. The largest owner message used 374 bytes and five keys. The compiler reported a 112-byte entry frame and zero heap allocation. These measurements apply to this synthetic mix only.
* The 12,000-byte [owner binary](program/owner.sha256) passed lowering, optimization and translation checks. Adding `--kernel` to the reproduction command **fails** at the [frame check](audit/FINDINGS.md#f012--owner-program-bounds). [OwnerProof](program/OwnerProof.lean) imports the source used to emit this exact file. Its cash-move and revision routines agree with the optional host arithmetic including the two failure codes. The cash readback assumes disjoint words at non-wrapping addresses. The single-leg test agrees with the zero economic fields under the stated mapping of memory reads to slot bytes. The four blocks visit all and only the occupied slots for every legal count. Under the full margin read mapping, the program returns success or 6012 exactly as the host emptiness check requires. [OwnerDelegate](program/OwnerDelegate.lean) relates the actual grant and revocation branches to the host permissions for all keys, signed expiries and masks. This assumes successful clock acquisition for grants, an accurate input image and the supplied account kind. It derives the revision write and subsequent 41-byte copy request. [OwnerBytes](program/OwnerBytes.lean) proves the exact 41-byte copy, sequence readback and unchanged memory outside those 49 bytes under the disjoint layout. The driver checks transitive dependencies and rechecks the proof modules with a fresh kernel. The six canonical source entries below assume ordered, nonduplicate accounts with matching runtime metadata and address results. PDA inputs on the host come from the fixture. General Anchor refusal precedence, noncanonical inputs, alias behavior, account serialization by the runtime and the binary proof remain open.

### Membership insertion in program memory

[OwnerScan](program/OwnerScan.lean) splits the actual `attach` function into account preparation, the 15 descending shifts and final writes. The split is proved against the source used to emit the program. For any duplicate among the live slots it returns 6007, even after earlier scratch copies. This result assumes preparation succeeded, the slot area fits and the count is below 16. It needs no ordering assumption.

For a fresh ID, `Split` specifies an insertion index with every earlier ID smaller and every later ID larger. [OwnerFresh.insertion](program/OwnerFresh.lean) proves that the commit moves every later byte by one 96-byte slot. The inserted market starts with zero economic fields and orders, and generation one. The count and sequence advance once. The session after the vector reads zero. Memory outside the affected slots, session, count and sequence is unchanged. Sequence exhaustion after the moves returns 6010 with scratch state.

[Placement](Venue/Placement.lean) derives a unique split for a sorted vector with a fresh ID and reads the original prefix and suffix back from the host result. [OwnerIndex](program/OwnerIndex.lean) uses the account header mapping to derive that same split in memory. Under the `Readable` relation after account context validation, the program accepts exactly when the host update accepts, including the count bound, session check, full vector, duplicate and sequence cases. The count is checked before reading the variable session offset. [OwnerContext](program/OwnerContext.lean) separates a fresh market account marker, owner, length and discriminator from the address check and the cross-mode, version, eligibility and domain checks. A failed context excludes success. These checks are used by the entry proof below.

### Signed cross-attachment entry

[OwnerEntry](program/OwnerEntry.lean) uses the compiler's `ValidSerializedInput.parse3_valid` result. For an eight-byte attachment instruction and three accounts it follows the actual selector to the authority and insertion routines. Every successful three-account owner instruction requires the nonduplicate marker and signer flag on the first account. The parent must be writable, have the clearing program owner, the 1,698-byte margin layout, the expected discriminator and the signing key as stored owner. Its version, active flag and slot count are checked after address validation.

[OwnerImage](program/OwnerImage.lean) derives every needed 32- and 64-bit little-endian read from a single byte mapping for each buffer. [OwnerScratch.entry](program/OwnerScratch.lean) connects this to the original input. Both address checks write below the original stack pointer, including their 32-byte responses. The two frames require 192 bytes of stack space. Under the declared stack and input separation, the account bytes used in the update still equal the original bytes.

[Output](program/Output.lean) and [OwnerOutput](program/OwnerOutput.lean) reconstruct the full 1,698-byte margin after the program call. This includes the sequence, count, unchanged prefix of positions, new position, relocated suffix, trailing session and arbitrary unused padding. Every byte outside the margin at or above the original stack pointer stays unchanged. The proof uses the source functions used to build the program.

[AccountImage](program/AccountImage.lean) proves that comparing four little-endian words is equivalent to comparing the host's 256-bit keys. [Address](program/Address.lean) relates the two program address checks to the actual modeled syscall responses, including a failed call or a mismatched key. [OwnerAdmission](program/OwnerAdmission.lean) links this to the independent `OwnerContract.Attached` relation.

* `commit` constructs a successful execution and exact margin image from the relation.
* `acceptedImage` derives the relation and the same image and frame for every successful execution.
* `refused` characterizes return of an error by absence of an allowed output. It leaves the error number and scratch bytes unspecified.

`Linked` requires a valid serialized three-account input, the exact selector, nonduplicate accounts with matching metadata, a non-executable market, input and stack separation, the two record sizes and sorted initial slots. The runtime must supply the signer and writable bits, program identity and accurate address responses for the two stored bumps. The proof checks how the responses are used. It assumes the host table agrees with the modeled lookups and does not prove canonical bump selection or runtime signature verification. The exact custom-error and receipt results below add framework preconditions.

[OwnerReceipt.agrees](program/OwnerReceipt.lean) compares the actual program result with the host receipt. It combines the admission and image proof with local conservation, slot ordering and uniqueness, the capacity bound and a zero session after a commit. [OwnerErrors](program/OwnerErrors.lean) proves error priority after the signer, header, stored address and initial count constraints succeed. A failed mode or eligibility check precedes session, capacity, duplicate and sequence errors. [OwnerEvents](program/OwnerEvents.lean) checks logs, CPI traces, return data and allocation on the actual result, including late failure. They are unchanged. The receipt discards failed scratch writes by definition. LiteSVM separately tests this runtime behavior.

[OwnerProfile.receipt](program/OwnerProfile.lean) derives the framework premises from the original signer and writable flags, record owners and discriminators, owner key, two stored address witnesses and count bound. It retains the runtime mapping in `Linked`. The program does not have to be assumed to pass its own address routines.

[OwnerProfile.financial](program/OwnerProfile.lean) applies [AttachmentRisk](Venue/AttachmentRisk.lean) to the bytes of any successful linked entry. At any fixed price, index and margin rates for each market, the new slot contributes zero signed lots, claim, maintenance contribution, debt and initial requirement. Each existing slot is counted once. The per-market sums and whole-portfolio withdrawal capacity are unchanged, including rounding. `rowAt` checks that the actual wire reader decodes the same leg at each index. This is a valuation result. A later cross withdrawal still needs the additional market's directory entries and fresh risk inputs.

The [statement snapshot](program/statements.txt) records these assumptions and conclusions. The engine check compares the elaborated statements before the fresh kernel run. Review any change to the output of [Statements](program/Statements.lean) alongside the underlying definitions. This is a conditional source result. Malformed framing, aliases, exact framework failures, native runtime behavior and the binary certificate remain open.

### Two-account owner instructions

[OwnerPair](program/OwnerPair.lean) connects `parse2` and the two selector lengths to the same account checks. [OwnerRead](program/OwnerRead.lean) derives the live slot reads, session word, reservations, children and delegate request from the original bytes. [StoreImage](program/StoreImage.lean) composes checked writes while preserving every byte outside the account and the observable program records.

* [Retirement](program/OwnerRetire.lean) checks all occupied slots as well as margin kind, children, cash, reservations and session. The only successful changes are the closed flag and a single sequence increment. An inactive record, outstanding obligation and exhausted sequence return 6005, 6012 and 6010 in that order.
* [Delegation](program/OwnerGrant.lean) checks the permission mask, key and signed expiry before advancing the sequence and copying the 41-byte request. The [clock proof](program/OwnerClock.lean) follows the five stores of the modeled clock call, derives the timestamp readback and keeps the instruction and margin intact. Revocation bypasses the clock. An invalid grant or revocation returns 6001 before any sequence error.

[OwnerPairSpec](program/OwnerPairSpec.lean) checks both directions against the independent contract for the two canonical wire forms. Its decision theorems derive authority from success. They require valid serialized input, matching metadata and address results, two distinct records, the fixed margin size and stack separation. Delegation also needs the instruction after the margin, room for an aligned clock buffer and agreement on signed time. For the exact custom-error results, `Initialized` adds the framework constraints on signers, writable margin, identities, count and stored address. The caller still supplies runtime signatures, bank rollback and syscall semantics. Noncanonical framing and exact framework errors are outside these proofs.

The signed cases include 3 successful and 7 refused retirements and 51 successful and 984 refused delegate requests. Both selectors matched the Python projection and both signed banks. Their largest messages used 332 and 373 bytes respectively, with four keys. The observed Rust maxima were 3,154 and 1,823 CU and the observed Lean maxima were 2,422 and 1,953 CU. These are fixture measurements only.

### Isolated position retirement

[OwnerCloseSpec](program/OwnerCloseSpec.lean) derives both directions of the decision from three nonduplicate serialized accounts, canonical instruction bytes, fixed record sizes, ordered data regions, 224 bytes of separated scratch space and the same address responses on the host and in the runtime model. Success implies the signer, ownership, writable accounts, discriminators and parent link. [OwnerMargin](program/OwnerMargin.lean) shares the margin checks with the two-account paths. [OwnerPosition](program/OwnerPosition.lean) follows the five child seeds through the modeled call. [OwnerThree](program/OwnerThree.lean) proves the two preparations preserve both images and the instruction.

On initialized records, the first invalid parent, inactive child, nonempty position and invalid count or revision return 6006, 6005, 6012 and 6010 respectively. [OwnerClose](program/OwnerClose.lean) checks the child slot and cash, the decrement of a positive two-byte child count, the closed byte, child generation and parent revision. The program sets the flag and count before checking for overflow. [OwnerDual](program/OwnerDual.lean) proves the disjoint writes agree with the host's opposite order. A successful receipt covers both complete images, unchanged bytes above the scratch stack outside those records, the financial projection and no new logs or calls. On failure the program trace stays unchanged and the modeled bank restores the initial state, including after a late overflow. Runtime rollback is an assumption.

All seven signed cases matched the Python projection and both banks, with one commit and six refusals. Maxima were 365 bytes, five keys, 2,585 Rust CU and 3,455 Lean CU. Aliasing, malformed inputs, general framework errors and binary certificates remain open.

### Cash movement receipts

[OwnerMove](program/OwnerMove.lean) and [OwnerSend](program/OwnerSend.lean) follow the signed three-account entries to the two host contracts. Success implies a valid signature and authority chain under the input mapping. The isolated path checks the direction byte, the empty child slot and the parent obligations in both directions. The internal transfer checks both margins, different account keys and the same domain, then checks the source obligations. [OwnerFlow](program/OwnerFlow.lean) derives the two cash writes from the checked amount, advances the parent revision and advances the other revision only for an internal transfer. Full account images agree with the host. The affected funded total, exposures, reservations and child fraction are preserved.

[OwnerPay](program/OwnerPay.lean) derives the event inputs from the two records after the writes. [OwnerEmit](program/OwnerEmit.lean) and [EventBuffer](program/EventBuffer.lean) follow the stores and copies into the 178-byte movement, including the clock syscall, account order, sequence and both balances. They read the descriptor back, prove the exact appended program-data log under the runtime encoder and preserve the other observable records. On initialized records the first failure determines the custom code. Even a late overflow of the destination revision leaves no event and rolls back both accounts in the bank model.

The input assumptions include the canonical instruction form (direction 0 or 1 for an isolated transfer), matched addresses, nonduplicate records, ordered key and data regions, the bank slot and aligned scratch space above zero. The modeled downward stack uses 224 or 208 bytes for address checks followed by 200 for the descriptor and payload and 40 for the clock. This describes source memory, separate from the compiler frame and binary bounds.

| Signed comparison | Commits | Refusals | Max bytes | Keys | Max Rust CU | Max Lean CU |
|---|---:|---:|---:|---:|---:|---:|
| Move isolated cash | 3 | 7 | 374 | 5 | 3,250 | 4,210 |
| Transfer internal cash | 7 | 17 | 373 | 5 | 6,159 | 4,793 |

All 34 cases matched the independent Python reference and both signed LiteSVM banks. General alias and framing behavior, runtime serialization, native execution and the binary proof remain open.

## Governance, records and funding

The following 25 additional instructions have an executable host projection. The comparisons use fresh synthetic account images and the signed Rust program on LiteSVM. All of these rows remain open.

| Source | Scope of comparison | Source results |
|---|---|---|
| [Creation](Venue/Creation.lean) | Initialize protocol, domain and signing domain, list a market, grant a role, create margin and isolated position, configure layout | Eligibility for a fresh system account, single use, empty margin economics, monotone next market, valid shard counts |
| [Governance](Venue/Governance.lean) | Configure a market, set status, revise maintenance, renew or revoke a role | Admissible status edges, exact local writes, risk and market revision increments, stale risk refusal under unique lookups |
| [Registry](Venue/Registry.lean) | Prepare directory root, child, page, position record, cross record and residual | Parent and child relation, exact allocation bit, unique signed page decomposition, flatness for every slot, shard bound |
| [Observation](Venue/Observation.lean) | Initialize risk and funding, refresh ordinary and funding marks | Clock limits, source change rule, strictly later funding boundary and protection of the prior observation after the boundary |
| [Activation](Venue/Activation.lean) | Activate a local market | Four distinct counter witnesses, admissible previous statuses and revision changes under validated reserves and risk |
| [Epoch](Venue/Epoch.lean) and [funding writer](Venue/FundingWire.lean) | Sample premium and finalize funding | Minimum depth quantity, signed discarded fraction, capped contribution time, clipping and grace rules. The epoch advances exactly once. Reset preserves the prior digest and publication fields and leaves the incident and hold data alone. |

```sh
node --import tsx tests/rpc-contract/lean-admin.ts "$RUST_DIR/rivalt_v03_clearing.so"
```

The [driver](../tests/rpc-contract/lean-admin.ts) compared 1,581 signed cases from governance through funding (390 commits and 1,191 refusals) against the [Lean reader](audit/AdminBank.lean). Maxima were 33,438 Rust CU, 769 bytes and 17 keys. Each row includes the second bank CU if the program is supplied. The host comparison covers acceptance, owners, non-executable data, instruction-account lamports, ordered committed event bytes and both attempted and committed System and Token calls. The driver separately checks Rust errors, exact rollback of instruction accounts, creation payloads, rent, signer debit and vault initialization.

[Rent](Venue/Rent.lean) derives an ordered creation plan from the signed selector and original accounts. The independent settlement pass computes owner changes, lamport credits, payer debit and calls from the pre- and post-images. A disagreement on a commit stops comparison. The source results establish the first unaffordable call, balance conservation, 64-bit range, exact payer debit and rollback. A five-decimal mint attempts four calls and commits none. [F015](audit/FINDINGS.md#f015--rent-remaining-after-a-successful-call-sequence) shows why leaving one lamport can also roll back the transaction after the instruction succeeds. The seven collateral domain payer cases include each partial shortfall, zero balance, both edges below exemption and the first exempt positive remainder.

Assume well-formed account contexts with distinct fresh zero-lamport destinations and a previously exempt empty System payer separate from the fee payer. Assume the supplied linear rent schedule, otherwise successful System and Token calls, an ordinary mint, canonical PDA and shard-hash results, test-oracle identity, the clock and the reporter’s depth attestation. Arbitrary prefunded addresses, all Anchor variants, reason precedence, other runtime failures and every fixed-width intermediate remain open. The comparison does not establish general Rust correspondence. Whole-program invariants, all branch proofs and native resource qualification remain open.

### Funding program

[Fund](program/Fund.lean) samples reporter premiums and finalizes funding. Both signed banks, the host and the [independent calculation](../tests/reference/funding_receipts.py) agree on 85 cases (38 commits, 47 refusals). The reference uses exact rational rates and the [ledger calculation](../tests/reference/funding.py), then derives the unreduced on-chain remainder, denominator, complete event bytes and account images. Cases exercise both premium signs, minimal depth, expired authority, hold limits, boundary age, coverage, grace, clipping, carry and accumulator reset. The largest observations were 690 bytes, 10 keys, 33,438 Rust CU and 22,044 Lean CU. Reporter depth and universe completeness remain trusted.

[Wide](program/Wide.lean) handles numerators that can exceed 128 bits. [WideProof](program/WideProof.lean) establishes the full 64-by-64 product from the actual upper-word expression and the machine low word. It proves the arithmetic of a binary division step and the quotient and remainder of a scan of any fitting width. The 72-bit model agrees with signed host division toward zero for either sign when the numerator factor is at most the positive denominator. The step bounds additionally require a denominator below 2¹²⁶. See [F022](audit/FINDINGS.md#f022--funding-depth-at-the-price-limit) for the wide fixtures.

The [24,504-byte binary](program/fund.sha256) passed lowering and refinement with a 96-byte entry frame and zero heap allocation. [F023](audit/FINDINGS.md#f023--funding-program-certification) records the compiler limits. Arithmetic model equality leaves the memory operations, the nine byte calls, the derivation of all input bounds, the complete funding entries and binary memory checks open.

### Activation program

[Activate](program/Activate.lean) requires four fee counters for the market. The signed programs, host and [independent reference](../tests/reference/activation.py) agree on 57 fixtures (32 commits, 25 refusals). They include every ordering, missing, extra and duplicate witnesses, counters with zero or maximum pending amounts, reserve limits, default restrictions, stale revisions, both signs of the price scaling and index boundaries, and exhausted market and risk counters. Maxima were 769 bytes, 17 keys, 9,923 Rust CU and 21,714 Lean CU.

[ActivateProof](program/ActivateProof.lean) establishes the four-shard mask equivalence for four valid shard indices, the pending fee test, the signed index range and the signed multiplication bound for scaling the price. For nonoverlapping state and risk records, assuming a successful ordinary snapshot check that preserves both counters, the transition theorem gives the exact writes or the error and intermediate state. Revision exhaustion precedes all four stores. Risk sequence exhaustion follows tentative revision and status writes. A failed transaction must discard them.

The [12,496-byte program](program/activate.sha256) passed lowering and refinement with a 120-byte entry frame and zero heap allocation. [F021](audit/FINDINGS.md#f021--activation-binary-bounds) records the failed kernel check. The counter lookup, complete snapshot predicate, multiple simultaneous faults, arrangement of extra accounts and serialized entry remain open.

### Observation program

[Observe](program/Observe.lean) initializes local risk and funding and refreshes both ordinary and funded marks. The host, [independent Python calculation](../tests/reference/observation.py) and both signed banks agree on 157 cases (60 commits and 97 refusals). Examples include the first disallowed maker count, duplicate entries across each four-maker block, exact confidence and one unit over, changes of source, publication ages, signed timestamps, sequence exhaustion and retained prices around the deadline. The reference uses the supplied address witnesses and the fixture's common slot and timestamp. Some stored confidence caps exceed the initialization limit to exercise arithmetic over the entire field. The largest observations were 720 bytes, 11 keys, 9,776 Rust CU and 17,998 Lean CU.

* [Arithmetic](program/ObserveProof.lean) proves the 64-bit confidence threshold agrees with the exact integer inequality for all 128-bit confidence values, all 16-bit caps and prices up to 10¹⁵. The calculation splits the price before multiplication. The clock guard agrees with the signed publication window. The source boundary routine returns the strictly next 60- or 3,600-second deadline or error 6010 on signed overflow for nonnegative input times.
* [Late updates](program/ObserveRetain.lean) require a nonnegative clock, a past signed deadline, at most 32 makers, a nonwrapping record and the clock slot below the record. The source routine updates exactly the two latest acceptance words and preserves all memory outside those 16 bytes and the observable trace. The proof includes the dynamic offset. The earlier boundary record is outside this write.

The [19,760-byte program](program/observe.sha256) passed lowering and refinement with a 96-byte entry frame and zero heap allocation. [F020](audit/FINDINGS.md#f020--funding-buffer-checks) records the build and kernel limitations. Entry proofs, full maker ordering, oracle identity, on-time retention and receipt proofs remain open.

### Registry program

[Register](program/Register.lean) handles directory roots and children, tick pages, cross and isolated execution records and trader residual accounts. The two signed banks, host and [Python reference](../tests/reference/registry.py) agree on 74 cases (39 commits and 35 refusals). The reference checks the System request even on rollback, computes rent from the supplied schedule, derives each account and event image and calculates the position shard from the position address, market and version. It uses the supplied canonical address witnesses. Maxima were 464 bytes, eight keys, 5,021 Rust CU and 10,840 Lean CU.

* [Directory and shard arithmetic](program/RegisterProof.lean) relates the child check to a level and a unique parent path. Given the 34-byte directory image, the source update sets exactly the requested bit and preserves the other bits, memory outside the record and observable trace. Page IDs use the high-bit bias before division. The accepted shard counts are exactly 1, 2, 4, 8, 16 and 32. Every two-byte digest prefix maps into range.
* [Cross membership](program/RegisterFlat.lean) checks the actual source scan against the host rule on a 1,698-byte margin image with at most 16 slots. It succeeds exactly when all active signed quantities are zero. Otherwise the scan returns 6023. Either result leaves its input state intact. This state follows the attempted creation. The transaction must roll it back on refusal.

The [16,272-byte program](program/register.sha256) passed lowering and refinement with an 80-byte entry frame and zero heap allocation. [F019](audit/FINDINGS.md#f019--registry-binary-bounds) records the failed binary proof. The entry path, account derivations, syscall results, full events and transactional rollback remain open.

### Account creation program

[Create](program/Create.lean) runs eight instructions on a second signed bank. The 1,119 comparisons include 196 commits and 923 refusals. They cover protocol, signing domain, collateral domain, role, market, risk layout, margin and isolated position creation. The 84 collateral domain cases include creation of the token vault, its initialization and the two other System creates. The driver checks attempted calls in order, including program, account addresses and data, as well as the final non-program accounts including missing destinations, exact errors and rollback. A one-lamport payer remainder can fail after four successful calls. See [F015](audit/FINDINGS.md#f015--rent-remaining-after-a-successful-call-sequence). The largest observations were 565 bytes, 11 keys, 11,843 Rust CU and 27,515 Lean CU.

The [creation ledger](../tests/reference/create_receipts.py) reconstructs initialized bytes, owners, lamport movements, System account creation, SPL vault initialization and exact fixture errors. It preserves the prefix of attempted calls on rollback, including all four calls when the payer is left with one lamport. It assumes distinct keys, fresh destinations, canonical address witnesses, initialized system accounts and a fee payer separate from the creation payer. The comparison covers these inputs only.

[CreateRent.payment](program/CreateRent.lean) derives the debit from the rent sysvar in the source interpreter. With aligned scratch space below account memory it proves the scratch frame and either an unsupported-input error or agreement with the LeanSVM bank and the host rent schedule. The supported threshold is 1.0, the rate is positive and at most ⌊(2⁵³ − 1) / 10,368⌋ and the size is at most 10,240 bytes. This keeps the product exact. See [F017](audit/FINDINGS.md#f017--creation-rent-schedule).

The [23,080-byte program](program/create.sha256) passed lowering and refinement with a 144-byte entry frame and zero heap allocation. [F018](audit/FINDINGS.md#f018--creation-binary-bounds) records the failed kernel attempt. All eight creation entries have conditional source proofs through the serialized receipt.

#### Protocol initialization

[CreateReceipt.receipt](program/CreateReceipt.lean) starts at the serialized three-account entry for the eight-byte protocol selector. It proves acceptance in both directions under the input and runtime mapping. A successful return requires enough lamports, a writable signer, a fresh writable destination, the executable System Program, the derived address and the local governance key. The [writer](program/CreateStore.lean) sets the exact 42 bytes, including version, bump and governance key, and preserves memory outside the record after allocation.

* [Fresh accounts](program/CreateFresh.lean) relates the permission and identity checks to the serialized flags and key bytes. The result assumes distinct, nonduplicate account views and a zero-lamport destination for this entry.
* [Address lookup](program/CreateFind.lean) reads the syscall result and proves the descriptor writes preserve the bump. It assumes the host derivation table matches that lookup and the destination key is preserved.
* [System invocation](program/CreateInvoke.lean) proves request construction reaches the call for the stated rent and stack layout. It checks the response code, owner and length. The [bank contract](program/CreateBank.lean) assumes the prepared call succeeds exactly when affordable and supplies the resulting zeroed record, identity and balance changes. Proving the runtime actually implements that relation, including decoding the assembled buffer, remains open.
* [Settlement](program/CreateSettle.lean) proves conservation through the final stores. For a previously exempt empty System payer with a separate fee payer, the rent model commits a successful instruction exactly when the remaining balance is zero or rent exempt. An unauthorized key after a funded allocation returns 6001. The rollback projection discards that allocation. The proofs leave actual runtime rollback, complete CPI traces and general error precedence open.

Seven protocol messages include a normal success, a foreign governance key and five payer budgets. The bank refused a one-lamport shortfall, accepted exact funding, refused remainders of one lamport and one below the exemption threshold, and accepted the first exempt positive remainder. All seven matched in the signed banks, host model and Python reference.

#### Signing-domain initialization

[CreateSigning.receipt](program/CreateSigning.lean) starts from the five-account serialized request. It composes the governance authority proof with [single-account allocation](program/CreateSingle.lean) and the [signing-domain checks](program/CreateSign.lean). The [writer](program/CreateSignStore.lean) sets the exact 76 bytes, including both 32-byte fields in order and the schema number. The proof covers the all-zero refusal after allocation and derives the payer debit, destination credit and conservation on a successful return.

The proof assumes matching address results, the System call contract and preservation of the domain key and instruction bytes through allocation. It covers instruction returns under the rollback projection. CPI trace equivalence and the bank's separate rent decision for this entry remain experimental.

The 39 signed messages include an all-zero genesis, a repeated nonzero value, one high bit at each of the 32 byte positions separately and the five payer budgets around creation rent and exemption. The banks agreed on 35 commits and four refusals. Maxima were 463 bytes, seven keys, 3,906 Rust CU and 7,954 Lean CU.

#### Margin creation

[CreateMarginEntry.receipt](program/CreateMarginEntry.lean) covers serialized four-account creation, including [allocation and domain validation](program/CreateMargin.lean), the [mode check after allocation](program/CreateMarginRead.lean) and [all 1,698 output bytes](program/CreateMarginStore.lean). Under the same fresh-account and System Program assumptions, acceptance requires a writable signing payer, the matching address and domain, sufficient rent and mode zero or one. The new margin has zero cash, reservations, children and slots. Its sequence starts at one. The final stores preserve the payer and destination lamport words. Refusal uses the rollback projection.

The 274 signed cases include all 256 mode bytes at ID 4. Both valid modes also ran at IDs 0, 2³¹ − 1, 2³¹ and 2³² − 1 and at the five payer budgets around creation rent and exemption. All four comparisons agreed on 14 commits and 260 refusals. Maxima were 403 bytes, six keys, 4,579 Rust CU and 9,342 Lean CU. This covers every mode at one fixed context. The proof still assumes preservation of the input regions, supplied domain and address responses and the System Program contract. Actual bank rollback and full error ordering remain open.

#### Risk layout creation

[CreateLayoutEntry.receipt](program/CreateLayoutEntry.lean) connects the five-account serialized instruction to the host decision, payer debit, destination credit and exact 64-byte result. The [protocol and market checks](program/CreateLayoutGuard.lean) precede allocation. The [numeric checks](program/CreateLayoutStore.lean) follow the System call. With a successful allocation, an invalid field returns 6021 before the final stores. Refusal uses the rollback projection.

Tick width must be between 1 and 10¹⁵ inclusive, the cohort cap must be positive and the shard count must be a power of two from 1 through 32. The proof assumes the account images, preserved source fields, address responses and System contract. It leaves full trace equivalence and runtime rollback open.

The signed matrix crosses 12 shard counts, five tick widths and four caps, including zero and the unsigned maxima. Five more cases vary the payer budget. The 245 messages produced 38 commits and 207 refusals, with maxima of 449 bytes, seven keys, 4,524 Rust CU and 10,968 Lean CU.

#### Role grants

[CreateGrantEntry.receipt](program/CreateGrantEntry.lean) relates the serialized six-account instruction to the host decision, rent movements and the [88-byte role record](program/CreateGrantStore.lean). The [market check](program/CreateGrant.lean) requires the listed market to belong to the authorized domain. After the System call, the [clock check](program/CreateGrantClock.lean) requires a tag from 1 through 3, a nonzero key and a signed expiry strictly later than the current time. Failure at this step returns 6001. The receipt uses the original state for a refusal.

The proof relies on the supplied address responses, fresh account images, System contract, preserved fields and clock context. It proves preservation of the two lamport words across the clock read and subsequent stores. Actual runtime rollback, general error ordering and post-instruction rent enforcement remain separate.

The 300 signed cases include all 256 tag bytes for one nonzero key, a high bit in each of 32 key bytes in isolation, an all-zero key, six signed expiry cases and five payer budgets. Each tag and holder had a corresponding derived address so the late validity check could run. The two banks, host and reference agreed on 39 commits and 261 refusals. Maxima were 505 bytes, eight keys, 6,706 Rust CU and 18,730 Lean CU.

#### Isolated position creation

[CreateIsoEntry.receipt](program/CreateIsoEntry.lean) checks the five-account entry against the host decision and both output records. After allocation, [authorization](program/CreateIsoGuard.lean) checks the margin owner and status, listed market and shared domain. The [parent update](program/CreateIsoParent.lean) must increment the child count and sequence exactly. An exhausted count returns 6011. An exhausted sequence returns 6010 after a tentative count write. The refusal projection restores the original state.

The [new position](program/CreateIsoStore.lean) has 157 bytes, including its parent key, both sub-ID bytes, market ID, sequence one and zeroed unused fields. The [combined write proof](program/CreateIsoWrite.lean) preserves all other input bytes and the payer and destination lamport words after authorization. It assumes the account images, disjoint regions, lookup responses and System contract. The host's canonical address lookup and the executable's stored-bump lookup must agree on the parent. Runtime rollback and complete error ordering remain open.

The 118 signed cases include 108 combinations of four sub-IDs, three modes, three child counts and three sequence values, plus the original five cases and five rent boundaries. All four comparisons agreed on 20 commits and 98 refusals. Maxima were 433 bytes, seven keys, 5,098 Rust CU and 9,503 Lean CU.

#### Market listing

[CreateListEntry.receipt](program/CreateListEntry.lean) relates the signed six-account entry to the host decision, two ordered System allocations and three final records. The [allocation proof](program/CreateListBank.lean) derives the remaining payer budget after the market creation. Admission needs the sum of both rents. The final payer balance and both destination balances sum to the initial payer balance.

After allocation, [the domain counter and flag checks](program/CreateListGate.lean) return 6007 on an ID mismatch or a flag above one. A matching maximum ID with a valid flag returns 6010. A commit advances the domain counter by one and writes the [market and market state](program/CreateListStore.lean), including their respective domain and market keys. The [three-record proof](program/CreateListWrite.lean) preserves every byte outside the three data regions after allocation. The refusal projection restores the original state.

The proof assumes disjoint account images, canonical lookup responses, the System contract and preservation of the first allocation across the second call. The signed tests separately check attempted calls, actual rollback and payer rent enforcement. The 52 messages include four original cases, 40 combinations of five IDs, four flags and matching or mismatching counters, and eight payer budgets. All four comparisons agreed on 12 commits and 40 refusals. Maxima were 469 bytes, eight keys, 7,152 Rust CU and 17,019 Lean CU.

#### Collateral domain initialization

[CreateDomainEntry.receipt](program/CreateDomainEntry.lean) connects the serialized nine-account entry to [the host decision](program/CreateDomainHost.lean). Admission requires rent for the 82-byte domain, the 165-byte token vault and the 76-byte cash ledger. The [allocation proof](program/CreateDomainFlow.lean) follows each payer balance in order. It distinguishes the clearing program that derives the vault address from the token program that owns the new account. The authority only needs an address lookup.

After the three System creates and the intervening token initialization, [the final checks](program/CreateDomainGate.lean) require six decimals, an initialized mint and no freeze authority (6003), then domain ID zero (6002). On success [the stores](program/CreateDomainWrite.lean) change only domain and ledger data and preserve the vault. The four lamport balances sum to the payer's starting balance. The vault token amount, cash shard, three allocations and sequence all decode to zero. This implies the initial cash backing check. On refusal the visible-state model restores the input.

The proof assumes separated images, lookup agreement, rent and System contracts, [classic token initialization](program/CreateDomainVault.lean) for eligible mints and preservation of earlier accounts across later calls. It does not establish bank rent enforcement or error order inside external programs. The 84 signed cases include 35 commits and 49 refusals. The tests vary each mint key byte, the ID, decimals, freeze authority and payer funding around each allocation. They check attempted calls even when the bank rolls back a successful instruction. Maxima were 565 bytes, 11 keys, 11,843 Rust CU and 27,515 Lean CU.

### Governance program

[GovernContract](Venue/GovernContract.lean) specifies authorization from governance signature through protocol, domain, role or market, state and any required risk record. The host engine commits exactly the specified revisions, writes and ordered event bytes or preserves the input images. This uses the same PDA, clock and privilege assumptions as the other host rules. `notify` remains the shared event encoder. The [program check](program/check-engine.sh) also imports the LeanSVM source used for the signed comparison. The following results are conditional on the stated memory and context assumptions.

| Program decision | Source agreement | Remaining premises |
|---|---|---|
| [Status](program/GovernProof.lean) | Exact success, invalid transition or exhausted revision. A commit reads back the requested status and increments the revision by one. | The state and instruction words represent the selected records. The state buffer fits. |
| [Configuration](program/GovernCopy.lean) | Signed eligibility including all four words of the feed key, margins and revision. All 36 bytes are copied and the revision advances once. Other memory is unchanged. | Disjoint copy ranges and an independent revision field, with nonwrapping accesses and the declared memory image. |
| [Maintenance](program/GovernRevision.lean) | Same decision as the host revision rule, including the two overflow checks. Exact stores leading to the event call and one appended log. Failure retains the intermediate scratch state. | The entry proof below derives the guard inputs and event from the linked account images, clock and scratch bounds. |
| [Role](program/GovernRole.lean) | Context failure propagates the exact error. After context success the signed expiry test agrees with renewal or revocation. The proof identifies the two stores on each successful path. | Correct input image after context validation and the observed signed time for renewal. |

[Entry routing](program/GovernRoute.lean) links the four, five and six account branches to their serialized inputs. [Authority](program/GovernRoot.lean) checks the signer, protocol and domain. [Market admission](program/GovernGate.lean) also checks the market and state, accounting for reuse of one address buffer. A successful path preserves caller input and the observed clock, logs, calls and return data across these checks.

* [Status and configuration](program/GovernFive.lean) establish both directions of the decision and the two complete output images. After valid context, a bad request returns 6007 and an exhausted revision returns 6010. The latter can follow a tentative write. Refusals project to the original state.
* [Role updates](program/GovernRenew.lean) check the domain link, authority, role record and writability. A zero timestamp clears the flag without reading the clock. A nonzero timestamp must be strictly later than signed Unix time or the authorized request returns 6001. The result includes the exact 88-byte record.
* [Maintenance](program/GovernCommit.lean) checks the [risk record](program/GovernRisk.lean) and [all revision conditions](program/GovernWords.lean) before accounting for [five stores across three images](program/GovernWrites.lean). The [event](program/GovernEmit.lean) uses the original margin, the new margin and both updated counters. The receipt includes all 81 event bytes and the frame outside the three output records above scratch space. An invalid authorized request returns 6007. Exhaustion of either counter returns 6010, including the second overflow after the first revision has changed. Both refusals preserve the original state in the rollback projection.

The proofs require the specified selector and length, the serialized account images and memory layout, and agreement of [address checks](program/GovernCheck.lean) with host witnesses. They derive success or refusal under these assumptions. The [version check](program/GovernInput.lean) returns its specified error without writes when the record has the declared owner, length and discriminator. General error order before successful context checks, arbitrary aliases, runtime serialization and the bank rollback mechanism remain open.

[Govern](program/Govern.lean) also executed 89 of the governance cases in a second LiteSVM bank, using the same signed bytes. Twenty-five committed and 64 refused. Both banks had identical non-program account images including lamports, ordered events, exact errors and rollback. Neither program made an inner call on these fixtures. The maximum message size was 475 bytes with up to eight keys. Peak consumption was 4,417 Rust CU and 8,791 Lean CU. This comparison includes change and revocation of an existing role, market status, market configuration and maintenance revisions. Both checks use stored bumps under the fixture's canonical address assumption.

The [independent reference](../tests/reference/governance.py) derives errors, complete record bytes and logged payloads for the same 89 cases from the original signed bank projection. It checks both counters before writing. The program makes provisional writes before checking each counter. Both produce the same committed state. Cases cover all four feed words, signed expiry extremes, stale and exhausted revisions, role and market versions and disagreement of the two market identifiers. [F016](audit/FINDINGS.md#f016--governance-version-errors) records a difference found by this comparison and the correction to the Lean program. The reference assumes canonical address witnesses, distinct records and the fixture clock. Unsupported contexts fail the comparison.

[Reporter use](Venue/RoleUse.lean) links a committed update to the host funding reader. Applying the same expiry again at the same time is idempotent. A revoked or expired role cannot authorize a sample against the updated record. A successful sample requires the designated signing reporter, role tag, market, current expiry and matching risk revision. This result assumes the updated record is supplied. Transaction replay protection and freshness across arbitrary histories remain open.

The 9,744-byte [file](program/govern.sha256) passed lowering and refinement. The compiler reports a 48-byte entry frame and zero heap allocation. The [kernel attempt](audit/FINDINGS.md#f014--governance-program-bounds) fails at frame separation. Run the engine driver with `--kernel` to test all seven binaries and retain failures. To run just the administration fixture after building, pass `"$OWNER_DIR/govern.so" "$OWNER_DIR/create.so" "$OWNER_DIR/register.so" "$OWNER_DIR/observe.so" "$OWNER_DIR/activate.so" "$OWNER_DIR/fund.so"` after the Rust binary.

## Isolated release and engine replay

[Release](Venue/Release.lean) prices the position, collects debt, tests available cash after reservations and moves the released amount into its parent. [Tick](Venue/Tick.lean) tracks whole cash and exact quantities, generation changes and the page bitmap. Source results cover the funded payment, reclassification, cell contributions and same-cell generation. All 52 signed releases matched between Rust, the Lean host, the [compiled program](program/Release.lean) and the [Python ledger](../tests/reference/release_receipts.py). There were 34 commits and 18 refusals with maxima of 45,753 Rust CU, 61,237 Lean CU, 670 bytes and 14 keys. Cases include negative pages, crossing zero, fractional balances and a late ledger overflow. [F013](audit/FINDINGS.md#f013--membership-event-on-a-flat-release) records the missing event found during replay. General agreement of page writes, read completeness, ordered events and all refusal paths remains open.

[Tick](program/Tick.lean) constructs both membership images, updates the affected cells, whole-atom counters and occupancy bits and preserves a generation when the position stays in its cell. The reference rebuilds the change from rational position entries and the supplied page witnesses. The comparison includes unchanged neighbors, exact event prefixes on refusal and positions of both signs. For a million lots at the 100-atom mark, 100,000,001 cash atoms and a funded fraction one tick short of an atom, the release of 90,000,001 leaves exactly the 10,000,000 required whole atoms. One more refuses with 6012.

[TickProof](program/TickProof.lean) relates the 128-bit division model to floor division for either sign, derives the signed page range and proves the reduced aggregate limit equivalent to the host check. The loop's memory implementation, page selection and writes still require a source proof. The [35,600-byte program](program/release.sha256) passed lowering and refinement. The [binary check](audit/FINDINGS.md#f025--isolated-release-binary) failed.

After running the combined build above, pass its printed output directory as `OWNER_DIR`.

```sh
python3 -B onchain-lean/audit/engine.py "$RUST_DIR" "$OWNER_DIR/owner.so"
```

[Engine](Venue/Engine.lean) dispatches only by the first eight instruction bytes. The table has 34 distinct names and selectors. Short or unknown selectors refuse. Selection is independent of the accounts, lookup results and host responses. An accepted owner instruction inherits the owner contract and accounting result. All refusals leave the account projection unchanged with no committed event, including failures after an attempted transfer. The optional transfer field records only a cash token transfer. Account creation calls and rent effects remain outside this field and are tested separately.

The command compares the [elaborated table](audit/EngineTable.lean) with the instruction register. It reruns both drivers through that same dispatcher and compares [the reviewed table](audit/engine.tsv) by signed instruction selector with [the register](audit/handlers.tsv). Every one of the 34 engine selectors requires both a commit and a refusal. Review changes with `--write` and inspect the diff. All 2,913 Rust messages (653 commits, 2,260 refusals) must have a positive measured compute count on the signed Lean bank. The integrated replay rejects missing second-bank coverage before writing any table. This table measures fixture coverage only.
