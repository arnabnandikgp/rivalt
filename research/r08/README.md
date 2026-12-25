# R08 · Which orders and cash operations finish?

**Keep all three signed execution choices.** Test a diverse 16-vector menu against eight vectors for price-sensitive orders that accept a finite choice. Keep Explicit for a fixed allocation and Strict Best for the bounded search promise. For keepers, prioritize urgent prerequisites among ready jobs, then the oldest ready work. Do not automatically substitute a different signing promise for one that fails.

[Decision record](../../docs/RESEARCH.md) · [Offer results](evidence/execution.json) · [Queue results](evidence/keepers.json) · [Reproduction](METHODS.md)

## Execution under matched offers

There were 3,072 offers per grid, including both sides, sizes 1/4/9/16, 96 deterministic seeds and four quote states. All had a preview. At the second observation the three nominees had 2,141 and 2,868 executable opportunities respectively. All-in regret is the sum in quote atoms **on that policy's fills only**, measured against exhaustive integer allocation among the three at that observation. Missing an order earns no fictitious price saving. The table separates availability and price.

| Policy | Primary fills | Regret | Wider fills | Regret | Wider worse fills | Worst extra cost |
|---|---:|---:|---:|---:|---:|---:|
| Explicit preview winner | 2,078 | 804 | 2,450 | 34,656 | 306 | 758 |
| Strict Best | 1,309 | 0 | 2,364 | 0 | 0 | 0 |
| Preview rank, 8 | 2,141 | 0 | 2,751 | 17,853 | 173 | 590 |
| Preview rank, 16 | 2,141 | 0 | 2,838 | 4,305 | 74 | 312 |
| Diverse, 8 | 2,141 | 9 | 2,867 | 5,838 | 147 | 320 |
| Diverse, 16 | 2,141 | 0 | 2,867 | 2,114 | 60 | 140 |

Worst extra cost covers the wider grid, per order. On the 2,450 wider offers both Explicit and Diverse 16 filled, the latter saved 33,550 atoms in aggregate. Diverse 16 also filled 417 additional offers. It used 46,620 distinct maker-size requests summed across offers versus 29,564 for Diverse 8. That is a work estimate before filtering for eligibility, with no CU claim. Rank 8 was enough on the primary grid. The **post-hoc** wider comparison changes depth, tolerance and price motion together and cannot identify their separate effects.

- Strict Best hit the search limit on 1,093 primary offers including 832 feasible ones. Other misses were 623 economic-limit and 47 unavailable-depth cases. Every committed result matched the exhaustive all-in price here. This establishes neither global optimality nor successful landing.
- In the wider grid, when one maker disappeared, Explicit filled 393 of 654 feasible offers, Rank 16 filled 631, and Diverse 16 filled all 654. Independently moving quotes accounted for all 60 worse Diverse 16 fills and the one feasible miss.
- A fourth, unsigned maker could improve 667 primary offers and make 208 more possible. On the wider grid those figures were 1,070 and 99. No policy executed outside the three. Better discovery can matter even if allocation within the signed set is perfect.

[Generator](execution.py) and [Rust test](route.rs) use flat, overfunded participants, canonical linear marginal prices, finite lot limits and at most two legs. The four updates are unchanged, independent, one unavailable and common movement. An allocation pays one aggregate ceiling fee at two bps. Traders allow three atoms per lot beyond preview and a maximum fee of eight. The wider case sets lane limits to at least 12, allows 20 atoms per lot and multiplies independent changes by four. Diversity first takes the cheapest vector for each distinct combination of active makers, then fills remaining slots by preview price.

The pinned Rust selector checked Strict Best and 22,796 + 38,040 distinct explicit vectors across the offers. Python reconstructed price and feasibility independently. Menus take the best successful authorized vector in the host model, with a nonbinding extra gross limit. Actual [schema-7 menu evaluation](../../programs/clearing/src/execution/menu.rs) also checks domains, account identity, gross limits, publications, tie order and the winning pages. No R08 menu signature, latency measurement or maker profit is implied. These orders are independent snapshots with no inventory carry, failed submission fees or maker hedges.

