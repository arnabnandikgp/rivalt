# Mixed recovery contract

[Decision](README.md) · [Evidence](EVIDENCE.md) · [Release math](../../docs/design/01-architecture-and-math.md) · [GPR5 ownership](../gpr5/CONTRACT.md)

## What the experiment tests

Can one transaction update collective obligations of continuing long and short positions at the same time as an isolated takeover and a complete cross-wallet collection? The smallest signed control includes a bankrupt isolated long, four cells of continuing holders, one ordinary maker, a flat creditor, a solvent two-market wallet and a committed receiver. [The independent book](book.py) reconstructs the economic outcome using [P01 legs](../../tests/reference/ledger.py). [The bank](mixed.rs) instead derives it from authenticated positions, counters, risk pages and reserves.

Ledger amounts below are quote atoms. The signed bank represents an atom by 10¹² internal units. The P01 oracle uses its own scale where it calls the full ledger. The standalone rational calculations operate in atoms. All native awards in this experiment are integral.

## Before any sharing

Require a verified isolated default and current price, funding, policy and generation. Preserve the margin, receiver and order checks from the existing takeover instruction. An empty pool alone grants no rights. The signed residual case requires no cross hold, no live order on the borrower, an empty ordinary settlement pool, no settlement dust or refund carry, a free committed receiver, and strictly less drawable insurance than debt. The branch is disabled for all release builds.

The ordinary fee sweep precedes the review. Read the market fee lane and all four counters, with no unswept whole insurance entitlement. Bound the draw by both the actual insurance balance and the unspent gross allowance in the finalized funding epoch. Never reuse an old recovery reserve. In the signed book the borrower is long more than two lots, the wallet is long, the short group has one lot per person and the explicit opposite is larger than the borrower. There is no eligible exact-size ADL pair. The host uses the release full-pair financial test as a screen. A match in that screen alone never authorizes ADL.

### Complete current sources

The inherited [GPR5 assembler](../gpr5/assemble.py) instruments financial changes in the disposable bank. Its signed stripes must be folded together. Flat positive claims contribute face and a divisibility constraint. A position with more complex financial state enters a review count. A further count covers clean rows with q = ±1, B = 120q, zero realized balance and zero funding checkpoint. This screen depends only on position fields. Cash and location are checked through membership.

Subtract the borrower, one complete wallet and explicit open positions. The borrower and wallet cannot be counted as clean isolated members. Deduct the clean indicator for each explicit isolated source. Require the remaining review count, remaining clean count and complete group memberships to agree. Explicit positions must be outside the selected cells. Each occupied cell must have generation 1 and exact cash equal to the sum of its whole-atom components. The latter equality excludes any funded fraction because every remainder is nonnegative. Positions outside collective membership because of an outstanding order cannot simply be skipped. Incomplete evidence aborts the entire instruction.

The wallet's execution record and margin must have the correct PDA, schema, domain and owner relationships. Require cross mode, no session, no reservation and all occupied slots. Load the other markets through clearing's current policy snapshot logic. Run the [ordinary sorted collector](../../crates/financial-core/src/settlement.rs) once over the wallet. Require every peer position and pool credit unchanged, positive post-collection normal surplus, a fully payable integral target loss, and no target debt or funding left. Advance both sequences. The signed wallet spends 32 of 298 atoms and keeps its BTC leg unchanged. Both markets had charged one fee atom on entry. If another market would also need settlement, this implementation declines. A general solution must supply all such accounts atomically.

## Current liability, cash and key

For known signed lots q, signed basis B, cash c, unsettled net u and funding checkpoint J, define

```
W = B − c − u − J
K = W / q                                    q ≠ 0
E = q(P − F) − W
H = E − m |q| P
```

Preserve cash ownership at each source. Settle due funding before impairing a positive open gain, offsetting a residual debt only against that source's own eligible gain. At the signed cutoff P = 88, F = 0, group entry = 120, tick width = 20.5 and maintenance ≤ 5%.

