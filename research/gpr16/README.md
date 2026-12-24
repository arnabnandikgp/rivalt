# GPR16 · Integrated recovery decision

**Close the experiment series and start engineering a fresh isolated market.** GPR can allocate the unavoidable residual after exposure resolution. Use aggregate certification only when it preserves the same complete owner accounting. The two signed GPR16 runs used no grouping. They provide a working example with six enrolled positions. They do not qualify general removal of bankruptcy-price ADL.

The implementation target is a single fresh launch. The [research adapter](assemble.py) runs only in a disposable copy of clearing. This branch leaves the release clearing program, financial core, SDK and indexer source unchanged.

## What happened

An insured transfer moved C's long to backstop R. C contributed 10 and insurance supplied 1. The next default needed a different response. At mark 67, A owed 22 with 12 cash. R was at its one-lot limit. The only remaining exposure solution tested was to reduce a healthy trader. Two profitable shorts had claims of 33 and 22. B held the older short.

| Decision | Exposure after pairing | Profit treatment | Resulting restriction |
|---|---|---|---|
| Existing ADL control | A and B close at 77. D and R continue. | B keeps 23 as an ordinary claim. D still has 22 of open profit at 67. B bears all 10. | Pending at the control endpoint |
| GPR, first loss | A and B close at 67. D and R continue from 67. | Of 45 funded atoms, B gets 27 and D gets 18. They bear 6 and 4. | Reopened with D's award locked |
| GPR, second loss | R accepts D's short and nets flat. C keeps its long and A its short. | C and R earn 12 each. The 22 available fund 11 each. D keeps the earlier 18. | Reopened with C's award locked |

The control ends after the first pair. It establishes the difference in pricing and loss incidence. It cannot establish time to reopen or ultimate withdrawals under the current release.

Between the two losses the market accepted fresh collateral, reserved and cancelled an order, selected between two makers and processed funding. At the second default the indexer correctly found D. D's old tick would have classified it as safe. We updated every affected position and tick in the recovery transaction, **deferring only payment**. This avoids stale risk in this small book. It leaves large-book application and reopening as engineering constraints.

One run paid B just after the first loss. The other delayed that payment until after the second. Both ended with identical financial snapshots. All positions closed, all awards were redeemed into isolated collateral, the settlement pool and dust reached zero and six fee atoms remained pending. R's final 26-atom receipt came from subsequent ordinary liquidation and settlement. It was separate from its 11-atom recovery award.

## What the result changes

* **Exposure and loss can be decided separately.** Both first-loss paths reduced the same healthy short. At the second loss, the receiver could absorb exposure even though insurance was empty. No healthy trader had to close then.
* **Protecting old awards has a cost.** D's prior 18 did not support its current short. Its 10 current cash fell 2 short of the 12 due. Both new winners therefore lost 1 while D later redeemed 18. This is the [chosen economic boundary](../../docs/DECISIONS.md#24-december-2026--equal-ranking-of-current-backstop-and-trader-profit-in-gpr16). Treat it as a real constraint on permitted risk.
* **Immediate revaluation changes the path of a position.** R contributed 22 and D's earlier gains became a locked award. D's next liquidation followed from its reset basis and spendable cash. This is more than a change to the payout formula. The price of continuity is timely settlement of current losses and current risk records.
* **The witness is small and costly.** The first cut cost 179,446 CU against 63,992 for the existing pair, with broader work in the cut. All fills in the test market gain a shared writable settlement account. The old [25,000-row prototype](../gpr15/README.md) does not establish that integrated clearing scales that far.

## Implementation decision

Make the first engineering deliverable a versioned admission and recovery contract for a bounded fresh market. List every position and claim writer. For each reachable state specify the resolution path, the maximum accounts and work required, and what remains restricted if that work cannot finish. Use the control and these signed traces as regression cases. Build the sharded registry, per-generation rights, risk updates and recovery journal against that contract. Keep the market restricted during incomplete application.

The integrated image requires distinct owners, one isolated position each, one distressed lot, one named backstop, exact whole-atom net claims, no outstanding orders or reservations at either cut and a flat, claim-free maker. It supports eight lifetime slots and uses six. It requires zero drawable insurance at impairment and zero prior dust. It cannot settle general cross margin, unresolved live maker exposure, arbitrary partial insurance, stale permits or simultaneous unfunded debtors. A guardian still attests the search for other willing liquidity. The trial supplies no unattended progress guarantee. These are release gates. There is no need for a further numbered experiment before addressing them.

[Evidence, costs and reproduction](EVIDENCE.md) · [Fresh-market blueprint](BLUEPRINT.md) · [Independent ledger](audit.py) · [Signed fixture](../../tests/rpc-contract/gpr16.ts) · [On-chain recovery](recovery.rs) · [Risk replay](../../packages/indexer/test/gpr16.ts)
