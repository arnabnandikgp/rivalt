# GPR7 · Mixed-market recovery

**Keep the release waterfall. Retain the mixed settlement prototype as a control.** One signed transaction on a local validator settled both sides of a restricted book, including a shared wallet, a profitable maker and a flat claim. The work still outstanding is deciding how to handle many simultaneous borrowers and how to maintain correct risk membership for heterogeneous winners.

[Financial contract](CONTRACT.md) · [Results, limitations and commands](EVIDENCE.md) · [GPR6](../gpr6/README.md) · [Release](../../docs/design/01-architecture-and-math.md)

## What changed

GPR5 compressed open gains. GPR6 compressed losses. In GPR7 the same takeover transaction transferred an insolvent long to a funded receiver, collected the solvent losers, applied available insurance, reset four risk cells, recorded the winning maker's award and reserved each other claimant's share. A real two-market wallet paid only the target debt. A flat claimant could later request its reserved share while another default was pending.

| Signed local fixture | 500 grouped positions | 1,500 grouped positions |
|---|---:|---:|
| Continuing longs / shorts | 375 / 125 | 1,125 / 375 |
| Separate distressed lots transferred | 375 | 1,125 |
| Borrower deficit / drawable insurance in atoms | 6,133 / 125 | 18,383 / 375 |
| Claims / funded reserve in atoms | 24,032 / 18,024 | 72,032 / 54,024 |
| Immediate transaction CU | 174,881 | 174,933 |
| Static keys / writable / wire bytes | 43 / 25 / 1,588 | 43 / 25 / 1,588 |
| Total CU to update all group members later | 11,766,200 | 35,343,233 |

Each column is **one** successful takeover with the same four cells, one ordinary maker and a specially constructed 75% recovery ratio. The count excludes the borrower, receiver, cross account, maker, flat creditor and unrelated BTC participants. The signed test uses a fixed cutoff and zero due funding. The much more varied eight-to-32 maker books ran on the host. Neither the ratio nor the near-flat CU observation is a general market result.

### Practical conclusions

1. **Both sides can share a cutoff.** Four complete cells, an explicit maker and a wallet can compose. Rejecting an incomplete wallet or missing risk page rolled the transition back. The unmodified release declined insufficient insurance. GPR6 declined the combined review. The local prototype preserved the old award through a new hold.
2. **A second hold is a larger problem than a second receipt.** At 55 the new receiver was short 3,375 atoms in the larger run. Reconstructing the whole book revealed 1,125 more insolvent accounts. The signed run never resolved that second wave. A separate host variant funded those other accounts ahead of time and tested two sets of awards. It does not solve the unmodified crash.
3. **Membership changes can dominate the account budget.** In 48 host cases, 247 continuing keys changed ticks. Requiring individual review of each affected group drew in 2,549 rows. In 30 cases the conservative fallback needed more than 64 remaining accounts even before most fixed costs. This count excludes the borrower and inactive makers. The initial estimate of 39 included them.
4. **Ordered bounds merit one targeted comparison.** A static tree over risk keys can settle a whole subtree when bounds prove every new key goes to one destination. In a 250-winner dispersed-entry fixture only two singleton nodes required inspection. With alternating positions on a boundary all 512 required inspection. The tree has no signed cost or writer qualification. Exact-entry grouping degraded sharply when prices varied.

## Recommended next decision

Use the ordinary waterfall, funded backstops, actual insurance limits and existing ADL eligibility as controls. Before considering an implementation, test the **unchanged second shock** with a complete current list of distressed sources, outstanding G1 rights, current reservations, permitted opposing pairs and separately funded receiver capacity. Count newly bankrupt positions again after each action. Leave the hold in place on incomplete attribution or insufficient resources. Do not assume voluntary deposits or carry forward last epoch's available allowance.

In the same test, compare the cost of maintaining bounds on existing risk pages with simply reviewing the few changing sources explicitly. Measure ordinary fills, partition changes, stale review, data loaded and total recovery cost. Stop if maintaining the metadata or certifying ownership costs more than the fallback. The data here do not justify adding a tree, a new order format, a market-wide write or a new forced-closure rule to the release.

Only the research bank changes balances. It is generated in an ignored build directory. No release account, program, economic rule, deployed balance, signature or authorization domain changes.
