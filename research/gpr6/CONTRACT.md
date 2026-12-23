# Financial contract for the GPR6 experiment

[Decision](README.md) · [Measurements](EVIDENCE.md) · [Inherited limits](../gpr5/CONTRACT.md) · [Venue rules](../../docs/design/01-architecture-and-math.md)

## The transaction a cell can represent

Start with one isolated source. Use quote atoms for the examples. The adapter uses 10¹² internal units per atom. Let signed lots be q, signed basis B, realized net claims u, funding checkpoint J and exact funded cash c. At the same mark P and funding index F,

```
W = B − c − u − J                          K = W/q     (q ≠ 0)
E = q(P − F) − W                           H = E − m|q|P
```

In the signed debit group u = J = F = 0. Every member has a fully collectible open loss d = B − qP > 0. Ordinary collection recognizes that loss, rebases the position and pays the debt from that source. With no other claim, the economic post-state is

```
c′ = c − d = qP − W          B′ = qP          u′ = 0
W′ = B′ − c′ = W             q′ = q           K′ = K
Σd = Σc + ΣW − PΣq
```

This lets a complete cell account for all debits at once. The aggregate alone cannot prove the premises. For example, two equal longs from 120 with cash of 60 and 10 owe 32 each at 88. Their combined 70 would cover 64, yet the second owner can contribute only 10. Spending 64 would use someone else's money.

[The local branch](loss.rs) specializes [the GPR5 image](../gpr5/assemble.py) under `target/gpr-bank`. The following conditions prevent that inference in this experiment.

* Require two risk shards and read both long cells at physical page 0 offset 3. The width is 20.5 and K lies in [61.5, 82). Require generation one, the initial event, q of 1 or 2 for each omitted member, B ≥ 100q in whole atoms and an integral P in [88, 100). Require maintenance at most 5%. Thus d is integral and positive. Moreover c′/q = P − K > P − 82 ≥ 6, above 0.05P everywhere in this range. Even with a backed fraction the whole-atom debit fits.
* Check the enabled market, active isolated hold, case identity and policy, collateral backing, current risk, committed receiver, exposure transfer, earned insurance and all four fee counters using the inherited adapter. The fee stripes carry signed changes in the number of review sources and in the number satisfying the clean-row predicate. Only the fold across all stripes has meaning. The current layout and ordinary order membership rules are prerequisites.
* The separately closed borrower is long more than two lots. Count every explicit continuing source once and verify its old membership. Keep explicit records outside both grouped cells. The residual review count must equal both the residual clean count and the sum of members in the two cells. Check total signed exposure. The grouped longs cannot be the opposite of this borrower. The pilot refuses an explicit size-matched opposite with sufficient current profit. The release guardian, order rules and other ADL requirements still apply outside this fixture.
* Require no shared cross hold, active reservation in the covered set, untracked history, ordinary pool balance, settlement dust or refundable insurance carry. A packed order removes an isolated holder from collective membership, so its row cannot quietly remain in a complete cell proof. The limit on software readers and writers below matters even when these counts pass.

At the commit, decrease each cell's cash by its proved debit and advance its generation. Keep its q, W and member count. Update the actual active and settlement ledger buckets, transfer the permitted insurance, close the borrower against a funded receiver, assign the explicit maker award and set the hold status in the same transaction. The member rows are now historical representations of still-open positions. **This generation change does not liquidate the paying members.** It records their collectible losses.

For example, a one-lot member entered at 122 with 41 cash. At 88 its debit is 34 and it now has 7 cash and basis 88. Its key remains 81. At 96 its economic equity is 15. Reading the old 41 as available cash after settlement would double count 34 already used for the event.

[Projection](loss.rs) authenticates the original default case, source PDA, margin, financial record, old location, generation and current page. It derives the exact individual debit at the **frozen** price, advances the source sequence and membership and writes the row once. It cannot debit the cell or ledger a second time. A stale trade and a repeated projection were refused. Raw historical cash must never be a spending input. The experiment covers the signed paths listed in [evidence](EVIDENCE.md). It has no complete reader/writer migration, automatic projection, multi-event debit chain or certificate garbage collection. Its census is single-use. A later event cannot simply reuse that count after basis resets.

