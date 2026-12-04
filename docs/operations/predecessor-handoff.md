# Planned improvements to execution and fee accounting

## Measure the price and size a trader can actually fill

How much does the price shown to a trader tell them about the trade they can execute? Compare two runs with identical starting balances, maker quotes, trader orders and index prices. In one, makers update together. In the other, each maker updates on its own schedule. Include traders who open, reduce and reverse positions while a resting order reserves collateral. Keep later orders on the schedule even if an earlier one fails.

For every submitted order, record the preview, the quantity filled and the price after fees, or the reason for refusal. Include refusals in the fill-rate denominator. A better quote outside the trader’s signed candidate set and a feasible fill missed within that set explain different shortfalls. Report them separately.

Use finalized fills to reconcile each maker’s inventory, funding, funded cash and unpaid profit or loss. Attribute transaction costs to the participant who paid them. Label any estimate of hedging costs as an assumption.

## Verify that batching preserves the insurance share

Insurance receives 25% of collected trading fees. Hold the fees charged on the original trades fixed. Processing those fees in several batches should give the same total to insurance, the same retained fees and the same rounding remainder as processing them together. Check the property for every valid starting remainder, including batches that cross a whole-atom boundary.

## Cases to revisit when the relevant rules change

| Scenario | Question to answer |
|---|---|
| A maker defaults against several profitable traders. One of those traders owes collateral in another market, and a winner holds more lots than the debtor can close. | Under a proposed forced-reduction policy, how many lots may close, who owns the remaining exposure, and who funds each payment? Derive the expected outcome from that policy. |
| A cross-margin trader with positions in four markets submits a fill without a required funding input from another occupied market. | Does the incomplete request leave every balance and position intact? With complete inputs, does the otherwise eligible fill reconcile across the portfolio? |
| An unrelated, healthy account adds a large funded balance before another account defaults. | Does the same default produce the same shortfall and insurance draw in both runs, with the unrelated owner’s cash still available to withdraw? |
