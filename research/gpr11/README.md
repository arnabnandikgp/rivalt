# GPR11 · Can a busy market finish recovery?

**Keep the combination of continuously verified groups and generation receipts as a candidate.** The group of positions in [GPR10](../gpr10/README.md) can settle at the live mark without a sequential holder review. The broader design still needs a way to finish when a position falls outside a verified group. Keep the release waterfall and ADL available. This branch changes no release handler.

[Native results and commands](EVIDENCE.md) · [Financial and progress tests](MODELS.md) · [Experiment source](assemble.py) · [Verification](audit.py)

## Handoff for the next conversation

Start with this decision, [evidence](EVIDENCE.md), [host models](MODELS.md) and the [GPR10 economics](../gpr10/README.md). The 10,000-position bank matched 15,001 lots at 55. The emergency operation used 151,552 CU, 41 accounts and zero holder-review batches. The later member and payment work still used 225,046,414 CU. At 500, reusing the validated movement reduced the extra opening-fill compute from 5,346,253 to 1,311,388 CU. No real-market default frequency is implied.

**Next decision for review.** The immediate question is whether to retain GPR as a bounded additional path or require it to handle every book before replacing existing ADL. If broader coverage is required, start with the [one uncovered short](evidence/other-500.json). Show that a keeper can locate and repair that single exception while retaining the other 499 verified positions. Then repeat with two accounts sharing an owner and a reservation changing during the review. Do not let the keeper omit a position, restrict unrelated funded collateral or rely on an old solvency check. These cases describe the remaining gap. No follow-on experiment or production integration is authorized by this report.

## What actually got stuck

In a [signed 500-position control](evidence/control-500.json) a keeper reviewed ten positions. A healthy short moved one funded atom from isolated collateral to its own free margin. No money left the vault. The page sequence moved from 64 to 65. Three calls subsequently returned 6023, including a freshly prepared batch and a new first batch. The original review requires an unchanged page and the stored cursor is already 10. Even a quiet market after that edit cannot resume this particular review through the tested GPR10 instruction. The GPR10 host simulation optimistically assumed a free reset.

There are two distinct issues. A reset would allow recovery after activity stops. Continual edits can still invalidate work faster than a keeper completes it. GPR11 tested both.

| Approach | What survives a change | Finding |
|---|---|---|
| A · Incremental pages | Unchanged pages | A busy page can still block the market. Smaller groups lower the cost of occasional changes. |
| B · Incremental positions | Every unchanged position | Strongest fallback in the service model. Requires a complete authenticated work list and more review capacity than the rate of new work. |
| C · Continuously maintained aggregates | Facts proved by current financial writers | Fast for uniform groups. A general exact income index is possible on the host but expensive to maintain. |
| D · Frozen generation with lazy settlement | Rights and obligations committed at a verified cutoff | Moves individual work off the urgent path. A frozen preview alone cannot justify forced closure. |
| C + D · Tested together on Agave | A complete group proof plus individually checked exceptions, followed by protected receipts | No G2 review batches. A change to the separately authenticated short can land before the commit. A missing group member keeps the hold. |

## Why this works on the signed book

The unit of proof is a class of financial states within a risk cell. Four occupied cells cover two sides on two shards. Every member of a certified class has the same relevant payoff per lot. An exact count and the existing quantity, funded cash and risk coefficients then suffice. A normal tick alone cannot prove this.

1. **At the writer.** Each risk page gains a 32-bit lower bound per tick, 256 bytes for 64 ticks. [Movement handling](page.rs) and [membership tests](coverage.rs) share the existing writable page. Removing a quantity that could have been counted subtracts one, saturating at zero. Even a same-cell rewrite removes first. Only a successfully checked post-fill position can add one. An uncertified exit can make the count too low, so incomplete evidence must refuse. Retirement clears the count.
2. **Identity and age.** A counted owner must use isolated margin root 33, subaccount 0 on this market. This is a fixture restriction. The canonical address provides one such position per owner. G1 longs carry one lot from 120 and 55 cash, G1 shorts carry one opposite lot from 120 and 23 cash. Other inputs including net claims, funding and orders are checked. The first cut at 88 continues those members into generation 2. A projected long has 23 cash and basis 88. One long adds a second lot, yielding 22 cash and basis 176. No new short can enter the old tier.
3. **Complete coverage.** The live long population must equal its bound. The short population must exceed its bound by exactly one. The late short B must occupy its own canonical owner slot, hold more than one lot, have the required generation and basis, be healthy and have nonnegative open profit. B cannot belong to the counted class. Its three cash releases change the page but cannot remove any counted short. The receiver and complete two-market cross wallet are checked individually. GPR10's four fee counters, position census, prior budget, flat claims, settlement backing and insurance cap checks still apply.
4. **At the actual cut.** Require current guardian authority, policy revision, live sequence, verified deficits and the entire funded waterfall. A move from 55 to 60 made the receiver solvent and prevented execution even with a fresh request. At 55 all old eligible shorts close first, B retains one short lot against the wallet's long, and the retired cells advance to generation 3. Clearing validates the actual post-movement aggregate of each group before retiring it. A repeated instruction in the same transaction rolls everything back.
5. **After the cut.** Old awards remain backed. The new reserve funds the approved owner-level floors. Any indivisible remainder below internal precision becomes separately accounted market dust. Member accounts project the frozen state once and eligible owners separately redeem whole atoms. Fractional amounts and B's final locked portion remain protected. The [parent financial transitions](../gpr10/offset.rs) are reused.

The direct image rechecks the authenticated participant and rediscovers the destination page. The fused comparator uses the authenticated position and destination of the exact same committed movement. It checks the position address, location, shard and cohort generation. Both use the same proof and settlement rules. No additional shared writer or indexer authority is needed on the measured fills.

## What this means for Rivalt

A replacement design should treat common groups and exceptions separately. Certify only facts a writer can prove locally. Refresh exceptional positions individually and require a complete live check of all remaining inputs in the transaction that commits economic closure. Freeze the amount and basis of each generation there. Charge later materialization to that generation. If proof is incomplete, retain the hold and an independently qualified recovery path. The mixed fallback is a recommendation. GPR11 does not combine the two runtime paths on one bank.

**Do not ship the fixture as a market-wide policy.** One short using margin root 34 was enough to prevent completion. The count does not identify which member to repair. Production would need a recoverable list or directory of exceptions, a complete ownership and exposure-age record across scopes, and writer coverage for arbitrary fills, orders, cash changes, settlement, transfers, liquidation and receipt projection. Durable order placement is explicitly disabled on both research markets. Arbitrary active funding, multiple creditors per owner, repeated arbitrary defaults and concurrent cross holds are outside the native result. No release account migration is specified.

The protected amount can be exact even when the payer is insolvent. This mechanism neither creates additional funded resources nor removes the consequence of matching distressed exposure against healthy hedges. Independent reductions and loss allocation remain different economic decisions. Existing authority, fresh financial evidence, sufficient resources for the applicable path, and a transaction that can land are all required.
