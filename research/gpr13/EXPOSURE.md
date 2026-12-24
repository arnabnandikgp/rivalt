# Exposure and money move on separate axes

A receiver can take on risk without paying an existing trading loss. Insurance can pay a loss without supplying a counterparty. A common mark preserves trading claims at the instant of transfer. The availability of each resource must be established independently.

## Controlled comparison in atoms

In [the host experiment](capital.py) a three-lot long entered at 100, has cash 12 and faces a mark of 90. Two funded shorts entered at 105 for one lot and 97.5 for two lots. Each has a gain of 15. The debtor owes 30. Its funded cash leaves a gap of 18. Old rights of 17 and unrelated cash of 103 remain untouched. The willing taker and backstop fund 10 per incoming lot, with a 10% initial requirement. They receive lots at 90 and have no historical gain.

| Drawable insurance | Willing lots | Backstop lots | Healthy lots forcibly reduced | Residual loss | Award per winner |
|---:|---:|---:|---:|---:|---:|
| 0 | 0 | 0 | 3 | 18 | 6 |
| 0 | 1 | 2 | 0 | 18 | 6 |
| 6 | 1 | 1 | 1 | 12 | 9 |
| 18 | 0 | 0 | 3 | 0 | 15 |
| 18 | 0 | 3 | 0 | 0 | 15 |

All 15 combinations and a reversed counterparty ordering reconcile in [the model output](evidence/capital.json). At fixed resources, changing which hedge closes does not change the gross awards. It can change access timing and future risk. These are economic counterfactuals. The signed GPR13 journal refuses fully insured events. The row with 18 insurance and no receiver illustrates an outstanding exposure problem and grants no authority to close a healthy trader.

[Replaying GPR9](../gpr9/live.py) separately exercises the previously approved order of fully funded groups. At 500 positions, staged transfers at 55, 57 and 56 removed 189, 187 and 375 lots with draws of 1,914, 1,496 and 750 atoms. A later price of 40 leaves the new receiver short 4,504. With exhausted draw allowance, even 4,913 insurance atoms on hand leave 376 open borrowers. A different path rebounds to 78 and no longer needs forced recovery. These are host replays of a different book.

## Signed scope

The new journal has no receiving lane. Age is the predetermined rank of each opening, independent of page registration order. The signed books contain one vintage per row. The first event at 70 and second at 24 reduce distressed longs and the oldest eligible shorts. The program admits only healthy trader rows with nonnegative open trading PnL as involuntary counterparties. A maker deficit or unsupported peer liability keeps the review pending. It checks survivor cash again after collection.

In the fully varied 10,000-row trial, 3,086 distressed open rows needed 7,202 lots from 10,978 eligible short lots. This reduced 3,086 opposing rows. The second event took 2,402 of 3,776 eligible lots, reducing 1,030 opposing rows, one partially. These are counts of positions, with shared owners possible. No bankruptcy price is used. Healthy hedges are still lost.

The [signed 120-row control](EVIDENCE.md) isolates opposite capacity, survivor health and maker coverage. A live system also needs liquidation authority, a complete wallet, actual receiving admission and allocation limits, a policy for age ties and additions, and a fresh decision when capacity changes. None is inferred from an ordinal on this bank.
