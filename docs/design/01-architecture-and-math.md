# 01 — Architecture and mathematical specification

[Index](README.md) · Next: [Accounts](02-accounts-and-custody.md)

## 1. Purpose, scope and terminology

Rivalt is a new perp venue, not a router across existing exchanges. Makers supply executable quotes from their own pricing logic and committed collateral. The common clearinghouse creates equal/opposite signed positions, controls collateral and settles obligations. A quote is not capital; a maker program cannot mint margin or bypass clearing checks. The SDK shortlists eligible maker candidates; the trader signs the candidate universe and economic constraints. Clearing selects the final one- or two-maker allocation at execution using current executable quotes and financial admission, then commits atomically (FOK). Initial target: three candidates, at most two fills; explicit-leg path retained as fallback/comparator. No internal CLOB is required for market fills; any durable limit/stop orders are execution intents with reservations and keeper execution.

The core invention under investigation is **lazy tick-based clearing**: a funding-adjusted position risk key remains stationary as price/funding changes. A sparse ordered index allows entire groups of isolated positions to be found and sometimes closed via one generation transition. Cross portfolios instead use virtual risk certificates to discover candidates, then exact portfolio validation. Neither is a claim of novelty or proven production throughput.

| Term | Meaning |
|---|---|
| Index / oracle price P | Authenticated external fair reference; V1 also uses it as risk mark. |
| Execution price p | Actual fill price; used for entry cost and realized PnL. Not the risk mark. |
| Impact bid/ask | Average executable sell/buy route price for standardized notional. |
| Funding index F | Signed cumulative USDC per base unit; positive increments charge longs. |
| Funded cash c | Actual allocated collateral in clearing custody; not equity. |
| Realized unsettled PnL u | Signed market-specific sum u_T + u_F: closed-quantity trading PnL (and realized open losses) plus realized funding. Only eligible positive realized amounts can be funded. |
| Equity E | Economic value of cash plus realized/unrealized PnL and funding. |
| Margin surplus H | Equity less maintenance requirement. |
| Risk key K | Position-specific normalized zero-equity coordinate after removing common funding. |
| Risk coordinate X | Market-level normalized maintenance threshold. |
| Risk tick | Fixed interval of K values, not execution-price tick. |
| Page / shard / cohort | Contiguous tick slots / independent lock partition / bounded aggregate exposure group. |
| Generation / receipt | Unique lifetime of a cohort and immutable historical closure snapshot. |
| Virtual allocation | Signed synthetic per-leg cash attribution; not a spendable balance. |
| Backstop | Funded participant authorized to take over distressed exposure. |
| ADL | Forced paired reduction of bankrupt exposure and eligible opposing exposure, with explicit loss allocation. |

```mermaid
flowchart TD
 U[Trader or maker] --> R[SDK shortlist and signed candidate intent]
 R --> A[Atomic execution entry]
 A --> C[Clearing: bounded JIT select and admit]
 C --> M[Approved maker pricing programs]
 M --> C
 O[Authenticated oracle] --> S[Market risk snapshot]
 K[Authorized funding sampler] --> S
 S --> I[Isolated risk ticks]
 S --> X[Cross portfolio exact health]
 C --> I
 C --> X
 I --> L[Funded backstop / generation receipt]
 X --> L
 L --> D[Insurance / emergency ADL]
 C --> P[Cash and market PnL ledgers]
 L --> P
 D --> P
 P --> V[Shared USDC custody domain]
```

## 2. Numerical model and financial state

All equations below use exact real/rational arithmetic to explain economics. Implementation uses base lots, quote atoms (USDC 6 decimals), configured price/funding scales, wide checked intermediates and explicit conservative rounding. Never use floats on-chain. Maintain signed quote quantities in i128 or proven wider checked representation; choose max price, lot, funding and exposure bounds before fixing widths. Reject overflow and noncanonical input. Positive credits round down, debits/margin round up; route fractional residual to explicit dust/rounding account, not arbitrary recipients. For liquidation, tick classification and compressed cohort health, compare exact maintenance at full precision, including equality. Round the aggregate required funded collateral up to whole collateral atoms for admission and withdrawals. For example, 1 atom of equity and 0.5 atom of exact maintenance gives positive maintenance surplus. Exact rational comparisons should use cross products with sign handling. Zero base is flat: no K or tick membership. Negative K and F are valid.

For active isolated position i, q is signed base, e its settlement entry basis, B=q*e signed cost notional, J=q*F_i checkpoint product, c>=0 cash, u=u_T+u_F signed unsettled realized PnL, with separate trading and funding subledgers. Use B/J storage or an equivalent exact representation, not rounded average entry as authority. With Y=P-F:

```
U = q*P - B                  # unrealized trading PnL
G = -q*F + J                 # pending funding
E = c + u + U + G
C = c + u                    # effective signed equity intercept cash term, NOT withdrawable cash
W = B - C - J
E = q*Y - W
MM = m*abs(q)*P
H = E - MM
```

Normal maintenance V1 counts economic PnL at face value (including u), with no tiered MMR or unrealized-profit discount. Restricted markets use the exceptional valuation in §8.1. Admission/withdrawal is deliberately more conservative: for a portfolio compute `eligible = cash - reserved_cash + sum(min(0, u_j+U_j+G_j))`, not counting positive unsettled net leg PnL; for isolated use same per position. This is a proposed stricter policy (limits capital efficiency) to avoid leveraging unpaid claims; verify it is conservative relative to economic equity and no fee/reservation is double counted. Maintain a separate cash lock for orders. For open exposure require eligible >= initial margin plus any non-cash risk reservations not already subtracted. For a purely reducing trade, allow below IM if it improves or does not worsen exact maintenance surplus and does not create new unbacked debt or reverse/increase absolute exposure; bankruptcy actions use their own path. User withdrawal requires sufficient funded free cash and post-withdrawal admission health for every remaining obligation; even a flat account cannot ignore negative u. For ordinary withdrawal, first settle realized debt and due funding obligations in deterministic market-ID order. Preserve the basis of an open unrealized trading loss and include the loss fully in post-withdrawal admission. With 30 cash, a long entered at 100 and a mark of 95, 10% IM permits withdrawal of 15. A rebound to 100 then permits 5 more. On 2026-12-02 the owner extended final fractional debt rounding to ordinary withdrawals on accounts with open positions. For each market, after realized-category netting, debit the ceiling of the realized amount owed from free funded cash. Credit the exact debt to that market’s settlement allocation and the excess to its separate dust reserve. One long with 20 funded atoms, 10 atoms of IM, no open trading PnL and 0.4 atom of due funding can withdraw 9. After withdrawal it has 10 funded atoms, the pool has 0.4 and dust has 0.6. Permissionless loss collection is a separate transition. All exact risk tests use current authenticated snapshots.

For cross portfolios, c is a single shared funded balance and each leg carries u_j, B_j, J_j. No duplicate cash per leg. Flat legs with unsettled u stay in portfolio/claim storage until resolved. Negative flat claims enter health even without active exposure; for virtual certificates incorporate them into effective C. No token borrowing, no negative funded cash.

