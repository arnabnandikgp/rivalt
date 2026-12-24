# What the signed seal does

A quote creates a revision, binds a mark, funding index and peer value, and starts a 1,200-slot local validity interval. The deadline cannot authorize settlement. The market authority can replace the quote during review, which invalidates every contribution.

The [seal](bank/src/lib.rs) checks current review phase, revision, freshness, zero pending pages, zero reservations, balanced signed exposure and agreement between reconstructed and funded cash. It checks gross face against actual collections and deficit, determines drawable insurance, requires residual loss and checks opposite supply. It walks each age-ordered page summary and assigns two one-byte quantities of compulsory eligible reductions. The page's minimum funded-health requirement must be satisfied. A single infeasible page rejects the whole transaction.

The seal stores the new generation in a four-slot ring. Reuse requires the outgoing slot's projected count to equal the full page count. Quotas, prices and the budget stay immutable for the generation's lifetime. Progress counters and distribution totals accumulate later. All writes to the generation and market balances are one Solana transaction. No individual owner division occurs at commitment.

## Physical layout

| Location | Meaning |
|---|---|
| Root, 32,768 bytes | Parameters and journal totals in the first 640 bytes. Four 320-byte generation records follow. Directory begins at 1,920. |
| Page directory | 48 bytes per ordinal. Address, review state, two capacities, two minimums, a weak-survivor flag and four pairs of generation quotas. |
| Page, 9,600 bytes | Header and up to forty 224-byte rows. Header holds sequence, last applied generation and the current review contribution. |
| Generation | Quote tuple, gross, deficit, collection, demand, capacity, budget, draw and later totals for awards, locks, reductions, carry, dust, count and actual debits. |

At 25,000 rows the directory uses 625 entries ending at byte 31,920. Market commit is linear in pages. The root is a common writable account. This is an explicit capacity experiment, with no claim of constant-time commitment or unlimited scale.

## Transaction boundaries

With one page pending, the keeper supplied its review and the seal in one signed transaction. A separate 10,000-row case bundled the authority's cancellation, review and seal. A double seal in each tested commit transaction failed with 14006 and restored the pre-transaction state. Signed LiteSVM snapshots independently compared the root and included page against native execution. Once committed, a page may apply its next epoch under a matching market revision. A new generation cannot overwrite unapplied history.
