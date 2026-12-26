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