### 2.1 Position transitions

Realize pending funding logically before changing q: u_F' = u_F + G, J'=q*F; no cash is created. A subsequent cash settlement of eligible signed balances is a separate action. For a same-direction increase by dq at price p, B'=B+dq*p, q'=q+dq, J'=q'*F. For a reduction of signed slice r with same sign as old q, |r|<=|q|, allocate signed cost `B_slice = B*r/q` (round deterministically, preserve total); u_T'=u_T+r*p-B_slice; B'=B-B_slice; q'=q-r; J'=q'*F. Reversal = full close then open remaining opposite quantity at p. For one atomic route the trader uses its exact quantity-weighted execution price across all selected makers. Each maker accounts at its own exact leg price. Compute the trader’s closed entitlement once and round it down in accounting subatoms. Preserve the exact aggregate signed notional by assigning the remaining cost to the reopened position. A short of 1 at $100 buying 1 at $90 and 1 at $110 realizes zero before fees and opens long 1 at $100 in either maker order. Owner decision 2026-12-02. At flat q set B=J=0. Fee is a funded debit or reserved debt under explicit policy; prototype rejects ordinary fills without cash to pay fee. Two legs always use equal/opposite deltas and identical fill price. Funding settled before mutation. Preserve original average entry/lifetime PnL separately for UI; not financial authority.

At any common valuation P, a fill changes the sum of the two accounts' economic equity by zero before fees; the sum of signed base is zero across traders, makers and backstops. Cash settlement changes neither exposure nor economic equity. Realization alone does not create cash.

### 2.2 Worked example — counterparty replacement

A and B deposit 1,000 each; A +0.1 BTC, B -0.1, entry 100,000. At 105,000, A E=1,500 and B E=500. C opens +0.1 at 105,000, deposits 1,050 for 10x IM. A closes against C: u_A=500, B remains short with U=-500. Collect B's loss against funded cash, rebase its unsettled accounting, pool +500; credit A from pool; A withdraws 1,500. Vault now 1,550; B cash 500, C cash 1,050. At 99,000 B gains 600 since settlement, C loses 600. Collect C's open loss: C cash 450, pool 600, B cash 500 with +600 unrealized PnL and E=1,100. B cannot fund this trading gain until closing. If B buys 0.1 from C at 99,000, both close, B realizes +600, and the pool funds B to cash 1,100; C stays at 450. Custody stays 1,550 until withdrawals. Lifetime profits A +500, B +100, C -600. No positive open trading PnL payout.

## 3. Risk key derivation (isolated)

For q!=0 and 0<=m<1:

```
K = e - (c+u)/q - F_i = W/q
X_L = (1-m)*P-F
X_S = (1+m)*P-F
H = q*(X_side-K)
```

For q>0 division preserves inequality: liquidatable iff X_L<=K. For q<0 it reverses: liquidatable iff X_S>=K. At equality V1 treats position as eligible. Bankruptcy coordinate Y=P-F: E=q*(Y-K); long bankrupt when Y<K; short when Y>K. Exactly zero equity is not negative debt. Liquidation prices:

```
P_liq_long = (K+F)/(1-m)
P_liq_short = (K+F)/(1+m)
P_bankruptcy = K+F
```

No price/funding update writes positions. K changes for cash deposit/withdrawal, realized fees, trade size/cost changes; uniform MMR change affects X only. A cash settlement of an eligible realized category changes c and u oppositely, preserving C and W. Realizing funding changes u and J oppositely in W, also preserving K. Rounding may break exact invariance unless dust accounted; reindex if canonical interval changes. If q<0, rational key comparisons require sign-normalized denominator. Do not store an early-rounded K as exact authority.

Example q=+0.1, c=1000, e=100000, F_i=0, u=0, m=5%: K=90000, liquidation P=94736.8421. Short K=110000, P_liq=104761.9048. Funding F=500 moves long liquidation P to 95263.1579 with K unchanged. At 88,000 with F=0, long E=-200. The oracle can jump from healthy 95k straight to 88k; no data structure eliminates bad debt.

## 4. Sparse risk ticks and aggregates

For market-configured linear width d>0, tick t=floor(K/d), page p=floor(t/64), slot t mod 64 (Euclidean, including negatives). Interval [a,b)=[td,(t+1)d). Use exact floor of rational K. Pages allocated only on demand; price can double without reallocating existing keys. Encode signed page IDs in an order-preserving biased integer representation for radix directories. Each market/side/shard has independent page address space; bitmap level locates allocated pages (a conservative superset of populated pages) and per-page word locates populated tick slots. No account for every price. A deterministic stable shard from position PDA spreads hot ticks over independent locks; add bounded cohort capacity within a tick for manageable takeover. Shard count changes require explicit versioned migration; do not change modulus in place.

| State for [a,b) | Long | Short |
|---|---|---|
| Safe for all members | X_L>=b | X_S<a |
| All eligible (sufficient conservative test) | X_L<=a | X_S>=b |
| Boundary / exact check | otherwise | otherwise |

Short full breach can be tightened using exact max key or integer upper endpoint; b rule is conservative. For short X_S=a, some or all may qualify; exact check. Only full eligibility authorizes collective liquidation. Current breach is derived, not a persistent flag: a price rebound can restore health before a takeover commits.

```mermaid
flowchart LR
 O[Oracle and funding] --> X[Compute XL and XS]
 X --> D[Shard radix bitmap]
 D --> P[Allocated tick page]
 P --> T[Risk tick / bounded cohort]
 T --> F{Entire interval breached?}
 F -->|Yes| A[Aggregate takeover checks]
 F -->|Boundary| B[Exact individual health]
 F -->|No| C[Skip]
```

Maintain per cohort Q=sum q, Ccash=sum c, Ureal=sum u, Bsum=sum B, Jsum=sum J; Wsum=Bsum-Ccash-Ureal-Jsum. For risk-only use compressed Q,W:

```
E_tick = Ccash+Ureal+Q*P-Bsum-Q*F+Jsum
       = Q*(P-F)-Wsum
H_tick = E_tick - m*abs(Q)*P
```

All cohort members same side, so sum abs(q)=abs(Q). Q,W sufficient for aggregate equity, NOT sufficient for withdrawal funding or collecting losses; Ccash and funded ledgers are still required. If compressed-only index is used, ordinary equity-preserving settlement need not write its risk aggregates, but cash aggregate used for takeover must remain exact in same transaction. Prototype keep Q,W,Ccash (and optional B/J/u for differential verification). A tick may contain thousands of positions; on-chain members list unnecessary for full takeover; off-chain reverse mapping used for individual paths.

### 4.1 Bankruptcy and residual-claim bounds

At a common closure price p and funding F*, Y*=p-F*. E_i*=q_i(Y*-K_i). Define R=sum max(E_i*,0), D=sum max(-E_i*,0), E_tick=R-D. With A=abs(Q):

