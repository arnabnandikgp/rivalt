# R02.3 checkpoint · Financial admission across four maker interfaces

**The same financial check worked with a binding ladder, a binding spline, scalar read-only CPI and batched read-only CPI.** On 12,000 generated Rust proposals the lightweight check agreed with the release planner on every acceptance and exact refusal. An independent integer model also matched all 1,312 accepted participant transitions, including health and accounting coefficients. In the signed comparison the cached route retained the release planner for the winning allocation. The measured advantage grew with the number of trader portfolio rows in the fixture. [Verified results](results/checkpoint.json) · [Reproduction and pins](verification.md)

The control is Rivalt v0.3 at `1c42cc8b`. R02.3 builds on the approved R02.2 research commit `ee23603d`. Execution evidence comes from `a53762bd` in the separate R02 worktree. This is a financial research program with synthetic positions and real local maker publications. The venue still uses its qualified signed candidate set, limits, FOK semantics, explicit fallback, risk page checks and financial commit. The four interfaces remain research alternatives.

## Where the shared evaluator fits

1. The quotation layer authenticates the maker, lane, versions and request as appropriate for its interface. It returns an exact gross in whole quote atoms, or Unavailable, for a specific integer lot count. The financial layer receives that point. A quantity that has no quote says nothing about larger or smaller quantities.
2. For each participant, prepare a snapshot with the full release pre-health check. Keep the target position and snapshot, unrounded IM contribution from other rows, pre-trade target claim, normal health and total withheld positive claims in restricted markets. Flat rows with outstanding claims count. The caller owns authentication and completeness of external accounts. The signed benchmark supplies synthetic complete portfolios.
3. Each maker can be checked independently at its signed direction, exact size and gross. The trader needs the total gross across the route and the single fee on that total. The cache stores up to 32 exact accepted or rejected points **per participant in one immutable evaluation**. If full, subsequent misses recompute. The trader key includes gross and fee even when two sell routes have the same all-in proceeds. New snapshots, policies, portfolios, prices, limits or reservations require fresh evaluation. No state survives a transaction.
4. Apply the existing signed limits and error order. Ordinary economic refusals reject a candidate. Malformed identity and mismatched snapshots propagate. Check every possible winner using the release fill arithmetic, then materialize the selected winner with the existing full `plan_route`. A disagreement is a failed experiment. The pure evaluator has no authority to commit balances or change policy. [Evaluator](src/lib.rs) · [Signed benchmark](src/benchmark.rs) · [Venue planner](../../../crates/financial-core/src/routing.rs)

### Equations, rounding and reductions

Let U = 10¹² internal units per quote atom, P the authenticated mark in internal units per lot, I the common funding index, q the signed starting lots, B signed basis, J the position’s funding checkpoint, T and F its realized trading and funding claims. Write δ for signed incoming lots, G for unsigned gross atoms and f for funded fee atoms. For a single affected market,

```text
N  = qP − B + T + F + J − qI
N′ = N + δP − sign(δ)GU
E′ = E + (N′−N) − fU
A′ = A + min(N′,0) − min(N,0) − fU
H′ = H + 10,000(E′−E) − (|q+δ|−|q|)P·maintenance_bps
IM′ = ceil((other_initial_numerator + |q+δ|P·initial_bps) / (10,000U))
```

E is normal maintenance equity, A is eligible funded admission equity after reservations, H is exact maintenance surplus multiplied by 10,000, and IM′ is in whole funded atoms. Positive claims in one market cannot cover a negative claim in a different isolated calculation or supply funded IM in cross. Cross IM rounds once over all market rows. A maker’s separately funded fraction counts as its own equity. Fees must fit in whole unreserved cash. The release `fill_notional` still realizes funding, splits the trader’s aggregate reversal and checks intermediate and final coefficient bounds. A net-value identity alone cannot detect a coefficient at its limit. [Position arithmetic](../../../crates/financial-core/src/lib.rs) · [Portfolio arithmetic](../../../crates/financial-core/src/risk.rs)

A same-side strict reduction, including a flat close, has zero maker stress add-on. Otherwise use `ceil(|q+δ| P stress_bps / (10,000U))`. Full admission requires A′ to cover IM′, stress and additional risk reservations. A reduction below IM must preserve maintenance surplus and avoid worsening negative equity and negative eligible equity. Under a restriction, only reductions qualify. Below IM the conservative valuation also removes positive net claims in restricted markets and must satisfy its own non-worsening equity and surplus checks. For a durable chunk the research adapter calls the existing `Chunk::settlement` and full planner. For example, filling one lot of a two-lot order with 29 aggregate reserved atoms leaves 11 held for the remainder and 18 reserved in total. [Directed regressions](tests/parity.rs)