Earlier [native bursts](../../docs/verification/unified/README.md) measured **18/28** independent pairs and median 158,791.5 CU for Explicit across three funded lanes, versus **0/28** and 312,200.5 CU for Strict Best sharing three nominees. Those are separate experiments. Before choosing a default, compare signed menus at both sizes on identical native arrivals and measure offered-to-finalized fills, all-in costs on common fills, expiry, retries, fees, maker inventory and time to withdraw.

## Keeper ordering

[Scheduler](keepers.py) compares 288 deterministic schedules per rule, 7,200 requested jobs each. Market A has a blocked recovery and market B has an independent claim. Both use shared accounting and vault resources at specific stages. The objective prioritizes independent cash access and urgent work, followed by overall timeliness.

| Rule | Sent by cutoff | Confirmed | On time¹ | Urgent on time / 864 | B withdrawn / 288 | B by tick 14 | A withdrawn / 216 funded |
|---|---:|---:|---:|---:|---:|---:|---:|
| Stop at first blocked job | 4,502 | 4,393 | 740 | 0 | 172 | 23 | 216 |
| Oldest ready | 6,768 | 6,736 | 3,405 | 288 | 288 | 148 | 216 |
| Earliest deadline among ready | 6,768 | 6,728 | **3,563** | 648 | 256 | 146 | 192 |
| Urgent prerequisites, then oldest ready | 6,768 | 6,736 | 3,541 | **648** | **288** | **176** | **216** |

¹ On time counts simulated starts by the target tick. Withdrawals count acknowledgments. In this model every submitted job lands successfully, including late jobs. Deadlines are service targets, never authority to use expired terms. The urgent score counts finalize, takeover and cancel. The last rule was added after the deadline tradeoff appeared. It includes the input refresh needed for finalization.

In 72 schedules A's backing never arrives. FIFO confirms no B withdrawals in these. The recommended rule confirms all 72 B withdrawals and none for A. Across all 288 schedules **464 jobs remain unconfirmed**, including 32 submitted with an unknown acknowledgment at cutoff. A dashboard must distinguish unfunded, waiting for a prerequisite, unknown submission and missed deadline. Stopping observation does not cancel the original.

Vary order pressure 3/12/24, one or three lanes, A ready at tick 0/4/12/never, one to three starts per tick, optional blackout at ticks 2–4 and acknowledgment delay of one or five ticks on selected jobs. A tick is a model step. Per-tick symbolic write sets must be disjoint. Each logical action has at most one submission and successors require its confirmation. The simulation retains memory during interruption. It does not crash a database, emulate a validator or prove exactly-once effects in service.

| Obligation | Responsible actor and completion rule |
|---|---|
| Observe marks and funding | Authorized reporters and funding worker. Track source age and advance one confirmed epoch at a time. |
| Resting orders and cancellation | Order worker or authorized owner. Recheck expiry and risk before constructing an action. |
| Liquidation, collection, receipts | Reconciler discovers eligible accounts, checks full risk and funded receiver state, and confirms each transfer or receipt before proceeding. This full worker remains to be qualified. |
| Default resolution | Guardian and funding sources retain their existing authority. A worker can report missing funding and prepare evidence. It cannot create capacity or lift a hold on its own. |
| Payout and withdrawal | Owner or authorized payment delegate as permitted. The owner authorizes withdrawal. Report a successful withdrawal only after finalized token movement. |

The [current workers](../../packages/services/src) cover funding and orders. A future scheduler must preserve [original transaction recovery](../../docs/application/durability.md), including persisted identity, finalized history, expiry and revalidation. Measure restart with missing history, rejection, contention, repeated priority arrivals and funding still absent before endorsing automation. No new keeper authority or production queue was introduced.
