# Rivalt financial specifications

These proofs describe selected economics of the [numbered contract](../docs/design/01-architecture-and-math.md) at the VQ08 baseline `cfbf0ea4`. See [coverage](COVERAGE.md) for the exact scope. A proof of an equation is useful even when the instruction that should establish its premises has no proof yet.

## Reproduce locally

With the toolchain in `lean-toolchain` on PATH (or elan resolving the pin) and Python 3.10+, run from the repository root

```sh
python3 -B formal/check.py
```

No Mathlib, hosted prover, wallets or RPC needed. The check builds all imported proofs with warnings as errors and queries Lean for each named theorem's dependencies. The trusted base includes the Lean kernel and the standard logical principles reported by the checker. Review the definitions and premises too. A checker cannot tell whether a theorem states the right contract.

## Reading the models

* [Model](Rivalt/Model.lean) defines finite committed histories. `Trace.preserve` lifts an initial invariant and a one-step argument to all reachable states. A refused request can leave the history unchanged. This assumes atomic commits and says nothing about how rollback is achieved.
* Use integer subatoms for aggregate accounting or uniformly rescale an exact whole-atom book. Lots are signed. Resources include settlement reserves. Count each funded unit once. Other markets' allocations stay earmarked in a one-market projection. Authority, sharding, register completeness and a valid initial projection are external obligations.
* Unless widths appear explicitly, theorems use mathematical integers or naturals. A successful model step need not fit machine bounds. Check Rust arithmetic, serialization, instruction guards and scheduling separately. Kani, differential tests, LiteSVM and signed bank evidence answer different questions.
* This tree makes no release, deployment or policy decision. Recheck the mapping when economics or writers change. Never infer approval to distribute a shortfall from a conservation identity.

### FV02 · [Conservation](Rivalt/Conservation.lean)

Given a valid book, any finite interleaving of the nine modeled operations preserves signed lots, T − S + X, coverage, exact vault surplus and other earmarks. See [Law III](../docs/design/01-architecture-and-math.md) and [settlement](../crates/financial-core/src/settlement.rs). A write-off records extinguished debt. Its authorization and amount are inputs. The projection alone permits spending reserved resources, so never use it for admission. The fee proof counts all protocol and insurance atoms and the remaining quarter-atom carry over any finite fee stream. The final-fraction proof concerns only the split of one atom.

### FV03 · [Fully backed payments](Rivalt/Payout.lean)

For [isolated pending settlement](../crates/financial-core/src/obligations/payment.rs), assume complete stable beneficiary slots, whole flat nonnegative claims, current verified custody and capacity, and no competing changes. `zeroBlockers` and `replaceField` apply separately to the nonnegative fields of [Totals](../crates/financial-core/src/obligations.rs). Identity, scan completeness and atomic maintenance of the real registers remain assumptions.

Matching the entire pool is necessary for each modeled positive payment. A payment reduces the remaining obligation by exactly the pool debit, preserves each slot's cash plus claim, and projects to FV02. Any prefix admits a finite completion with access to beneficiaries. Every completion yields the same per-slot balances, even with arbitrary splits or ordering. This assumes valid positive requests can be submitted and does not imply keeper liveness. Fractions, changing holds, reopening and shortfalls lie outside the completion result.

### FV07 · [Early correspondence pilot](Rivalt/Pilot.lean)

We placed this pilot directly after FV03 to test the proof-to-code connection before widening the model. There are three distinct checks.

1. Lean derives necessary and sufficient conditions for the modeled checked debit and credit (including the u64 addition limit) and for a flat, nonnegative trading-only whole-atom payment with a valid price and index. A positive funded payment to the first slot under the verified gate realizes an FV03 step and the same disjoint bucket move. A zero minimum can allow zero at the primitive. The adapter still requires progress.
2. [Kani harnesses](../crates/financial-core/src/proofs.rs) check the actual Rust against the corresponding arithmetic predicates. `fv07_full_width_funded_move` quantifies all three u64 inputs with u128 reference addition. `fv07_flat_funding` uses a u8 claim and u16 pool, request, minimum, cash or distance from the cash cap, and either restriction flag. Both use unwind 6. The harness/spec correspondence is manually reviewed. No extraction or general Rust semantics proof is claimed.
3. `python3 -B formal/compare.py` compares the Lean executable and [Rust host adapter](../crates/financial-core/examples/formal_pilot.rs) on deterministic small grids and boundary inputs. It checks acceptance or refusal, balances and, for funding, amount, trading, funding and all three journal fields in unified subatoms. Rejection codes are coarsened. This is sampled agreement, independent of Kani. CI runs this and the Lean check.

Run from the repository root with Rust and Kani on PATH (tested with Kani 0.68.0, CBMC 6.11.0).