| Bound | Long | Short |
|---|---|---|
| D_max | A*max(0,b-Y*) | A*max(0,Y*-a) |
| R_max | A*max(0,Y*-a) | A*max(0,b-Y*) |

If all equity nonnegative, D=0,R=E_tick; if all nonpositive, D=-E_tick,R=0. Mixed interval: reserve D_max and a tightened R upper bound min(R_max,E_tick+D_max) with conservative rounding. Add rounding error budget. Bounds are economic not cash. Example two same-side members with E=+100,-100: aggregate zero but R=D=100. Never use max(E_tick,0) as entitlement.

## 5. Custody, payout and three conservation laws (ADR-013/014)

Shared USDC clearing domain, logical market settlement ledgers. Separate funded insurance and backstop capital; do not count either twice. Physical vault SPL amounts back mutually exclusive funded allocations. Funded cash is not economic equity. Positive unsettled claims are not cash; negative unsettled obligations are receivables, not spendable backing.

### 5.1 Eligibility and loss collection

For each market leg, maintain signed realized trading `u_T` and signed realized funding `u_F`; `u=u_T+u_F`. Pending trading `U=qP-B`, pending funding `G=-qF+J`. Positive trading PnL becomes eligible only by closing/reducing quantity (including forced closure) using exact signed cost slices. No owner/keeper/admin instruction may mark positive open U into a payable trading claim. Permissionless loss-only rebase: when U<0, `u_T += U; B=qP`; q unchanged. When U>=0, do not change B or u_T. Funding checkpoint separately: `u_F += G; J=qF` regardless of G sign. A loss-only rebase may realize the whole open loss even if cash collection is partial; remaining negative realized balance stays owed. Both transformations preserve E and W exactly before rounding. Once the entire account is flat, collect a final subatom-denominated debt below one collateral atom by debiting one available funded atom. Credit exactly the remaining debt to that market’s settlement allocation and the excess to its separately accounted funded dust reserve. This explicit rounding cost reduces debtor equity by the excess. A 0.4-atom debt consumes one atom, credits 0.4 to S and 0.6 to dust. Delta T equals delta S and delta X is zero. Dust is excluded from available settlement. Retain debt when funded cash is unavailable. No funding-category relabeling of trading gains.

Collect negative realized balances from actual free funded cash into the correct market pool, using explicit category attribution. Same-market realized credit/debt offset is allowed as a noncash extinguishment of equal opposite signed balances (deterministic trading then funding debt order, no cross-market implicit netting); no positive open U is eligible to offset a debt into withdrawable cash. Before funding a profit, realize current funding, realize/recognize negative open trading losses, offset same-market realized debts, enforce remaining negative obligations and default gate. For cross, verify all occupied legs including flat claims and use actual shared cash once; settle competing negative obligations in deterministic market ID order. If unpaid negatives remain, no payout to wallet; V1 conservatively defers positive claim funding until negative obligations are resolved (may atomically collect/fund in a bounded transaction; no circular funding assumption). This may delay settlement for hedged portfolios with insufficient free cash even when economically healthy; allow safe close/reduce, deposits, and same-market realized netting. Cross-market funded net settlement may later be implemented with explicit market-attributed pool debits/credits, not an implicit cross-market cancellation. Reservations must be safe or cancelled first. If offsetting realized categories or rebase changes the signed total only by rounding, account for dust explicitly.

For a cross account, debit whole unreserved atoms against the sum of eligible debts. Credit each market its exact paid debt in ascending market-ID order, trading debt before funding debt within that market. Ordinary collection with open positions rounds aggregate debt down. Flat collection and withdrawal round aggregate debt up. Withdrawal recognizes due funding and realized debt and charges open trading losses through post-withdrawal admission. The final credited market records any excess in its separate dust reserve. A payment that uses the last funded atom can credit multiple pools. Commit all credits, custody and position changes together or reject the operation. For one atom of cash and flat debts of 0.4 in BTC and 0.5 in ETH, debit one atom, credit the pools 0.4 and 0.5 and record 0.1 in dust. All claims on the debtor are then settled.

The claimant or its expressly authorized, unexpired payment delegate must request ordinary profit funding. The destination is the claimant’s own funded balance. Other users and keepers need an explicit grant to request payment. In Normal status, successful authorized requests draw from the available pool in transaction execution order. Ordinary withdrawal requires the owner. Ordinary funding of eligible realized claim: `x <= min(requested, eligible_positive_realized, available_unreserved_pool)` with minimum-fill guard, same market/home shard, current status and applicable receipts. `c+=x; u_category-=x; S_available-=x`. Collect negative: `c-=x; u_category+=x; S_available+=x`. Cash funding is separate from withdrawal; post-withdrawal admission, funded cash, all current negative obligations, reservations, custody and default restrictions are mandatory. Pending positive funding may become eligible on realization even while position remains open; it is funded from the same market pool after the above debt checks, not minted. Document category priority (trading then funding for ordinary funding after netting) and record each signed delta.

### 5.2 Three conservation laws — normative after every committed transition

**Law I: signed exposure.** Per market `sum_active q=0`, including makers and backstops, excluding economically closed receipt generations. Equal-price/equal-opposite fills or takeovers preserve it. Funding updates use this same active set.

**Law II: funded custody.** For each custody shard `V >= active_cash + pool_available + receipt_reserved + fee_allocated + other_allocated + separately_allocated_dust`, with disjoint categories and actual token custody. If dust included in another category do not add it again. Insurance held separately reconciles to its own tokens; an injection debits that reserve and credits actual custody, never both. Internal allocation debits equal credits; deposits/withdrawals change actual assets and allocated liabilities together. Unsolicited tokens are unallocated surplus. Outstanding receipt PDA cash is not active once generation closes. Backstop margin is active cash, not a second reserve. Verify allocation conservation, not only inequality.

**Law III: claims reconciliation.** At a single common market snapshot define `T_active = sum(u_T+u_F+qP-B-qF+J)` across economically active positions and flat unpaid balances, including makers/backstops. Define `T_receipt = sum(E_i*)` for all unmaterialized receipt members, *signed full closure equity* including their original released cash, not merely their positive claims. Define `T = T_active+T_receipt+T_other` where `T_other` contains only explicitly transferred unresolved signed obligations (e.g. closed default debt; never duplicate a live or receipt balance). `S = all funded market settlement resources` (available plus market-attributed claim/refund reserves, including default reserves; exclude already credited cash, fees, undrawn insurance). `X` is the signed sum of independently derived journal adjustments since genesis. For empty market initialize zero. If migrating use independently audited opening journal, not a plug. At all times:

```text
T - S + X = 0
```

T is signed economic obligation, not a sum of positive claims. P/F updates leave market T unchanged by Law I, except explicit fixed-point dust journal. A matched equal-price fill, realization, loss-only rebase or funding checkpoint changes aggregate T by zero (exact arithmetic). Cash-only fee does not affect T/S/X; it changes funded allocation categories in Law II. Insurance capital injected before claims is not profit and is recorded in X. Do not use X as `S-T` calculated after the fact.

