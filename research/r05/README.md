# R05 · When can a defaulted market reopen?

**Keep the waterfall. Require an explicit, verified transition back to normal.** The control can finish an emergency close and leave even a fully backed winner waiting. A narrow experimental instruction got the winner all the way to a token withdrawal and another trade. It also handled two smaller winners when the debtor could close voluntarily and new insurance arrived. The account count alone rules this implementation out as a general release path.

[Decision record](../../docs/RESEARCH.md) · [Pre-run questions](PLAN.md) · [Native evidence](evidence/native.json) · [Independent ledger](evidence/ledger.json) · [Reproduction](../r08/METHODS.md)

## What the current program can do

[Settlement](../../programs/clearing/src/execution/settlement.rs) records an actual default and gates ordinary payment. An empty pool by itself only tells us that cash is unavailable. [Insurance](../../programs/clearing/src/execution/insurance.rs) can settle eligible flat debt in full. [ADL](../../programs/clearing/src/execution/adl.rs) needs a scoped authorization and an eligible equal opposite isolated position. Escalating to recovery leaves the hold in place. Cross sessions track their own holds. Clearing the last cross hold must preserve a separate isolated default.

The [instruction design](../../docs/design/03-instructions-and-transactions.md) describes recapitalization and status resolution. The [release entry points](../../programs/clearing/src/lib.rs) do not expose that general pair of instructions. A transfer into a vault, display of a balance or the reference ledger's recovery operation cannot substitute for a release decision.

## Four fresh private Agave banks

All balances below are synthetic whole quote atoms. The candidate changes only a disposable archive of the pinned source. Both profiles use a dedicated market 8 that rejects cross attachment. All four runs used signed v1 transactions and finalized receipts.

| Question | Observation |
|---|---|
| [Can the control resume?](evidence/control.json) | A is long one from 1,000 with 100 after fees. B is short with 110. At 880 A lacks 20. The authorized pair closes at 900. A contributes 100 and B keeps a claim of 100. Payment refuses with 6020, including after a standby commits 120 against one lot. The pool still holds 100. |
| [Can an explicit release finish the job?](evidence/candidate.json) | Same financial path. Missing a record refused with 6027. An old revision, a second resolve in the same bundle and a replay refused with 6034. The bundle restored the pending state. A complete five-record check reopened epoch 1 once, paid 100, moved 100 into B’s wallet and permitted a fresh trade between C and B through the maker. |
| [What if no equal pair exists?](evidence/rescue.json) | A maker shorts two at 200 with 80. Two one-lot longs each gain 50 at 250. After guardian escalation both sides willingly reduce at 250. Four fees total remain separate. Collection brings in 80. Both payments refuse. With 19 available the 20 draw refuses with 6037. Adding one funds the full draw. With insurance now empty, even a fresh funded receiver leaves the candidate held (6013). Another atom restores the test buffer. Reconciliation over 24 records succeeds and C then A receive 50 each. |
| [Can the same market recover twice?](evidence/repeat.json) | Extra run after the first three. Following the first reopening, C and B close at 870. C owes 10 and can pay. An attempted default refuses with 6033 and payment against an empty pool refuses with 6035. Collection funds a real 10 withdrawal two bank-clock seconds after close. C goes long again from 880 with 98 after fees. At 760 the new deficit is 22. A second authorized pair closes at 782. Epoch 1 reconciliation refuses with 6034. Epoch 2 reopens at revision 5, then B receives 98. |

In the rescue run there were four initial participants, one standby and **19 empty prepared records**. Two simultaneous creditors were active. A willing exit and replenishment are real dependencies. There was no forced split of a larger position, no forced contribution, and no token withdrawal in this arm. In each experiment the fixture authorizes an extra exclusive lot of exposure budget for the new standby. That is a governance action alongside the deposit.

| Finalized operation | Bytes | Keys | Writable incl. payer | CU |
|---|---:|---:|---:|---:|
| Reconcile five records | 977 | 25 | 2 | 55,525 |
| Withdraw to wallet | 627 | 12 | 6 | 15,898 |
| Trade again | 1,569 | 29 | 14 | 263,264 |
| Insurance transfer of 20 | 853 | 21 | 10 | 28,074 |
| Reconcile 24 records | 2,231 | 63 | 2 | 166,357 |

The first five-record candidate run reached reconciliation, withdrawal and a new trade 5, 7 and 9 bank-clock seconds after detection. The rescue run reopened at 17 and finished payments at 18. These are single scripted paths with explicit waits, refusals and setup. They cannot estimate normal or tail recovery time.

## What the experimental check establishes

[Preparation](prepare.py) extends the risk layout by eight bytes. Every new isolated execution record increments an append-only counter. Registration takes the additional write, ordinary trades do not. The dedicated market excludes cross exposure and collective liquidation. [Reconciliation](reopen.rs) requires the matching epoch, policy, case and fresh risk snapshot, zero cross holds and exactly one canonical position and execution record pair for every counted member, including the default case and standby. It relies on the existing duplicate-account and typed ownership checks.

The check requires flat unindexed positions, no open orders or reservations, no funded fraction, no negative or fractional claim and exact equality of claims and the single pool. It checks zero dust and pending insurance refund, ledger and vault coverage, remaining gross draw allowance in the current funding epoch, funded insurance and an active receiver able to accept one lot either way with no exit notice. Only policy state changes. Epoch history remains available. Payments use ordinary instructions. **One atom and one lot exercise the gate. They are inadequate as a launch specification.** See [R07](../r07/README.md).

[Ledger replay](ledger_check.py) uses the repository's independent ledger with one experimental release flag. The reference preserves the original restriction history. It projects guardian status and its additional revision explicitly. It does not independently execute guardian authorization. For the second default the overlay archives the first completed ADL case before applying the normal detection rule again. All 39 financial snapshots (5 + 9 + 10 + 15) matched, including claims, cash, positions, pool and fees. The signed fixtures check token deltas and ledger coverage. They compare writable state on expected refusals. The payer still incurs network fees.

An additional **64** reference paths compare a single loss and two vintages, including a legitimately paid earlier winner, both claimant orders, insurance of 0/19/20/21 and an unrelated withdrawal of zero or one million. At 19 the missing contribution is one, while the full 20 remains unsettled. At 20 the claims have backing but the test buffer is gone. At 21 all remaining claims pay in full, in either order. No earlier payout was clawed back. A separate host case leaves a two-lot short at −20 equity against a three-lot profitable long and a solvent one-lot short. The mismatched pair refuses and all three remain exposed. The host also rejects a 25th record. [Two Kani harnesses](bounds.rs) cover set equality for unique IDs drawn from a frozen 24-member universe and a payment preserving other funded claims within stated bounds. Neither checks the account reader or proves end-to-end recovery.

## Decision for engineering

The next design needs to separate **permission to settle backed claims** from **permission to add new risk**. In this experiment a zero insurance buffer blocks both after an otherwise complete settlement. Releasing the former earlier requires a separate economic decision. Keep the existing hold until that decision and implementation evidence exist.

A continuously maintained obligation register or a frozen, resumable scan must account for creations, closures, transfers, repeated defaults, late receipts, funding, exact fractions, pending orders, overlapping cross claims and all shards. Require provable completion, invalidation of stale work, an explicit restart path and conservation at every step. A size counter cannot handle a retired record or an unbounded history. At 25 pairs this transaction would need 65 keys. No clearing of open exposure by fiat, priority change, final haircut, partial ADL or shortcut for missing capital was tested. Until there is a complete path for a market's admitted states, keep that exposure out of a funded offering.
