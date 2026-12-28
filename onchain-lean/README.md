# Rivalt Lean

**Decision after the [executable pilots](pilots/README.md)** — Continue source proofs and keep Rust as the implementation. The signed tests exercised four-seed token transfers and two sequential maker responses. The [C12 compiler](pilots/COMPILER.md#c12-custody-and-the-port-decision) certified Select and Quotes together. The original collector has a [source proof](pilots/fork/CustodyCollect.lean) of the account walk and header preservation across up to 16 markets. The [C11 sender](pilots/COMPILER.md#c11-ordered-binary-events) proves the order and content of two pre-encoded events. The original Custody and its event variant both failed binary certification. The [C13 revisions](pilots/c13/README.md) passed both kernel checks on the same fork. Their event-bearing entry has a checked admission theorem against the tested bytes. [C14](pilots/c14/README.md) exercises a complete signed two-lot opening with three nominees under both route policies. Its [upstream review](pilots/c14/UPSTREAM.md) separates reusable compiler work from venue rules. General execution, implementation and whole-system proofs remain open. A green observation job on the pinned compiler records the original baseline.

### Pilot input sizes

Run `pnpm exec vitest run packages/sdk/src/lean-pilot-wire.test.ts` after the standard workspace install. The [offline test](../packages/sdk/src/lean-pilot-wire.test.ts) signs synthetic v1 messages with distinct account addresses. A single withdrawal with 16 markets and 16 collections takes 2,059 bytes and 58 keys with the owner paying, or 2,155 bytes and 59 keys with a separate payer. The [transaction ceilings](../docs/design/02-accounts-and-custody.md#8-account-lock-and-size-engineering) are 4,096 bytes, 64 accounts and 1.4M CU. This fixture requests 256 KiB heap and a 32 MiB loaded-data budget. The maker codec writes 142 bytes for a quote instruction including its discriminator and 166 bytes for the response.

These are wire measurements only. Account validity, actual calls, execution cost, rollback and headroom for bundled operations require runtime tests. See [F001](audit/FINDINGS.md#f001--calls-to-other-programs) for the signer and return-data requirements.

The first milestone gives the venue a checked specification and a register of open program obligations. **All full venue handlers and release binaries remain unverified.** The Rust programs remain the implementation. The comparison target is the fresh schema-7 `local-unified` build at `d6f21d3d`, including both maker identities. The schema-6 control, private recovery profiles and the local test oracle have separate evidence. The default financial write gate remains in place.

[Phase 2](PHASE2.md) checks cash arithmetic, cross admission, owner operations and membership. The 64-bit planner agrees with the integer model for every input. The [engine replay](audit/engine.tsv) compares signed Rust to the Lean host on all 34 financial instructions. All 3,688 cases also ran on signed Lean banks and passed independent Python comparisons using the fixture inputs. Isolated releases include independent tick accounting and proofs for signed rounding and the cohort limit. The 48 deposit and withdrawal messages include attempted transfers and event prefixes, independent ledger comparisons and exact errors. The owner and governance instructions have ten conditional receipt proofs and independent Python comparisons. The [protocol](PHASE2.md#protocol-initialization), [signing domain](PHASE2.md#signing-domain-initialization), [margin](PHASE2.md#margin-creation), [risk layout](PHASE2.md#risk-layout-creation), [role grant](PHASE2.md#role-grants), [isolated position](PHASE2.md#isolated-position-creation), [market listing](PHASE2.md#market-listing) and [collateral domain](PHASE2.md#collateral-domain-initialization) entries bring the total to eighteen conditional receipt proofs. These eight assume a System Program contract. The domain proof also assumes classic token initialization. The eight creation instructions share a proof of the rent calculation and a [reference ledger](../tests/reference/create_receipts.py) for account initialization and payer rent. Six [registry receipts](PHASE2.md#registry-receipts) bring the financial total to 24. The page proof derives the emitted event from the initialized header and key. The six registry instructions have independent Python comparisons, including the byte-level placement check for isolated positions. All four [observation entries](PHASE2.md#observation-program) have receipts, bringing the financial total to 28. The funding setup proof covers the entire maker list and both System allocations. The refresh proofs cover local feed identity, confidence arithmetic, the signed publication window, exact snapshot bytes, emitted data and funding marks on both sides of the deadline. [Activation](PHASE2.md#activation-program) brings the total to 29. Its receipt connects signed counter permutations, reserve checks and integer bounds to the two updated records. Funding adds rational receipt comparisons and a [source proof](program/WideDivide.lean) of the two-word divider, including its guards, signed remainder and memory effects. The [premium caller](program/FundPremium.lean) derives its input bounds and proves the exact rate and discarded fraction. [Time integration](program/FundThrough.lean) covers both hold intervals, including the first observation and exact signed accumulation. [Report admission](program/FundReport.lean) checks the two publication clocks and prior digest under a readable account context. Signer admission and finalization remain open. All nine binary proofs and complete instruction proofs remain open.

## What has a proof

Read the statements before the [proofs](Venue/Proofs.lean). Each row describes a mathematical projection. The last column names what we must still connect to the real implementation.

| Statement | Model guarantee | Still required from the program |
|---|---|---|
| [Headline.Conservation](Venue/Headline.lean) | Every prefix of the one-market journal preserves matched lots, signed claims reconciliation and custody slack. | Count every market, allocation, receipt, remainder and shard exactly once, and derive the journal from each writer. |
| [Headline.FundedWithdrawal](Venue/Headline.lean) | Under funded admission, withdrawals respect reservations and leave enough for initial margin including losses. | Decode the entire portfolio, collect debt, check signer, current inputs and token deltas. |
| [Headline.OneBudget](Venue/Headline.lean) | Each debt gets the smaller of its amount and the cash left after preceding debts. Every slot retains its exact unpaid balance. | Show the actual market ordering and conversion from internal units. |
| [Never.SignedFill](Venue/Never.lean) | Successful modeled Best fills respect the nominee list, quantities, leg limit, fee and all-in bounds and require the winning pages. | Authenticate every input, derive the search and required pages, enforce other signed terms and commit both sides atomically. |
| [Never.NoDowngrade](Venue/Never.lean) | A missing winning page rules out a successful fallback to a worse route. | Connect the modeled page set to the physical tick directory and rollback. |
| [Never.ScopedHolds](Venue/Never.lean) | A session release preserves other markets and independent holds. | Prove the session, membership and aggregate hold records are current. |
| [Never.NoShortcut](Venue/Never.lean) | A nonnegative account has no isolated deficit. Underfunding blocks the private paused payment. | Authenticate the incident, reconstruct every creditor and distinguish the private exception from ordinary settlement. |
| [Exit.FundEveryone](Venue/Exit.lean) | After any permitted prefix in one stable, clear, exactly backed isolated incident, at most one additional payment per remaining slot suffices. | Establish complete slots, authorizations, transaction resources and the separate path to a wallet. |
| [Exit.NoUnfundedExit](Venue/Exit.lean) | A conserved cash budget below total obligations cannot pay them all without an inflow. | Characterize permitted progress and remaining rights when insurance and available backstops are exhausted. |

[Witnesses](Venue/Witnesses.lean) cover nonzero custody, both first payees for 50 + 50, refusal at 80, two 70 debts against 24 cash, and a five-check route with feasible proceeds of 4,999. A modeled payment funds a claimant's balance. The exit proof assumes a fixed gate, whole claims and access to each beneficiary. It provides a finite sequence without promising elapsed time or scheduling. It does not grant a payment permission in the unified profile.

## Audit and reproduce

Use Python 3.11+, Rust 1.97.1 and Lean 4.36.0 via elan or PATH. The [original models](../formal) keep their Lean 4.19.0 build. Both Lake projects use the same model files with separate build caches. The first new build checks out [lean-svm](https://github.com/aeyakovenko/lean-svm/tree/dca7379d8963c66e87bcaa6d6936816febbfad71) at a fixed revision. Run from the repository root.

```sh
source ops/env.sh
python3 -B onchain-lean/audit/inventory.py
python3 -B onchain-lean/audit/test_inventory.py
python3 -B onchain-lean/audit/proofs.py
(cd onchain-lean && lake env leanchecker --fresh Venue)
python3 -B onchain-lean/audit/cash.py
python3 -B onchain-lean/audit/portfolio.py
```

[Check.lean](audit/Check.lean) examines the elaborated program of proofs. Each public closed proposition in Headline, Never and Exit must have a theorem of exactly that type in Proofs. The transitive axiom check allows only `propext`, `Classical.choice` and `Quot.sound`. The fresh checker replays the imports. The [statement snapshot](audit/statements.txt) exposes edits to public propositions and the signatures of named results. Regenerate from the repository root with `python3 -B onchain-lean/audit/proofs.py --write-statements` and review the diff alongside any changed definitions. Matching pretty-printed types cannot validate the economic meaning or completeness of the specification.

The [handler table](audit/handlers.tsv) records program, discriminator, unified disposition, planned implementation PR, writer family, related invariants, branch examples, static signer and writable accounts, and the distinct proof target. Every row is open. `review` marks an instruction present in the unified or maker interface. `refuse` requires a refusal proof for the private-only call. The same four maker operations apply to each maker ID. Static accounts exclude dynamically supplied records. Variants are review prompts. Full branch coverage and derived read/write sets must be established during implementation.

[Inventory checks](audit/inventory.py) reconcile the table with the Anchor dispatch modules, unified, recovery and maker IDLs, the [writer inventory](../docs/design/recovery.md#writer-inventory) and [all 23 invariants](../formal/COVERAGE.md). The [scope file](audit/scope.json) pins the reviewed dispatch sources, build recipe, feature definitions, interfaces and compiler. Reconcile changes before refreshing file hashes. These checks cannot infer effects behind a helper call or certify feature behavior.

### Compiler boundary

Run `bash onchain-lean/audit/compiler.sh` on a builder with room for the native compiler. It checks an upstream non-CPI fixture against the exact supplied ELF, checks rejection of different bytes and records the expected refusal for the upstream CPI fixture. Only the specific documented reason counts as a refusal. The job must be reviewed when the pin changes. See the [compiler audit](https://github.com/aeyakovenko/lean-svm/blob/dca7379d/AUDIT.md) and [open compiler work](https://github.com/aeyakovenko/lean-svm/issues/173).

The reviewed compiler models a specific Agave 4.3.2 feature set. Rivalt's [scheduling evidence](../docs/operations/validation.md) uses instrumented 4.2.2. Reconcile feature and syscall behavior before using a shared runtime for the pilots. Account serialization, bounds, loader, rollback, external program rules, pricing, scheduling and deployment identity all need explicit treatment. Native checks, reproducible hashes and measurements stay separate from theorems about bytes.

## Parallel checks

The required `venue-proofs` status checks that both jobs finish successfully. `venue-source` runs the inventory, statement checks, fresh Venue replay and custody comparison with Rust 1.97.1. In parallel, `venue-compiler` builds the pinned compiler with four Lean threads. Afterward the upstream fixtures run alongside the pilot checks. Each pilot gets a separate one-thread worker, freshly emitted bytes and its own proof log. The aggregate checks all three hashes and verdicts. Reproducing the documented refusals only passes observation mode.

Only a push to main touching the compiler inputs or workflow can populate the shared dependency cache. Its key binds the runner, Lean toolchain, locked dependency, Lake configuration and preparation script. Every run still checks the pin and runs Lake. The cache excludes Venue, generated certificates, test artifacts and verdicts. A cold run works without a cache. For local reproduction the existing two scripts still run serially with parallel pilot workers.

## Delivery sequence

| Phase | PR | Review condition |
|---|---|---|
| Foundations | 1. Specifications and infrastructure | Review every named guarantee, its assumptions, open handler map, findings, compiler boundary and reproductions. |
| Foundations | 2. Executable pilots | Prove deposits and withdrawals including 16 occupied cross slots and token calls. Prove Explicit and Strict Best with three nominees, two maker legs, quote return data, fee and reservation accounting, missing pages and budget refusals. |
| Implementation | 3. Financial engine | Verify custody, account identity and lifecycle, funding, risk ticks, margin and directory completeness. |
| Implementation | 4. Makers and execution | Verify both maker builds, signed authority, reservations, packed orders, all-in and gross terms, and atomic effects. Then prove policy-specific rankings and ties, with BestOfMenu limited to its signed list of at most 16 splits. |
| Implementation | 5. Insolvency and recovery | Verify liquidation eligibility, priority, insurance, transfer, reserves, ADL, sessions and resumption at every committed step. |
| Whole system | 6. Histories and exit | Establish all applicable invariants from initialization by induction. Prove individual and joint exits including the final beneficiary under explicit market, funding and scheduling premises. |
| Whole system | 7. Binaries and qualification | Independently rebuild and recheck every in-scope first-party program, compose the proofs with exact sBPF bytes, qualify the candidate and separately review a single local cutover. |

The [pilot protocol](pilots/README.md) sets the acceptance budgets. For a complete comparison use identical v1 messages, initial accounts and pinned runtime features across Rust and Lean. Compare signed outcomes, bytes, events, transfers, independent projections, refusal classes, compute distributions and maxima, stack, heap, transaction size, locks and scheduling. Preserve the existing portfolio and execution bounds. Report source feasibility and binary feasibility separately. Require demonstrable support for both CPI patterns before committing to a full binary-verified rewrite. Keep compiler work separate if it requires a fork.

Every implemented handler needs independently stated admission and refusal conditions, exact effects, unaffected accounts, checked arithmetic and reachable examples. A successful fill enforces signed terms at execution. Future losses on the resulting exposure are governed by the risk engine. Global optimality, guaranteed fills, perfect SDK discovery and price quality are outside these promises.

Record failures in the [findings register](audit/FINDINGS.md). Report unproved claims explicitly. No economic rule, production deployment or funding is authorized by this plan.