| Committed operation | Delta T | Delta S | Delta X |
|---|---:|---:|---:|
| Collect x of loss | +x | +x | 0 |
| Fund x eligible realized profit | -x | -x | 0 |
| Matched fills / checkpoint / negative rebase / equal realized offset | 0 | 0 | 0 |
| Deposit / withdraw / cash fee / move between settlement reserve buckets | 0 | 0 | 0 |
| Inject I actual insurance or external funded recovery into S | 0 | +I | +I |
| Refund I from S to its funding source | 0 | -I | -I |
| Recognize write-off of debt D (remove signed negative claim) | +D | 0 | -D |
| Impair eligible unpaid gain L under finalized policy | -L | 0 | +L |
| Move active claim to another signed obligation ledger | 0 | 0 | 0 |
| Explicit unsettled fee or rounding adjustment changing T by d, S by s | d | s | s-d (derived from named source and exact residue, not balancing plug) |

Worked A/B: before collection T=+500-500=0,S=0,X=0. After collecting B: T=500,S=500,X=0. After funding A's eligible closed profit: T=0,S=0,X=0. With bankruptcy D=200, debt write-off adds +200 to T and -200 to X; injecting 200 insurance adds +200 S and +200 X. If no insurance, impairment of matching unpaid claims by 200 instead subtracts 200 T and adds 200 X. These are different transitions, not both applied to the same shortfall. ADL before writing off debt is a matched pair at the same execution price, changing the individual obligations without inventing funds; subsequent collection and any residual write-off journal separately.

An insurance draw moves whole funded quote atoms from the originating market’s insurance vault into clearing. Reserve the unused fraction for that same fund as part of S. After an obligation consumes its exact verified amount, add the unused amount to that fund’s reserved balance and transfer every whole refundable atom back to the source vault. For two separate 0.4-atom deficits, two one-atom draws fund 0.8 in market resources, return one whole atom and leave 0.2 reserved for the source. Debit X for each actual refund and each verified debt cancellation independently. The governance-configured draw cap counts gross SPL atoms drawn in a market’s finalized funding epoch. Refunds replenish available insurance. A higher finalized funding epoch starts a fresh allowance on its first draw.

### 5.3 Receipt accounting identity (normative representation; implementation gate P08)

At closure price p and F*, let A=sum original cohort funded cash; E=sum signed closure equity; D=sum negative magnitudes; R=sum positive closure equity. Before commit members contribute E-A to T at closure valuation. Transfer equal base to backstop at p: the combined matched transition is T-neutral when measured at a common mark (backstop receives the corresponding exposure; its ordinary position transition realizes any netting). Replace old member unsettled contribution at closure price with signed frozen E, release A to settlement: delta T=+A, delta S=+A. Inject I=D_bound actual insurance: delta S=+I, delta X=+I. Repartition S into available/claim/refund reserve without changing S. Commit total `(A, A+I, I)`. This holds at any common P/F if the paired transfer is accounted at the same p/F*, since the remaining active exposure is balanced. No stale IP contributes a second time.

Materialize positive member r: remove +r from receipt T, transfer r reserved S to active cash, deltas (-r,-r,0). Materialize negative member -d: remove -d from receipt T as write-off, deltas (+d,0,-d); if unresolved debt is carried instead, transfer it to T_other with zero delta until actual write-off. Zero member: zero. Final release of excess claim reserve within S: zero; refund I-D from cohort-controlled funds: (0,-(I-D),-(I-D)). Therefore total delta S=A+D-R after all materializations and refund, delta T=A+D-R, delta X=0 (assuming all deficits written off and insurance exactly covers actual D; other cases use explicit journals). For mixed example E1=100,E2=-100, A=200, I=125, R_bound>=100: closure (+200,+325,+125); positive claim (-100,-100,0); debt write-off (+100,0,-100); refund 25 (0,-25,-25); total (+200,+200,0). Reserve for claim and refund must be disjoint; unavailable backing rejects commit. Claim bounds/rounding and existing backstop realized balances must be independently tested. These identities are not evidence that reserve sufficiency or membership completeness is already proven.

### 5.4 Enforce locally, reconcile globally

Do not add a global hot writable account or scan all positions for every fill/withdrawal. Each pure transition emits independently derived signed deltas for market T/S/X, exposure and funded allocation categories, checked before atomic commit. Journal types carry reason, market, source/destination, amount, snapshot and unique operation/receipt ID. Maintain per-lane journal counters only when needed for authoritative accounting (insurance, write-off, impairment, refund, dust); indexer may reconstruct analytics but cannot authorize cash. Reference ledger recomputes global T from positions, flat claims and receipt snapshots, S from actual disjoint allocations, X from accepted journal history, and validates all three laws after every action. P01 prove transitions without vacuous reject-all assumptions. No production receipt or default feature until applicable gates in 06 pass.

```mermaid
sequenceDiagram
 participant A as Trader A
 participant C as Clearing
 participant K as Keeper
 participant S as Market pool
 participant V as USDC vault
 A->>C: Close quantity against eligible maker
 C->>A: Record eligible realized trading claim
 K->>C: Collect B's authenticated open loss
 C->>C: Debit B cash and adjust basis
 C->>S: Credit funded allocation
 A->>C: Settle eligible profit and withdraw
 C->>C: Verify debts and Normal settlement status
 C->>S: Debit available allocation
 C->>A: Credit funded cash
 C->>V: PDA-authorized withdrawal after margin checks
```

### 5.5 Funded residual from a forced individual isolated takeover

At the common takeover mark and funding index, reserve the liquidated trader’s exact positive equity in custody. Credit whole atoms to that trader as their funded residuals accumulate. Track the remaining fraction as an exclusive funded entitlement and exclude it from market settlement resources, insurance refunds and market dust. For 10 funded atoms and one long from 100 taken over at 90.6 with no funding or fees, 9.4 atoms cover the trading loss and 0.6 atom belongs to the trader. If a later takeover produces another 0.6 for the same trader in the same collateral domain, credit one whole atom and retain 0.2 for that trader. In Normal status, clearing must reject a takeover that cannot fully fund the positive residual. During an existing unresolved default, transfer the actual position and protect the trader’s already funded cash after any net trading or funding loss. Keep any net positive unpaid gain at face in its realized categories on the flat leg, attributed to that market’s default cohort. The forced transfer does not spend the settlement pool to pay that gain. With one funded atom, one atom of unpaid gain and five atoms of exact maintenance, the receiver takes the lot, the trader retains one funded atom and one atom of unpaid claim, and the pool keeps its atom.

For a liquidated ordinary maker or backstop, keep all funded residuals in the originating lane until verified retirement (owner decision, 2026-12-02). With whole cash `c`, subatom remainder `f` and scale `L`, use `c·L + f` as funded collateral in that lane’s exact equity, admission equity, risk-key numerator and tick cash aggregate. Round the required admission collateral upward as before. The fraction can pay that lane’s own trading and funding debt. Other subaccounts cannot spend it. A lane with 5.6 funded atoms and exact maintenance of 5 has 0.6 atom of maintenance surplus. With owner carry of 0.6 and independent lane carry of 0.6, the owner receives one whole atom and retains 0.2 only after verified retirement. All existing cooldowns, position checks and outstanding obligations apply.