### Exactly what can be pruned

Let d be −1 for a trader buy or +1 for a sell. The release passes the maker’s effective cap (lane limit minus reserved base). Bound it by the protocol maximum to get b. For requested Q, a positive maker size z must satisfy

```text
max(1, −b−dq) ≤ z ≤ min(Q, b−dq)
```

A restricted maker additionally requires dq < 0 and z ≤ |q|. The minimum can exceed one if existing inventory is outside the cap. For a two-maker split, intersect the first interval with Q minus the second. Check singles separately. This cuts only lots that violate a necessary exposure condition. It makes no inference about price, margin or quote availability. Missing or inconsistent prestate disables domain pruning. The fixed synthetic probe explicitly refuses an unsupported snapshot. Durable reservations use the full planner. [Intervals and enumeration](src/domain.rs) · [Release maker cap construction](../../../programs/clearing/src/execution/nominees.rs)

For example, a maker long 2 at 100 with 9 funded atoms faces exact gross asks of 90, 200 and 330 for 1, 2 and 3 lots respectively. At a 100 mark, 10% IM, 5% MM and 2% stress, **only size 2 passes**. Selling 1 realizes a loss and fails the reduction test. Selling 2 closes flat. Selling 3 reopens short and its unpaid profit cannot supply funded IM. A separate signed contextual producer declined size 3 and supplied size 4. Neither financial feasibility nor quote availability is a safe prefix for binary search.

A second Rust replay used two flat makers at a 6.25-atom mark, charging 7 atoms per lot. Each had 100,000 funded atoms and a 99,999.9-atom realized debt. At size z the lane has 0.1 + 0.75z eligible atoms against separately rounded requirements ceil(5z/8) + ceil(z/8). Only multiples of eight pass. Both cap intervals extend to 60,000. Of 40,003 in-domain splits across two orders, none satisfied 99,999 lots and 2,501 satisfied 100,000. The 60,000/40,000 tie winner costs 700,000 gross. The cached check matched the full planner on every split. This synthetic financial state has no signed lifecycle reachability qualification. [Rust replay](tests/parity.rs) · [Original rounding fixture results](../results/r01.json)

## Parity and search results

| Evidence | Result |
|---|---|
| Seeded ordinary and explicit Rust route proposals | 530 accepted, 9,471 `Minimum`, 1,968 `Bounds`, 31 `Debt`. Exact agreement among cached Rust, release Rust and the independent Python integer model on all 12,000. |
| Accepted coverage | 341 cross routes, 193 routes with a restriction, 196 with at least one reversal. These sets overlap. Checked all 1,312 participant post-states and before/after health values. Portfolio widths 1, 4, 8 and 16 occurred 3,003, 2,954, 3,047 and 2,996 times respectively. |
| Directed Rust cases | Per-market clipping of flat claims, one-tick IM ceil, funded fractions, two-valuation reductions, aggregate-fee thresholds, stale generations, identity/error precedence, malformed portfolios, coefficient envelope and a 200-million-lot financial reversal. The quote interface can have a tighter point limit. |
| L17 host replay | Across 768 two- or three-maker orders, exactly 672 were feasible and 96 infeasible. Exhaustive search inside the proved caps matched the independent optimum and tie-break on all 768. The originally budgeted release selector filled 440/672 feasible orders. |
| L17 work | Of 11,904 single or paired allocations, 4,128 survived the hard caps. The full planner shadowed all 11,904, including those outside. Inside, there were 5,952 maker checks plus 1,296 memo hits and 4,052 trader checks plus 76 hits. |

L17 includes both sides, 48 books at each width, and order sizes 1, 4, 9 and 16. It has flat, overfunded accounts with a real exposure constraint. The 232 additional fills establish completeness on **this exact small workload with exhaustive in-domain enumeration**. They do not establish that the release work budget can search every arbitrary maker curve, or that the client selected the best makers in the venue. The independent replay compares net economics, leg count, selected IDs and deterministic split ties. [Archived release traces](../raw/release-l17.jsonl.gz) · [Rust replay](src/bin/l17.rs) · [Independent oracle](oracle.py)

For each accepted transition, the Rust checker and independent financial survey verify that signed lot deltas sum to zero, cash deltas plus the single earned fee sum to zero, and the common-mark/index claim deltas sum to zero. The unchanged funded fractions cancel individually. No settlement pool, insurance or adjustment-journal transfer occurs in this experiment. System-level custody, claims journals and failure rollback remain covered by the release financial controls. [Verification details](verification.md)