```sh
source ops/env.sh
python3 -B formal/compare.py
cargo kani -p rivalt-v03-core --features unified \
  --harness fv07_full_width_funded_move --harness fv07_flat_funding --output-format terse
```

### FV04 · [Risk](Rivalt/Risk.lean) and [funding](Rivalt/Funding.lean)

* [Risk keys](../crates/financial-core/src/risk.rs) give exact normal maintenance including the equality boundary. Signed floor and page decomposition handle negative ticks. The interval implications use a positive size, normalized weight and a half-open membership hypothesis. Same-side aggregate surplus follows for a common coordinate. None of this proves who is present on a page.
* The [leg equations](../crates/financial-core/src/lib.rs) conserve aggregate claims on a matched trade even for arbitrary realized slices. This shows why conservation by itself cannot certify the correct cost slice. Loss-only preparation leaves positive open gain open. Settlement moves a signed amount between cash and realized trading with a common index checkpoint. This is an algebraic identity, with category attribution and permissions checked separately.
* Admission deducts every negative claim and reservations in common units. Virtual maintenance allocations require a complete signed budget, including flat claims. With at least one active leg a nonpositive total implies at least one candidate. Actual portfolio enumeration and the rounded initial requirement are inputs.
* [Finalization](../crates/financial-core/src/funding.rs) assumes valid schedule, observation summary, mark freshness flag and computed increment. Proved the 80% boundary, grace fallback, epoch advance, immediate replay refusal and aggregate cancellation at zero net lots. [Scenario valuation](../crates/financial-core/src/default.rs) withholds only positive pending net claims and interpolates monotonically in surplus × BPS. It does not decide liquidation.

### FV05 · [Default and recovery](Rivalt/Default.lean)

For [sorted whole debts](../crates/financial-core/src/settlement.rs) the same free cash can be spent once. FV05 proves the exact additional funds needed. In the [VQ mixed case](../docs/verification/venue-followup.md), starting at 24 against 70 and 70, 115 more still leaves one due. The 116 threshold is necessary and sufficient to collect these debts. The partial outcomes are model calculations. They do not assert the program admits partial collection in a given session. Clearing this debt leaves open risk. Dropping a modeled session hold leaves other markets and other holds intact.

An isolated incident requires negative equity. For [an eligible isolated full pair](../crates/financial-core/src/adl.rs), the signed close price adjustment consumes exactly the deficit from current opposing profit. The remaining claim is unpaid. Size matching, executable price, actual priority, unreserved eligibility, pool headroom and availability of the pair are separate conditions. [Insurance](../crates/financial-core/src/resolution.rs) budget and refund arithmetic and [receipt](../crates/financial-core/src/risk.rs) endpoint bounds assume complete, valid and singly consumed inputs.

An exact external top-up can enable FV03 under its other premises. With insufficient resources, conservation alone rules out full payment in cash. This leaves policy, actual replenishment, progress under scarcity and reopening unresolved.

### FV06 · [Signed JIT](Rivalt/Routing.lean)

The [Strict Best](../docs/unified-execution.md) model uses only positive legs in canonical order and a finite list of enumerated routes. An executed route has at most two legs, live identities and structural epochs from the signed set of up to three, exact quantity, one rounded fee, and acceptable all-in price. Before the page check, a winner exists exactly when an eligible route does. Its net cost is minimal on buys or proceeds maximal on sells among those routes. Missing a required page of that winner refuses execution.

Examples include an outsider, a three-leg alternative, a missing winning page and a sell fee plateau. The model uses the [tie order](../crates/maker-interface/src/routing.rs), but the general optimality statement concerns the economic score. Actual tie equivalence, authentication, enumeration and pruning, unused candidates, [financial admission](../programs/clearing/src/selection.rs), account and page derivation, and atomic writes are external. No global or exhaustive integer split optimum is asserted. Explicit and menu policies have separate contracts.

### FV07A · [Current-register payments](Rivalt/Payment.lean)

The [Rust planner](../crates/financial-core/src/obligations/payment.rs) takes existing authenticated registers. The Lean input projects the complete list at a chosen beneficiary and recomputes its net eligible balance. `amount` characterizes success in both directions, including the zero-minimum case. `refines` proves that a successful request realizes an FV03 step, so its journal follows from `Payout.journal`. `preserved` keeps coverage, active plus settlement plus fees, and per-beneficiary cash plus claims exact. `register` proves the credit and member-count deltas for every shard. `replay` and `terminal` cover finite request histories with refusals under the same gate. A refusal leaves the model unchanged. The pure Rust planner returns a value or an error. Atomic application by the clearing program is a separate obligation.