## 6. Collective liquidation and lazy generation settlement

Normal route: fully breached isolated cohort -> funded backstop takes same signed Q at current risk mark p (prototype zero liquidation fee; later separate fee capped by positive equity, not a price distortion). Counterparties unchanged. Backstop post trade must pass IM, committed exposure cap and stress reserve; existing position netting uses the ordinary exact transition. Receipt fixes p,F*, market/config version, cohort generation, sums and reservations. Every position in closed generation is economically flat from that instant; no subsequent funding/exposure on it. Physical position PDA remains unchanged until materialization. Old generation cash is removed from active ledger exactly once. All instructions must resolve generation before consuming position, including order execution, cancellation and withdrawals. Resting intents bind generation/sequence; group liquidation may only include positions whose reserved-order treatment is provably safe (prototype: exclude accounts with live orders from group index; individual liquidation cancels first). Do not mix in cross legs.

Apply Law III receipt transitions in §5.3; all receipt accounting uses signed frozen equity, not only positive payouts.

**Proposed conservative full-cohort commit contract:** authenticate interval and current market snapshot; compute exact E_tick and bounds; verify aggregate active funded cash A_cash, claim reservations and insurance availability; require enough insurance to cover D_max and enough funded pool liquidity (including cohort cash released) to reserve R_bound. Atomically move all A_cash into pool, inject D_max from committed insurance, allocate R_bound from pool into receipt reservation, transfer Q to backstop, zero old aggregates, increment generation, and emit receipt. If checks fail, no partial changes: use individual takeover or emergency ADL. On materialization compute E_i* from untouched member data and receipt, credit max(E_i*,0) from receipt reserve, record max(-E_i*,0) as final default; erase old u/exposure and cash; decrement count once. Reserve consumption and default audit totals bounded. Once all members resolved, release unused claim reserve and refund unused insurance injection (D_max-actual D) from the *same cohort-controlled funds*. To avoid refund spending races, lock an additional insurance refund reserve of D_max (or use an exact D case and no refund reservation); do not count it as pool spendable. Tighten this conservative contract before optimization; if sufficient cash cannot be reserved for both claim and possible refund, fall back to individual liquidation. Accounting target after all materializations: pool delta = A_cash + actual D - actual R, including explicit fees if introduced. No double counting of c, u, or insurance. Reserve may be larger than final liability; that is capital cost, not income. Reserve/insurance bookkeeping must handle prior unsettled u and enforce market attribution.

```mermaid
sequenceDiagram
 participant K as Keeper
 participant T as Tick cohort
 participant C as Clearing
 participant B as Backstop
 participant R as Receipt
 K->>C: liquidate_cohort(expected generation)
 C->>T: Validate full breach and aggregates
 C->>B: Verify capital; take Q at p
 C->>C: Collect cohort cash; allocate reserves
 C->>R: Create immutable snapshot and mutable claim ledger
 C->>T: Advance generation, clear exposure
 Note over C,T: Entire transition atomic
 participant U as User
 U->>C: Materialize old position
 C->>R: Verify unclaimed generation, credit exact residual
 C->>U: Clear old exposure, record funded balance
```

## 7. Insurance, bankruptcy and emergency ADL

Fermi separates exposure liquidation from residual PnL bankruptcy and uses an insurance vault then a depositor-index haircut. Phoenix and Flint document backstop/ADL last-resort paths. Rivalt does NOT implement a global depositor haircut: changing funded cash via an index would change K for many accounts and introduce cross-domain contagion, as well as altering the custody promise. The recommended prototype path is:

1. Normal backstop at risk mark, collect losses, reserve residuals. For negative equity, insurance funds the deficit if enough; never leave a zero-cash bankrupt position active after declaring it closed.
2. If insurance or backstop capacity insufficient, do not commit aggregate closure. Resolve individual bankrupt exposure by bounded ADL against eligible profitable opposite isolated positions, including makers/backstops. V1 uses insurance as a funded settlement allocation only; if full funded takeover cannot be committed, do not inject partial insurance directly into distressed margin before ADL. A future partial pre-credit needs its own custody/journal and bankruptcy-price derivation to prevent double spending. Keep the full-pair ADL path simple.
3. If no eligible opposite liquidity or residual debt cannot be allocated safely, enter affected market/default-domain reduce-only or settlement mode; preserve other independent markets. Record residual shortfall; no early unfunded payouts. Complete affected unpaid claim cohort and determine pro-rata impairment or recapitalize. Cross accounts with affected claims must be restricted until valuation policy safe. No guarantee that a fundamentally insolvent market continues unrestricted.

### 7.1 Proposed bounded ADL math and constraints

For bankrupt isolated q, E(P,F)<0. Let p_b=K+F, such that E(p_b,F)=0 exactly. For distressed long, p_b>P; short p_b<P. Pair its close with an opposite profitable position at p_b. For full matched size s=abs(q), loss relative to the healthy counterparty's mark-value close is s*abs(p_b-P)=-E. This explicitly transfers the deficit burden to an opposing winner through worse execution, rather than minting cash. Both positions reduce, net signed exposure still zero. At p_b the distressed account has zero remaining equity; collect its remaining cash to pool against its negative realized obligation; winner's u is based on p_b, not P. Check opposite position has positive economic PnL available to absorb haircut, remaining maintenance health nonnegative (or flat and no negative equity), no new shortfall, no increase/reversal; check positive bounded aggregate notional and supported lot size. If the exact aggregate falls outside the supported accounting bounds, reject the pair. No liquidation fee on ADL. Require authenticated current P/F and verify bankrupt status, order cancellation and authority. Cross opposing accounts excluded from prototype ADL until exact portfolio path validated; no unrelated cash haircut.

For a full emergency ADL pair use the exact aggregate bankruptcy notional, including when dividing by the closed quantity would produce an off-tick price. Compute that amount from the distressed position's funded balance, signed basis, realized obligations and current funding. Settle both legs with the identical amount, check eligibility at the authenticated mark, and record exact notional and closed quantity in the ADL event. The implied per-lot price is descriptive. For example, a three-lot long entered at 100 with one funded atom and a mark of 99 closes for exactly 299 atoms. Its loss consumes one funded atom and the matched short from 100 earns one. The rule is exclusive to emergency ADL. Ordinary execution still validates each actual quote against its configured price ticks.

The opposing position’s unrealized trading profit at the authenticated mark must cover the entire sacrifice. Check `q_o * P - B_o >= -E` and that the total opposing claim after closing remains nonnegative, including funding and previously realized obligations. A positive realized trading or funding claim cannot increase the first bound. For a one-lot bankrupt long from 100 with one funded atom at a mark of 98, bankruptcy notional is 99. A short from 98 with two atoms of earlier realized credit cannot be paired. A short from 99 has exactly one atom of open trading profit and can absorb the sacrifice while retaining the full earlier credit. If no eligible position exists, preserve the pending deficit for insurance or explicit default recovery. Any later impairment of an unpaid claim requires the separate recovery policy and its completeness proof.

