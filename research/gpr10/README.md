# GPR10 · Can a market recover without bankruptcy-price ADL?

**Yes on the exhausted book, with a material cost to healthy traders.** One transaction closes equal long and short quantities at the authenticated mark. The resources collected determine each owner's proportional award. The remaining loss reduces the current generation's profit claims. A healthy short can still be forced out of a hedge. Eliminating the bankruptcy price and eliminating forced deleveraging are different goals.

[Signed evidence and reproduction](EVIDENCE.md) · [Independent reconstruction](reference.py) · [Rust control](control.rs) · [Experimental clearing](offset.rs) · [Previous hold](../gpr9/README.md)

## What changes for a trader

Suppose a long entered at 57, posted 1 and now faces a mark of 55. Its equity is −1. A healthy short entered at 55 and has zero current trading profit. Another account has an unpaid gain of 2. With no drawable insurance the release full pair cannot charge that short a one-atom sacrifice. Under the research rule both positions can close at 55. The short keeps its cash and loses the hedge. The long's atom funds 1 of the other account's 2. This example illustrates the policy. The signed banks use profitable shorts.

Apply the ordinary funded waterfall first. When cash and receiver capacity suffice, the [GPR9 funded case](../gpr9/EVIDENCE.md) transfers the obligations without reducing healthy shorts. A sufficient rebound can also end a hold without a forced trade. Here the initial receiver R is itself underwater, the insurance draw allowance is exhausted, no second receiver is funded and the mark stays depressed. The emergency branch requires a fresh signature from the active market guardian. Ordinary release ADL permits have no authority over this instruction.

## Same 1,500 grouped positions at the second shock

This replay starts from the [GPR8 scarce book](../gpr8/evidence/scarce.json), including its first experimental recovery. The release programme cannot produce that first-generation state unchanged. The comparison below therefore specifies exactly which evidence is shared.

| Path | Evidence | Result at 55 |
|---|---|---|
| Classical ADL for R | Unmodified Rust full-pair planner on the reconstructed positions | R needs a 1,125-lot short. Opposing sizes are 1 or 1,877. Zero matches. |
| Hypothetical permits for every borrower | Same planner, optimistic pairing ceiling | At most 375 one-lot pairs, leaving 1,876 distressed lots and 10,909 missing atoms. No claim of executable permits for those borrowers. |
| Keep the hold and wait for a funded buyer or a rebound | Prior signed GPR8/GPR9 controls | At unchanged resources and mark the gap remains 14,659. The funded GPR9 bank has different starting capital. |
| Oldest exposure first, common mark and proportional awards | GPR10 experimental bank | Closes all 2,251 distressed lots. 375 older shorts close fully. A newer short loses 1,876 of 1,877 lots. One short lot remains against the cross wallet's long. |

The account that opened the large short was funded earlier. The user chose **age of open exposure** for this experiment. A continuing G1 short in the old cohort outranks the single G2 entrant. No tie needs breaking at the cutoff. The sorted order of owner addresses authenticates unique ownership during review. It never ranks hedges. A general ordering of mixed-age lots would need additional state and a separate decision about ties.

## Conservation at the commit

All monetary amounts here are quote atoms. The first recovery at 88 used the entire 375-atom insurance allowance. Eight more insurance atoms were present but unavailable. After the maker and the flat creditor received their payments, 9,000 remained exclusively reserved for 375 old short owners. No new money arrives.

* The two debtor cells hold 1,126 lots and 25,874 cash. R holds 1,125 lots and 33,750 cash. Their combined loss is 74,283. The difference from 59,624 cash is 14,659.
* X is solvent. Its additional one-lot loss of 33 is collected after checking both legs. Cash moves from 266 to 233. The BTC leg stays unchanged. Both surviving positions restart at 55.
* New short gains total 2,252 × 33 = 74,316. The available 59,657 is the sum of 59,624 and 33. The award ratio is 59,657 / 74,316. Old awards stay outside both quantities.
* Each short owner receives the floor of its total entitlement at 10⁻¹² atom precision. The 375 small owners each receive 26.490674955595 in addition to their earlier 24. The large owner receives 49,722.996891651865. The residual lock is the ceiling of one lot's share of this award at internal precision, 26.490674955596. The owner can claim whole atoms from the unlocked portion. The conservative lock cannot increase a payment.
* Only 10 internal units, or 0.000000000010 atom, become market dust. Every representable fractional award stays with its owner. At the end of the payout exercise, 68,446 whole atoms have moved into participant cash. Remaining awards and dust together account for 211 atoms in settlement custody.

The signed position sum is unchanged by equal opposite reductions. The ledger reclassifies exactly the collected principal from active cash into settlement, preserving the physical vault. Claims use the same units as their backing. With dust outside claimant resources, the operating adjustments are negative debtor write-off, positive reduction of winning claims and negative allocation to market dust. Their sum is −14,659 + 14,659.000000000010 − 0.000000000010 = 0. The event records the independent amounts. The reference computes each from individual rows and verifies the three laws. Later payouts reduce a specific protected budget and increase that owner's cash by the same whole amount.

## What the bank actually verifies

1. Rebuild the first cut using ordinary signed trades and a funded takeover. Prove an isolated default on R and identify the two losing cells. Pay the already funded flat G1 claim under the later hold.
2. Review ten triples of margin, position and execution record per transaction. Check ownership, unique ascending owner addresses, exposure, basis, cash, generation, location and absence of orders and reservations. Exclude the later owner's address. Strictly increasing keys plus the exact source census prevent a duplicate replacing a missing row in this class.
3. Bind the review to four authenticated page revisions. Membership writes advance a local revision even for changes that return the aggregate to its initial value. New oracle observations alone do not invalidate the financial rows. The guardian can start over at the committed cursor. At commit require fresh marks, current role and policy, distinct generations, exhausted gross allowance, an intact prior budget, zero uncovered flat credit, all four fee counters, R's active commitment and a complete solvent cross wallet. The guardian remains responsible for completeness of the search for willing receivers.
4. Remove R, relocate the surviving short, collect X, verify and retire the two older long and two short cells, and post the second receipt in a single transaction. Reopen only after matching the entire book and funding the awards. A second invocation in that transaction must roll everything back.
5. Project each retired member once. G1 and G2 budgets assign their respective awards independently. Only an owner or authorized delegate can convert them to participant cash. A projection can be submitted by anyone. The experiment ends at participant cash, before external token withdrawal.

## Decision

**Keep the common-mark mechanism as a replacement candidate for classical ADL. Keep the release implementation available.** This is a real signed result for a narrow class. It is still automatic reduction of healthy exposure. Its distributional effect, the cost of reviewing owners and its need for a stable account set matter more than the CU of the final transaction alone.

The signed path accepts one supported shape of a second event. It requires two populated shards on each side, one positive claim source per distinct short owner, an integral live mark below 58, zero funding index, the tested capital and entry pattern, one solvent cross wallet, no pending orders on the participating positions, and one newer large opposing position. Review and finalization are guardian-coordinated. A whole-market search for receivers is outside this proof. There is no guarantee of progress with insufficient eligible shorts. A recovered R must leave this path and be re-evaluated.

Before a release decision, a general engine would need complete writer coverage, authenticated exposure age and ownership across multiple scopes, mixed funding and fractional debt, orders, repeated holds, valuation after reopening, and a way to refresh changed rows without indefinite full restarts. Verify ordinary trading and later redemption of the surviving lock after another price move. These banks establish the policy transition, mark-time payouts and deferred account materialization. They do not qualify a general recovery service, a production migration or public deployment.
