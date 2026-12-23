# Decision record · isolate the unpaid loss and certify the exceptions

Research only. The v0.3 [financial laws](../../docs/design/01-architecture-and-math.md), [custody](../../docs/design/02-accounts-and-custody.md), [instructions](../../docs/design/03-instructions-and-transactions.md), [approved decisions](../../docs/DECISIONS.md) and [unified accounting](../../docs/unified-execution.md) are the controls. The additional economic assumptions here belong to the GPR experiment. No activation or migration is proposed in this patch.

## The denominator can come from the liability side

At the common price and funding cutoff, assign every signed obligation exactly once. Use the three existing laws after each economic transition. Let G be the sum of eligible positive historical faces, D the magnitude of verified uncollectible signed debts still on the books, and O the **signed** value of everything outside that cohort. S includes all recorded settlement resources. A is the part actually available for this recovery. X is the independently posted journal. All quantities use the same market and snapshot.

```text
Σ q = 0
vault = disjoint funded allocations + named unallocated surplus
T = G − D + O
T − S + X = 0

G = S + D − X − O
  = A + D − Xeff              Xeff = X + O − (S − A)
R = min(A,G)                 ρ = R / G for G > 0
```

This rearrangement works **only** after collecting eligible losses, proving no other negative obligation was skipped, excluding protected resources, and accounting for prior generations. A booked write-off already enters X and cannot also enter D. A positive entitlement that is still locked belongs in G if it is eligible for impairment. Xeff is a projection of named postings and excluded balances. It is never computed as a residual to make the equation balance.

For the large-population signed pilot O and X at the normalized cutoff are zero, since it has one market, one generation, no external injection, no old receipts and no undischarged insurance. This avoids assuming that the actual venue can read a scalar X from its indexer. A general implementation must maintain these sufficient statistics under clearing authority or fall back to an independently verified complete census. `G=0` cannot justify removing unresolved debt. Excess capital, insufficient proof or an ineligible category requires a separate authorized disposition or continued restriction.

**Example with insurance.** Start with 120 of gains, 80 of losses, 40 in settlement. Collect 50, draw 10, keep 30 debt. A=100, D=30, X=10. G=120. The seal writes off 30 and impairs 20, leaving matched claims and reserves of 100. Gross insurance allowance remains consumed. Counting the injection twice would give a spurious denominator of 130.

**Example with a receipt.** A retired member released 10 of cash and has −0.4 of frozen equity. The receipt drew 1 and owes 0.6 back to its source. With a separate 2 debt, S=11, X=1, O=−0.4. G=12.4 and A=10.4. After materializing that member the signed outside obligation disappears, X falls to 0.6 and the refund is still protected. The same G follows. The positive-equity case in [the control tests](tests/compat.rs) reserves the member's 1 and excludes it from recovery. Ambiguous mixed receipts whose final refund depends on member outcomes need resolution or a proven equivalent before authorizing a seal.

**Why a net alone fails.** Both (+100, −20) and (+120, −40) net to 80. Missing 20 of debt understates G by 20. Counting debtors replaces the *creditor* scan only if protocol writers establish completeness. An undiscovered debit can otherwise exhaust reserves before the last owner is paid.

## How a constant-size commit becomes possible