On a verified full emergency pair, clearing cancels the orders backed by the distressed position’s exhausted collateral and the opposing position’s live orders tied to the generation it closes. The distressed account’s collateral funds its bankruptcy close. Released opposing reservations stay in that isolated position, and unrelated positions keep their reservations. A failed pair rolls back all releases. The local 16-live-order limit per isolated position bounds the complete atomic witness set.

Partial ADL: split distressed cash, u, B, J proportionally to matched q slice, preserving residuals exactly by deterministic remainder; compute slice bankruptcy price from slice coefficients, realize both closes atomically, consume only allocated distressed cash, remaining position stays in liquidating state and must not withdraw. Each chunk reduces base. Alternatively V1 first ship full-pair ADL only, then partial slice with proofs before stress deployment. If positive residual/rounding exists do not silently seize it. Do not use ADL against already closed base as though it still existed. Residual already-realized insolvency uses insurance/cohort resolution, not fictitious trades.

Example: distressed long +0.1, c=1000, e=100k, P=88k; p_b=90k. Opposite short from 100k could realize 1200 at mark; ADL at 90k realizes 1000, sacrificing 200. Distressed closes at loss 1000, uses cash 1000; no new bad debt. If winner is only 0.04 BTC, full pair fails; slice path must be verified. Selection initially keeper orders by profit/exposure/leverage and stable position ID, on-chain eligibility only; this is not globally fair/ranked. Production requires disclosed selection rule and anti-abuse review.

### 7.2 Default detection, settlement priority and last-resort recovery (ADR-015)

