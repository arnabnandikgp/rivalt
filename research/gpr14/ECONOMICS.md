# Decisions needed before integration

GPR14 compares the same candidate awards as GPR13. The [existing decisions](../../docs/DECISIONS.md) remain in force within their original scope. The following cases would affect who can access money or keep a hedge. None changes release behavior.

## Partial release can differ in either direction

The research journal first floors the cleared **face**, then applies the ratio. Prorating the already floored **award** instead leaves a ceiling on the locked part, consistent with the single-source GPR10 example. Use internal units throughout.

| Face | Closed lots | Budget / gross | Entire award | Cleared face first, available | Award first, available |
|---:|---:|---:|---:|---:|---:|
| 4 | 3 of 4 | 7/10 | 2 | 2 | 1 |
| 3 | 1 of 2 | 2/3 | 2 | 0 | 1 |

In the first case the cleared face is 3, worth 2. Prorating the award gives floor(2 × 3/4) = 1. In the second, the cleared face is 1, worth 0. Half of the award is 1. Across [309,960 small cases](evidence/screen.json), 288,670 agreed, award first released more in 16,355 and face first released more in 4,935. Neither rule always locks more. Matching GPR13 proves reproducibility of its tags only. Before making a tag spendable, decide the unit of rounding, proportional release rule and treatment of later partial closes.

## A joint floor creates a destination question

Take two isolated gains of 1 held by the same owner, in a market with gross 3 and budget 2. Separate floors give 0 + 0. A joint floor gives 1. When only one source is clear, assigning the carry to that account can free a right partly earned by the other. Even after both clear, crediting a particular margin account can change its liquidation status. The first row stores the receipt in this fixture. Neither a margin destination nor an authority to move funds follows from that choice. Decide which scopes share a floor and who may direct each credit.

## Forced exposure and insurance are different permissions

A distressed two-lot long faces a healthy one-lot trader short and a healthy one-lot maker short. With no other buyer, the trader-only policy leaves one lot unmatched. Expanding eligibility takes away the maker's hedge. For two equally old traders the tie-break also decides whose hedge survives. Keep the synthetic ranks and the [expanded sensitivity study](MODELS.md) separate from any release rule.

In the [signed transfer](WATERFALL.md), a funded receiver removed one compulsory reduction while the deficit stayed unchanged. More drawable insurance increased the budget but could not place a single lot. Require explicit authority for each operation. An unresolved dependency keeps the affected market pending. It cannot make another market's principal available.
