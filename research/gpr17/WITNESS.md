# GPR17 development witness and reproduction contract

Parent e1139f1549de96d6647e34e95556bef46e391960 fixes the [rules](DECISION.md) and [economic contract](ECONOMICS.md). This record freezes one development counterexample for fresh reproduction. The initial bank and host results are already known. No held-out seed, scale or service score is involved. This is a falsification check before building the rest of the comparison. A pass would require continuing the plan.

## Question

Can both candidates finish the same feasible quantity cut with no additional forced reduction of a healthy input position? Count a forced lot when its original owner loses it involuntarily, even if someone else agrees to take it. Count the consenting receiver's new exposure separately. Fix health at the common input using ordinary exact portfolio maintenance. Otherwise a rule could first turn an account unhealthy, then erase its induced closure from this metric. Also report the answer if health is taken after the change in eligibility. This timing convention makes an ambiguity in the original rule explicit. It was chosen during development. Keep the stricter interpretation for the repeat.

## Tape

Use the [signed prehistory](../../tests/rpc-contract/gpr17-cross.ts) and [journal forks](../../tests/rpc-contract/gpr17-journal.ts). All marks are in atoms. The BTC receiver is independent, active, commits 30, reserves zero, can take one lot and needs one stress atom. ETH has no receiver, no drawable insurance and no willing exit. No later deposits, voluntary closes or cross-market credit. Zero funding. IM 10%, MM 5%, equality triggers liquidation. No grouped certificates.

* X has 30 after fees, long one BTC from 100 against Z and one ETH from 60 against C. Both makers end flat. C has 60 and Z has 30.
* A long ETH and B short ETH enter at 100 with 10 and 30 left. Authenticate ETH 80 and BTC 71. Hold ETH. Execute the control's only eligible isolated pair, then check X. Expect a feasible pair and a continuing market hold. Do not assign a reopening time.
* Each candidate journal receives the decoded cross cash, BTC price, verified shortfall and receiver capacity. Other inputs are fixed by this fixture. Reconcile all fixed assumptions against the control. Run a zero-capacity refusal, atomic retry, base cut and a diagnostic with 33 cash. Include both original sign and reflected host anchors, the independent second loss on both journals, and G's physical application. Compare committed bytes against LiteSVM. Never infer full clearing qualification from these adapters.
* The initial planner held if any survivor failed. The one development revision gives both a joint ETH cut and a funded worst-leg BTC transfer before holding. The [grid](host.rs) preserves both outcomes over 20–40 cash, BTC 70–100 and deficit 1–10 inclusive. Compare against an independent [constraint](review.py) even if the implementation finds a more expensive solution. A hold on an infeasible cut is valid.

## Reproduction and stop

Repeat the entire 131-transaction fills fixture on one new local Agave genesis. Require the same normalized account history, error classes, journal states, CU, wire sizes and fees. A mismatch requires investigation. Require the P01-based calculation and integer allocation bound to agree with both journals. Apply the matched forced-lot stop separately to P and G. At least one unit above the control on this cut is a failure. No inference about full-path losses, terminal activity or speed from a first cut.

Use one 8-core, 16 GiB host, one validator, one transaction at a time with the harness finality timeout of 60 seconds. The observed combined bank took less than 10 minutes including setup. Allow 70 minutes for this repeat, no economic changes or selective retries. Keep the signed wires, local ledgers and addresses out of Git. Inputs and hashes are in [witness.sha256](witness.sha256). The two fixture tags combined17 and repeat17 denote independent genesis histories. The first tag predates a TypeScript nominal lamports cast and type annotation. The economic code and program hash are identical. All confirmation market seeds remain unused.
