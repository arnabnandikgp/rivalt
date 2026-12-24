# Financial specification

One quote atom is 10¹² internal units. Use signed exact coefficients. The program checks arithmetic overflow. The tested inputs are bounded, and full-width safety for a production market is outside the proof.

## Valuation

For signed lots q at mark p and funding index f, trading value t equals q × p less signed basis plus realized trading. Funding payable d equals q × f less the signed checkpoint and realized funding credit. Let c be this scope's funded cash.

1. Collect a = min(c, max(0,d)) of funding. The remaining economic face is y = t − d + a.
2. Gain g = max(0,y). Collect b = min(c − a, max(0,−y)) against negative face.
3. Uncovered loss l = max(0, −y − b). Thus g − l − a − b = t − d.

Prior receipts have their own funded reserve and are absent from t and c. Each isolated debt consumes only its own resources. The paired fixture has zero net exposure and balanced claims. Summing yields G = C + D, where C is collection and D is the deficit before insurance. The bank refuses an inconsistent total.

## At commitment

The insurance draw I is the minimum of deficit, funded insurance and remaining allowance. The budget P = C + I. A zero deficit or P ≥ G leaves this emergency branch unavailable. Store the exact pair (P,G), never a rounded decimal ratio. Transfer C from cash and I from insurance to a **pending generation reserve**. The allowance is a limit, not another asset.

At this point the local claim adjustment is +I − D + (G − P) = 0. Debtor write-off and profit impairment are separate effects. No dust estimate enters this decision. The change in active cash is known even though the individual debits are still implicit.

## During materialization

For each owner, sum current positive face F across authenticated contributing scopes. Award floor(F × P / G) once. The sum A of those floors cannot exceed P since the faces partition G. Until coverage is complete, the difference between P and awards issued so far remains reserved. At completion Z = P − A becomes market dust. The final identity +I − D + (G − A) − Z = 0 follows by substitution.

At every instruction the root checks vault = active cash + total reserved rights and pending budgets + remaining insurance + fees + dust + free margin. Materializing an award consumes its own budget and does not credit custody again. The per-generation record tracks materialization within the combined reserve. The last page also checks actual collections and matched quantities. The [reference](eager.py) independently checks paired exposure, mark-preserving fills, disjoint backing and claims reconciliation. These are the local equivalents of Rivalt's T − S + X = 0 for the balanced fixture. Integration needs the actual pre-existing settlement journal.

A disagreement first detected during deferred work would be a serious failure after an irrevocable decision. No such discrepancy was observed. The bounded checks are not a global proof that an arbitrary release account can always normalize.
