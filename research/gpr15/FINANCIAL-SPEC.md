# Effective financial state

GPR15 preserves the [GPR14 balanced journal](../gpr14/FINANCIAL-SPEC.md). The [release contract](../../docs/design/01-architecture-and-math.md) remains authoritative. All cash calculations here use 10¹² integer units per quote atom.

## State at a cut

For signed lots q, signed basis b, realized trading t, realized funding plus signed checkpoint h, funded cash c, price p and common index f, write

    trade = q p − b + t
    owed = q f − h
    a = clamp(owed, 0, c)
    y = trade − owed + a
    gain = max(0, y)
    collected = a + clamp(−y, 0, c − a)
    gap = max(0, owed − trade − c)

The signed identity is gain − gap − collected = trade − owed. The opening pairs balance, so for the market G = C + D, where G is gross gain, C is collection and D is uncovered loss before insurance. A solvent or fully insured book refuses the emergency branch. Otherwise I is the least of D, funded insurance and the remaining allowance. Commit the exact budget P = C + I, protecting older reserves.

At this instant the decrement in active cash is C, the insurance debit is I and the reserve increases by P. The allowance falls by I without becoming another asset. The operation-derived claim adjustment is I − D + (G − P) = 0. After materialization A is the sum of actual awards and Z = P − A is dust. The final adjustment is I − D + (G − A) − Z = 0. These identities implement the balanced fixture's version of T − S + X = 0. Arbitrary opening settlement journals are outside the experiment.

## Effective record

Let e be the last generation fully acknowledged by a page. Each of its ten four-position groups can have applied e+1 already. Its physical record includes the effects through e plus its completion bit. Replay only later cuts up to the committed generation, using each cut's own price, index, supplied peer value, owner map, age ordering, budget and quotas. Never replay a cut on a group that already applied it.

1. A debtor closes its open quantity. Other eligible positions reduce in oldest continuing order at the same mark. The page's committed reductions must meet every survivor minimum. Opposite lots balance.
2. For one side with page quota Q and local eligible prefix h, a group with supply s closes min(s,max(0,Q−h)). Applying groups in a different order cannot change h. A group cannot borrow another group's quota.
3. Deduct only that row's own collection. Rebase surviving lots to the cut mark and index and reset current realized categories. Funded rights from older generations are excluded from cash and the current positive face.
4. Sum current faces F belonging to each supported owner. Issue floor(FP/G) once. The experimental available amount is the floor using combined cleared faces, with each open source first prorated by its closed lot share. Earlier locks clear on full closure of all contributing lots. This preserves the [GPR14 lock convention](../gpr14/ECONOMICS.md). General release, margin and destination authority remain undecided.
5. An award stays inside its already funded reserve. Page-local issuance counts are pending until the page is acknowledged. Only the final acknowledgement classifies residue. At every committed root update vault equals active cash plus rights and pending budgets plus insurance, fees, dust and free collateral. A slice alone leaves that root unchanged.

The virtual read used for a later review reconstructs exposure, basis, funding and cash. It omits award division because awards cannot finance risk here. The host [deferred reader](layers.py) also reconstructs rights and locks. Actual writers need the relevant physical updates before using a right. A deferred read is never permission to spend a balance.

## Health and funded admission

For the test maintenance screen a local open position reaches maintenance at 20 × (c + trade − owed) ≤ |q|p. The peer fixture adds its credit to equity and 100 atoms plus that credit to notional. A new generation also requires strict post-collection maintenance using funded cash for every survivor. These assumptions do not replace full release health.

The separate [unified-core checks](risk.rs) price every supplied portfolio leg. Equity adds signed claims to cash. Eligible capital deducts reservations and every negative claim and excludes positive claims. Initial requirement rounds up once after the full portfolio sum. The comparison includes a second market with one pooled cash balance. Its projected peer state is an input to the test, without a cross-market settlement transition.

## Small examples and decisions

A short with 20 funded atoms earns 30 at 70. When G = 60 and P = 42 its locked right is 21. At 110 the continuing short owes 40, pays its 20 and leaves 20 uncovered. Its earlier 21 stays funded. In [the host replay](study.py) the original distressed long later receives a new 12-atom deposit and can be distressed again. No older receipt funds the new debtor.

For face 4, three of four lots closed and P/G = 7/10, the current experiment makes 2 available. Prorating the rounded award would make 1 available. Two isolated gains of one unit under the same owner at P/G = 2/3 yield a joint unit with no uniquely determined destination. The [existing decision record](../../docs/DECISIONS.md) gives no general permission to choose a destination, extend forced eligibility to makers or rank mixed vintages. Keep these choices open. No release economics changed.
