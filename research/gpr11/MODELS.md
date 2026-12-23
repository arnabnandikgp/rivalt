# What can finish under continuous activity?

These are host computations and bounded proofs. [The native banks](EVIDENCE.md) measure only the certified group path and signed controls.

## A and B · Revisiting changed work

[Service model](progress.py) · [80 observations](evidence/progress.json)

A turn can check ten rows. An edit invalidates the entire review, its affected page, a contiguous 64-position block or just the affected row. Four modeled page populations split a 3:1 long to short book evenly across two shards per side. The block size is a model parameter independent of the 64 tick cells on a real page. Invalidations coalesce. A keeper works FIFO, finishing the current unit first. The model discards one speculative batch and reconstructs the queue from committed work after a restart. It assumes complete dirty tracking and gives the global control a free reset.

| At 1,500 positions | Whole review | Page | 64 positions | One position |
|---|---:|---:|---:|---:|
| Only market data changes | 150 | 150 | 150 | 150 |
| Same row edited every seventh turn | held | held | 167 | 151 |
| Distributed edit every seventh turn | held | held | 237 | 152 |
| Nine edits per turn | held | held | held | 1,491 |
| Ten edits per turn | held | held | held | held |

Numbers are turns to completion during activity. Held means incomplete after four ordinary scan durations, extended to twelve durations for the nine-edit case. Each run then drained in a quiet window. The ten-edit sequence revisits the preceding batch. It can continue indefinitely. Distributed edits use a stride of 137. The service model assumes that each reviewed term can be revalued under a common live mark and funding index without reading the account again. Saving a previous liquidation verdict would violate this assumption.

With D outstanding checks, I newly invalidated checks and B landed checks of service, the next backlog is at most max(0, D + I − B) for a work-conserving queue. The potential strictly decreases when D > 0 and I < B. No such guarantee follows for unbounded edits, failed scheduling, a missing registry, a write that escapes invalidation or a separate finalization instruction that can itself be outrun.

## C · Exact financial aggregates

[Range index](index.py) · [Results](evidence/index.json)

Consider two longs, one lot each, cash 5 each, at a mark of 100. Add a solvent two-lot short entered at 100. With entries 90 and 110 the long pair owns 10 of gross gain and has a deficit of 5. With entries 100 and 100 both quantities vanish. The signed quantities, aggregate basis and total cash are identical. A signed sum cannot recover a sum of positive parts.

The model uses integral quote atoms. Remove every previously protected award from current trading income. Let q be signed lots, A signed entry notional less current realized trading credit, J the position funding checkpoint plus realized net funding credit, c available funded cash, P the mark and F the cumulative funding index. For an independent isolated scope write

    t = qP − A
    d = qF − J
    a = min(c, max(d, 0))
    y = t − d + a
    Gᵢ = max(y, 0)
    Dᵢ = max(0, d − t − c)
    Rᵢ = a + min(c − a, max(−y, 0))

The first payment a services funding. Any unpaid remainder offsets that scope's gain. Gᵢ is surviving positive face, Dᵢ is residual deficit and Rᵢ is collected cash. For the balanced synthetic book with no starting unallocated pool, sum(Gᵢ) = sum(Rᵢ) + sum(Dᵢ). A cross wallet must first establish its complete cash and liabilities across markets. Never feed its whole cash independently to each leg.

For h(x) = max(0,x), the exact positive face equals

    h(t−d) + 1[d>0]·(h(t)−h(t−d)) + 1[d>c]·(h(t−d+c)−h(t)).

When d is nonpositive the first term applies. In the paid band the result is h(t). Beyond the cash cap it is h(t−d+c). Equality at either breakpoint is continuous. A deficit needs just h(d−t−c). Flat claims contribute constants.

Normalize long and short signs separately. For w > 0, sort h(wx−b) by the exact rational b/w. A prefix below x contributes x times the prefix sum of w minus the prefix sum of b. To select the funding bands, sort on J/|q| and (J+c)/|q|, querying at sign(q)·F. Fenwick prefix nodes each contain the two required price sums. This supports live P and F changes. The prototype uses arbitrary-precision host arithmetic and rebuilds changed 128-row blocks.

* All 5,265 small cases matched direct funding-first arithmetic, including ties, flat claims and zero cash. Across four sizes, 128 static queries and 256 blocked queries matched a separate per-row calculation. Each size made 32 collateral edits on the blocked path.
* At 10,000 rows the static structure stored 247,100 price entries and needed at most 60 prefix evaluations on sampled queries. Each evaluation still includes binary search. The blocked version used up to 1,732 and rebuilt 49,144 entries across the 32 edits. Entry count understates storage since it excludes prefix arrays, funding keys and metadata. These are logical operations. No SVM account fit or CU advantage has been established.
* The index computes the denominator and funding gap. It cannot select counterparties, authenticate omitted accounts, divide an owner's rights between locks, or authorize spending.

## D · What can be deferred

[Ledger replay and receipts](epochs.py) · [Results](evidence/epochs.json)

The [independent P01 ledger](../../tests/reference/ledger.py) supplies positions through the [GPR9 reconstruction](../gpr9/live.py). Each replay compares live gross gain, residual deficit and collection to the block index and checks exposure, claims and physical backing. Two sizes, 500 and 1,500, produced 252 checkpoints including 72 price and index steps, 72 deposits, 72 funding checkpoints, 12 matched reductions, two old-credit payments and eight cache resets. The peer market stays fixed on this host path. At 1,500 the mark of 55 gives a 14,659-atom gap. Repricing to 96 removes the gap without a member update. An earlier snapshot cannot establish that a forced reduction is still authorized.

Once authority, exposure resolution and reserve backing are committed together, later claimant work can use immutable terms. A separate arithmetic experiment interleaves three independently funded award books per size. For generation g with reserve R measured in internal units, gross positive face G and cumulative proved positive face V for an owner, allocate floor(VR/G). When a new scope is processed, credit the difference between the new and old cumulative floors. Never subtract one isolated scope's debt from another. With cleared face C, at most floor(CR/G) is supported by those cleared scopes. A jointly earned unit stays locked until enough contributors clear. Remainder stays reserved until every entitlement has been counted.

At 10,000 rows per book, 15,669 positive source records produced 9,776 owner-generation awards. Forward, shuffled with duplicate deliveries and reverse processing agreed, including the 4,869 internal units of eventual market dust across three books. This tests assignment and lock arithmetic only. It assumes distinct funded books and an authoritative set of contributing scopes. It does not execute three consecutive on-chain defaults.

## Proof scope

[Four Kani harnesses](proofs.rs) check conservative removal, checked addition, complete coverage with at most one separately authenticated exception and strict reduction of dirty work under the stated service condition. Six cover goals ensure the critical branches are reachable. The counter proofs assume the writer supplies correct membership facts and each entrant is credited once. They cannot prove every writer satisfies that assumption, that owners are unique, that the market meets the special shape, or that a transaction will land.
