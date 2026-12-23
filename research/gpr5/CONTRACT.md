# GPR5 financial contract and integration limits

[Decision](README.md) · [Evidence](EVIDENCE.md) · [Earlier rules](../gpr4/CONTRACT.md)

The research hypothesis is that a funded award can move from an event reserve to an individual source exactly once, while a proved group can defer that movement. The GPR4 fee-stripe census, real takeover, market hold, settlement and insurance planners remain the starting point. The handoff's impairment experiment and the [approved earlier-payment exception](../../docs/DECISIONS.md#23-december-2026--experimental-treatment-of-sealed-awards-during-a-later-hold) have different scopes. There is no authority here to activate loss sharing.

## Three conservation laws

Use exact internal accounting units. The examples below divide whole amounts by 10¹². Let G be newly eligible positive face, C collected cash attributable to that event, D the debt without cash backing, I actual insurance drawn, L the reduction of positive claims and R the new exclusive reserve. The signed subsets require an empty ordinary pool, no settlement dust and no insurance carry payable to an owner. The resulting identities are

```
G = C + D                    R = C + I
0 ≤ I < D                    L = D − I = G − R
award_i = face_i × R / G     Σ award_i = R
```

Compute G from independent positions, flat claims and certified groups. Compute D from the actual marked closure and C from the source's cash plus actual collections. Reject a mismatch. A signed census tracks position changes on the four existing fee counters, including a count of simple short rows. All four must be present. Sweep earned whole insurance first. Insurance is limited by both funded tokens and the **gross** remaining allowance in the current finalized funding epoch.

1. **Signed exposure.** Per market Σq = 0. A real, admitted receiver assumes the borrower's signed lots at the seal mark. Rebased winners retain their lots. No capacity means no transfer. Exact full ADL remains a separate release remedy. The seal refuses a size-matched explicit witness with enough current profit to cover the deficit. The grouped proof excludes such a match by size.
2. **Collateral.** Across clearing and insurance, Δactive = −C, Δprotected settlement = C + I and Δinsurance = −I. The vault actually receives I. The outstanding settlement liability equals unassigned event balances plus assigned unpaid rights. Locked value is a subset of assigned value. Assignment moves ownership of the reserve without changing the vault or funded cash. A payout moves that amount out of settlement into cash once.
3. **Claims.** T counts effective net claims, S settlement backing and X the separately derived journal. The combined closure gives ΔT = C + D − L, ΔS = C + I and ΔX = I − D + L. The three X postings come from the insurance transfer, retirement of uncovered debt and impairment of face. Assignment leaves all three unchanged. Payment reduces T and S equally. The oracle checks T − S + X = 0. This test overlay does not implement a production event or indexer journal.

## One source across events

[assemble.py](assemble.py) starts from the isolated GPR4 image, with the qualified main sources pinned by the previous generator. It uses the prior experimental suffix on fresh accounts. In this variant the misleadingly named `reserved_face` stores the **assigned award amount**, never original face. No existing account may be reinterpreted this way.

* Each case stores immutable mark, funding index, G and R and mutable unassigned face and reserve. The account key includes domain, market and default epoch. [assign](groups.rs) consumes both mutable amounts together at the original ratio, with checked exact division. The source's protected amount rises, and its trading field contains that value once. Do not add both fields to equity.
* A flat ordinary creditor gets its original event's terms at payment. An active explicit winner gets its assignment at the seal. A grouped winner gets it upon projection. A receipt can show zero unassigned value while the whole amount is still owed to specific sources. No later generation can use this backing.
* On a new review the open source must have no current realized amount mixed into its assigned trading credit, no due funding or live reservation, and a current financial record. Compute new gain from the current basis and price only. Collect a new loss from eligible cash. Reset basis to qP and require positive normal surplus at the new state. No previous award enters the new face.
* A same-side add leaves the prior lock untouched. Each new award adds its full amount to the lock. For a reduction staying on the same side, lock′ = lock × |q′| / |q|. Close or reversal releases the entire old lock. Refuse an unrepresentable result. This follows by distributing each award uniformly over the then-existing lots, then retiring every live lot proportionally. The [per-lot replay](locks.py) retains the individual rational weights.
* Released lock does not itself authorize payment. This bank requires an authorized, debt-free, flat source, no orders or reservations and exact full payment. The latest event anchors the aggregated source. A previously sealed eligible flat claim can be paid during a later hold, with no effect on that hold. Ordinary unsealed payments remain blocked. There is no transfer across owners or collateral locks.

## A whole cell plus exceptional rows

The one-shard stack checks each open exception directly. The two-shard pilot permits one group per shard, short side, first physical cell, generation one, initial event only. It requires a positive even mark at most 88, F = 0, maintenance at most 5%, recovery of exactly half, and a borrower long more than two lots. A clean member is short one or two lots with no other claim or funding checkpoint, signed basis B ≤ 100q and even whole-atom basis. The inequality is signed because q is negative.

The release order mechanism removes a short with an outstanding order from the collective cell. Its exposure is still in the census. Require an exact match of aggregate member count, residual clean count, all individually checked records and total signed lots. Every explicit record must be outside the certified cells. A missing shard, duplicated member, omitted record or outstanding order in the tested population invalidates the proof. The owner in the signed fixture cancels under existing authority before retrying.

For each complete cell with summed risk coefficient W and funded capital c, its eligible gain is g = qP − W − c. Each post-state has B′ = qP and positive claim g/2 in individual notation, hence W′ = W + g/2 in aggregate. Each member's new key lies between P and its old key. Both are in the first interval [0,180). Even at P = 88 the smallest award per lot is 6, exceeding 4.4 of maintenance before counting cash. Individual records may therefore stay in place while their cell advances one generation. The high-entry exception at 154 with 56 cash moves from 210 to 177 and joins that cell after the update. Its individual movement is included exactly once.

[project](groups.rs) authenticates the financial source, old record, derived cell and event, assigns that source's amount, resets its basis and advances its membership against the current cell. It must **never** update aggregate W a second time. Ordinary trading on a stale row refuses. The pilot borrows a collection instruction for the projection test and the insured takeover instruction for sealing. Discard both overloads in any real integration.

## What this does not certify

The synthetic cutoff oracle separately exercises funding debits before the impairment of gains. A same-source unpaid funding debt reduces that source's historical gain. Other isolated accounts are never jointly liable. The signed success cases have zero funding due. They do not generalize to new realized gain or debt intermingled with an old award. A production model would need complete effective balances for all claim, funding, collateral, order, liquidation, ADL, receipt, vault and risk-policy readers, including stale members. The pilot disallows untracked changes to the financial position and conservatively rejects unsupported histories. A new collective closure in these test markets after default history is also gated.

The synthetic full-pair check covers the financial predicate. The release guardian, availability, order and transaction requirements still govern any real ADL. Synthetic books grant no cancellation rights. The signed cross test leaves both markets pending. No sampled estimate, time limit, journal plug or indexer value can establish a spendable asset. General cross settlement, shared receipts, arbitrary partial payouts, all emergency paths, full owner-scoped dust accounting and progress under continuous changes remain unqualified.
