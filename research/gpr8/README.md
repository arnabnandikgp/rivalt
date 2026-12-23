# GPR8 · Mass insolvency and recovery

**Decision. Keep the release waterfall and current ADL.** Retain the two-cell insurance experiment as a candidate for a bounded, fully funded transfer. In the unchanged crash, keep the market hold. There is no approved way to transfer all 2,251 lots with the available capital and existing counterparties.

[Results and commands](EVIDENCE.md) · [Parent experiment](../gpr7/README.md) · [Math](../../docs/design/01-architecture-and-math.md) · [Signed fixture](../../tests/rpc-contract/gpr8.ts)

## Where the second loss came from

GPR7 first closed one borrower at 88. The funded receiver R took 1,125 long lots. After another trader added a lot, the price fell to 55. At zero funding, these are the distressed sources after accounting for the first cutoff, including its deferred debit.

| Source | Members | Long lots | Funded atoms | Loss at 55 | Unfunded gap |
|---|---:|---:|---:|---:|---:|
| Unchanged longs | 1,124 | 1,124 | 25,852 | 37,092 | 11,240 |
| Long that added a lot | 1 | 2 | 22 | 66 | 44 |
| First receiver R | 1 | 1,125 | 33,750 | 37,125 | 3,375 |
| Total | 1,126 | 2,251 | 59,624 | 74,283 | 14,659 |

The 1,500 label counts grouped positions. It excludes R, the explicit traders, maker and wallet. There is also a solvent cross wallet long one lot. The opposite side has 375 single-lot shorts and one 1,877-lot short. The first recovery still owes the small shorts 9,000 protected atoms and a flat claimant 3 atoms. All three local banks preserved those rights.

### Unchanged resources

The first receiver has used all its assigned capacity. Insurance has 8 atoms left in the vault at the first seal but has exhausted its 375-atom gross allowance. Additional earned fees give no additional allowance this epoch. The earlier funded awards stay ring-fenced.

The [observer](wave.rs) authenticates one explicit case and two additional long cells. For each long in [61.5, 82), equity is q(P − F − K). At P − F = 55 **every equity is negative**. The gap over this cell is exactly W − Q(P − F). A fully maintenance-breached cell alone would be insufficient. For two one-lot positions with equities +1 and −1, aggregate equity is zero and the deficit is one.

The research case appends a separate group count, quantity and gap before the six prior seal fields. These fields identify a lower bound over disjoint sources. The original case remains tied to R. Independent reconstruction establishes completeness for this fixture only. The witness gives no authority to spend, seize positions, lift the hold or reuse old marks. The recorded group gap is 11,284 atoms in addition to R's 3,375. After the rebound to 96 the old snapshot no longer describes current liquidation eligibility. The test keeps the restriction and verifies the earlier award can be paid. It does not resolve the second case.

### Sufficient resources

The alternative bank changes the initial insurance cap and sizes the first borrower's cash to keep first-generation awards identical. At 88 it uses 383 rather than 375 insurance atoms and 8 fewer borrower atoms. At 55 it has a new, separately funded 2,251-lot receiver with 22,510 atoms and zero fixture stress add-on. New actual insurance funding supplies 14,659 atoms. The gross cap is 383 + 14,659. The smaller test uses 129 + 4,909 and 7,510 receiver atoms. These are explicit fixture inputs.

The transaction runs **before** an isolated G2 default is recorded, while policy is normal. Two existing cohort takeovers transfer 575 and 551 lots from different shards. The committed-lane insured instruction transfers R's 1,125 lots. All three use current price, risk membership, sequence, admission and insurance checks. The larger group goes first to keep the receiver on a prepared page. Only the two specified G1-projected debtor cells qualify for the additional post-seal branch. An authenticated G1 seal is mandatory. The test never clears a pending default to make this path work.

* The receiver gains 2,251 lots. The two retired cohorts and R lose the same signed lots. Opposite exposure stays unchanged.
* Active debtor cash falls by 59,624. Settlement increases by 74,283 and the collateral vault receives 14,659 from insurance. Receiver capital stays committed. Previously assigned resources remain separate.
* At collective commit, the release receipt records ΔT = collected cash, ΔS = cash + draw and ΔX = draw. Materializing negative equity d in absolute units gives ΔT = d, ΔS = 0 and ΔX = −d. Over the completed closures actual draws equal written-off debt. No balancing journal entry is inferred from a residual. The separate C payment decreases signed claims and settlement equally.
* A cold G1 long still displays basis 120 on its own account. Replaying the earlier 32-atom debit sets basis to 88 and reduces member cash by 32 **without another custody movement**. The risk coefficient is unchanged. The frozen G2 receipt then consumes the projected marker. The already projected two-lot long skips that step. New marks never revalue a retired position.

## What scarce capital permits

[Release full pairs](../../crates/financial-core/src/adl.rs) require an exactly opposite quantity and enough current trading profit. A one-lot long with 23 atoms from 88 closes at 65, leaving the short 23 new atoms of gain plus its earlier 24. Even if all 375 such pairs were authorized, 751 distressed accounts, 1,876 lots and 10,909 atoms of deficit would remain. The [actual permit](../../programs/clearing/src/execution/adl.rs) targets the evidenced position R, for which no exact opposite exists. The research bank also restricts historical positions. No ADL was executed.

The earlier **experimental** common-mark alternative can pair all 2,251 lots at 55 by reducing healthy hedges. [Host accounting](offset.py) collects the cross wallet's own 33 in the solvent BTC context alongside 59,624 of debtor funds. Fresh face is 74,316 and backing is 59,657. Ten internal units of 10⁻¹² atom each remain as aggregate rounding dust after one floor per distinct winning owner. The first-generation 9,003 atoms remain outside the denominator.

Taking the large short first leaves a small short open and its old 24 locked. Taking small shorts first leaves one lot on the large short. These two hypothetical registry orders affect 375 and 376 opposing accounts respectively. The mechanism changes who loses a hedge and whose old claim unlocks. It needs separate authority, complete current membership, a cross-wallet check, resource bounds and execution qualification. It is neither the release full pair nor an approved fallback.

## Integration boundary

Keep the current risk pages. Ordered bounds performed well on clustered inputs, but even a small mixed boundary can require inspecting every member. A delayed risk coordinate would also require every liquidation reader to search the transformed interval. There is no measured advantage on a normal signed writer path yet.

If follow-up work is authorized, the most useful question is whether a **recorded** default can progress with exact current evidence when resources arrive incrementally. Specify who is still distressed after each change, whether a bounded transfer can commit without releasing unrelated restrictions, and how to prove the last outstanding deficit is gone. Retain the pending outcome if any of those conditions are unknown. This is a separate gate from successful pre-hold execution.

No release accounts, signature domains, order semantics or economic policies changed. The disposable case layout is incompatible with existing funded state. Do not deploy this overlay.
