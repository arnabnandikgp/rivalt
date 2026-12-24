# Incremental review and writer cost

A review consumes up to two pages per signed transaction in the primary suite. The client restarts discovery from the root with a [fresh process](../../tests/rpc-contract/gpr14-discover.mjs). Account ownership, page address, root, page ordinal and review status are checked on chain. The review state is authoritative for this fixed population only.

A permitted writer checks the page sequence and that its last applied generation equals the committed generation. During review it subtracts the page's old contribution once and marks the page pending. Later writes on that pending page coalesce. Updating the market quote resets all contributions. The system cannot assume that an unchanged cash balance implies unchanged dependencies.

The signed fixtures exercise placement, replacement, slot-based expiry, cancellation, cash movement, matched reduction, peer and index changes, voluntary transfer, additional insurance and one earlier credit. These are simplified test instructions. The release reservation control separately checks twelve host transitions. A release integration would have to cover every real order, funding, portfolio, fee, maker, receipt and liquidation writer.

## Alternative work placement on identical inputs

[Host comparison](service.py) starts with 10,000 rows, applies 142 cash edits over 32 rounds and changes mark and index three times. Every round checks a fresh valuation. The optional class model starts with groups of eight or more equal keys, evicts any edited member and handles all other positions exactly.

| Varied rows | Full recomputation | Page replacement | Individual replacement | Maintained classes and exact tail |
|---:|---:|---:|---:|---:|
| 0 | 320,000 | 34,640 | 30,117 | 319 |
| 5,000 | 320,000 | 34,680 | 30,117 | 15,235 |
| 10,000 | 320,000 | 34,520 | 30,117 | 30,117 |

These are modeled post-initialization term evaluations. Building the map, storing dependencies, deleting membership, validating identities and computing owner results cost additional work. The model recomputes totals independently for comparison. The native programs used zero classes. No signed saving for an index is claimed.
