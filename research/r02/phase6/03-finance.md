# Financial admission and atomic settlement

**Integration boundary.** Quotation hands finance an authenticated participant identity, signed position delta and exact gross in whole quote atoms. Finance returns a candidate refusal or checked projections. The winner passes the full `plan_route` before writes. Use the authenticated oracle for risk and the current keeper-derived common index for funding. Preserve all release margin, payout, liquidation, insurance and ADL policies. [Financial contract](../../../docs/design/01-architecture-and-math.md) · [Approved amendments](../../../docs/DECISIONS.md)

## Snapshot and units

For every participating account, materialize the complete set of occupied market rows, including flat unpaid claims, with their authenticated price, funding index, margin rates and current default policy. Load its signed lots, signed basis, trading/funding claims, funding checkpoint, funded whole cash and owned fractional units, cash and other risk reservations and effective exposure cap. Verify financial identity, sorting/uniqueness, generations, sequence, completeness and active restrictions before sharing calculations. A lane remains financially isolated. Never use the SDK cache to authorize funds.

Let `U=10¹²` internal units per whole quote atom in the fine-index profile. At one fixed market snapshot let `P` and `I` denote mark and common funding index in internal units per lot. `q` is signed lots, `B` signed basis, `J` funding checkpoint, and `uT,uF` realized signed trading and funding claims. For signed incoming lots `δ` and absolute gross `G` atoms the reusable identity is

~~~text
N  = uT + uF + qP − B + J − qI
N′ = N + δP − sign(δ)GU
~~~

The linear change holds after a *valid* fill. Exact signed basis, realized claims, settlement of the old funding checkpoint and the new checkpoint must still be computed with the release rounding and checked coefficient bounds. A reversal applies one aggregate trader notional to closing and reopening and rounds closed credit down. Each maker receives its own signed quantity and gross. Do not turn marked equity or positive unfunded profit into cash. [Position implementation](../../../crates/financial-core/src/lib.rs) · [Independent integer model](../phase3/oracle.py)

For aggregate gross `G=ΣGᵢ` charge the trader once, `f=ceil(G/5,000)` atoms. Buys cost `G+f` and sells receive `G−f`. Two legs of 2,500 atoms each earn one fee atom in total. Rounding each leg independently would charge two. A maker projection pays zero taker fee. In the following equations use `f=0` for that participant and express monetary quantities consistently in internal units except the rounded whole-atom IM requirement.

~~~text
E     = funded + ΣNⱼ
A     = funded − reserved_cash × U + Σmin(0,Nⱼ)
E′    = E + (N′−N) − fU
A′    = A + min(0,N′) − min(0,N) − fU
H′    = H + 10000(E′−E) − (|q+δ|−|q|) P maintenance_bps
IM′   = ceil((other_initial_numerator + |q+δ| P initial_bps)/(10000U))
~~~

`H` is exact normal maintenance surplus scaled by 10,000. Cross IM rounds once across all market rows. Admission includes applicable additional reservations and the separately rounded maker stress add-on. A below-IM pure reduction must meet all existing non-worsening tests, including conservative valuation where restricted. An active restriction excludes reversals and new risk as specified. Full fees require available whole funded cash. Exact funded fractions retain their lane ownership. Preserve the release error and restriction precedence and use the existing order-chunk settlement for resting orders. [Risk arithmetic](../../../crates/financial-core/src/risk.rs) · [Qualified cases and precise reductions](../phase3/README.md)

## Pruning, caching and final planning

For an order of `Q` lots, take `d=−1` for a maker selling to a buyer and `+1` for the opposite direction. If the verified effective maker cap is `b` after base reservations and protocol bounds, require `|q+dz|≤b`. Intersect positive lot sizes with `[max(1,−b−dq), min(Q,b−dq)]`. A restricted maker also needs `dq<0` and `z≤|q|`. For two makers intersect one interval with the complement of the other. An empty interval excludes that allocation. Availability and financial acceptance inside it can have holes. The R01 rounding fixture accepted only multiples of eight in the relevant range. Search by binary threshold on financial acceptance loses valid points. [Domain helpers](../phase3/src/domain.rs) · [Rust parity checks](../phase3/tests/parity.rs)

Prepare pretrade health, the unchanged-row IM numerator, target claim, and restricted positive claims once when evaluating many alternative fills. Within the same authenticated immutable transaction snapshot, reuse a maker result only for its participant, direction, exact size, gross and identical risk inputs. Reuse the trader result for the same total quantity, gross, fee, financial snapshot and order constraints. A changed reservation, generation, mark, funding index, restriction, consumed input or changed order invalidates affected entries. Memo exhaustion should recompute or fail the specified work bound deterministically. The final planner must agree on gross, fee, economics and permitted transition. Classify remaining errors using the release contracts. A malformed snapshot or arithmetic disagreement never becomes an ordinary “unavailable” hint.

| Execution shape | Integration recommendation | Reason |
|---|---|---|
| Explicit / single known allocation | Use the direct authoritative planner. Keep the current strict single-nominee path as the initial control. | On four matched one-nominee strict fills per bank, research cached strict took 196,537 median CU versus 169,028.5 release. These are whole-binary comparisons, including build differences. |
| Several allocations, repeated maker quantities or a complex cross portfolio | Qualify the cached classifier in shadow against the full planner, then enable by a deterministic predeclared dispatch rule once parity and full-fill costs justify it. | Five splits, eight portfolio rows and four quoted points per maker saved 182,635.5 median **paired** CU on R02.3 planning transactions. Authentication and state reads still cost 151,762.5 median CU on R02.5 two-maker binding fills. |
| Unsupported account shape, durable chunk, or bounds outside the qualified fast path | Use the original full checks where the signed domain and resource budget permit. | The net-claim identity alone cannot certify coefficient bounds, reservations or chunk fee/rate rules. Work exhaustion still refuses strict execution. |

[Cached evaluator](../phase3/src/lib.rs) · [Release planner](../../../crates/financial-core/src/routing.rs) · [Stage and full-fill measurements](../phase5/measurements.md)

## Conservation at commit

1. **Signed exposure** — Per market `Σq_active=0`. An immediate fill adds `δ` to the trader and maker deltas summing to `−δ`. Include maker and backstop positions and exclude economically closed generations.
2. **Funded custody** — Physical custody covers disjoint active cash, available pools, reserved receipts, fee allocations, other allocations and separately owned dust. Record any unallocated surplus independently. For an ordinary fill `Δvault=0`, `Δactive_cash=−f` and `Δearned_fees=+f`. Pool, insurance and residual ownership are unchanged by the fill. Preserve the protocol/insurance fee classification and carry. An inequality alone cannot detect an allocation silently disappearing.
3. **Signed claims** — Per market `T−S+X=0`. `T` includes active marked claims, flat balances, signed closure equity still in receipts and transferred unresolved claims exactly once. `S` is funded market settlement resources and `X` the journal of independently caused adjustments. At common mark and index the trade’s changes in `N` cancel across participants. For this operation `ΔT=ΔS=ΔX=0`. A residual discrepancy must fail verification.

Verify the complete poststate, consumption on winning lanes only, old/new memberships and tick aggregates, including coincident pages. A failed participant, winner-page validation or later instruction must leave no venue balance, depth, nonce, order, membership or committed event change. The independent ledger reconstructs conservation per transition, including independently derived journals for operations that need them. Production review must exercise these assertions on the final binary and feature profile. [Release reference ledger](../../../tests/reference/ledger.py) · [Signed and independent audits](../phase5/verification.md)