| Cell | Why the update is safe | Authoritative update |
|---|---|---|
| Long, offset 3, K in [61.5, 82) | At K < 82, c = 120 − K > 38. Paying 32 leaves more than 6 against at most 4.4 maintenance. | Basis drops by 32. Both exact and whole cash fall by 32. W and K stay unchanged. |
| Short, offset 6, K in [123, 143.5) | Integral K ≤ 143. The signed cell sum W = −143 × members proves every member is at that maximum. Each has 23 cash. | Of 32 gross profit, 24 becomes an exclusively reserved locked claim. W increases by 8. K falls to 135, still in this interval. Cash stays 23. |

Do this on both shards. Advance the four generations, retain member counts and signed lots. **These positions continue trading after projection.** Only the separate borrower closes against the receiver at the cutoff. The explicit maker uses the usual movement planner, so its location can change.

GPR6's experimental debit write changed exact cell cash while leaving the separate whole-atom total stale. [The GPR7 assembler](assemble.py) updates both representations in one transaction. The decoder and independent replay check both before the seal, after it and again after the first continuing long adds a lot. This issue belonged to the previous research adapter. The [release movement implementation](../../programs/clearing/src/ticks.rs) already writes both.

### Example for 500 group members

The borrower has 5,867 after its fee. Its 375 lots lose 12,000. The remaining deficit is 6,133. The other 375 longs pay 12,000 and the cross wallet pays 32. Ordinary collections including the borrower therefore total 17,899. Insurance holds 129 and the gross cap allows 125.

The 125 shorts have gross claims of 4,000. The maker holds −626 lots with signed basis −75,116. That gives it 20,028 of open gain. The flat creditor owns 4. The gross total is 24,032. The reserve is 18,024, so the exact ratio is 3/4. This equality is checked, never used to supply missing money.

| Posting | Amount |
|---|---:|
| Award to the maker, locked until close in this trace | 15,021 |
| Awards for the 125 continuing shorts | 3,000 |
| Award to the flat owner | 3 |
| Loss borne by historical gains | 6,008 |

Only the maker's award is assigned immediately. The receipt initially has 4,004 of unassigned face and 3,003 of unassigned budget. Assigning the flat owner consumes 4 and 3. Assigning each short consumes 32 and 24. Exhausting the unassigned budget leaves the assigned, locked balances fully reserved.

## Conservation and delayed access

* Exposure sums to zero per market. Transfer +375 from borrower to receiver in one step. Grouped lots and the cross wallet's lots do not change.
* Active cash decreases by actual collections. A vault transfer adds the drawable insurance. Settlement increases by their sum. A later claimant payment moves a reserved amount back to active cash. Unassigned, locked and released amounts are disjoint. Do not sum a receipt budget with the same assigned claims twice.
* With signed claims T, funded settlement S and named adjustments X, require T − S + X = 0. Collection changes T and S equally. Insurance adds +125 to X, borrower writeoff contributes −6,133 and impaired face contributes +6,008. Each follows from an independent operation. Final award assignment changes neither physical funds nor total liability.
* The first newly marked long has 23 cash and basis 88. Buying another lot at 88 with a one-atom fee raises its W by 89 and reduces cash to 22. A stale raw account cannot execute that fill. Projection must validate the frozen receipt, old record, margin, position and current page before advancing the member. A projection never charges the group or common ledger again.
* The flat owner can request its older, fully supplied award while the new hold is active. Existing flatness, authorization, lock, reservation and debt checks still apply. The later generation cannot spend the older budget. A mark rebound alone cannot release the hold.

## Boundaries

This disposable adapter specializes the first event to four complete cells and one explicit wallet. The count and generation assumptions are single-use. It supports projection under a second hold. A second joint seal remains unsupported. A general bank needs authenticated receipt and membership lineage through every reader and writer, safe reclaim, multiple cross or affected market resources, real funding checkpoints, arbitrary reservations, live liquidation and changes in assignment. A signed multi-source rounding implementation remains open. Same-owner rounding cannot transfer liability between isolated sources or turn locked awards into free capital.

The host's time-varying views use in-memory version maps and a complete universe. No external list, indexer or trusted off-chain calculation can authorize a balance change. The synthetic outcomes do not authorize a new liquidation rule, change insurance priorities, replace ADL or impose a market-wide freeze.
