# GPR6 · Can recovery collect losses without writing every debtor?

**Yes for a proved group of isolated positions. Keep the current release waterfall for general markets.** On local Agave, clearing collected 72,000 atoms from 1,500 continuing longs at one cutoff, transferred a separate bankrupt borrower's 2,250 lots to a funded receiver, drew 389 atoms of insurance and reserved 108,000 atoms for the winning maker. No continuing debtor account was a takeover input. The maker then closed and received the reserve while all 1,500 historical records still awaited updates.

[Financial contract](CONTRACT.md) · [Evidence and reproduction](EVIDENCE.md) · [GPR5 control](../gpr5/README.md) · [Release default process](../../docs/design/01-architecture-and-math.md)

| Signed local book | Immediate transfer | Static / writable accounts | Deferred member updates | Total CU for updates |
|---|---:|---:|---:|---:|
| [1,500 other longs](evidence/lazy.json) | 128,309 CU | 38 / 22 | 1,500 | 34,932,845 |
| [4,992 other longs](evidence/wide.json) | 128,798 CU | 38 / 22 | 4,992 | 116,361,538 |

Both books filled the same **two** complete cells, one per risk shard. Each had one borrower, one winner, one receiver and zero due funding. The market size and exposure both increased. The immediate step used 1,423 bytes in both runs. Each result is one observation. A general mixed-market cost or throughput claim would require different evidence.

## What changed

A long bought one lot at 122 with 41 funded atoms after fees. At a mark of 88 it owes 34. After collection its cash is 7 and its signed basis is 88. Its risk key is still **81**. The cell can therefore subtract the sum of exact affordable debits without moving any member between ticks. An old row must reflect this obligation before anyone can use its balance. Its position stays open.

This addresses the main limitation in [GPR5](../gpr5/README.md) for this subset. GPR5 could group profitable shorts, yet refused the identical debtor book. GPR6 changes the group proof to **losses** and handles the winner individually. The two group proofs have not been combined on one bank.

## Decisions from the experiments

| Question | Finding | Recommendation |
|---|---|---|
| When does this problem arise? | In [90 synthetic books](evidence/workloads.json) the existing remedies or outstanding restrictions accounted for 57 outcomes. Only 33 passed the screen for studying residual loss sharing with a receiver. | Recheck current health, available collateral, reservations, full-pair rights, receiver capacity and actual drawable insurance first. Preserve the hold where prerequisites fail. |
| Can keepers collect earlier? | A stable sweep eliminated subsequent ordinary cash debits. With movement toward worse prices, 26,419 of 32,248 required debits recurred across the 33 books. A temporary deeper dip changed who bore the loss on rebound in 33 of 33. | Continue ordinary authorized collection. Never assume that advancing a sweep is economically neutral or gives a final cutoff. |
| Can a market move during review? | [Host certificates](evidence/partitions.json) matched the eager model at 35 price/funding points per book. Quiet partitions first helped when up to four repeatedly changed per round. Five could still prevent completion. | Preserve bounded certificates as a candidate. A versioned partition is useful for reusing calculations. Only an authenticated, complete and current set could participate in settlement. |
| Does this solve mixed recovery? | The synthetic books contain 52,444 ordinary trader rows outside the borrower. Only 4,248 even fall inside this signed debit band's row and price conditions. A different host grouping covers more cases. Maker positions, cross wallets, award rounding and risk changes still need handling. | Keep release recovery. Do not merge the research overlay, add a compulsory pause, broaden ADL, advance collection deadlines or activate a haircut. |

## Next decision

The strongest next test is **one mixed bank**. Start from the 500-trader BTC crash in [the workload](evidence/workloads.json), including its eight maker lanes. Carry complete loss and gain groups simultaneously, explicit exceptions and a shared cross wallet through one current cutoff. Use the existing release routes as controls. With an unchanged book, compare each owner's permitted cash, claim, lock, post-event health and risk membership with an eager independent ledger before permitting any reserve use. Repeat after a deposit, restricted reduction, funding change and withdrawal. Include a second event before every old debit has been converted.

Stop if a necessary account cannot observe a prior obligation, a stale partition can be spent, an earlier award changes ownership, or the complete barrier cannot fit the runtime. A fresh implementation would also need a complete reader/writer inventory, event schema, keeper restart and release tests. The recipe for group debits is worth retaining. The overloaded instructions, fixed interval, disposable account suffixes and single-event assumptions should be discarded. No change to release policy or approval for economic activation is implied.
