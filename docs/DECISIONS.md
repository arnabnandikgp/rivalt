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

## 2026-12-07 — Open Liquidity research decisions

The owner approved an explicit maker inventory unwind independent of its original quotation producer. A capital owner or explicitly authorized delegate may reduce an existing maker position against willing, independently authorized counterparties. The fill must strictly reduce exposure without reversal, observe signed price and fee limits, pass ordinary admission and post through ordinary clearing and risk membership. A short originally sold at 100 can buy from another maker at 101, recognize a loss of one and pay one taker fee. The source producer has no role in that instruction.

A fully flat maker with no debt, reservations or outstanding collateral obligations may release funded principal while keeping a positive unpaid claim. For 1,000 funded atoms and a 0.4-atom claim, the owner may withdraw 1,000. The financial account and its 0.4 claim remain with the owner under the same payout and recovery rules. LP ownership of an unpaid pool claim survives distribution of its funded principal.

For pooled redemptions the owner selected a common post-unwind epoch NAV. Queue requests, bound execution price and fees, recognize actual costs before incoming deposits participate and price all outstanding shares at the same checkpoint. With two equal owners, 100 funded units and an actual unwind cost of four, each owner's value is 48 units. [Research evidence and remaining gates](../research/open-liquidity/README.md)

For the initial pool, disclosed queue size and maximum wait govern permissionless bounded unwinds. Use safely available idle liquidity first. A request can trigger an early unwind once the queue reaches the published threshold. After its fixed wait it can trigger one irrespective of size. Parameter changes cannot worsen a pending request's terms. The maximum wait gives a right to initiate, while actual fills still require willing counterparties, admission and the pool's price and fee limits.

### Open Liquidity · funded residuals and unrealized gains (private research)

Keep a final indivisible USDC atom funded in external LP escrow. Beneficial owners keep their exact fractions, can voluntarily assign them to another holder, and may collect whole atoms. Operational maker retirement can precede escrow closure. The equal owners of 99 atoms may each collect 49 and each still owns half of the last atom.

Report open profit in marked economic NAV. An LP cannot draw that profit against idle USDC during share redemption. Include open losses when assessing safety, use the approved queue and bounded voluntary unwind, and apply the common checkpoint after actual costs. Realization creates a claim. Further collection and ordinary settlement determine whether that claim is funded. A flat unpaid positive claim stays with its original LP cohort. These decisions apply to the Open Liquidity research programme.

A partial redemption preserves the original strategy mandate for remaining active shares. A successor maker commitment requires fresh venue approval, the same strategy and risk limits, and sufficient active capital after all requested exits, historical entitlements and the disclosed liquidity buffer. Earlier owners retain their separate claims and funded escrows. Failed approval leaves capital idle. Material changes require fresh LP consent. This is an Open Liquidity research decision.