## What the signed runs cost

Two registered makers each returned four exact quantities. Five possible allocations filled a four-lot FOK order. The common fixture started the trader short 4, each maker long 2, with per-maker caps 4 and 5. The trader had 20,000 + seed funded atoms, 123 reserved and 3 additional risk-reservation atoms. Makers had 2,000 funded atoms plus a one-third-atom funded fraction truncated to internal precision, and 19 atoms reserved. The timed trader had eight populated portfolio rows. The 30 replications alternated buy and sell, with one separate warmup and a deterministic shuffled order within each replication. The signed harness also checked 8 mixed/contextual routes per runtime against their own observed quote matrices.

| Interface | Quote only, median CU | Quote → cached checks → full winner, median CU | Quote → full planner per allocation, median CU | Cached route p95 CU | Maker CPIs per transaction |
|---|---:|---:|---:|---:|---:|
| Binding ladder | 6,513 | 245,456 | 428,157.5 | 272,728 | 0 |
| Binding spline | 6,419 | 245,362 | 428,063.5 | 272,642 | 0 |
| Scalar CPI control | 95,438 | 334,381 | 517,082.5 | 361,272 | 8 |
| Batched CPI | 78,539 | 317,482 | 500,183.5 | 344,385 | 2 |

These are native Agave transaction CU. LiteSVM and Surfpool produced the same CU distributions. **Median paired savings were 182,635.5 CU** for each interface, with a range of 172,641–192,762 CU. Subtracting the two column medians instead gives 182,701.5 CU. Quotes were acquired for all eight points before admission in this runtime comparison, including points that an exposure cap later ruled out. The host replay measured what could be eliminated before pricing.

On a buy, all five splits survived the cap. Three distinct trader checks and two trader cache hits covered them, while the makers needed eight checks with zero hits. On a sell, three splits were outside the caps. The remaining two used two trader and four maker checks with zero hits. Consequently the measured savings combine portfolio reuse, cheaper checks, cap pruning and fewer full plans. L17 provides the separate evidence for reusing a maker point across alternative pairings.

The separately signed prequoted classification cost **148,831.5 median CU** for snapshot preparation, exposed-domain checks and financial classification. Prequoted ranking plus one materialized winner and the three conservation checks cost **239,315 CU** in the paired meter suite. These are whole-transaction measurements with shared fixed overhead. The primary suite’s prequoted route measured 239,320 CU with a different family discriminator. Diagnostic prequoted runs with 1, 4 and 16 rows measured 128,922, 218,258 and 301,728 CU. Each of those three is a single observation, and the four-row case uses the opposite side from the other two. [Per-runtime distributions and raw archive digests](results/checkpoint.json)

Each primary RPC suite finalized 470 originals (450 successful observations and 20 setup transactions, including 3 expected authority refusals). Each separate meter suite finalized 62 more. LiteSVM executed the same counts in-process. The only writable key on every measured action was the fee payer. Binding actions were 601 wire bytes with 6 read-only keys, live CPI actions 735 bytes with 10, and prequoted actions 468 bytes with 2. Each RPC charged 10,000 lamports per observation. Loaded bytes are available from LiteSVM only. The runtime comparison ends at a planned winner. Actual custody writes, page preparation, tick membership, scheduler contention and committed fill throughput were outside this measurement. [Raw public records](raw/) · [Earlier signed release fill baseline](../decision.md)

## Decision checkpoint

- **Carry all four interfaces to the next comparison.** Admission consumed identical economic inputs from all four. Binding surfaces were cheaper on the matched book. Batched CPI supported a quantity gap and used six fewer inner calls than scalar. Selection quality, available size and producer availability still affect the complete path.
- **Record binding sparse quote menus as a separate hypothesis.** An owner-authorized publication could specify exact quantities and gross values with explicit gaps, expiry and structural epochs. Measure expressiveness, omitted feasible sizes, cost to reprice and stale execution independently. This concerns what one maker offers. A trader-signed allocation menu concerns which allocations clearing may execute. Neither was introduced here.
- **Two existing blockers remain open.** The native measurements used default-feature banks with genesis-preloaded research ELFs. Default-bank fresh loader deployment remains unqualified. A live producer can return Unavailable as data, but an arbitrary CPI failure can still abort a transaction that invoked it, including a mixed route containing a healthy binding maker. Financial caching provides no failure isolation. [Loader evidence](../results/upgrade.json) · [R02.2 failure cases](../phase2/README.md)
- R02.4 would compare route policies and shortlist quality under an equal snapshot. It requires a separate decision. No production maker interface or change to signed routing was selected here.
