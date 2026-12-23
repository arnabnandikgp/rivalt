# GPR4 · Recovery with live positions and successive defaults

**Decision for review. Keep release recovery in place.** Carry forward a separate funded receipt per event, current valuation of the remaining positions and a sufficient test for grouping simple winners. A recovery can finish while the price moves and while earlier awards remain unpaid. We have demonstrated both on signed local banks. A general guarantee of completion in a busy, heterogeneous market remains open.

[Financial contract and design limits](CONTRACT.md) · [Signed measurements and reproduction](EVIDENCE.md) · [GPR3 control](../gpr3/README.md) · [Release economics](../../docs/design/01-architecture-and-math.md)

## What the experiments changed

| Question left by GPR3 | GPR4 result | Boundary |
|---|---|---|
| Must the market come back to the observed price? | A default observed at 90 closed at 89 with an active gain, and at 91 with an active loss. The gain moved the maker to a different risk tick. The loss supplied real cash. | The explicit path must check all non-skippable rows and their old and destination accounts in one transaction. |
| Can the next default complete before all previous recipients claim? | Two receipts on one market, with distinct amounts and two real receivers. A G1 owner claimed during the G2 hold. Both budgets eventually reached zero. | An isolated source has room for one historical right. G2 can coexist with a dormant flat G1 claimant. A still-open G1 winner with its own G2 adjustment remains outside this design. |
| Do we have to touch every open winner at takeover? | 1,500 open shorts at two different entries remained open. Clearing adjusted their aggregate risk and reserved their awards in one 35-key transaction. A new trade landed before any individual rewrite. | One completely proved short cell, one lot apiece, zero funding and an exact split. A different market image tested this separately from repeated defaults. |
| How does a large active book finish? | All 1,500 members were projected against the receipt. One subsequently closed and collected. | The other 1,499 remain exposed, with locked rights. Rewriting the accounts still costs work proportional to membership. |
| What pays for the recovery? | Actual collected cash and a capped insurance transfer. The funded receiver takes real lots. The uncovered deficit reduces eligible unpaid profits by the same amount in the experiment. | No approval to activate a haircut. No transfer without receiver capacity, no borrowing another generation’s backing and no replacement of the existing ADL policy. |

The [same-bank control](EVIDENCE.md#same-bank-separate-markets) left the first market pending while a scarce cross account paid BTC 50 and ETH 10, a rebound stopped further liquidation and a separate emergency pair settled with 32 live orders on each side. The first market then completed both events with the same economic outcome as its standalone run.

## Two useful reconciliations

**Old rights, new borrower.** On market 14, 1,500 flat creditors each had 30 unpaid atoms. At 91 the borrower supplied 29,500, the continuing short paid its 1,500 loss and insurance supplied 500. Each flat creditor earned 21. One withdrew that award into funded cash during the second hold. The remaining 31,479 stayed reserved for G1. The new borrower supplied 30,000 against 43,500 of new gain. A fee sweep put another nine atoms into insurance, but its allowance for the epoch was already used. G2 drew zero. A real trade closed the maker’s 3,000 short lots before it received its 30,000. The two backstops still held 1,500 long lots each against the new short. Both receipt balances and outstanding face reached zero.

**Active winners.** Half the 1,500 shorts entered at 118 and half at 122. At 88 their gains were 30 and 34. The borrower supplied 23,615 and the insurance fund could supply only 385 of its 500 allowance. The 24,000 reserve bought half of every gain, so each member retained 15 or 17 of protected, locked value. The original 1,500 short lots and 61,500 of cash remained in the cell. Its summed risk coefficient changed from −241,500 to −217,500. Payment to the first closing short left 23,985 reserved. The second group’s higher entry mattered even though both groups occupied one risk tick.

## Architecture worth keeping

1. Keep the source of funds separate from the mechanism for closing exposure. Collect real losses, apply existing insurance limits, respect the funded remedies and exact ADL conditions. Keep the market restricted if the required evidence or counterparty is missing.
2. Record the cutoff terms on the original default evidence. Carry outstanding rights and remaining backing forward independently for each event. The [approved earlier-payment rule](../../docs/DECISIONS.md#23-december-2026--experimental-treatment-of-sealed-awards-during-a-later-hold) applies only to the eligible holder’s own earlier award.
3. Let the index prove an entire cell only when it proves the economics **and** the new risk location for every member. Route everything else to explicit review. No sampled estimate, keeper assertion or timeout can substitute for an exact result.
4. Keep the current four fee counters as the ordinary fill writers. Reuse their ability to track signed changes. The experiment adds fields, compute and deferred accounting. It introduces no global writer on all ordinary fills.

## What would change the decision

The main remaining obstacle is how to finish the exact remainder when it exceeds one transaction and keeps changing. In a separate host test, 107,882 of 262,144 synthetic position observations were certified. Another 11,070 could have stayed grouped under exact evaluation and 143,192 required individual treatment or another remedy. These counts describe this workload only. Even a good average result cannot establish that the last dependency will clear.

The other essential gate is complete effective-balance accounting across open awards, orders, funding, existing receipts, cross collateral and outside controllers. An ordinary reader cannot use pre-cutoff face as collateral. The [implementation boundary](CONTRACT.md#production-handoff) records what must be proved before this would be a venue feature. Retain the generators, ledger comparisons and fixtures as research controls. Discard the test instruction overloading, fixed market numbers and account suffixes at any future integration.