This scope assumes current canonical identities and registers, correct slot and blocker projection, a valid snapshot and authority, and representable counters. The model checks that the active allocation covers the projected slots together. The Rust planner only sees the beneficiary cash and the aggregate, so this global precondition must come from the caller. The model does not derive a payout from an aggregate alone. The core supports independently reconciled earmarks. The [private clearing adapter](../programs/clearing/src/execution/paused.rs) requires no additional settlement allocation.

Run `python3 -B formal/payments.py`. CI replays 25 continuous histories across 1, 2, 4, 8, 16 and 32 shards. Each begins with synthetic balanced flat positions followed by a recorded isolated default, collection and funded insurance settlement in the [reference ledger](../tests/reference/recovery.py). Cases include all six payout orders for three creditors, mixed trading and funding signs, repeated partial requests, exhausted claims, a full cash-cap book and a shard exceeding one scan page. The Lean driver, Rust and Python compare paid atoms, the target's cash, residual net, signed trading and funding, pool, active and settlement totals, shard credit and live count. Rust and Python also compare directory revision. `categorySplit` proves the closed form of both remaining categories after netting and paying trading first. The host adapter checks the actual journal and immutable holds, register encoding, retirement, scan invalidation and fresh full scans against `plan_current`. Refusal codes are grouped. These histories begin eligible. Independent blocker checks are separate.
[Kani bounds](../crates/financial-core/src/obligations/payment/proofs.rs) on the unified profile

| Check | Quantified inputs | Fixed assumptions |
|---|---|---|
| Current payment | Claim 1–8, second creditor 1–256, any two u64 request and minimum values | Two canonical slots in two shards, trading one atom above each net and funding −1. Seven earmarked atoms, two posted fees, exact vault coverage |
| Independent holds | All combinations of eleven pending status, evidence, funding and other-shard receipt conditions | One-atom request against five and eight eligible atoms before blockers |
| Backing | Independent u64 active, posted fee, settlement and vault amounts and u128 other settlement units | Exact matching credit and one available pool atom, valid policy and no other holds |

Kani 0.68.0 with CBMC 6.11.0 could not resolve `memcmp` for record addresses. [Verification builds](../crates/financial-core/src/obligations/live.rs) compare each byte and the other record fields explicitly. A host test compares that implementation with native derived equality for each of 256 single-bit address changes and each other field. The two planner harnesses use unwind 34. No financial function is replaced. The backing check uses a widened reference sum and explicit carry. The [host tests](../crates/financial-core/tests/reconciled_payment.rs) also check a missing or out-of-order register, excess and insufficient coverage, and individual blockers on another shard while credit remains unchanged.

```sh
cargo test --locked -p rivalt-v03-core --features unified
cargo kani -p rivalt-v03-core --features unified \
  --harness recovery_live_generation_never_reuses_a_revision \
  --harness fv07a_backing_widths --harness fv07a_current_payment \
  --harness fv07a_independent_holds --output-format terse
```

### FV07B · [Custody](Rivalt/Cash.lean)

`python3 -B formal/finance.py` checks each operation in the following sections by passing the same rows to executable Lean and the real unified Rust functions. Independent Python calculations provide the expected values. Each tag needs both an accepted and a refused example. CI reruns the comparisons. A rejection is compared at the outcome level. Pure Rust results by themselves cannot prove rollback of a transaction.

[Cash cases](cases/custody.py) and [Rust driver](../crates/financial-core/examples/support/fv07/custody.rs) compare signed cash changes, fee carry, two sorted flat debts on withdrawal and the recovery journal. The driver reproduces the aggregate allocation caps around `external_cash` from [clearing](../programs/clearing/src/lib.rs). The proof preserves sibling balances, surplus and reversibility at unchanged allocations. FV02 receives the corresponding accounting step. The withdrawal cases use the ledger's independent collection and remaining-capacity logic on a common precision grid. Neither token-program effects nor open maker withdrawals follow from these results.

On the unified profile run `cargo kani -p rivalt-v03-core --features unified --harness fv07b_cash_widths --harness classify_two_interleaved_fees --harness envelope_preserves_external_spending --output-format terse`. The new predicate uses i128 balances and ranges over every u64 input and both directions of the primitive. Fee and envelope checks retain their stated Rust preconditions.

### FV07C · [Position, risk and funding](Rivalt/Inventory.lean)

[Reference cases](cases/risk.py) and [Rust driver](../crates/financial-core/examples/support/fv07/risk.rs) compare `fill_notional` with rational average entry, including partial closes, reversals, both signs and one-subatom remainders. The gain proof assumes positive sizes on the price grid. At a fixed mark and index the change in claim is the marked delta less the signed cost. A second family checks `portfolio`, `Health::admits`, `Contribution::tick` and isolated surplus with one open leg and one flat claim, 10% initial and 5% maintenance. The comparison reports eligibility at exact normal maintenance, before policy or account checks.

