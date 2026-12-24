# Design decisions

ADR-011 through ADR-015 govern signed candidate selection, atomic tick membership, closed-profit eligibility, conservation journals and scoped default restrictions. The financial design records the approved rounding rules, funding precision, committed residuals and insurance ownership. [Design authority](design/README.md) · [Financial contract](design/01-architecture-and-math.md)

## 3 December 2026 · Promote v0.3 to the project root

The root Rust and TypeScript workspaces build and publish v0.3. The financial core owns admission, custody and accounting. The maker interface owns pricing and route search. Published account layouts, PDA seeds, program addresses, error numbers, signed domains, exact-leg fallback and local feature switches remain protocol contracts. Git retains the predecessor as the reproducible comparison point. [Pinned revisions](HISTORY.md)

### 3 December 2026 · Limit v0.3 emergency ADL to profit on the current exposure

Both positions close at the same exact aggregate bankruptcy notional. For three lots the aggregate can be 299 atoms even when the per-lot price falls between ticks. Ordinary orders retain their tick requirement. The opposing position must earn the full sacrifice at the authenticated current mark and have enough net claim to absorb it. A short entered at 98 cannot cover a one-atom sacrifice at 98 using two atoms from an earlier trade. A short entered at 99 can cover the same sacrifice and retain both earlier atoms. An ineligible pair leaves the deficit pending for insurance or explicit market recovery. Any later impairment of earlier claims requires its own complete-cohort recovery authorization. [Successor financial contract](design/01-architecture-and-math.md)

### 3 December 2026 · End v0.3 cross liquidation at positive exact maintenance surplus

