# Profit attribution and default verification

Clearing keeps two bounds on the average entry of each open position. Exceptional resolution can charge only eligible unpaid open gains. A second market can have a claim on the same debtor's funded cash.

## Entry, payment and partial close

Increasing exposure weights old and new inventory at their execution prices. A partial reduction retains average entry for the surviving lots. A close clears entry, and a flip starts the residual position at the execution basis. The trader receives the aggregate route price and each maker receives its own leg price. Any unpaid fixed claim stays with the account.

Ordinary payments draw only on the fixed component and are capped by the total positive market claim. An ordinary payment leaves the surviving lots' entry intact. Each position's entry-cost record stays at 40 bytes through repeated mixed-price increases. A listed market slot also carries identity and position fields. For frozen selection, clearing uses the highest possible entry for a long or the lowest for a short. It converts that endpoint to a canonical per-lot fraction on chain. The keeper proposes against the same fraction. This bounds the winner charge even when qualified exact histories would give different whole-atom outcomes. [Ordinary payout arithmetic](accounting.md#ordinary-payouts-on-closed-quantity) · [On-chain storage admission](../../programs/clearing/src/profit_attribution.rs)

The earlier RVPROF01 deployment permitted open-price payments after fixed claims. It reserved space to distribute those payments across the surviving lots. Its historical frozen records retain that interpretation. [Earlier attribution and storage bound](https://github.com/arnabnandikgp/rivalt/blob/9c4825830842b6cd316ebd6c8458ecc9d34e28a9/docs/clearing/default-plan-verification.md#storage-reserved-at-trade-admission)

## What clearing verifies

1. **Freeze.** Bind the venue, episode, complete Financial membership, original cash, accrued claims and position histories, market prices, pools, insurance and retained fees. Preserve the original division of each cross debtor's funded cash between markets.
2. **Establish baseline payouts.** Value the full book and derive the original creditor receipts and insurance use. During forced reduction, a winner’s eligible charge is bounded by its unpaid open price gain, whole-account market claim, matched lots and the attributable shortfall.
3. **Compare allowed reductions.** BTC and ETH can form a joint plan when the complete result protects other-market receipts and insurance. Maximize permitted recovery, apply the market-balance and proportional charge rules, then the lot and frozen-episode ordering rules. A proposed feasible schedule alone is insufficient.
4. **Apply and reconcile.** Clearing authenticates the selected schedule and market movements, checks conserving whole-atom payouts, applies each original member once, and verifies final custody before allowing resolved withdrawals. A keeper can submit or resume work. Its signature, database, simulation or proposed plan cannot authorize a different payout.

The local runtime selects an exhaustive or paged verifier from frozen inputs. A book that cannot be verified stays frozen. Recovery work and restarts were measured on specific books. [Default and wallet exits](../operations/performance.md#default-and-wallet-exits)

## Default on a funded venue with a listed market

In the local `listed-venue-default` profile anyone can submit
`freeze_listed_default` for a financial member. Clearing authenticates the
target's membership and each market in the venue directory. It prices the
target's inline and listed positions using the bound asset and collateral
feeds and the funding earned at that clock. Open exposure requires negative
economic equity. A flat account can also default when its gross unpaid debt
exceeds its funded cash. Margin failure alone cannot trigger this operation.

The episode PDA uses the seeds `["listed-default", venue]`. It records the
membership commitment and count, venue and safety epochs, allocated vault
balance, and each market's ID, reference price, funding index, gross lots,
settlement pool, insurance, retained fees and insurance carry. The freeze
advances the venue and safety epochs and pauses financial activity. It makes
no transfer from the SPL vault.

For `settle_listed_default`, anyone can supply the proposed recovery proof, every
listed book in frozen market order and every financial margin account in
stable member order. Clearing authenticates the addresses, values every
position at the frozen indices and derives each potential winner's eligible
charge from its stored entry cost. The market-indexed verifier checks the
debt allocation, market insurance, creditor protections and selected plan.
Clearing reconciles the original and terminal cash totals to the allocated
vault before committing. One transaction clears all positions and orders,
retires the old market-capacity generations and assigns each member its funded
cash. If verified insurance covers the full shortfall in an authenticated frozen
episode, the creditors receive their full claims with no forced reductions.
A fully paid book with zero insurance spend and zero residual loss cannot use
this settlement path. After settlement each owner can withdraw that cash to its own token
account. No oracle update or keeper signature is required for the withdrawal.

Terminal settlement closes each member's open positions, including a
position with zero unpaid claim in a solvent market. In the four-column
native regression, the fourth market's debtor owes six atoms and has two.
Its creditor receives two. An unrelated BTC trader keeps its 500 cash atoms
but its one BTC lot closes at the frozen valuation. This differs from an
active-venue payment of fully backed claims, which preserves unrelated
positions. Activating another market on a live venue would extend the set
of markets that can trigger this terminal close.
[Terminal application regression](../../programs/clearing/src/instructions/account_safety/resolution/listed/settlement/tests.rs)

On the funded three-market build, terminal settlement records nine fixed
account revisions, one listed book and one revision per financial member.
The 32-revision limit therefore allows 22 financial members. The build
checks this at opening, freeze and settlement. Each further listed market
uses one of those revisions. On the four-market build this gives a structural ceiling of 21 financial members. The signed four-market default exercised 14. The frozen verifier sizes its working
memory to the roster and accepts up to eight market columns. The historical
indexed-custody fixture retains its 12-address layout. Opening reads the canonical
registry in the same transaction that changes the profile. A concurrent
membership change must execute before or after that transition. Once open,
financial joins and departures are disabled. Freeze and settlement still
authenticate the actual membership. [Account lifecycle](accounts.md#follow-a-deposit)

Per-cell claims must fit the signed 32-bit atom range after accounting
for the fractional part. On the funded book, committed cash, positive claims, settlement pools and
reserves together must fit the unsigned 32-bit atom range. Committed cash is
the lesser of the owner's cash and its total original frozen debt rounded down
to whole atoms. Cash above this stays with that owner and retains the protocol
cash limit. The
enumerated plan count, proof size and execution budget also bound settlement.
An unsupported book can remain frozen. General wider admission remains open.

### Recovery searches above sixteen plans

For one defaulting debtor and one eligible opposing winner per charged market,
clearing ordinarily checks every combination of whole-atom charges. With more
than 16 combinations it can verify the baseline alongside a plan charging
every market’s maximum simultaneously. Clearing derives those
maxima from the frozen shortfall, original position gains and available lots.
It checks that each market actually recovers its entire proposed charge and
that the other creditors and insurance retain their protections. Reaching
every bound proves that a smaller charge cannot recover more. The settlement
event reports the number of outcomes clearing checked.

The distinction matters when a winner owes another market. Charging that
winner can remove cash it needed to pay a second creditor. If the maximum
would reduce that creditor’s protected payout, a smaller charge may be best.
With one charged market, one pair and whole-atom starting claims, the caller
can propose a positive partial charge. After the baseline rate frames, a zero
tag and a 32-bit charge introduce the terminal frames. Clearing checks that
the matched lots cover the charge and that every atom charged removes one
atom of loss. A smaller charge therefore cannot improve recovery.

To exclude larger charges, let the winner own `C` of that market’s total
positive claims `F`. For a charge `x`, the winner can receive at most
`A × (C − x) / (F − x)`, or zero when no claims remain. The upper bound
`A` includes the pool, insurance, other debtors’ full debts, and the charged
debtor’s cash and other positive claims at par. The fraction decreases or
stays constant as the charge grows. In each market the winner owes, clearing
adds the most that other debtors could pay, the pool, the original insurance
draw, and the winner’s cash and other possible receipts. If those resources
and the bounded receipt together fall short of baseline creditor payments at
the next atom, every larger charge violates protection. Clearing also verifies
the proposed outcome and its rounded payouts. A loose upper bound or several
competing pairs can still require a different proof.
[Partial-charge verifier](../../crates/default-plan-selection/src/market_indexed/partial.rs) · [Verifier](../../crates/default-plan-selection/src/market_indexed/competition.rs)

### Inventory shared by several debtors or winners

Selected value 64 in the funded verifier requests a complete inventory allocation.
Clearing derives each debtor's original whole-atom uninsured writeoff and each
winner's usable gain from frozen positions. The compact selector must match its
upper bound on recovery, uniquely minimize the sum of charge squared divided by
eligible capacity, and achieve its lower bound on forced lots. It derives the
debtor and winner assignments in frozen member order. The caller supplies rates
for the baseline and the jointly applied terminal plan. Both cover every financial member and
market. Clearing verifies every proposed atom removes one atom of loss, preserves
market insurance and reconciles the signed postings before assigning cash.

Every charged market must attain its own bound. A market with a single charged
debtor can have linked debtors or creditors in other markets. Once each maker's
or trader's optimal charge is uniquely fixed, there is only one assignment to
that debtor. Clearing verifies exact and rounded foreign receipts and caps
insurance at the baseline draw. When several debtors compete in one market,
this format requires that market to have no shared claim-bearing members
with other markets. If those conditions or the selector's bounds fail, a
different proof is required. The inventory format changes no account
layout. [Funded verifier](../../crates/default-plan-selection/src/market_indexed/inventory.rs)

### Freeze for a flat cross-market debtor

A flat target whose gross debt exceeds its cash can have nonnegative net
equity. Such a target permits a listed freeze only when the next top-level
instruction in the same transaction settles the same venue and episode.
Clearing checks the instructions sysvar. A zero-loss, zero-insurance result
refuses terminal settlement, rolling back the freeze. A caller may instead
submit the active-venue [backed closed-claim payment](accounting.md#ordinary-payouts-on-closed-quantity).

### Precision of listed-market claims

Cash moves in whole collateral atoms. Funding can change a position's claim
by one billionth of an atom. A signed regression on clearing `69c2f5d5`
produced opposing SOL claims of 20.00625 atoms. The trader owed 42.00625
atoms across all three markets. Its 42 collectible atoms gave creditors
an exact recovery rate of 6720/6721. The earlier settlement reader rejected
both fractional positions. [Signed regression](../operations/validation.md#signed-fractional-claim-regression)

Clearing reads each claim at its frozen funding index. It collects up to
the whole part of a debtor's combined debt, limited by available cash, and
allocates that collection in the original exact debt proportions. Fractional
receipts forwarded to other creditors keep those proportions up to each debt
cap. Each market can spend only whole atoms of its own insurance. If an
initial calculation uses a fraction of an insurance atom, clearing lowers
that market's budget to the whole amount and verifies the next calculation.
The existing protected rounding rule then produces whole wallet balances.

When all starting claims are integral, the verifier accepts the existing rate
format. For fractional input, the caller sets the instruction denominator
to zero. Each pass starts with a zero tag and a positive 32-bit grid
denominator. When the denominator needs more than 32 bits, the proposal
puts zero in that field and appends the low and high words of the denominator.
Clearing requires a nonzero high word for the extended encoding. A 64-bit
total receipt for each market follows, low word first. A grid
denominator of 480 means one unit represents 1/480 of an atom. Clearing
reconstructs each creditor's proportional share from its own claim and checks
that the market's total matches debtor payments, pool cash and insurance.
Every required share must be exactly representable on that pass's grid.
A caller cannot round away a creditor's fraction to make a proof fit.
[On-chain reader](../../programs/clearing/src/instructions/account_safety/resolution/listed/settlement.rs) · [Verifier](../../crates/default-plan-selection/src/market_indexed/mod.rs)

For example, a debtor owes five atoms and has one. The two creditors hold
claims of 1.000000001 and 3.999999999 atoms. On a grid of 5,000,000,000,
they receive exactly 1,000,000,001 and 3,999,999,999 units. The existing
rounding rule allocates the single spendable atom to the second creditor.
The complete native verifier checks the debtor's debit and both postings.
[Independent fraction calculation](../../tests/financial/test_indexed_default_wire.py) · [Verifier regression](../../crates/default-plan-selection/src/market_indexed/mod.rs)

Clearing bounds the grid for the actual frozen book. Add committed member
cash, positive claims, pools and available reserves. Round that sum up to
whole atoms and use a minimum of two. Its product with the pass denominator
must fit an unsigned 64-bit integer. This reserves room for the flow amounts
and for exact comparisons between plans. All creditor shares must still fit the
chosen grid exactly. Many independent fractions or a sufficiently large book
can exceed that limit even when individual claims fit.

A nine-member reference book illustrates the common-denominator limit without
any linked debt. Each of three separate debtors has one atom. In each market
one creditor is owed one atom and another is owed the rest. With total debts of
1,000,003, 1,000,033 and 1,000,037, the three rates each fit 32 bits. Their
least common denominator is 1,000,073,001,431,003,663. The integral witness
cannot encode it, and the maximum grid for this book is 6,148,758,922,677.
The independent rational reference and native financial model both assign the
three available atoms to the three larger creditors. This is a verifier-format
boundary on model inputs. Signed reachability of this book remains unverified.

## Creditor protection and competing reductions

On wider books, equally effective finalists can draw different amounts from
market insurance. Verify their rounded creditor payouts before comparing those
draws. Remove a finalist if another spends less in at least one market and no
more in every other. Frozen market or member order applies to the surviving
plans under its existing conditions. A trade between two different reserves
cannot establish that either plan saves insurance.

For exactly two competing markets and two distinct finalists, a funded caller
can prove the complete reflection that permits frozen member priority. Set bit
7 of the selected allocation byte, use framed rates and prepend one word with
the lower then higher market ID in its low and high 16 bits. Supply one peer
ordinal per financial member, followed by the ordinary rate witnesses. Applying
the permutation twice must recover every original member. The settlement
event reports the selected allocation with the flag removed.

Clearing checks the frozen valuation and entry basis, every debtor and winner
pair, matched lots, each market’s insurance and both the exact and whole-atom
cash flows. Other columns retain their own market IDs under the permutation.
Fees already earned remain separately owned and reconciled. In the reference
case both markets recover three atoms and spend one insurance atom each.
Four retained BTC fee atoms versus three ETH fee atoms leave the member-order
payouts of eight and seven intact.


A candidate charge must fit the debtor's attributable uninsured loss and the
winner's unpaid gain on opposing lots that can actually close. On a funded frozen book with more than two open positions, clearing computes
the most a winner can contribute from its frozen entry and the smaller of
its own and the insolvent debtor’s opposing lot counts. A solvent trader’s
open position cannot increase that bound. A matched quantity carrying less
than one whole atom of admissible gain contributes zero. Two winners
competing for the same last lot share a single lot budget. Compare each plan
against the complete frozen book with the original attribution of debtor cash.

A close can affect creditors in another market through the same cross debtor.
Protect each creditor's exact and rounded recovery there and bound the use of
that market's insurance. If ordinary rounding takes away a protected atom,
recompute with protected receipts as minimums. Reject a plan whose minimum
receipts cannot be funded. Verify joint reductions together before any owner
can withdraw. [Settlement equations and ranking](risk-and-resolution.md#settlement-across-a-frozen-set-of-markets)

The standalone five-root custody fixture admitted particular single-pair and
two-winner books. Its roster and algebraic shortcuts belong to that fixture.
[Single-pair derivation](https://github.com/arnabnandikgp/rivalt/blob/ef9ba31aac8fed71c917eafa50f3d29ae5762e77/docs/clearing/default-plan-verification.md#signed-three-market-default-with-one-eligible-pair) · [Two-winner derivation](https://github.com/arnabnandikgp/rivalt/blob/ef9ba31aac8fed71c917eafa50f3d29ae5762e77/docs/clearing/default-plan-verification.md#signed-settlement-with-a-second-btc-winner) · [Verifier implementations](../../crates/default-plan-selection/src/)
