# GPR9 · Progress after a recorded default

**Decision. Retain the release waterfall. Carry the separate current-state reopening check and deterministic, fully insured steps forward as research candidates.** The first works even when no individual receipt has been processed. The second requires both a solvent receiver and drawable insurance. Neither creates capacity in an exhausted market.

[Signed runs and reproduction](EVIDENCE.md) · [Prior crash](../gpr8/README.md) · [Current-state check](reopen.rs) · [Independent ledger](live.py) · [Decision](../../docs/DECISIONS.md)

## What changed

[GPR8](../gpr8/README.md) could transfer the positions before recording the second default. Here a fresh local market **records the second default first**. A capital provider or a second keeper can arrive later. The research path can return settlement policy to Normal in two ways.

1. Recover with capital. Transfer the two distressed long groups and the original receiver R to a funded second receiver. Current marks and funding determine the loss on each complete transfer. An authenticated case records the completed prefix. The second receiver, earlier generation, fee counters and risk pages are clearing accounts.
2. Recover with no transfer. Before any transfer, prove all current obligations covered after a price rebound. The original observation stays in the case. It cannot justify liquidating a recovered position. No fee, insurance, custody or user position changes in this branch.

Both paths require a fresh, complete financial check before reopening. The check rejects a new deficit even after all scheduled transfers succeed. The prototype keeps a hold if a rebound happens **midway** and any remaining task can no longer execute. A fully general design must also reclassify such tasks from current evidence.

## The 1,500-position test

The count refers to the two grouped sides. There are additional explicit sources. The first recovery G1 at 88 has a 3/4 award ratio. The second shock G2 leaves 1,125 debtor positions in two risk cells and one additional distressed receiver R. Total distressed exposure is +2,251 lots, with 59,624 atoms of available debtor cash and 14,659 missing at 55. The cross wallet has a separate BTC leg and a solvent one-lot exposure in the affected market.

The earlier maker receives its award after closing, and the eligible flat creditor receives 3 protected atoms during G2. Another 9,000 atoms already belong to 375 short holders. They cannot be used to finance G2.

| Committed step | Mark | Lots transferred | Principal collected | Draw | Distressed sources left |
|---|---:|---:|---:|---:|---:|
| First long cell | 55 | 575 | 13,201 | 5,774 | 552 |
| Second long cell | 56 | 551 | 12,673 | 4,959 | 1 |
| Original R | 55 | 1,125 | 33,750 | 3,375 | 0 |

The independent receiver commits 22,510 atoms. Its new signed basis is 124,356. The transfers collect 59,624 and use 14,108 in insurance, creating 73,732 of ordinary settlement backing. Holding the second price at 55 instead would use 551 more insurance atoms and give the receiver a 551 lower basis. Timing transfers economic risk. The approved experimental priority is shard 0, shard 1, then R. This fixture never sorts by live profitability or lets a keeper skip the next group.

**The original capital constraint remains binding.** G1 in the original bank uses 375 atoms and exhausts the gross epoch cap. A 14,659 top-up brings physical insurance to 14,667. The first transfer still fails. The two funded variants instead begin with a different cap of 15,042 and 8 fewer atoms of first borrower principal. Their G1 spends 383, leaving identical G1 awards and 14,659 of draw allowance. No top-up resets the cap. All these quantities are local fixtures.

## State machine and progress argument

```text
Normal G1 -> recorded G2, policy revision 4, cursor 0
  0 -> 1  complete eligible shard 0, insurance and receiver admission
  1 -> 2  complete eligible shard 1, same receiver, live financial check
  2 -> 3  insured takeover of the identified R and generation
  3 -> Normal G2, revision 5     if complete current review passes
  0 -> Normal G2, revision 5     in rebound variants only, with source recheck
```

Each arrow is atomic. The three transfer instructions can also commit in a single transaction. The [cursor](steps.rs) and financial mutations share that commit. Stale sequences, missing witnesses, incomplete coverage and failed transactions leave the last committed state intact. Cursor 3 still means pending. Committed lots and membership totals must match the recorded wave. The same hold blocks ordinary claim payments across settlement shards. This experiment has one shard for settlement and two shards for risk.

For a stable, fully serviceable task list, the remaining transfers plus the final review give a decreasing integer measure. Each accepted step strictly decreases it. Under current input availability, sufficient funding, a willing eligible receiver, fair transaction inclusion and a keeper that continues submitting correct work, this instance needs at most three successful transfers and one review after preparation. There is no wall-clock bound. A new default, insufficient capacity, changed membership, a mixed unresolved cell or a missing cross input can prevent that premise from holding. A timeout never authorizes payment.

