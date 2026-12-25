# R04 · Liquidation liquidity and backstop inventory

**Decision — modify.** Improve receiver selection first. Advance a voluntary backstop exit to implementation review, preferably in the same transaction as a known next takeover. Keep the transfer at the risk mark, current insurance rules, scoped holds and emergency ADL. Assign **zero guaranteed capacity** to a future voluntary trade.

An exit can make room when even perfect assignment of the available receivers cannot. The four lots sold still sit with a maker. In the example below, the receiver ends with ten lots after starting with nine. No new capital was added between the two transfers. The venue still needs someone funded and willing to hold the risk.

[Decision criteria](PLAN.md) · [Architecture, alternatives and implementation handoff](DESIGN.md) · [Methods, tests and reproduction](METHODS.md) · [Economic decision](../../docs/DECISIONS.md#26-december-2026--r04-voluntary-exit-experiment-only)

## What changed the result?

Across 14,400 paired synthetic books, both victims needed a whole transfer. Every policy faced identical starting capital, prices, depth and positions within each book. The caller can change its choice of receiver without a program change.

| Caller policy | Both transferred | Lots taken | Exits | Lots traded out | Marked exit cost in atoms |
|---|---:|---:|---:|---:|---:|
| First feasible receiver | 4,368 | 65,526 | 0 | 0 | 0 |
| Best fit by funded room | 4,806 | 68,076 | 0 | 0 | 0 |
| Sell early | 5,949 | 74,901 | 6,760 | 22,940 | 363,590 |
| Sell only for known demand | 5,949 | 74,901 | 1,143 | 3,823 | 51,808 |
| Require no net inventory increase on the pair¹ | 5,353 | 70,637 | 547 | 2,632 | 36,803 |

¹ Exploratory owner constraint. [All groups and examples](evidence/compare.json)

Best fit reached the exhaustive no-sale ceiling on these two-wave books. It can fail on three. With limits six and four, arrivals of two, four and four fit if the two-lot arrival goes into the six-lot lane. Assigning two to the smaller lane strands the last four. A keeper should use current funded room as a heuristic.

Demand-triggered exits added 1,143 completions beyond any assignment, including 609 long and 534 short. There were **zero** additional completions without quotes, 360 with depth three and 783 with depth ten. Early selling spent money in 5,617 books without adding any lots over fit. Demand had 85.8% lower total cost at the same two-wave completion count. This result assumes an unchanged opportunity across the two decisions.

## What happens if the market moves?

In [1,440 paired timing paths](evidence/timing.json), depth can disappear, a second maker can arrive, the debtor can recover or the mark can move further against both accounts. Each row partitions the same paths across the first three outcome columns. The last columns measure separate consequences.

| Policy | Second transfer | Debtor recovered on its own | Still waiting | Receiver at or below maintenance | Insurance used in atoms | Marked exit cost in atoms |
|---|---:|---:|---:|---:|---:|---:|
| Hold | 0 | 288 | 1,152 | 288 | 0 | 0 |
| Sell early if possible | 1,250 | 48 | 142 | 408 | 750 | 15,490 |
| Act on demand and retry | 1,060 | 96 | 284 | 384 | 1,500 | 23,780 |
| Wait one period for competition | 300 | 288 | 852 | 288 | 4,500 | 5,100 |
| Apply an extra downside check¹ | 660 | 192 | 588 | 336 | 1,500 | 14,100 |

¹ Exploratory, selected after observing the shock. Early selling also gets a favorable assumption here. Its fixed four-lot sale is exactly sized for the eventual arrival.

- Early action completed 190 transfers that demand missed. Waiting left a debtor unresolved in 568 cases where acting on demand did not. Waiting was cheaper in 120 paired completions and avoided 192 immediate transfers when the debtor later recovered.
- Acting on demand put the receiver at or below maintenance in **96 cases** where holding kept it healthy. At a mark of 835, holding nine leaves equity 437 against maintenance 375.75. Selling four at 919, paying one and taking five at 920 leaves equity 347 against 417.50. Conversely, holding can leave the original debtor with a larger deficit. Count both sides.
- The extra downside check reduced receiver breaches by 48 compared with acting on demand but left 304 more debtors waiting. In this grid the receiver's aggregate negative equity fell from 11,616 to zero, while unresolved debtor deficits rose from 84,900 to 171,300. No single cutoff is justified by these paths.

The [directed cases](evidence/scenarios.json) show the boundaries. A five-lot victim at 880 needs 75 of cover. With 74 its market remains held after default detection despite a prior sale. With 75 and enough receiver margin the transfer consumes exactly 75. In the two-market run the unrelated market still completes and an outside deposit withdraws intact. A separate owner sells all nine after effective notice, settles its remaining debt and withdraws 1,191 of 1,202. Those lifecycle results are reference-model evidence.
## What actually ran on Solana?

Four fresh, local Agave 4.2.2 banks ran signed schema-7 transactions with synthetic assets. The [unmodified control](evidence/control.json) took nine lots, refused five more against the same ten-lot cap and refused an ordinary backstop order. The candidate reproduced those outcomes. It rejected a different signer, increasing inventory, flipping direction and one-atom-tighter all-in terms. One independent maker, one receiver, no new deposit.

| Finalized action | Bytes | Keys | Writable | Compute units | Network fee in lamports |
|---|---:|---:|---:|---:|---:|
| Control takes nine | 895 | 22 | 13 | 55,997 | 5,000 |
| Control refuses five | 895 | 22 | 13 | 26,274 | 5,000 |
| [Separate long sale](evidence/split.json) | 1,185 | 25 | 10 | 150,819 | 10,000 |
| Subsequent takeover | 895 | 22 | 13 | 63,229 | 5,000 |
| [Long pair, stale second instruction](evidence/atomic.json) | 1,538 | 34 | 17 | 164,696 | 10,000 |
| Long pair succeeds | 1,538 | 34 | 17 | 214,048 | 10,000 |
| [Short pair, stale second instruction](evidence/short.json) | 1,538 | 34 | 17 | 165,271 | 10,000 |
| Short pair succeeds | 1,538 | 34 | 17 | 214,988 | 10,000 |

The pair uses two existing-style instructions in one v1 signed message. It fits the project's [4,096-byte v1 transport](https://solana.com/upgrades/larger-transaction-sizes), 64-key and 1.4M-CU envelope for these accounts. A stale receiver sequence failed instruction two with 6023 and reverted the voluntary fill and trading fee. The network fee remained due. With the advanced sequence the transaction committed both. Separate execution exposes the owner to a paid sale even if the next takeover becomes ineligible.

At an entry of 100,000, both victims retained 10,500 per lot after fees. An 8,000 move against them left 2,500 per lot, below maintenance. The nine-lot transfer put 72,000 into settlement and returned 22,500. After the next five, settlement was 112,000 and returned funds totaled 35,000. The insurance vault stayed at one atom.

| After both actions | Long | Short |
|---|---:|---:|
| Independent mark | 92,000 | 108,000 |
| Trade for four lots | Sell at 91,999 | Buy at 108,001 |
| Receiver / maker / opposite trader lots | +10 / +4 / −14 | −10 / −4 / +14 |
| Receiver trading loss / cash fee | 4 / 74 | 4 / 87 |
| Receiver final cash / eligible equity | 109,926 / 109,922 | 109,913 / 109,909 |
| Required initial margin plus stress | 92,002 | 108,002 |
| Pending fees including 560 at entry | 634 | 647 |

All 29 financial checkpoints and 30 labeled transaction outcomes matched the [checks](verify.py). The pure Rust comparison matched 39,600 inputs, and two bounded arithmetic proofs passed. See [methods and limitations](METHODS.md) and [program hashes](evidence/native.json).

## What this settles

The optional exit clears the [predeclared feasibility criteria](PLAN.md) for implementation review. It produces a genuine additional whole takeover in both directions within a single signed message. It cannot restore capacity when the receiver is already distressed, depth is absent, the owner declines or the resulting position cannot pass admission. It cannot pay a deficit by moving inventory.

The remaining commercial question is who will commit and recycle capital at these terms. At a flat price with no other income, the long example costs the consenting lane **78 atoms before carry, hedging, funding and network costs**. No participant has agreed to bear that cost. [Participation thresholds and release gates](DESIGN.md) explain what would change this judgment.

Keep the protocol control in place. Review the keeper improvement separately from the optional owner instruction. The next architectural question is how a held market returns to normal when funded transfer and the existing full-pair fallback are exhausted. R04 leaves that question to R05.