`Epoch::sample` and `finalize` process one constant premium at a 3,600-second boundary. The reference uses fractions for clipping and discarded ticks. Cases include a regressing epoch, 2,879 versus 2,880 seconds, freshness at five and six seconds, and grace at ten. The signed quotient theorem assumes a positive denominator. Report authenticity, all portfolios and the general finite-width product division algorithm remain outside this proof.

For the bounded Rust checks use `cargo kani -p rivalt-v03-core --features unified --harness k03_pair_reduction_and_reversal --harness k07_common_boundary_index_and_rotating_holders --output-format terse`. The pair starts with two one-lot fills at adjacent grid points with an eight-bit price offset. The funding harness checks rotating holders at a common index.

### FV07D · [Default and loss allocation](Rivalt/Resolution.lean)

[Cases](cases/loss.py) and [Rust driver](../crates/financial-core/examples/support/fv07/loss.rs) check three separate decisions. The source break-even price is derived as a rational number for `adl::full_pair`, with both open and net opposing profit limits. `takeover::value` is compared to a marked close and a flat receiver opening under the ledger's health rules. This step ends before allocating the trader's residual. The receiver has three lots of capacity, one atom of cash reserved and one atom of stress.

The third comparison goes from isolated flat `MarketPolicy` evidence through `WrittenOffDebt` and `InsuranceReservation`, including mismatched generations, journal signs and a moving budget epoch. The independent calculation nets the prior refund against the face value. Lean proves minimal whole-atom reservation and the exact balance between net tokens, face and carry for valid inputs. Authority, actual token movements, cross-session sequencing and emergency policy remain caller obligations.

Run `cargo kani -p rivalt-v03-core --features unified --harness k13_full_adl_only_reallocates_available_opposing_profit --harness k06_individual_takeover_exact_health_and_committed_receiver --harness k17_insurance_source_refund_and_exclusive_market_cash --output-format terse`. These cover one or three lots for ADL, three takeover marks and tenths of an atom for refund accounting under the harness preconditions.

### FV07E · [Selection through financial admission](Rivalt/Execution.lean)

The [independent ledger search](cases/routing.py) enumerates the three-maker allocations for two lots, then ranks executable plans by net economics, count, maker IDs and first quantity. The Lean model proves completeness for that quantity. It admits opening positions using the losing portion of PnL, initial requirement and maker stress. The page check follows the economic choice. This proves optimality for the supplied model routes and leaves the implementation of pruning as a separate question.

`python3 -B formal/finance.py routing` invokes [clearing's host selector](../programs/clearing/examples/formal_selection.rs) with `local-unified`. The 4,032 cases include both sides, Best and explicit legs, flat inventories at mark 2,500, constant price curves, 1% maker stress, fee thresholds, stale or changed books, insufficient capital and missing first-maker pages. Every winner is replayed with `plan_route` and compared on the complete fills including participant health. The driver checks matched exposure, offsetting basis and cash with the aggregate fee. The missing-page test uses distinct fixture shards.

The clearing selector allows four financial admissions. For two lots each maker pair has only one positive split. The quote and interval limits cannot bind on these fixtures. Lean counts checks in visitation order. Python instead counts plans that would beat every earlier financially feasible candidate. Lean proves that the budget suffices for at most four plans, and that a completed two-lot choice remains optimal among all eligible model splits. It makes no claim that search always finishes.

Of 2,016 Best cases, 1,196 filled, 770 refused normally and 50 reached `SearchLimit`. Of 2,016 explicit cases, 104 filled. For each budget refusal the host separately reprices all six explicit orders, ranks them and applies the winner's page check. In 13 cases the unrestricted winner could have filled. For example, sell two lots at mark 2,500 with trader cash 501, maker cash 275/275/555, prices 2,499/2,500/2,501, minimum proceeds 4,995 and maximum fee 2. The split across makers one and three yields 4,999 after fees and requires a fifth check in Best order. A leading `-1` in the replay output keeps the budget refusal distinct even when the diagnostic returns that winner. There is no automatic retry. These counts describe a synthetic boundary grid and cannot estimate venue fill rates.

For the core limits and page checks run `cargo kani -p rivalt-v03-core --features unified --harness k21_signed_allocation_and_aggregate_fee --harness k21_two_winners_and_shared_destination --output-format terse`. The signed-set inputs are data. Signatures, arbitrary curves and search budgets, account loading, token effects and atomic rollback of real writes remain outside FV07. The [signed fill fixture](../tests/rpc-contract/v03-fills-rpc.ts) exercises rollback separately.
