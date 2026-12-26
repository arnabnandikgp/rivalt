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

## F001 · Calls to other programs

**Question.** Can the pinned compiler carry every executable Lean theorem to the exact sBPF bytes?

[Upstream audit](https://github.com/aeyakovenko/lean-svm/blob/dca7379d/AUDIT.md#not-covered) excludes cross-program calls from automatic kernel certification. The [compiler check](compiler.sh) exercises a supported example, alternate bytes and the upstream unsupported call. This is a compiler limitation. No Rivalt execution is tested by these fixtures.

Keep the pin for source development. In PR 2 isolate an SPL transfer and a maker quote with return data. Evaluate upstream progress or a scoped compiler change. Require exact artifact proofs and discharged assumptions for both calls and the final binaries before extending any public guarantee to compiled code. Retain the original program semantics. No fork or upstream submission is implied.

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

## Review rule

For each new finding record the exact statement, assumptions, revision, smallest example, affected guarantees, alternatives, decision and reason, proof or regression and remaining dependencies. Keep unresolved work visible. A proof difficulty may need a lemma. A code discrepancy needs independent ledger evidence. A wrong specification needs review. An architectural change that affects payout, liquidation or collateral requires an explicit owner decision and a record in [Decisions](../../docs/DECISIONS.md). Continue independent work while the affected claim stays open.
