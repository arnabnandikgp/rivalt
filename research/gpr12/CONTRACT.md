# What the GPR12 bank accepts

[Decision](README.md) · [Measurements](EVIDENCE.md) · [Models](MODELS.md)

This is a disposable descendant of [GPR11](../gpr11/README.md). The research assembly pins the clearing writers to the same release control. There is no migration, upgrade, release ABI, production guardian authorization or change to the agreed financial policy here.

## Separate two decisions

First pursue ordinary resolution, available insurance under its current draw limits, and genuinely funded receiving capacity. Recheck the live deficit. A clearing pool with no available funds cannot establish insolvency. A rebound, newly available capital, a changed policy or an unverified obligation changes what can be executed.

1. **Exposure.** In the exhausted test book R and the older longs must exit. Reduce equal opposing lots at the same current mark, consuming existing exposure before the single newer short B. Leave one short against X's long. No owner-address sort decides whose hedge closes. No age tie crosses the boundary. This is the previously studied emergency policy under a market guardian. There is no general search over receivers, partial transfers or tied vintages here.
2. **Loss.** Revalue every participating financial scope at that cut. Never treat a prior award as a new gain or finance a loss by taking another isolated scope's deposit. Allocate collectible resources proportionally over current eligible face, flooring once per owner in internal units. A funded receiver can remove the need to force healthy exposure out. Merely changing the price used for closure cannot supply missing cash.

Safety requires one coherent commit of the exposure changes, financial terms, funded allocations and protected rights. Lazy projection is valid only after that commit. The bank reuses the parent authority, live mark, exhausted funding journal, full wallet, fee-counter, risk, census, backing and claim checks. The two mechanisms are logically separable even when the bank commits them together.

## What a certificate says

Four cells cover older longs and shorts on two shards. The ordinary fill path can raise a conservative count only for a position meeting the parent class tests. An exit that might have been counted first removes one from the lower bound. A rewrite can therefore leave the count too low. This favors a hold over paying on incomplete evidence.

GPR12 adds 193 bytes to each experimental risk page, taking it from 4,657 to 4,850 bytes. Six 32-byte margin addresses and an overflow byte precede the existing sequence. The [writer](discovery.rs) appends distinct hints for the two trial variations at entry. The keeper reads four pages and derives the extra accounts using the hints, with no fixture holder list. It repeats discovery after the live cash releases. Hints cannot authorize a cut. A stale list, overflow, an uncovered writer or conservative undercount can still require rediscovery or keep the hold. The client stops on overflow. The bank has no complete fallback directory.

The [exact path](exception.rs) uses mode 2 and repurposes the cursor as a count of up to six additional sources after the fixed 20 remaining accounts. This count is independent of the number of hints on an individual page. Clearing authenticates distinct margin, isolated position and execution record triples. It reconstructs the canonical address, membership and old financial state. It admits two documented cases.

* A one-lot old short on an alternate margin root cannot be a counted root-33 short. A canonical sibling address must be present as a witness even if empty. A live sibling must be an authenticated older short. The bank excludes the late owner and multiple alternate shorts from one owner. The explicit receiver, B and full cross wallet remain separate.
* A cold one-lot canonical long entered at 120 with 56 to 58 cash after the entry fee cannot belong to the 55-cash class. Its effective cash after the first cut at 88 is 24 to 26. The bank checks the per-shard increment against actual cell cash and coefficients at retirement. Native positive trials used 56. Other values in the code are arithmetic coverage only.

For population N, lower bound L, true class size C and E distinct authenticated outside positions in a cell, the premises imply L ≤ C ≤ N − E. Equality L + E = N pins C and excludes omissions. Across short cells the code permits exactly one further uncovered member. The parent validates and removes B in the same atomic operation before retirement. B has multiple lots and cannot be a counted old short. The two shard totals, exposure, cash and coefficients must still match. These arguments depend on correct, complete writer accounting. They give no automatic repair if an actually ordinary member lost its count.

The signed negative cases include a missing tail, duplicate address, substitution of a counted long, stale risk, recovered receiver, absent required financial inputs and a repeated seal. For missing fixed inputs the GPR12 harness keeps the layout width constant by substituting an unrelated read-only address. The maximum case also declares seven on the six-source payload and checks the capacity refusal. No claim is made about settling seven actual exceptions.

## Owner rounding and separately locked claims

In this book each old short has one equal unit of gain per lot. Let P be the new funded pool in internal units and L the number of positive lots. Two old shorts belonging to one owner have joint entitlement floor(2P/L). Two source floors sum to 2 floor(P/L). Writing P = aL + r shows that equality holds exactly when 2r < L. The [guard](partition.rs) uses r ≤ floor((L − 1)/2) to avoid an overflowing doubling. Both old positions close fully. Their first-generation rights are already exactly 24 atoms each.

In the 500-position paired trial with one extra deposited atom, L = 752. At mark 45 the pool is 19,918 atoms and r = 432 in internal arithmetic. An extra internal unit belongs to the owner. The bank holds with 6012. At 55 the pool is 19,908 atoms and r = 112. The source floors now agree and both accounts resolve. Waiting for a convenient mark is not a completion strategy.

The smallest example is two one-unit faces for one owner in a three-unit book backed by two units. The owner gets one, while two independent floors give zero. If only one source is clear, the existing arithmetic supports zero from that source alone. Carry must remain reserved until contributor eligibility and release rules are known. Selecting the destination for that unit when the two scopes have different locks needs a decision before any integration. This branch authorizes no transfer between them.

## Independent conservation checks

[Replay](replay.py) reconstructs the first shock with P01 average-entry legs. Additional cash on the chosen cold longs survives the identical, fully funded 32-atom first debit. It is added to both custody and the reconstructed G2 opening balances. The ledger mirrors each release from B to free margin. It collects the wallet's target loss once, leaves unrelated funds intact, matches exposure at the mark, retains locked fractions and reconciles claims again after payment.

At the cut the three journal effects are the negative write-off, the reduction of current profit claims and the negative transfer of market dust. If gross gain G equals collections R plus deficit D and awards total A, their sum is −D + (G − A) − (R − A) = 0. The replay checks zero net signed exposure, disjoint funded balances against the vault and T − S + X = 0. Old reserves and market dust are distinct. Payment exchanges settlement allocations for funded cash. It creates no new entitlement.