**Approved settlement-only recovery.** After a verified isolated default, an eligible claimant may receive fully backed closed profit while new risk stays paused. Require complete reconciliation, disjoint custody allocations, exact available pool coverage and no competing holds or unresolved entitlements. Recheck remaining backing after every payment. Empty insurance alone cannot hold back reconciled cash. Existing ordinary payment gates remain in force. This dedicated path is still under implementation. See the [decision](../DECISIONS.md#26-december-2026--fully-backed-payment-during-an-isolated-risk-pause) and [recovery contract](recovery.md).

Separate trading status (Normal/ReduceOnly/Retired) from settlement status (Normal/DefaultPending/DefaultRecovery/Resolved). A low or empty available pool alone is liquidity delay, not insolvency. Normal payouts may be partial/first-available with disclosed timing policy. A verified negative-equity isolated account or authenticated unresolved bankruptcy obligation which cannot be fully resolved within the same atomic transaction triggers `DefaultPending` for the attributable market. A virtual cross leg with negative health is not proof of bankruptcy; cross default requires complete exact portfolio equity and deterministic debt attribution. After clearing verifies negative equity on the complete cross portfolio, each market with a current net collectible debt on that portfolio pauses ordinary claim payments. A market with no such obligation stays open. Collection spends shared funded cash once in ascending market-ID order. Each committed collection removes this case’s restriction from a market only after its obligation settles. Other unresolved cases continue to restrict that market. With 60 funded atoms and BTC and ETH debts of 50 each, both markets pause. BTC receives 50 and can reopen, ETH receives 10 and stays pending for 40, and unrelated SOL stays open. The pause protects funded collateral and permits safe exposure reductions. Cross-default allocation remains a production gate. `record_default_pending` validates current canonical position/receipt, complete portfolio where applicable and authenticated P/F; records evidence, market default epoch and risk-policy version, and commits successfully even if no takeover possible. A failed transaction cannot persist a freeze. If a fully funded takeover and insurance resolve the verified obligation in the same successful transaction, no prolonged restriction is necessary. Guardian may restrict risk-increasing activity separately, but cannot fabricate insolvency or arbitrary claim haircut. Known uncovered deficits and capacity failures are not silently ignored.

All settlement shards read the same authoritative market status (normally read-only); stop ordinary unpaid claim funding atomically with DefaultPending. Existing funded cash and reserved receipt claims are not reclassified as unfunded. Protect funded allocations; withdrawals remain subject to exact debt, portfolio and restriction checks. Continue safe deposits, cancellations, risk-reducing execution and default recovery. Restrict affected market/risk domain only; unrelated markets remain operational when independently safe. Emergency backstop/insurance/ADL work may resolve pending default; if fully funded and reconciled restore Normal, with version transition and certificate/index requalification. Otherwise enter DefaultRecovery. No guarantee that unknown defaults cannot precede earlier payments; equal priority is prospective from committed gate, not clawback of valid earlier payouts.

For residual loss, freeze membership of eligible outstanding *unfunded* claims under explicit epoch and snapshot rules (including newly realized obligations assigned to correct epoch; no arbitrary exclusion). Complete enumeration must be proven by authoritative count/root or complete exposure settlement, never keeper asserted denominator. No ordinary partial payouts during recovery. Once complete, allocate unreserved recovery capital S_rec and compute `rho=min(1,S_rec/C_eligible)`; each eligible claim receives floor(rho*claim), residual rounding explicit. Record impairment separately from payout, preserve Law III. Already-funded claims are not impaired. Until completeness, late-claim attribution and recovery semantics are implemented, do not finalize haircut: recapitalize/reconcile and maintain scoped restriction. No blanket cash socialization. Production gate: test defaults that race payouts and explicitly disclose detection latency and prospective fairness.

```mermaid
flowchart TD
 N[Normal settlement] -->|Pool low only| W[Defer or partial eligible funding]
 W --> N
 N -->|Verified unresolved bankruptcy committed| P[DefaultPending: gate payouts, bump policy version]
 P -->|Backstop insurance ADL fully resolve| R[Reconcile and restore Normal]
 P -->|Residual deficit| D[DefaultRecovery: prove complete cohort]
 D -->|Recapitalize or verified recovery| R
```

## 8. Cross margin model and virtual risk certificates

Cross portfolio with cash c, legs j, each q_j,B_j,J_j,u_j, market P_j,F_j,m_j:

```
E = c + sum(u_j + q_j*(P_j-F_j) - B_j + J_j)
MM = sum(m_j*abs(q_j)*P_j)
H = E-MM
```

Reservations affect admission; any maintenance-affecting charges must be represented in H and virtual allocations. Flat unsettled claims are included in effective cash C=c+sum u_j (including flat legs); if no active base, no leg certificate; check flat liabilities directly. Define virtual signed allocations a_j, sum a_j=C, then K_j=(B_j-J_j-a_j)/q_j. h_j=q_j*(X_j-K_j), sum h_j=H. If H<=0 then at least one h_j<=0; contrapositive all h_j>0 -> H>0. No false negatives for a correct index, but false positives expected. No virtual cash is withdrawable. Refresh at verified snapshot: define g_j=q_j*(P_j-F_j)-B_j+J_j; choose weights w_j>=0,sum w_j=1; a_j=MM_j-g_j+w_j*H. Then sum a_j=C, h_j=w_j H. Can be negative; use signed fixed-point and exact remainder so totals match. Off-chain only initially; exact on-chain health authoritative. Refresh on portfolio mutations, or when persistent false positives justify recalculation. Maintain candidate union, revisit already-breached legs on *any* relevant market update; never just process threshold crossings. Off-chain index outage delays liquidation, not authorizes invalid liquidation. Independent indexers reconstruct from on-chain accounts/events.

```mermaid
flowchart TD
 P[Cross portfolio: shared cash + bounded legs] --> V[Virtual allocations at snapshot]
 V --> A[BTC virtual tick]
 V --> B[ETH virtual tick]
 V --> C[SOL virtual tick]
 A --> U[Union of breached legs]
 B --> U
 C --> U
 U --> H[Exact full portfolio health on-chain]
 H -->|Healthy| R[Keep monitoring / refresh certificate]
 H -->|Breached| L[Cancel risk orders; bounded backstop takeover]
```

### 8.1 Default-aware maintenance valuation (ADR-015)

Keep normal maintenance at face value; admission and withdrawals remain conservative per §2. In a restricted market j define net unsettled `T_j=u_Tj+u_Fj+U_j+G_j` (flat claims included), and deterministic `lambda_j` in [0,1]. `T_risk_j=min(T_j,0)+lambda_j*max(T_j,0)`, `E_risk=c+sum(T_risk_j)`, `H_risk=E_risk-MM`. Negative net obligations always counted fully; no claim write-off merely from risk discount. Normal, pool shortage alone, or atomically insured default: lambda=1. Unresolved DefaultPending/DefaultRecovery: lambda=0 for conservative restriction/monitoring. Final recovery applies authoritative impairment to affected claims once; do not both haircut principal and discount again; remaining unimpacted claims valued normally once status restored. If distinct claim cohorts have different finalized recovery rates, apply to their actual claim balances, not the whole market's net PnL a second time. Keeper cannot choose lambda. Example cash 40, BTC T=-50, ETH T=+50, MM=20: normal E=40,H=20; at lambda_ETH=0 E=-10,H=-30; threshold lambda=.6. Admission E=-10 before reservations. No new risk or withdrawals relying on doubtful gains.

This piecewise valuation breaks the normal affine risk-key and virtual certificate equivalence. Bump authoritative risk_policy_version on entry/exit or recovery-policy change. Indexer tracks dependencies on active legs AND flat claims. Invalidate all affected certificates immediately by version (no eager PDA writes); enqueue affected portfolios even if no threshold crossing. While restricted, do exact individual default-aware checks, not collective liquidation using invalid assumptions. Do not automatically force liquidation solely because of temporary zero valuation: V1 allow safe deposits/cancellations and explicitly validated reducing actions, ordinary forced liquidation only if normal exact H<=0 or separately proven default-resolution rule authorizes it. A restricted-but-normally-healthy account remains monitored/restricted; if normal H<=0, applicable backstop/default path rechecks both valuations and actual obligations. Unaffected domains stay on fast path. Restore index authority only after exact reconciliation and rebuild/refresh with version; isolated K may stay unchanged mathematically but impaired claim mutations reindex atomically. Default paths can cost O(affected accounts); no false-negative guarantee for stale certificates. No new risk in portfolios exposed to unresolved default; withdrawal allowed only under exact conservative policy and no unresolved obligations/locks, default-dependent cash excluded. See 03/05 for checks and scheduling.

Cross liquidation cannot generally be grouped by one leg tick; portfolio health is a hyperplane in market coordinates. Enter liquidation state after exact check, cancel orders, execute bounded leg takeovers while recomputing full health; stop assigning exposure as soon as exact normal maintenance surplus is strictly positive. A separate default restriction or unpaid debt retains its own settlement gate. If the breach persists until flat, settle remaining debt in deterministic market order. No group liquidation of cross legs. For chunked liquidation define deterministic market selection (worst deficit contribution, stable market ID tie), freshness each step, no withdrawal or new risk during session; takeovers at current mark, not stale trigger price. For remaining negative cash obligations, collect shared collateral once and allocate by deterministic order; cross bankruptcy uses individual backstop/insurance and explicit default domain handling, no automatic ADL against cross until proven. Initially 16 active legs, one packed portfolio, benchmark 32/64/128; hundreds of listed markets do not imply hundreds per account. Pack read-only market snapshots when necessary; freshness and writer-lock trade-offs in 02.

For an ordinary voluntary fill during a restriction, an affected trader or maker must strictly reduce its absolute target exposure without reversing it. Use complete post-fill funded admission first. A fully admitted close can lower maintenance surplus. If the post-fill portfolio is below IM, both normal and default-aware exact maintenance surplus must be non-worsening. Retain the safeguards against increasing negative normal equity, conservative equity or admission shortfall. Include the fee and all active or flat default dependencies. At a mark of 100, 5% MM and 100 cash, selling a one-lot long from 100 at 94 costs one atom in fees. The portfolio closes with 99 cash and six of realized debt. Admission equity of 93 passes the flat requirement, so the close is permitted.

## 9. Funding model

For standardized impact notional N, base size Q=ceil(N/P_oracle) in executable lots. The owner selected upward rounding on 2026-12-02. Both reported routes must cover Q. At a $100 mark a $150 target requires two lots on both sides. A positive sub-lot target requires one lot. An unsupported size or insufficient side depth produces no sample. Keeper computes best executable bid and ask routes under same max two-maker route constraints; VWAP = sum(q_k*p_k)/sum q_k. No actual fill required. Use a bounded approved maker universe; exclude stale/insufficient-capacity quotes; do not fake missing side. Prototype trusts authorized keeper for route completeness/availability, validates report bounds on-chain. Later verify maker quote logic/snapshots; signatures alone don't prove best route. Risk mark remains external oracle; last fill and midpoint only for display.

```
premium = (max(impact_bid-P,0)-max(P-impact_ask,0))/P
integral += last_premium * valid_elapsed_seconds
avg = integral/covered_seconds
r_hour = clamp(avg/8, -hourly_cap, hourly_cap)  # explicit 8h convention
DeltaF = P_boundary * r_hour
F_next = F + DeltaF
```

Default 1h funding, 30s sampling; missing coverage policy: max valid hold 2 sample intervals, >=80% coverage or zero-rate degraded epoch (logged), never forward-fill indefinitely. Use authenticated on-chain time; accepted sample timestamps monotonic, no backdate; finalize exact epoch once, use boundary oracle snapshot within configured age, no retroactive funding on already-mutated positions. At due boundary, position mutations must first finalize or fail stale (zero fallback after grace); deposit-only and safe cancellations allowed. For shortened local epochs scale rate by epoch_seconds/(8*3600) so economics consistent unless explicit test mode. Funding at epoch boundary is a discrete payment to holders at that boundary, not continuous time held; disclose. The owner selected a finer common index on 2026-12-02. The successor host kernel uses 10^6 index ticks per price-accounting subatom, hence 10^12 fine quote units per collateral atom. For a sample, compare the exact gross bid and ask route notionals to oracle price times route lots. Quantize the signed premium toward zero to 21 decimals and retain its exact signed remainder for audit. Compute the covered time-weighted rate, apply the hourly cap before duration scaling, and round the common epoch increment toward zero once in fine ticks. Report the exact signed remainder of this final division. At a maximum price of 10^15 accounting subatoms/lot, combined sample and index quantization error is strictly less than 1.125 fine ticks per lot per full hour. Positive and negative matched exposures receive opposite claims from the same published increment. Bound and verify the price, rate, duration, cumulative index, checkpoints, health and compressed-key intermediates. Quantize each epoch independently at that finer precision. Any fraction below the published precision is reported for that epoch and never carried into subsequent epochs. Apply the identical signed index to all active base, including backstops. A +0.6 accounting subatom/lot increment on 10 million lots transfers 6 quote atoms in each epoch to the contemporaneous shorts. At 100k, +2bps hourly -> DeltaF=20, long 0.1 pays 2. See 05 for schedules and trust controls.

## 9.1 Execution-time routing contract (ADR-011/012)

SDK discovers and previews a bounded shortlist; trader signs candidate identities, market/side/size, all-in limit, fee ceiling, expiry, nonce/position generation, schema/domain and structural quote epochs. Price-only update within signed constraints may change winner; disablement, stale quote, exhausted depth or structural epoch mismatch invalidates candidate eligibility; no unsigned candidate may win. On-chain bounded search optimizes executable one/two-leg allocation under current price curve, depth, margin and budgets; do not claim global optimum outside candidate/search bounds. Clearing validates selected read-only maker CPI and consumes depth atomically. Preview is not commitment. Explicit-leg fallback has same safety checks and requires valid signed terms. SDK prepares bounded old/new tick pages for all plausible route outcomes including reversal, near-flat denominator, funding/fees/reservations; if range cannot be bounded within accounts/CU, use narrower candidate set or signed explicit route. No off-chain-only delayed authoritative index writes. Actual canonical destination checked on-chain; if best financially admissible route missing page, reject `MissingPreparedPage` rather than silently downgrade. All declared writable candidate/page accounts lock even when unused. Benchmark in P05/P12; see 02/03 and 07.

## 10. Exposure budgets and parameters

For ordinary makers, the owner approved a governance-configured market stress rate on 2026-12-02. For a risk-increasing fill, add `ceil(abs(post_fill_lots) * authenticated_mark_subatoms_per_lot * stress_bps / (10_000 * subatoms_per_quote_atom))` funded atoms to the separately rounded initial margin and existing risk reservations. The trader pays the aggregate route fee. Ordinary maintenance and liquidation keys use the normal maintenance formula. At a $100 mark, one lot, 10% IM and a 2% stress rate require $12 of admission equity. A pure reduction follows the ordinary reduction rule.

Per maker/backstop: initial margin, absolute base cap and stress buffer; risk-increasing quotes/fills require post state within cap, including binding order reservations. Maker subaccounts independently funded and budgeted; cannot recycle same capital across lanes. Market allocations sum<=global configured capacity; ordinary fills touch local budgets, not global OI. Monitor actual OI/concentration asynchronously; cannot claim exact dynamic concentration bound from static budgets. Backstop commitment locks withdrawal capacity; reserve across cohorts only once. Cohort cap by aggregate base/notional at conservative reference price, not user count; price growth can push existing cohort above cap, stop additions and use multiple backstops/individual fallback. Backstop exposure indexed and itself subject to risk. If all capacity exhausted, restrict affected market. Insurance seed before exposure; retain configurable fee share (example 30% of 2bps = 0.6bps; 50% protocol/20% operations); not calibrated. Stress target alpha*max_s sum max(-E_i(s),0), include makers, backstops and correlated cross defaults, plus execution and oracle gap stress; reserve draw limits per market. Not mathematical guarantee.

## 11. Invariants (normative acceptance criteria)

| ID | Property |
|---|---|
| I01 | Physical custody covers disjoint funded liabilities in each shard; no unfunded claims treated as cash. |
| I02 | Deposit/withdraw/insurance transfer and internal allocation conservation with dust/fees explicit. |
| I03 | Net signed base zero per market incl active backstops; closed receipt generations excluded. |
| I04 | Fill at identical price/base; atomic route; no partial failed CPI state. |
| I05 | Risk-key exact comparison equivalent to H<=0; signed floor/index correct. |
| I06 | Price/funding updates never require position writes; settlement preserves W/H modulo accounted dust. |
| I07 | Every active eligible isolated position in exactly one cohort, aggregate Q/W/cash equals members; no ghost occupancy. |
| I08 | Full cohort closure only when all eligible, correct snapshot, sufficient capital/reserves, atomic exposure transfer. |
| I09 | Receipt immutable snapshot, unique generation/incarnation, materialize once, no stale use, reserve bounds and final refund conserved. |
| I10 | Withdrawal only funded free cash; current negative obligations, margin and reservations respected. |
| I11 | Funding epoch finalized once, common delta, conserved across signed exposure; no stale/retroactive mutation. |
| I12 | Cross exact health includes all legs/flat claims, virtual certificate sum and candidate completeness under additive model. |
| I13 | Bankruptcy bound conservative; default debt/insurance/ADL never counted twice; no arbitrary haircut of funded unrelated assets. |
| I14 | Maker/backstop capacities exclusive and enforced post-fill/takeover; reserve funds cannot be withdrawn prematurely. |
| I15 | All accounts canonical owner/PDA/domain/market/version; role authorization; no duplicate aliases/replay. |
| I16 | Stale/invalid prices, incomplete portfolio inputs, overflow, unavailable funds, or failed cap checks fail closed, without partial economic effects. |
| I17 | Default handling protects complete cohort priority; no final payout ratio from incomplete enumeration; unrelated risk domains continue where safe. |
| I18 | Every pending order bound to generation/sequence; liquidated or cancelled orders cannot execute; reservations released once. |
| I19 | Claims law T-S+X=0 per market at every committed intermediate step; X independently derived from named journal transitions, never residual plug; signed receipts/flat claims counted once. |
| I20 | No positive open trading PnL is converted to eligible payable claim; separate funding accounting and same-market netting cannot bypass rule; closed cost slices exact. |
| I21 | Verified unresolved default and payout gate commit atomically across settlement shards; pool shortage alone never triggers default; prospective equal priority only after gate. |
| I22 | Default valuation discounts only positive unfunded net PnL; negative obligations full; no double impairment; policy version invalidates dependent active/flat certificates; no stale group eligibility. |
| I23 | Signed candidate universe and economic bounds enforced; JIT allocation only within supplied candidates, max two legs; tick changes atomic and prepared; missing page causes rollback. |

The architecture does not yet prove global economic liveness, production capital requirements, or globally fair ADL ranking. Those are explicit research gates, not implicit assumptions.