## Ownership and accounting at the cutoff

First use the release remedies. Recompute actual normal health, insured capacity, gross allowance, outstanding commitments, available receiver and full-pair eligibility. No empty pool, review timeout or uncertainty about profit is independent evidence of insolvency or authority for a forced closure. The host classification is a financial screen. In a bank, the release authorization and account checks are also required.

Let C include borrower cash and exact collections, D be the remaining unbacked debt before insurance, I the actual insurance transferred, G newly impaired face, L the reduction and R the exclusive reserve. For an initially empty settlement pool the experiment requires

```
G = C + D       0 ≤ I < D       L = D − I       R = C + I = G − L
```

1. The receiver gets the same signed quantity the borrower closes. Grouped positions keep their quantities. At the later maker close a new willing trader assumes its side. Each transition conserves market exposure.
2. Active funded cash falls by C, exclusive settlement grows by R and insurance falls by I. The common physical vault grows by I. Assignment consumes unassigned reserve and replaces it with an equal protected individual right. Assigned and unassigned are disjoint. An authorized payout lowers settlement and raises cash by the same amount. The receipt's remaining unassigned amount can therefore be zero while payment is still owed.
3. For signed claims T, resources S and journal X the closure posts ΔT = C + D − L, ΔS = C + I and ΔX = I − D + L. The last three components are separately derived insurance, retirement of the uncovered debt and impairment. Thus T − S + X remains zero. Projection and assignment create no new resource. Payout lowers T and S equally. [Independent replay](verify.py) checks the positions and disjoint custody, including the fee sweep. No production indexer journal is implied.

The earlier fully reserved award exception, owner and lock checks, market-specific hold and partial-closure rules remain those of [GPR5](../gpr5/CONTRACT.md). No new scope may draw on an old reserve. A same-source unpaid funding obligation first consumes permissible cash and then offsets that source's historical gain. Ownership aggregation for rounding never authorizes another isolated source to cover it. Host rational entitlements quantify a counterfactual. Exact owner rounding, dust release, joint locks and arbitrary settlement histories remain outside the signed pilot.

## Broader host model

In [the moving-book model](workloads.py) independently track loss recognition, funding and actual transfers. In a complete cross account use the existing market-ID order and one cash balance after reservations. [The Rust test](cross.rs) changes the BTC inputs while ETH is unchanged. Both ETH availability and the composed journal must be reconsidered. A market-local proof cannot assign that wallet.

[Versioned partitions](partitions.py) test a wider **host** hypothesis. For clean isolated rows at entry e and zero initial claims, define open PnL U = q(P − e), pending funding V = −qF. The ordinary debit for these whole amounts is min(free cash, max(0, −V − min(U, 0))). It is computed before assigning positive face U + V + debit.

* A certificate checks a rectangle of possible (P,F). On the loss side require max U + max |qF| < 0. The debit is B − q(P − F). On the gain side require min U > max |qF| and one common winner direction. Those winners first pay max(0, FΣq) in total. Their total face is (P − F)Σq − ΣB plus that payment.
* Check at certification that every member independently has enough cash even at the worst debit and highest maintenance, without relying on a future award. Store separate signed lots and basis sums per side. Invalidate on band exit, membership, unhandled changes, claim or version mismatch. Check all partition identities and sizes. The host knows the entire source set. No external manifest or indexer has authority to certify completeness on a bank.
* A pure cash deposit into an already certified source improves its bound. The last host comparator updates its exact cash total and revision synchronously. This assumes the proof is already bound to that member and unaffected by changes of location. In a real risk index cash additions can move keys. A position-ID partition and a risk tick have different membership rules. A production implementation would need atomic movement and any additional writes measured.
* For arbitrary individual exceptions always reconstruct current health, funding, existing claims, reserved capital and any shared obligations. A certificate over total face and cash still leaves per-owner rounding, award locks, changed winner keys, risk membership and old receipts to handle. It cannot authorize spending on its own.
