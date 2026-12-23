# GPR3 · Recovery in a traded clearing book

**Decision for review. Retain the release waterfall.** The new experiment demonstrates a specific additional recovery path for a residual loss with a funded receiver, partial insurance, flat winning claims and very few other current positions. It establishes a reason to keep pursuing that path. It gives us no basis to turn on general profit impairment.

[Contract and writer coverage](CONTRACT.md) · [Runs, evidence and reproduction](EVIDENCE.md) · [Earlier investigation at c0f654f2](https://github.com/arnabnandikgp/rivalt/tree/c0f654f2104a9936f205362980cd6edcf076713e/research/gpr2)

## What changed

The earlier experiment preloaded research accounts. This one starts with a fresh local Agave ledger and the actual clearing, maker, oracle and token programs. It creates and funds accounts, executes signed trades, maintains physical ticks and then tries to resolve a loss. The only program with an experimental variant is clearing. [The generator](assemble.py) applies the changes in an isolated build directory. The release workspace never links the variant.

| Question | Result | Limit |
|---|---|---|
| Can one transfer cover a book with 1,500 actual creditors? | Yes. The transfer and reserve commit cost 93,719 CU, with 36 static keys and no creditor account. New exposure landed in the next slot. | All winning claims were flat. One maker remained open at zero PnL. |
| Is the amount independently explainable? | The backstop assumed +1,500 lots at 90. The borrower supplied 29,500 atoms and insurance supplied 500. The recovery reserved 30,000 against 45,000 face. Each claimant received 20 against 30. | The experiment requires exactly divisible whole awards. Permission to permanently reduce unpaid claims remains a venue decision. |
| What happens in the release? | The transfer lacked 15,000 atoms after maximum available insurance. The release refused it before drawing. The only remaining opposite held zero open gain, insufficient for emergency ADL. | The control demonstrates a pending case. Future resources or a different eligible counterparty could change the outcome. |
| Can dependencies overlap? | Two markets entered default with one shared cross account. One reopened while the other stayed restricted. A pre-existing collective receipt was paid separately. An unrelated BTC order succeeded. | The shared account had zero PnL and no cross debt. Scarce cross cash was exercised in the reference ledger. |
| Can the market keep moving? | At 91 and 89 the pilot refused to seal. Back at 90 it rechecked the live book and succeeded. Cash movement and a stale maker adjustment were tested separately. | Unreviewed open profits, a changed funding epoch and a large active witness set can stall recovery indefinitely. |
| Can two successive events finish in the same market? | A second real default preserved the previous reserve and blocked payment. Multiple independent reserves reconcile in the host model. | The pilot cannot complete the second event. A holder of a protected award can still have to wait. |

For the first book, 1,500 funded accounts each sold a lot at 120 then bought it back at 90. The maker that took the other sides of these trades faced an independently funded borrower. The fees were 3,036 atoms, including 36 on the borrower's order. The market swept 759 to its existing one-atom insurance balance. The **gross epoch limit of 500 atoms** was binding. A 260-atom balance remained in insurance. No earlier claimant, unrelated market or backstop contribution funded the other 15,000. In this experimental branch the unpaid loss and the same amount of eligible profit were extinguished together.

## Implications

1. **Keep first priority with existing funded remedies.** Verify current loss, collateral, a genuine funded receiver, available insurance after the fee fold and eligibility under the existing ADL rules. Do not impair a profit when those resources suffice. Without an authorized transfer, retain the signed position and the market hold.
2. **Use the four existing fee writers for the count on ordinary trades.** This avoids a new shared write. The count is an independent invariant. The three financial laws can all pass after an unreported collection. Compare every source-changing writer to an exhaustive ledger and decline unsupported histories.
3. **Use current common inputs and version individual mutations.** Reusing final amounts from a partial scan gave stale answers in 128 of 128 deliberately changed books. Reusing signed coefficients and rereading changed rows matched full recomputation in these cases. Constant churn can still prevent the last reviewer from catching up. A deadline cannot supply missing evidence.
4. **Preserve prior awards separately.** Every generation needs owned, backed rights with its own consumption and risk semantics. One mutable market record suffices for one event only. A second default must never consume the first reserve or resurrect old face. This comparison leaves payout timing under repeated restrictions undecided.
5. **Keep the deferred workload visible.** The transfer did not pay 1,500 creditors. Their 1,500 separate transactions cost 42,415,838 CU, and all wrote the same two financial accounts. The release fee sharding continues to help fills. It cannot remove genuine contention over an unpartitioned reserve.

## Gates before any implementation proposal

- Generalize the exhaustive writer proof to the full domain. Include unconverted rights in effective account reads, payout, withdrawal, margin eligibility, capital release, retirement, order cancellation, recovery and vault valuation. A test overlay cannot define a migration.
- Establish liveness for many active positions, moving marks and funding. Any global commit must prove all required current exceptions have been visited once, with authenticated identities, no stale market context, no omitted negative and an enforceable last revision. Existing keeper enumeration alone is insufficient.
- Retain live receiver eligibility, existing insurance priority and emergency ADL. Keep liability attribution and actual exposure transfer separate. Verify multiple debtors, scarce cross collateral, prior receipts with refundable draws, no receiver, newer defaults and changed capital together on signed banks.
- Implement a versioned award ledger with per-owner rounding, protected scopes, new inventory, exact release rules and effective risk discovery. The old open-credit and mixed-inventory results remain bounded experiments. This phase did not change the fractional policy.
- Require explicit economic approval of the impairment trigger, cutoff and loss allocation. Require new schema and event domains, fresh deployment or verified migration, independent review, finalized indexer replay, client and external vault integration before activation.

No production program, SDK, wallet, indexer, venue policy or historical research branch has been changed. The timing and CU observations describe these fixtures only.