Clearing recomputes full face-value maintenance before each forced transfer. With six funded atoms and one long entered at 100, the session can begin at 98 when equity is four and maintenance is 4.9. At 102, equity is eight and maintenance is 5.1. The keeper must stop. The trader still needs 11 whole atoms for 10% initial margin and can withdraw zero. A temporary discount to market claims can continue to restrict admission. Existing default restrictions and settlement obligations keep their own conditions for release. [Successor liquidation contract](design/03-instructions-and-transactions.md#71-cross-session-semantics)

### 3 December 2026 · Scope provisional cross-default holds to debtor markets

After clearing verifies negative equity on the complete cross portfolio, each market with a current net collectible debt on that portfolio pauses ordinary claim payments. A market with no such obligation stays open. Collection spends shared funded cash once in ascending market-ID order. Each committed collection removes this case’s restriction from a market only after its obligation settles. Other unresolved cases continue to restrict that market. With 60 funded atoms and BTC and ETH debts of 50 each, both markets pause. BTC receives 50 and can reopen, ETH receives 10 and stays pending for 40, and unrelated SOL stays open. The pause protects funded collateral and permits safe exposure reductions. [Successor default contract](design/01-architecture-and-math.md)

### 3 December 2026 · Reserve durable order collateral at placement

A resting order reserves funded cash at the current authenticated mark using its signed execution limit and maximum fee. A flat one-lot buy capped at 100, with a current mark of 100, 10% IM and a one-atom fee ceiling, locks 11 atoms. If the mark falls to 80, a fill at 100 needs 29 atoms. Clearing may use the order’s own reservation and available unreserved funds. It must keep sibling reservations intact, recompute full admission at execution and leave the order unfilled on failure. Oracle updates alone do not resize the reservation. [Successor order contract](design/03-instructions-and-transactions.md)

The owner also selected the placement basis for partial fills. On a two-lot buy at 100 with 10% IM and a two-atom fee ceiling, a one-lot fill at 100 after the mark drops to 80 leaves ten risk atoms and the unspent one-atom fee reserved. Each later chunk independently clears current admission. Calculate the remaining risk share from original quantities so repeated fills have no cumulative rounding effect.

### 2026-12-03 • Partial order limits and reservations

Each executed chunk must meet its share of the signed all-in limit on its own. Divide the signed total by the original size and multiply by the chunk size using full precision. Round maximum buy cost down and minimum sale proceeds up to whole atoms. The signed gross limit also applies to each chunk. Each actual fee reduces the order’s remaining fee ceiling. A two-lot buy with a 201-atom cap rejects a one-lot cost of 101. A two-lot sale with a 199-atom floor rejects one-lot proceeds of 99.

An unfilled remainder retains its proportional share of the original placement risk reserve, rounded upward, plus the entire unspent fee ceiling. Each subsequent execution repeats full admission and preserves every sibling reservation. The trader may cancel the remainder directly.

### 3 December 2026 · Round cross-market debt once against shared cash

One funded atom covers debts of 0.4 BTC-market atoms and 0.5 ETH-market atoms. Independent per-market ceilings would spend the whole atom on BTC and leave an artificial ETH deficit. The owner selected one aggregate debit with exact market-ID allocation. The final credited shard records the 0.1 excess as separately backed dust. Withdrawal and liquidation-session collection use the same allocation rule and require a single atomic commit. The existing open-loss recognition and withdrawal policies determine which debts are collectible.

## 2026-12-03 — Emergency ADL and live orders

A healthy short can have one atom of unrealized profit available for ADL while its resting buy reserves another atom. The verified full emergency pair closes the short’s exposure generation and cancels its associated live orders in that transaction. Each released reservation stays with its owner. Earlier realized claims retain their existing economic treatment. A rejected pair preserves the orders, reservations and authorization. Standalone cancellation follows the existing owner, delegate, expiry and proven-breach rules.

The owner selected a provisional limit of 16 live orders per isolated position, across all order types. The 17th new placement rejects even with funded collateral. Otherwise one well-funded position could hold 65 active orders and exceed the instruction’s 64 remaining-account limit. Both sides of a full ADL may carry 16 orders. The debtor’s reservations are released with its exhausted collateral. The opposing position retains its own collateral. Compact per-position receipts carry the order identities, terminal revisions and released amounts within Solana’s log budget. Higher limits require separate qualification or a versioned cancellation design.

## 2026-12-05 — V1 for all Rivalt transactions

The owner selected transaction v1 for every Rivalt producer, including messages under 1,233 bytes. Encode account addresses inline, set resource budgets in the header and reject signed packets over 4,096 bytes. A signed order retains its atomicity and economic limits. Treat pre-cutover queued or browser-held originals as historical signatures to reconcile. New wallets, workers and local tooling must never submit them. This transport decision applies to the SDK, clients and operators using this release. Solana callers can independently construct instructions targeting the public programs.

## 12 December 2026 · Maker recovery and live capital

An ordinary maker's capital owner may initiate an explicit, strictly exposure-reducing fill against independently executable willing makers. The owner may grant a time-limited recovery delegation. The initiating lane's quote producer has no role in the unwind. The initiator pays the normal aggregate order fee. If the lane is flat and debt- and reservation-free, its owner may release funded principal and its backed remainder while retaining positive unpaid claims on the original financial account. The lane then stops quoting and releases its assigned lot capacity exactly once. Final retirement follows settlement of all claims.

For an active lane, the owner approved funding actual exposure and reservations. A five-lot assigned capacity remains exclusive when the lane is long one lot at a mark of 100 atoms. With 100 funded atoms, 10% initial margin, 2% maker stress and no other obligations, clearing may release 88 whole atoms. The next fill requires fresh admission. New risk, new fee economics and position transfers outside ordinary execution require their own authority. [Implementation contract](design/03-instructions-and-transactions.md#ordinary-maker-recovery-and-live-capital)

## 14 December 2026 · Managed trading vault reference mandate

Investors subscribe to one fixed trading term before the manager takes risk. The manager may trade within the disclosed bounds during the term. From maturity, anyone may initiate a bounded strictly reducing order against a willing maker. Realized costs and funded receipts belong to the participating cohort pro rata. Maturity confers the right to initiate recovery. Execution and payment depend on live liquidity, admission and funded resources. This is the user's selected policy for the external trading example. Other controllers define their own mandates. [Developer contract](application/open-liquidity.md)

## 17 December 2026 · Isolated durable order capacity

The owner approved the direct packed array for durable orders only, with a 32-order limit subject to signed qualification. A full pair at that bound supplies four position-local pages and releases up to 64 live orders atomically. Keep the 16-order bound for individual schema-6 orders. The new bound applies to the opt-in unified profile. It does not change the keeper's authority, reservations, the emergency eligibility test, cross-margin storage or the risk directory. Further increases require another full-pair resource and rollback check. [Qualification and rollout boundary](verification/packed-orders.md)

## 23 December 2026 · Experimental treatment of sealed awards during a later hold

In GPR4 the owner approved access to an exclusively reserved earlier award during a subsequent default. For example, a debt-free flat account can claim its own sealed 20 atoms from G1 while the market handles a new 9-atom G2 deficit. A later debtor cannot spend the G1 reserve. Require the original owner or valid payment delegate, a matching generation, no exposure, debt, pending order or reservation, current inputs and atomic consumption. Ordinary unsettled claims remain restricted. This is a [local research decision](../research/gpr4/README.md) only. The release payout gate and emergency waterfall remain unchanged.

## 24 December 2026 · Deterministic partial recovery during a hold

For [GPR9 research](../research/gpr9/README.md), the owner approved committing fully covered groups in deterministic order while the market remains restricted. If two groups each need 10 atoms and insurance has 10 usable atoms, the first group can transfer now. The second can cost less or more later. Recheck each task at the live mark and funding index with actual receiver admission, current drawable insurance and complete coverage of that task. A later failure leaves earlier committed transfers intact. Keep ordinary payments restricted until a separate current review proves resolution. The experimental order is shard 0, shard 1, then the first receiver. No release liquidation priority or insurance policy changes.

## 24 December 2026 · Oldest open exposure for GPR10 research

For the [GPR10 experiment](../research/gpr10/README.md) the owner chose the oldest continuing exposure first when the research market has no trader registry. Assume one long must close and two healthy, profitable one-lot shorts are eligible. A opened the first short and still has a locked prior award of 24. B funded its account first but opened the second short later. Reducing A releases the 24 and leaves B hedged. Reducing B would leave the 24 locked. Use A first. In the larger signed example all 375 continuing shorts precede one new 1,877-lot short. Owner-key order checks uniqueness only.

This experiment pairs equal quantities at the authenticated mark after the ordinary funded options fail. Only healthy opposing exposure with nonnegative current trading PnL qualifies. Reserve prior awards separately, allocate the current shortfall proportionally to the current generation's positive claims and keep one remaining lot's share locked on the partially closed short. The smallest-unit ceiling on that lock preserves the holder's total award. The experiment neither changes the release emergency authority nor approves a general priority rule for ties or mixed-age additions.

## 24 December 2026 · Equal ranking of current backstop and trader profit in GPR16

For [GPR16](../research/gpr16/README.md) the owner accepted the recommendation to rank the active backstop's eligible current profit alongside the trader's. Each has 12 atoms of net profit with 22 available after collection. Reserve 11 for each. Giving the backstop priority would instead pay it 12 and the trader 10. Taking the distressed short into the backstop's long resolves exposure. It gives the backstop no seniority over other eligible claims. A surviving open source keeps its award locked until it qualifies for payment.

Earlier funded awards remain segregated. In the same case D still owns 18 from G1, has 10 in current collateral and owes 12 in G2. D contributes 10, goes flat and can later redeem the 18. The two current winners each lose 1. Treating that 18 as collateral would change both liquidation eligibility and who bears the shortfall. Reassess admission and risk limits with this consequence in view before enabling real markets.

The owner also confirmed there are no deployed positions to migrate. Target one fresh schema at first launch. This decision guides implementation design. The experiment changes no release authority, settlement rule or deployed state.

## 24 December 2026 · Test backing for the same continuing exposure in GPR17

For [GPR17](../research/gpr17/ECONOMICS.md), the owner approved testing a funded award as backing for the position that earned it. A continuing position has one locked, exclusively funded atom, no free cash and one atom of its own debt. Apply that atom to this debt once. Nothing remains for redemption and this atom creates no shortfall for other winners. Under the GPR16 control the atom stays protected, leaving one unpaid. With zero equity an open position can still breach maintenance.

Only the surviving exposure that earned the award may use this backing. The amount must be assigned by the experimental ledger and actually collectible in the same settlement. It cannot fund new exposure, fees, unrelated debt or a withdrawal while pledged. Keep prior flat rights protected. This tests whether preserving adjusted maintenance equity avoids a second loss without promising unavailable cash. Retain the GPR16 rule as a measured control. The authorization covers research only. Exact attribution, rounding, cross treatment and any change to release policy still require review.
