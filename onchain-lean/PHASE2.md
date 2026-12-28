# Phase 2 · Executable financial rules

The goal is to show which instructions can commit, which must refuse and exactly what each commit changes. Work in the Rivalt repository from the schema-7 `local-unified` contract in the [scope manifest](audit/scope.json). Keep the Rust implementation, compiler pin, signed domains, account layouts and default financial write restrictions. The [pilots](pilots/README.md) are evidence about specific programs. They do not discharge any of the [92 handler obligations](audit/handlers.tsv).

## Progress

The [signed replay](audit/engine.tsv) covers every financial engine selector. Each case runs the signed Rust transaction and sends its original inputs to the Lean host. For the owner and governance subset, a second bank also runs the same signed transaction on a compiled Lean program. The second bank cases are included in the host total.

| Financial engine comparison | Selectors | Commits | Refusals |
|---|---:|---:|---:|
| Rust and host, also signed Lean | 10 | 214 | 1,072 |
| Rust and host only | 24 | 173 | 214 |
| Total | 34 | 387 | 1,286 |

All ten second-bank selectors now have a conditional proof from the serialized Lean entry to a receipt. They cover [attachment](#signed-cross-attachment-entry), [margin retirement and delegation](#two-account-owner-instructions), [isolated position retirement](#isolated-position-retirement), [both cash movements](#cash-movement-receipts) and [all four governance entries](#governance-program). These are theorems about source under a declared input and runtime mapping. The signed tests compare them with Rust on concrete banks.

All 92 whole-handler obligations remain open. The remaining 58 selectors belong to makers, execution, insolvency and recovery. The numbers above measure fixture coverage. The sections below identify which parts also have source proofs and which assumptions still need evidence.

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
* The signed run checked 44 synthetic v1 transactions, 26 commits and 18 refusals. LiteSVM executed Rust. The Lean host adapter consumed the decoded instruction bytes, meta flags and original account data. Compare all input account data after execution, attempted token payloads and keys, and committed event bytes in order. The Rust run also asserts expected error codes and reverted log counts separately. Maxima were 2,155 bytes, 59 keys and 264,536 Rust CU.

Both handlers stay open. The adapter assumes ordinary initialized non-native SPL accounts and canonical PDA results. It does not implement every Anchor/SPL failure, distinguish Lean refusal codes or model attempted log prefixes on rollback. The portfolio uses mathematical integers with validity guards. General bounds on intermediate arithmetic, all account and event encodings, platform behavior and execution of this source as a signed program remain to verify. C13 certified a different, restricted program.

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

Use a clean checkout of the [compiler fork](https://github.com/arnabnandikgp/lean-svm/commit/bfc8ff5a86e70d213cff3ab14616caa3e2f3a825) and the same reviewed clearing build. The combined driver prints an output directory, verifies both program hashes and runs the engine comparison. Each TypeScript driver reports the case name, Rust outcome, calls, Rust CU, bytes, keys, Lean CU and selector. A zero Lean CU entry means host comparison only.

* 1,276 signed messages matched the Lean host projection, including the previous 44 cash cases. For the other 1,232 (201 commits and 1,031 refusals), LiteSVM also ran the identical signed transaction on a second bank with the [owner program](program/Owner.lean). The comparison covered full non-program accounts including payer and balances, exact custom errors, no inner calls, event data in order and rollback. The 136 successful attachment cases cover every insertion index for each initial width from zero to 15. The existing slots now carry a mixture of signed exposure, claims, reservations and open orders. Unused padding starts at 0xa5. The [Python owner reference](../tests/reference/owner.py) decodes the initial wire and images independently for all 1,232 cases. It reassembles positions by sorted market ID and computes custody movements, event bytes, refusal codes and rollback without reading any program output. It uses the fixture's typed addresses, signed privileges and equal slot and timestamp, and requires canonical initialized records. The signed matrix includes all 256 flag bytes for both margin modes and both account kinds. These synthetic inputs include combinations that might not be reachable from initialization. Checks with multiple simultaneous refusals include active session before capacity, capacity before duplicate, obligations before payment and amount before exhausted sequence.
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

The [driver](../tests/rpc-contract/lean-admin.ts) compared 353 signed cases (132 commits and 221 refusals) against the [Lean reader](audit/AdminBank.lean). Maxima were 26,421 Rust CU, 769 bytes and 17 keys. Each row includes the second bank CU if the program is supplied. The host comparison covers acceptance, owners, non-executable data, instruction-account lamports, ordered committed event bytes and both attempted and committed System and Token calls. The driver separately checks Rust errors, exact rollback of instruction accounts, creation payloads, rent, signer debit and vault initialization.

[Rent](Venue/Rent.lean) derives an ordered creation plan from the signed selector and original accounts. The independent settlement pass computes owner changes, lamport credits, payer debit and calls from the pre- and post-images. A disagreement on a commit stops comparison. The source results establish the first unaffordable call, balance conservation, 64-bit range, exact payer debit and rollback. A five-decimal mint attempts four calls and commits none. [F015](audit/FINDINGS.md#f015--rent-remaining-after-a-successful-call-sequence) shows why leaving one lamport can also roll back the transaction after the instruction succeeds. The seven payer cases include each partial shortfall, zero balance, both edges below exemption and the first exempt positive remainder.

Assume well-formed account contexts with distinct fresh zero-lamport destinations and a previously exempt empty System payer separate from the fee payer. Assume the supplied linear rent schedule, otherwise successful System and Token calls, an ordinary mint, canonical PDA and shard-hash results, test-oracle identity, the clock and the reporter’s depth attestation. Arbitrary prefunded addresses, all Anchor variants, reason precedence, other runtime failures and every fixed-width intermediate remain open. The comparison does not establish general Rust correspondence. Whole-program invariants, all branch proofs and native resource qualification remain open.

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

The proofs require the specified selector and length, the serialized account images and memory layout, and agreement of [address checks](program/GovernCheck.lean) with host witnesses. They derive success or refusal under these assumptions. Error codes before successful context checks, arbitrary aliases, runtime serialization and the bank rollback mechanism remain open.

[Govern](program/Govern.lean) also executed 54 of the governance cases in a second LiteSVM bank, using the same signed bytes. Thirteen committed and 41 refused. Both banks had identical non-program account images including lamports, ordered events, exact errors and rollback. Neither program made an inner call on these fixtures. The maximum message size was 475 bytes with up to eight keys. Peak consumption was 4,417 Rust CU and 8,789 Lean CU. This comparison includes change and revocation of an existing role, market status, market configuration and maintenance revisions. Both checks use stored bumps under the fixture's canonical address assumption.

The 9,720-byte [file](program/govern.sha256) passed lowering and refinement. The compiler reports a 48-byte entry frame and zero heap allocation. The [kernel attempt](audit/FINDINGS.md#f014--governance-program-bounds) fails at frame separation. Run the engine driver with `--kernel` to test both binaries and retain failures. To run just the administration fixture after building, pass `"$OWNER_DIR/govern.so"` as the second file argument.

## Isolated release and engine replay

[Release](Venue/Release.lean) prices the position, collects debt, tests available cash after reservations and moves the released amount into its parent. [Tick](Venue/Tick.lean) tracks whole cash and exact quantities, generation changes and the page bitmap. Source results cover the funded payment, reclassification, cell contributions and same-cell generation. The 44 signed Rust releases included 28 commits and 16 refusals, up to 44,032 CU, 670 bytes and 14 keys. Cases include negative pages, crossing zero, fractional balances and a late ledger overflow. [F013](audit/FINDINGS.md#f013--membership-event-on-a-flat-release) records the missing event found during replay. General agreement of page writes, read completeness, ordered events and all refusal paths remains open.

After building the owner program above, pass its printed output directory as `OWNER_DIR`.

```sh
python3 -B onchain-lean/audit/engine.py "$RUST_DIR" "$OWNER_DIR/owner.so"
```

[Engine](Venue/Engine.lean) dispatches only by the first eight instruction bytes. The table has 34 distinct names and selectors. Short or unknown selectors refuse. Selection is independent of the accounts, lookup results and host responses. An accepted owner instruction inherits the owner contract and accounting result. All refusals leave the account projection unchanged with no committed event, including failures after an attempted transfer. The optional transfer field records only a cash token transfer. Account creation calls and rent effects remain outside this field and are tested separately.

The command compares the [elaborated table](audit/EngineTable.lean) with the instruction register. It reruns both drivers through that same dispatcher and compares [the reviewed table](audit/engine.tsv) by signed instruction selector with [the register](audit/handlers.tsv). Every one of the 34 engine selectors requires both a commit and a refusal. Review changes with `--write` and inspect the diff. Of 1,673 Rust executions (387 commits, 1,286 refusals), 1,286 also ran as signed Lean transactions over ten selectors. The rest use the Lean host comparison. A zero in the second bank column means there was no such signed Lean comparison. This table measures fixture coverage only.