On the signed path the keeper rereads progress between draws. It uses the known account list for this market. The host drops cached state and resumes from committed financial state. Neither exercise qualifies operational recovery from a validator outage or ambiguous RPC confirmation.

## Why the reopening check works on this book

For a position with signed lots q, collateral c, signed basis B, realized net claims u and checkpoint J, let W = B − c − u − J and Y = P − F. Equity is qY − W. Check insolvency using equity. Maintenance eligibility alone does not prove a deficit. A positive aggregate can hide a negative member.

* Authenticate market, domain, policy revision, snapshot sequence, G1 and G2 records, four fee counters, the settled resources, and all four page addresses. The surviving source count must equal the sum of the signed counter deltas plus the settlement correction. The first receipt adds one new receiver and removes its group. The second adds no new source. Closing R removes one more. There must be exactly one separately evaluated two-leg wallet. Require no outstanding cross holds, no active wallet liquidation session, and fresh valuation of both legs.
* For each surviving cell enforce its generation where a transfer was recorded. Use exact equity on singletons. For larger long cells require Y at least the upper bound on all keys, and for shorts require Y no greater than the lower bound. Sum Q, W, funded C and membership from the authenticated cells. Check net Q plus the wallet's target quantity equals zero.
* Signed active claims in a cell are QY − W − C. Add the wallet's target claim once. Require the result to equal the ordinary pool plus the protected G1 budget less actual redemptions. The unassigned amount alone misses awarded but unpaid balances. Check insurance allowance, source backing, custody and no pending dust or refund in this specialized class.
* The G2 cells have strictly negative equity for every member at close. Their receipt claims are exactly negative draws. Until materialized, these offset the corresponding positive insurance adjustments. The individual R closes with its own exact insured deficit. Each member processed later removes its negative receipt claim and records the matching negative write-off. These identities justify checking active claims against settlement on this book. Positive residuals, fractional refunds and other debt journals need additional terms.
* After the last takeover a separate mark of 40 puts the new receiver underwater. Both funded banks stay pending. At 96 the check advances the policy and risk sequence. A new ordinary fill then changes B's short from 1,877 to 752 lots and opens a 1,125-lot maker short. B pays 22 fee atoms and realizes a 9,000-atom trading loss. The 1,500 historical positions are processed afterwards.

## What can still delay a solvent market

A rebound to 70 leaves one two-lot long with 22 cash and a 14-atom gap. Its key is 77. All other grouped longs have key 65. At 78 nobody has negative equity. The broad tick [61.5,82) still straddles 78. The full-tick proof waits for 82 or higher, tested at 96.

The [optional tighter bound](envelope.rs) records the largest bucket touched in each long cell since it was last empty. For width d, lower edge L and a long with q > 0, compute

```text
bucket = floor(256 (W − qL) / (qd))
peak   = max(peak, bucket)
edge   = L + ceil((peak + 1)d / 256)
```

Ceiling is in accounting subatoms. The witness includes every incoming and changed member, even on same-tick updates. Arithmetic uncertainty uses bucket 255. Removal may leave a conservatively high value. Only an empty cell may restart from zero. G1 collection changes basis and cash equally on the long side, preserving W. Short winners move differently and use the broad bound. The new layout adds 64 bytes to each page. It is a fresh-bank experiment with long-side tightening on page zero only. It cannot read old pages as if their bounds were initialized.

On fresh 1,500-position banks, both readers refused at 70. The tighter writer produced peak bytes 193 and 43. The larger edge was 77.03515625. Clearing proved solvency and reopened at 78 with no insurance draw, transfer or change to balances. The broad reader refused at 78 and reopened at the next sampled mark, 96. Median long-fill cost increased by 909 CU. This improvement is specific to the demonstrated layout and membership history.

## Recommendation and boundaries

Keep a durable record of the original event, the committed steps, and a separate live solvency check. Reuse authenticated position coefficients across price and funding changes. Refresh changed membership locally. Service dirty work fairly, and never treat an old solvency bit or empty queue as proof of current solvency.

The prototype assumes the GPR7/GPR8 book, historical conversion rules, two long groups, one specific R, one new receiver, page zero, known offsets, whole-atom losses, one protected generation and one uncomplicated cross wallet. The counters are valid for the exercised writers. Before wider use, qualify every financial writer, all live and flat sources, late obligations, multiple holds, repeated and partially recovered generations, cross attribution, exact fractional entitlements and a bounded fallback for ambiguous or stale bounds. The witness cannot authorize arbitrary membership omissions or replace that work. No generalized ADL, new insurance policy, loss mutualization, public deployment or production schema migration is proposed here.
