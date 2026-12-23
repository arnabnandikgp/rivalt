# When is a loss actually uncovered?

**Recommendation for the next disabled integration.** Keep the existing covered takeover and emergency ADL routes. Test the new transfer only for a verified residual case with a funded receiver, a proven available insurance amount and no available ordinary remedy. The decision to permanently impair unpaid gains remains a venue decision. This experiment introduces no permission to do that in clearing.

## One book, three different outcomes

A borrower loses 20 and has 6 funded atoms. A backstop can accept the three lots. One opposing trader has two lots and an open gain of 20. Another has the last lot and zero gain. Neither can form the exact full pair required by the release ADL rule. Loss collection leaves 14 missing. In this single-creditor example, a recovery award remains locked while the winning exposure continues.

| Fund at cutoff | Actual transfer to settlement | Historical impairment | Outcome |
|---|---:|---:|---|
| 30 funded, 10 limit, 10 drawn | 0 | 14 | Six reserved |
| 30 funded, 10 limit, 6 drawn | 4 | 10 | Ten reserved |
| 4 funded, vault contains 100, room for 14 | 4 | 10 | The extra 96 have no spending authority |
| 12 funded, room for 14, two more earned by insurance | 14 after a real sweep | 0 | Ordinary insured takeover. Open gain stays intact |
| 30 funded, previous epoch fully drawn, new finalized epoch limit 16 | 14 | 0 | Ordinary insured takeover |

These are [signed local cases](evidence/waterfall-native.json). The capped outcomes treat the verified allowance **at the frozen event** as the resource limit for this research question. Waiting for a future reset would expose a different group of creditors and future insurance capacity. No production cutoff timing or obligation to wait has been decided. The empty-settlement-pool condition alone can never initiate recovery.

## Inventory of resources and restrictions

| Resource or action | Required authority and economic use | Evidence |
|---|---|---|
| Debtor cash and collectible losses | Collect eligible cash first. Honor same-account funding priority, reservations and partial units. Exhaust cross cash once in market-ID order using aggregate rounding. | [Census](reference.py), [portfolio comparison](portfolio.py), [settlement](../../crates/financial-core/src/settlement.rs) |
| Committed receiver | Independently fund initial margin and stress and check reserved base. Accept signed exposure at the mark. Committed cash remains the receiver's collateral. | [Receiver](../../crates/financial-core/src/takeover.rs), both signed programs |
| Available settlement | Use exclusively available resources once. Exclude earlier generation reserves, member claims, source-owned refunds, trader residuals, market dust and fees. An apparent surplus or a negative virtual cross leg cannot establish a default. | [Law III](DESIGN.md), [receipt controls](tests/compat.rs) |
| Current market insurance | Verify source and vault backing. Gross draws are capped by the finalized funding epoch. A refund replenishes funded capital and leaves gross allowance consumed. Whole draws for fractional debt must return any excess to the original fund. | [Released arithmetic](../../crates/financial-core/src/resolution.rs), [signed debit and refund](extension/src/bank.rs) |
| Earned insurance fees | Derive the whole entitlement from posted fees and all four counters plus carry. Only the market's actual swept amount can increase funded insurance. Protocol fees, unposted fees and old carry have no independent draw authority. | [Fold](../../programs/clearing/src/execution/fee_counter.rs), [sweep](../../programs/clearing/src/capital.rs), signed simplified fold and SPL sweep |
| Emergency ADL | A full pair that already covers a loss leaves nothing to impair. Never pre-credit insurance to distressed margin to derive a new bankruptcy price. Earlier realized credits cannot qualify an opposite. | [Released eligibility](../../programs/clearing/src/execution/adl.rs), [host control](tests/compat.rs), signed refusal in the extension |
| Previously liquidated members | Retain signed closure equity and refund rights. Old receipt proceeds become available only through authenticated allocation. A collective liquidation lacking its required reserves must fall back to qualified individual actions. | [Collective adapter](../../programs/clearing/src/execution/collective.rs), host receipt and two-market cases |
| Future fees, governance top-up, new epoch | Revalidate admitted resources before an irreversible impairment. Count a top-up only when actually committed. No promises of future money, automatic draw of another market's assets or clawback of paid profits. | Integration requirement. Dynamic top-ups during capture remain untested |

## Execution rules in the experiment

1. Validate a real deficit and the receiver through release financial primitives. With full coverage, use `TakeoverValue::insure`. Move actual tokens and allow no second write-off. With no receiver, retain the exposure and follow existing authorized alternatives.
2. For the new branch, first check whether a fee sweep could increase permitted coverage. If so, refuse until swept. The example has counters [1,1,1,2] and carry 3. Five earned atoms produce two to insurance and three to protocol. Sweeping reduces the funded fee allocation and moves two physical atoms to the fund. Replaying the sweep fails. This precondition is a proposed guard for the experiment.
3. Require absence of a financially eligible full pair among **both known opposites**. A potential pair blocks the experiment. This conservative check grants no ADL authority. The release also requires emergency authorization, correct generations, order handling, actual available receiver/insurance checks and other accounts. On a large market, failure to supply an opposite cannot prove none exists. The [large population benchmark](EVIDENCE.md) operates independently of this choice and includes books where ADL could work. It measures the candidate counterfactually.
4. Transfer the base, collect six and preserve the flat liability. Apply verified partial insurance to **settlement only** in that same atomic transfer. Draw four, for example, so S=10, D=14, X=4, G=10+14−4=20. The debtor never spends those four. The later seal writes off 14 and impairs 10. Net journal 4−14+10=0. A failed CPI or a failed later instruction rolls everything back. Existing release instructions require full coverage and cannot perform this partial path.
5. At a real seal, bind the market, evidence, finalized allowance, complete fee state, cash mutations and policy revision. A change in authority or funding availability requires a fresh proof or continued containment. Protect completed transfers and injected assets on resume. The small test bank holds these inputs fixed. A system permitting late draws must subtract already injected coverage, and distinguish a new deficit from funding the same debt again.

**Fractional case.** Loss 20.4, cash 6 and 0.6 already owed to the source. A full draw of 15 covers 14.4. The two 0.6 remainders generate a one-atom refund and 0.2 remains reserved. With six previously drawn and a cap of 21, the allowance is exhausted. The partial case draws four, retains the old 0.6 and impairs 10.4. The [raw results](evidence/waterfall.json) separate physical net draw, gross allowance, refund, written-off liability and impairment. Token quantities are atoms. Signed journal and claim fields use 10¹² internal units per atom.

**Two markets.** A flat cross account has 60 against 50 BTC and 50 ETH. The collection pays 50 and 10. A second flat ETH account owes 10. A permitted 12-atom injection leaves 38 of impairment in ETH and zero in BTC. Each market also has an old funded generation and a negative retired member. The signed frozen obligation and reserved refund cancel correctly in the projection. The independent [host experiment](portfolio.py) varies cash, losses, funds and limits across 2,001 books. It checks both orders of attributing insurance to debt in that aggregate model. Production ordering and multi-case eligibility remain open. The model uses no open cross exposure, concurrent withdrawals, active liquidation session or live market movement.

## Remaining decision boundary

Policy must specify the irreversible cutoff and priority between a still-possible emergency ADL and socialization before activation. For example, 14 is owed, 4 can be drawn now and a future epoch could draw 14. Sealing now charges 10 to current gains. Waiting could remove that charge and consume more future insurance while prolonging containment. The experiment does not introduce a timeout that decides ownership of those ten. It also leaves the existing safety gates intact when neither a funded receiver nor a qualified opposing pair exists.
