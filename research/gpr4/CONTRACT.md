# Recovery contract and implementation boundary

The [original release](../../docs/design/01-architecture-and-math.md) and the [GPR3 traded-book experiment](../gpr3/CONTRACT.md) are the controls. The experiments below use the prior research policy of proportional impairment of eligible unpaid gains after real loss collection and partial insurance. There is no production authorization for this haircut. Neither image changes how a mark, default, liquidation, backstop, insurance cap or ADL sacrifice is authorized.

## Source of funds and order of operations

1. Authenticate the current risk inputs, domain, market, policy, evidence epoch, distressed position, position generation, record guard and receiver. The observation and the execution snapshot are distinct. A price move alone does not make the old evidence an executable valuation.
2. Recompute current negative equity. Validate funded receiver capacity and all required old and destination pages. A source with outstanding orders or reservations cannot use this path. A missing receiver leaves the original position open.
3. Check the four canonical fee counters and posted fee lane. Require a real sweep when a whole insurance atom is due. Use the lesser of the **funded balance** and unused **gross funding-epoch allowance**. A later fee transfer can increase the former without increasing the latter. Prior claim, insurance refund, collective receipt and principal reserves have no spending role. The pilot declines a nonempty ordinary pool or dust balance, pending cross hold, unsupported insurance remainder or flagged history.
4. Require a complete census. The explicit review image excludes any potential exact full ADL opposite whose current gain covers the deficit. The grouped image proves that every opposite is a single lot against a larger borrower. A profitable old trade alone cannot make an ADL pair. Use ordinary insurance if it covers the entire deficit. These are conservative applicability checks. A production choice of remedies must still enforce the entire release waterfall and its policy authorizations.
5. Transfer the actual signed exposure at the current mark using the release takeover planner. Collect the borrower's cash and any independently verified collectible losses. Transfer only the actual insurance draw. Reserve the exact recovery budget. Close the loss and impair the corresponding unpaid gains once. Advance the risk policy, update memberships, commit the closure and release the affected hold in the same transaction. A failed later instruction undoes the entire transition.

### Identities in the tested subset

Let G be total positive eligible face, C current collected cash, D uncovered debt before insurance, I actual insurance, R exclusive reserve and L final impairment. All amounts use exact internal units. Both images require exact whole-atom distributions. One atom equals 10¹² internal units under this build.

```
G = C + D             0 ≤ I < D
R = C + I             L = D − I = G − R
A_i = g_i R / G       Σ A_i = R
```

This special identity depends on the tested closed book. Derive G independently from the participating claims and require equality. An unrelated ledger surplus cannot be substituted for C. In a general book include only explicitly free and attributable resources.

- Exposure. The old borrower leaves and the funded receiver enters with the same signed quantity. A continuing member retains q. The opposite is unchanged.
- Custody. The sum of active cash and all other allocations falls by C in the active category and rises by C + I in settlement. The clearing vault rises by I and insurance falls by I. The fee sweep is a separate physical movement. No projected fee pays a creditor.
- Claims. For the combined event, ΔT = C + D − L, ΔS = C + I and ΔX = I − D + L. The independent postings are the draw, debt retirement and face impairment. Each payment reduces T and S equally. A prior frozen receipt has its own journal. The independent [replay](replay.py) and [joint model](markets.py) check the identities. The overlay does not publish a production recovery journal.

## One receipt per default, with disjoint spending

[assemble.py](assemble.py) builds on the pinned GPR3 generator. Test accounts live only on fresh local banks. The research image appends six i128 fields to the existing default evidence PDA keyed by domain, market and epoch. They hold execution price, index, initial G, initial R, outstanding face and remaining reserve. Only the last two decrease. The original observed price, funding and debt stay intact.

The GPR3 fee-stripe census still tracks flat credits and the signed count of rows that cannot be skipped. The effective uncaptured face is the sum of the four signed flat deltas minus prior ordinary payments and gross flat face already captured at earlier cuts. A paid old award never decrements this sum twice. The pilot retains the old experimental shard suffix for build compatibility. The earlier single-seal budget fields are unused. Fold out these fields in any new schema.

Each isolated source adds an epoch, protected original face and locked amount after the GPR3 tag. A flat trading credit is tagged for the next open event, or the current unresolved event if it arises during a hold. A prior unconverted flat credit cannot be traded through. Resolve by canonical source and original receipt. Compute at the original ratio, consume the source once, debit that receipt and stage only that exact amount for the existing authorized claim-payment planner in the same instruction. A mismatch, partial or excess request or unfunded payment fails. The release owner, delegated-payment flag and expiry, top-level signature and reserve gates remain.