1. Give each source one canonical obligation identity. The signed pilot uses program-owned, exact-length, tagged accounts linked to one synthetic market. The genesis fixture assigns a wallet record per owner, a receiver and four unique stripes. A real realm must derive and validate these identities from clearing PDAs.
2. Define eligibility for omission using stored state only. The first class contains flat rows with nonnegative trading and funding balances and zero reservations. A negative, encumbered, open or unsupported row requires processing or an explicit refusal. The optional second class is described below.
3. Maintain the **cardinality** of rows requiring review, independent of position size. For each committed writer add the sum of after indicators minus before indicators over every touched source. Deltas may go to any one authenticated stripe, including the fee stripe already selected for that fill. Stripes are signed. A position opened through stripe 0 might close through stripe 1. Constraining each stripe to be positive or clearing the count at fee sweep is incorrect. The pilot posts one combined delta per matched fill. It has no fee sweep.
4. Obtain current negative equity using [MarketPolicy](../../crates/financial-core/src/default.rs). Transfer at the mark using [value_funded and Receiver](../../crates/financial-core/src/takeover.rs), preserving real signed exposure and the opposing hedge. Relocate the debtor's available cash, leave the unpaid negative on a flat source, and enter CAPTURE in that transaction. The population bank represents the exhausted-insurance branch. The [separate insurance trial](RESOURCES.md) executes token transfers in a small closed market. It cannot independently certify actual venue insurance exhaustion.
5. Fence every source writer while processing the old slice. Sealing needs immutable economic inputs. In the lab, no normal fill, source transfer, withdrawal, second takeover or old-credit conversion can modify that slice. Only an exactly-once, generation-scoped capture can consume a required source. The single-event stage is a stand-in for a real generation number. Mark/funding entries are frozen inputs. Every visit validates market and source identity, computes the debt from current program state, collects, rebases at the cutoff, records the remaining debt or separate open and free rights, and subtracts one. Each visit and count change is atomic. Omitted sources stall progress. Duplicates fail, even within one batch.
6. Fold exactly the four authenticated stripes in canonical order. All required visits were distinct members of a fixed set. Equality of the visit count and initial set size therefore proves the set is exhausted, regardless of keeper order. Only now may clearing compute G and reserve R. The market generation invalidates old face and debt globally. Resources are reclassified inside custody. Journal ΔX is −D for write-off and +(G−R) for impairment. Per-source conversion later cannot post either again.
7. Recheck open risk before enabling fresh matches. Historical faces keep their own reserve. Old source bytes alone never authorize spending. A normal fresh match requires both participants' signatures and CURRENT rows. The pilot allows a matched full voluntary close of a locked position against an unlocked opposite. All releases and withdrawals must still honor the applicable owner and capital scope.

The mechanism supplies **safety conditional on an exhaustive writer contract**. An off-chain list may help find work. It has no power to prove completeness. The lab has no dynamic creation or removal during the event. A failed keeper can retry a remaining row. A missing row can strand recovery. A production design needs a permissionless way to enumerate every obligation and resume, even if all initial keepers leave.

### Late cash change

A verified debtor owes 20 and has no cash. Claims are 100 and the pool has 80. A transfer of 20 to the debtor before cutoff cures the loss. The correct settlement is 100. The prior two-pass digest experiment could observe matching historical reads and still miss a later mutation. The signed lab accepts a pre-cutoff cure and rejects the following negative-equity operation, reverting both instructions. During capture the same transfer instruction fails before mutating the source. A failed post-seal instruction rolls back the seal. No digest is accepted as spending authority.

Temporary restriction has a cost. In an integration, normal funded capital outside the affected dependency set must remain usable. A long freeze of live positions would expose participants to changing risk. A writer that must proceed while capture runs would need first-touch conversion, cancellation with safe restart, or a separately qualified versioned delta. It cannot silently change the snapshot. A timeout may never authorize an incomplete seal.

## A second fast path for open exposure

With an unchanged position at cutoff, define signed open trading U, signed realized plus accrued funding V, and T=U+V. After crystallizing open losses, debt requiring collection is the negative part of V+min(U,0). A sufficient and necessary sign test for no such collection is **V ≥ 0 and T ≥ 0** under the tested same-market netting. T ≥ 0 alone fails for a trader owing funding with a larger open gain.

In the optional signed example, a preclassified source has no realized amounts, checkpoint or reservations, at least 12 cash atoms per absolute lot, and either a long basis at most 99 per lot or a short entry at least 101. If the actual mark is in [99,101] and F=0, it owes nothing. Even total loss of its historical profit would leave 12 against at most 5.05 of maintenance per lot. No forced close or individual visit is required at this cutoff. Count membership in this class continuously. Outside the range or with nonzero funding, add its **entire signed count** back to required work. At materialization, reconstruct face at the original mark, keep the award locked, and reset basis and funding checkpoint exactly once.

