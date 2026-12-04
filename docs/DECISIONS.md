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

### 5 December 2026 · Collect due funding before the GPR haircut

For the recovery experiment the owner selected funded collection first. Alice holds 20 funded atoms, has 100 of open trading gain and owes 20 of due funding. Bob has a flat claim of 100. Starting with 90 available atoms, collection debits Alice's 20 and credits the settlement pool. Reserve 110 against 200 of eligible profit. Alice retains a locked entitlement of 55, and Bob can request 55. Open trading gains keep their closure requirement. The experimental cutoff ordering is scoped to GPR. [Experiment record](../research/gpr/README.md)

If collection exhausts available cash and due funding remains, offset the unpaid amount against historical trading gain inside the originating isolated account before computing the haircut. With zero cash, 100 of open gain and 20 of unpaid funding, Alice contributes 80 of locked face. Bob contributes 100 of flat face. Reserve 90 against 180, leaving Alice locked 40 and Bob payable 50. The offset changes neither custody nor the pool. It extinguishes the matched obligation exactly once. A shared wallet aggregates surviving entitlements only for rounding. With two atoms of pool funding, two atoms of defaulted funding debt in Alice’s first isolated account, a two-atom gain in her second account and two atoms due to Bob, Alice and Bob each receive one atom. Her first account’s debt goes through default resolution. [Runnable cutoff cases](../research/gpr/reference/src/tests.rs)

### 5 December 2026 · Assign subprecision GPR remainders to market dust

At the smallest internal accounting unit, round the total entitlement down once per owner per market recovery generation. For partial requests, debit the difference between the cumulative whole-unit entitlements before and after consumption. After every owner's entitlement has been accounted for, post the residual reserve to separately funded market dust. Three owners with one unit of face each and a reserve of one unit receive zero units each. The market dust allocation receives one unit. A representable fraction of a transferable USDC atom retains its funded ownership. [Reference cases](../research/gpr/reference/src/tests.rs)

### 5 December 2026 · Keep jointly earned units outside active margin

When rounding once for an owner produces a whole internal unit from two differently locked capital scopes, reserve that unit for the owner until both scopes permit release. In the owner's example, the free trader and active backstop each earned exactly 0.6 unit. Neither scope can count the shared unit toward maintenance, admission or withdrawal. A backstop notice keeps the unit locked. Verified retirement and settlement of all applicable obligations permit funding it to the owner once. Ordinary withdrawal checks still apply.

Alice's 0.2 unit contributes to the market dust journal. In the complete three-unit example Bob earns exactly 1.8, giving him one funded unit and contributing 0.8 to dust. The final funded allocations are one joint unit for Alice, one attributable unit for Bob and one market dust unit. [Scoped recovery test](../research/gpr/reference/src/census.rs)

### GPR research · Partial release across cleared capital scopes

On 5 December 2026 the owner approved paying the whole units supported by already-cleared scopes. Three scopes earning 0.7 internal units each give their owner two units in total. Two verified retirements release one unit. The third retirement releases the other. Keep fractional contributions in the joint reserve until used, recheck release evidence and exclude pending fractions from margin. Rounding remains once per owner and recovery generation. [Reference scenario](../research/gpr/reference/src/census.rs)

### GPR research · Matched closure at the authenticated mark

On 5 December 2026 the owner authorized a research comparison that closes equal opposite quantities at the same authenticated mark even when the healthy opposite has zero open profit. Preserve its funded collateral. Collect the debtor's available funds and allocate any uncovered loss only through eligible recovery claims. With no eligible claims, retain the unpaid debt and its restriction. Previously funded payments stay with their owners. Measure lost hedging exposure and closing-price sacrifice separately against classical ADL before any production decision. [Matched-book results](../research/gpr/mark-pair.json)

### GPR research · Selection of the opposing exposure

The owner chose the first eligible position in canonical registry order for the common-mark experiment. Current open profit determines eligibility at the zero-profit boundary. Its size gives no priority among eligible sources. Clearing verifies the actual registry and proposed counterparty. The guardian cannot substitute a later profitable source. The profit-prioritized alternative has its own local build and signing instruction. This decision applies to research. Production selection awaits evidence on concentrated hedge removal and the timing of payouts.

At a mark of 98, Alice is short from 100 and Bob is short from 98. Bob registered first. Closing Bob preserves his funded cash and leaves Alice’s one-atom recovery award locked on her open short. Closing Alice at the same mark makes that award redeemable. Both choices remove exactly one lot. [Reference results](../research/gpr/selection-incidence.json)

The owner explicitly excluded healthy opposing positions with negative current open trading PnL from the research candidate. At 98, skip an earlier short from 97 and close the eligible later short from 100. With only the losing short available, keep both the exposure and the verified default outstanding for a separately qualified fallback. Compulsory closure of the short from 97 would turn a reversible loss into a debt due before withdrawal. The broader rule is a mathematical comparator. [Two-policy comparison](../research/gpr/losing-opposites.json)

### GPR research · Indivisible proportional exposure reductions

For one verified reduction and its complete eligible registry at a fixed cutoff, the owner selected largest remainder with ascending registry ordinal breaking ties. Compute each exact share of the whole-lot target, close its floor, and assign each leftover lot to the next highest remainder. Two one-lot shorts with a one-lot target each have a half-lot ideal. The first short loses one lot and the second stays open. Freeze this allocation for the entire economic action. If execution is batched, independently recomputing on each batch can change whose hedge is removed. The decision authorizes experimentation. [Reference cases and measured incidence](../research/gpr/proportional-scale.json)

### GPR research · Eligible proportional cohort

For paired and proportional common-mark reductions, the owner requires a healthy opposite with zero or positive open trading PnL. Form the proportional denominator from the sum of lots of those eligible positions. With a two-lot target at 98, Alice short two from 100 and Bob short two from 97, close both of Alice’s lots. Bob keeps his position and has zero realized debt from the operation. If eligible quantity is insufficient, dispatch fallback for the full unresolved exposure. A refused fallback leaves exposure and the default in place. The broader-eligibility comparison stays in the reference ledger. [Signed plan](../research/gpr/signed-proportional-preview.json) · [Mixed books](../research/gpr/mixed-exposure.json)