The [approved GPR4 exception](../../docs/DECISIONS.md#23-december-2026--experimental-treatment-of-sealed-awards-during-a-later-hold) allows a strictly older, sealed, debt-free flat isolated award through a newer pending hold. Ordinary payouts are still blocked. The test includes rollback after a successful first instruction, a wrong generation and a replay. This approval does not authorize impairment generally.

**Bound.** Several market receipts can coexist. Each position in this image carries only one unspent historical slice. An overlapping market event can proceed around cold flat credits. A continuing live position with an earlier unpaid slice cannot enter another review. This is a deliberate refusal, not a general solution for arbitrary owner histories.

## Live rows at an authenticated cutoff

[cutoff.rs](cutoff.rs) verifies every additional non-skippable source through its canonical execution record, position and current physical membership. The account loader rejects aliases. Distinct witnesses, the exact count and zero net lots are all required. Only the tested isolated sources are supported. A cross leg, unsettled funding, changed funding checkpoint, existing orders or an unsupported realized category requires another path.

For a continuing q with clean trading and funding, use U = qP − B. Collect a negative U in full from that account, or give a positive U its nonspendable historical award. Set B′ = qP. The signed checkpoint already equals qF. With the adjusted trading amount included in risk, W′ = W + (U − A) for a winner. Loss collection leaves W invariant. Recheck exact maintenance after the adjustment, plan both old and new locations and update the record sequence. A new exposure must still pass full current admission.

An open award appears once in trading for adjusted economic health and its separate tag prevents ordinary payout. A same-side addition changes no historical units. A same-side reduction multiplies the outstanding locked slice by |q′|/|q|. Flat or reversal unlocks the remainder. The signed subset rejects nonintegral updates and a fill that would mix additional realized PnL into the protected amount. Payment is qualified only after full closure. This leaves the more general partial credit, loss and reversal treatment from the earlier mixed-inventory investigation open.

## Whole active cell

[band.py](band.py) and [band.rs](band.rs) build a separate image. It asks a narrower question. Can a moving price be evaluated without enumerating all the open winners, while retaining actual exposure and correct indexed health?

For each fill record the change in clean short count and sum of positive entry prices on an existing fee stripe. Qualifying positions have q = −1, zero trading, funding and checkpoint, and whole-atom entry. Store the minimum, maximum and greatest common divisor of observed eligible entries. Departures remove the exact count and price, while the extremal and divisibility certificates can only get more conservative. No new shared fill account. The suffix beyond the pilot is 72 bytes per fee counter and eight bytes on the default evidence.

The first isolated event must have one distressed long of N > 1 lots and exactly N clean offsets. The active row count must be N + 1. The authenticated short cell at shard 0, page 0, offset 0 must have N members, Q = −N and W + cash = −Σ entry. No other flat credits, cross exposures, retired-history adjustments or unsupported writers may contribute. The census and cell equality together prove membership. An order that takes a source out of the indexed set cannot be silently omitted.

At zero funding and P below every eligible entry, G = Σ entry − NP. Require an exact distribution by checking the common entry divisor and P against the reduced ratio denominator in whole-atom units. The formula for each continuing short is

```
g_i = entry_i − P            A_i = g_i R / G
K_i = entry_i + c_i          K′_i = P + c_i + A_i
W′  = W + (G − R)            Q′ = Q
```

Require the minimum award alone to exceed maintenance and the maximum observed entry plus **all** the cell cash to fit inside the first interval. That loose upper bound proves every new K remains in the cell. Updating W and advancing the membership generation leaves member count, Q, occupied bitmap and cash unchanged. The borrower transfer is a separate financial change inside that same commit. There is **no** liquidation of these shorts.

An untouched member's old record cannot pass ordinary membership checks. The local permissionless projection authenticates the old generation, the receipt, the canonical source and the new membership. It writes B′, the award, lock and new record generation. It never changes cell totals a second time. The experiment uses the collect dispatch only inside this dedicated lab image. Repeating it fails. An unrelated trade can join the new cell before any projection. The owner closes via an ordinary signed fill and only then claims.

The two entry prices and one wide cell are fixture choices. This proof cannot handle arbitrary mixed losers, several old generations, a nonzero funding checkpoint, a location crossing or a partially covered cell. [markets.py](markets.py) tests a tighter sufficient bound over varied intervals using exact fractions. It counts conservative refusals separately. Holding obsolete unqualified rows in a certificate is allowed only when that makes acceptance stricter.

## Production handoff

1. Specify a new versioned recovery event with an explicit policy decision for trigger, financial priority, authorized impairment, exact owner aggregation, timing and default scope. Keep existing ADL and ordinary funded remedies. Require active exposure disposition independently of any financial seal.
2. Use dedicated immutable terms, consumption state and per-source rights across generations. Have one effective financial reader for every writer and projection. Include positions, makers, backstops, liquidation receipts, risk ticks, packed order access, cross legs, withdrawals and vaults. Never allow raw historical face to serve as effective margin or available liquidity.
3. Prove the census for all writers, including old cohort retirement and projected account re-entry, using authenticated market and source revisions. Treat every unproved cell as exact work. Define how to complete an oversized residual set under ongoing changes. An incomplete certificate keeps the affected hold. No timeout may authorize spending.
4. Implement actual collateral attribution and funding collection before impairment. Require all shared-market inputs, verified market-ID priority, active reservation checks and funded replacement capacity. Multi-case resolution needs capacity and exactly-once per-obligation accounting for the entire case set. A profitable account cannot be picked to subsidize another outside authorized ADL.
5. Build public instructions and events with new versioning, dedicated permissionless projection, journaled debits and checked payouts, client codecs, keeper retries, finalized indexer and vault valuation adapters. Fresh deployment or an explicitly verified migration is required. Do not reuse these lab discriminators or rebase existing funded accounts.
6. Require differential and signed replay across the full lifecycle, including prolonged cutoff movement, funding finalization, concurrent liquidations, failures after each CPI, partial payments and multiple old claims per capital scope. Measure deferred work and shared locks as well as constant-size commits. Keep unqualified combinations disabled.