This deliberately simple condition was chosen to supply a constructive existence test. Its hit rate is synthetic. Real books can have almost no members in it. A possible generalization uses per-partition outward bounds for both V and T and a collateral floor. On removal of the member that established an extreme, keeping a stale *wider* bound loses speed safely. Narrowing without a complete rebuild can miss a debt. No such dynamic bounds have been qualified.

## Risk discovery without trusting stale ticks

A continuing credit with old key K, signed lots q, funded c, W=qK and cutoff Y*=P*−F* has eligible face g=qY*−W−c in the simple clean class. For a future side-specific coordinate X, normal maintenance after a fixed haircut is

```text
H' = qX − W − (g − floor(ρg))
   = q[X − (1−ρ)Y*] − ρW + (1−ρ)c − ε,    0 ≤ ε < 1 internal unit.
```

At the original tick [a,b), use e=b for a long and e=a for a short. Then

```text
H' ≥ q[X − (1−ρ)Y* − ρe] − 1.
```

If this bound is strictly positive every eligible member passing it is safe. A nonpositive bound is a **candidate for exact checking**. The inequality includes rounding and works at zero recovery without division by ρ. For mixed lot counts use the least favorable signed endpoint and minimum absolute lot when the bracket has the safe sign. A shift by one universal constant is unsafe. Funded corrections, owner carries, locked scopes and additional claims require their own bounds. The equation only covers the stated clean slice.

No collective takeover can use an old aggregate W as if unchanged. A real index must track the frozen population until refresh, include both old and new directories in discovery, remove the old contribution on touch and atomically add the exact adjusted one. For stale or mixed classes, force individual verification. The SBF program records W and a tick per touched source and rejects trading on raw rows. It has a fixed mark. The moving-threshold calculation is independently exercised on the host. Real physical page and cross-certificate updates remain an integration gate.

## Historical rights and dust

A generation reserves exactly R even before claimants are visited. A claimant's cumulative unlocked eligible face is z. The next unlocked slice x earns

```text
floor((z+x)R/G) − floor(zR/G).
```

The differences telescope for every owner. The sum of owner floors never exceeds R. The [checked calculation](src/lib.rs) handles products wider than u128 using a binary recurrence. Only a whole token atom in an authenticated owner's balance can exit via SPL. Representable fractions remain assigned. No rounding dust becomes available until the last face is accounted for. This conservative lab keeps the possible dust reserved through the last unlock, which can be indefinite. Exact aggregate entitlement applies at seal. The unassigned part and its rounding reserve move together. Moving final residue out of settlement to named funded dust reduces T and S equally.

The pilot aggregates ordinary free sources only. It does not release jointly earned units to active committed lanes. For production, each scope keeps its own floor and the owner receives any extra whole internal units only once contributed fractions from cleared scopes support them. Two cleared contributions of 0.7 can release one unit even while a third scope is active. Keep the third outside usable collateral. Funding debt offsets are local to the originating isolated account. Never use an owner's other account to reduce the historical denominator.

## Open product decisions and hard stops

- No funded receiver means exposure remains. The current emergency full-pair rule needs an authorized eligible opposite willing or subject to existing ADL rules. If that fails, stay pending. A deficit haircut by itself cannot move a single lot.
- The population pilot supports a full matched release. The [signed extension](MIXED.md) tests the delegated proportional policy for additions, partial closes and reversals. Exact representation under arbitrary inventory churn remains open.
- Active mixed free and locked credits, reserved rows, a second open insolvency, fractional source debits and uncovered risk after conservative rebasing can block capture. A production adapter must handle or safely quarantine those paths with a progress guarantee. It must distinguish debt backed by remaining funds from genuine uncollectible debt.
- Partial insurance across concurrent defaults, proven exhaustion on a full venue, liquidation during capture, multiple active generations, cross-market funding, ADL interactions and program-owned capital all require integration tests. No global waiver, emergency power, involuntary closure of healthy hedges or change to the normal waterfall is authorized here.
