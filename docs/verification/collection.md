# P01 collection experiments

Reproduce with `python3 -B tests/reference/scenarios.py E01` or `E02`. These are reference-model transactions on synthetic collateral. The labels E01 and E02 here denote the economic experiments requested for P01. Document 06 uses the same labels for later signed RPC tests.

## E01. Timing of open-loss collection

Two accounts each deposit $30 and buy one unit for $100. The authenticated mark moves to $80 and back to $100. One account pays the $20 loss at the dip. It now owns one unit with an $80 settlement basis and $10 in cash. On the rebound, its $20 open gain is ineligible for payment. The other account retains its $100 basis. The maker takes the opposite side of both trades. Fees and funding are zero for this experiment.

| After rebound | Collected at $80 | Uncollected |
|---|---:|---:|
| Funded cash | $10 | $30 |
| Realized trading / funding outstanding | $0 / $0 | $0 / $0 |
| Unrealized trading gain | $20 | $0 |
| Normal economic equity | $30 | $30 |
| Maintenance surplus at 5% | $25 | $25 |
| Funding-adjusted risk key | $70 | $70 |
| Admission equity | $10 | $30 |
| Additional same-price notional at 10% IM | $0 | $200 |
| Immediate withdrawal capacity | $0 | $20 |

At the dip both have $10 equity and $6 maintenance surplus. Collection changes cash and basis together. Permissionless collection lets a submitter select one debtor. Demand-driven collection can produce the same disparity when a pending claim needs only one debtor's cash. A synchronized sweep covering both accounts at the dip leaves both with zero withdrawable cash after the rebound. A sweep after the rebound leaves each with $20 withdrawable. A prescribed interval would also need a common authenticated snapshot, complete membership and a policy for skipped or failed members. A polling schedule alone cannot provide uniform treatment. Retain v0.3 permissionless collection. P03 admission, P06 collect/pay/withdraw and P11 keeper scheduling consume this policy.

## E02. Two markets, one funded balance

A cross account deposits $60, opens one $100 position against a funded maker in each of two markets, and both marks fall to $50. Each market has a $50 collectible loss. The reference registers the higher market ID first, then collects against the complete portfolio. The lower ID still receives payment first. The alternative experiment uses exact rational weights and largest-remainder rounding with ascending market ID for ties.

| Immediate outcome | Market-ID order | Proportional experiment |
|---|---:|---:|
| Cash paid to markets 0 / 1 | $50 / $10 | $30 / $30 |
| Unpaid debt in markets 0 / 1 | $0 / $40 | $20 / $20 |
| Trader funded cash / normal equity | $0 / −$40 | $0 / −$40 |
| Settlement resources across markets | $60 | $60 |

If default follows immediately, these are the funded market resources and outstanding attributable debts before resolution. A $40 portfolio deficit remains in either case. The experiment neither finalizes a haircut nor supplies proof for market restrictions. The paying markets' potential recoveries differ. There is no implied draw on other accounts or insurance.

Market-ID order has a stable priority that concentrates the shortfall in the later market. Proportional collection shares each snapshot's scarce cash in proportion to its debts. Both need a common authenticated complete portfolio (including flat claims), free shared cash under one writable lock and atomic debits/credits to the recipient market pools. Omitting a debt or allowing separate keeper-selected target collections defeats either policy. Proportional collection also needs sum-of-debt weighting, exact remainder ranking and all nonzero destination writes. Splitting a deposit can change its rounded distribution. For debts of 1 and 3 atoms, a single payment of 2 gives 1/1 with the stated tie-break. Two separate payments of 1 give 0/2. Fixed ID order is invariant to that split with prices/debts fixed; replay with zero cash collects zero. Changing marks, incoming cash and transaction order can change both policies' outcomes. P06 cross collection and pre-payout debt checks, P09 default evidence, P10 liquidation sessions and P11 keeper ordering depend on this choice. Market-ID order remains the v0.3 contract.

## Ordinary withdrawal after the owner’s 2026-12-02 decisions

For a long opened at 100 with 30 cash, a mark of 95 and 10% IM, withdrawal of 15 preserves the entry basis and leaves 15 cash. At a mark of 100 the owner can withdraw another 5. A 2-atom funding obligation at the dip first credits the market pool and reduces the first withdrawal capacity to 13. For an open long with 20 cash, 10 IM and a 0.4-atom realized funding debt, one atom leaves active cash, 0.4 goes to settlement and 0.6 to market dust. The owner can withdraw 9. `python3 -B -m unittest discover -s tests/reference -p test_withdrawal.py` reproduces all three cases. The ordinary loss-collection timing comparison above uses its original rule and remains independently reproducible.
