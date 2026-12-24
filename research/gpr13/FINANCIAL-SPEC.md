# Financial specification of the research journal

The [release contract](../../docs/design/01-architecture-and-math.md) remains authoritative. This page defines the limited experiment. One quote atom equals 10¹² internal units. Prices and funding inputs are in thousandths of an atom per lot. The bank uses checked signed integer arithmetic. Its registration bounds and fixture sizes constrain the products. There is no full-width proof for arbitrary accounts.

## Valuation at a coherent cut

For signed lots q, price p and funding index f, let t be realized trading plus q × p less signed basis. Let d be q × f less the signed funding checkpoint and realized funding credit. Positive d is owed. Let c be funded cash of this scope. Prior protected receipts are separate from both t and c. No outstanding reservation may remain at planning.

1. Pay a = min(c, max(0,d)) of funding. Remaining face y = t − d + a.
2. The new positive face is g = max(y,0). Collect a further b = min(c − a, max(0,−y)). Unpaid loss l = max(0,−y − b).
3. Therefore g − l − (a + b) = t − d. Neither a prior award nor another isolated scope's funded principal finances this operation.

The independent replay uses P01 average-entry legs and explicit funding realization. The bank uses signed coefficients and the equivalent shortfall max(0,d − t − c). For the balanced books, summing gives G = R + D, with gross positive face G, collections R, and deficit D. A market with pre-existing settlement activity requires a full opening journal. That is outside these inputs.

## Budget and owner floors

The drawable amount I = min(D, insurance, remaining allowance). An empty deficit or a fully covered deficit refuses this emergency branch. With a residual, reserve the budget P = R + I. For each owner o aggregate current positive faces Fₒ and allocate Aₒ = floor(Fₒ × P / G) once in internal units. Independent debts still use their own funded cash. The owner of two profitable sources may gain one internal unit relative to two independent floors.

With A = Σ Aₒ, market dust Z = P − A is nonnegative and strictly smaller than the number of positive owners in internal units. The bank checks the weaker bound by total row count. The reference checks the tighter one. The separate journal contributions are insurance draw +I, debtor write-off −D, profit reduction +(G − A), and removal of rounding dust −Z. They sum to zero. The replay checks the opening signed claim sum, mark-preserving trades, the adjustment sum and the reset current claims. Each funded receipt has an equal reserved allocation. This gives the local equivalent of T − S + X = 0.

Every committed instruction checks the root allocation identity. Vault = funded cash + credited reserves + insurance + fees + dust + free collateral. A deposit adds custody and cash. A release moves funded cash to free collateral. The seal deducts R from cash, deducts I from insurance and allowance, increases reserves by A, and assigns Z to dust. The allowance is a limit and is never counted as additional money. Fees are zero in this bank.

## Exposure, locks and timing

For each side the bank compares required closures with the opposite eligible quantity. Page prefixes are counts of eligible lots. The closure at a healthy position of size q with h eligible lots before it is min(q, max(0, required − h)). A debtor's open quantity closes fully. The reference independently pairs successive lots and verifies unchanged claims at the mark. The sum of signed lots must remain zero. A survivor passes a strict 5% maintenance screen using remaining cash alone. This is deliberately conservative and specific to this experiment.

For each positive source with b original absolute lots and r remaining, the experimental cleared face is floor(g × (b − r) / b), or g for a flat source. The candidate unlocked amount is the owner floor on the sum of cleared faces. The rest stays locked. Old locks remain until all contributing lots in that owner group are gone. This can delay access after partial clearance. Old externally seeded credits have no initial lock in this fixture. The new generation cannot spend either category.

These tags express candidate availability only. There is no payout instruction. In particular, flooring cleared face before allocation can differ from prorating an already rounded award. With 4 lots, 3 closed, face 4 and ratio 3/5, the award is 2 and both calculations give 1. At ratio 7/10, the award is still 2 but the cleared-face method gives 2 and prorating the award gives 1. A release integration needs the approved lock rule and a separately authorized destination. The experiment grants neither.
