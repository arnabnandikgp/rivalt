# Separating review, application and acknowledgement

The [program](bank/src/lib.rs) is a standalone local journal linked to the unmodified unified financial core. It retains GPR14's 32,768-byte directory and 9,600-byte review pages. The root still serializes changes of market inputs, review contributions, generation commitments and final accounting. Its 48-byte entries begin at byte 1,920. At 25,000 rows the 625 entries end at 31,920. The experiment caps admission at 25,000.

## Why four rows

Each existing page holds forty positions. A possible shared owner spans two short rows in a four-row group. Splitting that group could issue two separately floored awards or release an old lock too soon. Individual application would need an authenticated owner contribution list, completion accounting and a canonical destination. The four-row choice keeps the known group intact. General owners need a different representation.

| Alternative | Evaluation |
|---|---|
| GPR14 full page | Signed reference, one acknowledgement per page |
| Smaller review pages | Directory cost at 25,000 would be 76,920 bytes with 16 rows or 301,920 with four, before alignment. A new directory is needed. |
| Single position | Correct for some independent positions. The joint-floor example prevents applying it unconditionally. |
| Background application | Signed page-local updates with separate fee payers and a read-only root, followed by accounting. |
| Forty-row review with variable application | Signed 4, 8, 16, 20 and 40-row updates. The directory stays unchanged. |

## Page-local changes

| Byte range | Purpose |
|---|---|
| 64–71 | Fully acknowledged generation |
| 72–79 | Ten-bit mask for the next generation |
| 256–9,215 | Forty unchanged 224-byte records |
| 9,216–9,325 | Five slots of eleven two-sided eligibility prefix pairs |
| 9,344–9,439 | Six signed page totals for awards, locks, two closed quantities, owner carry and collections |
| 9,440–9,503 | Current price anchor and three contribution slopes |
| 9,504–9,551 | Risk bitmap, revision, generation, sequence and price |

Four prefix slots may still be in use when the next review starts. A fifth slot permits a new review without overwriting any committed prefix. The root still has four generation records. The prefix is computed during review before any award calculation. A fresh review replaces the open prefix only.

The [application instruction](bank/src/slices.rs) takes the page, epoch and contiguous group range. It checks identity, revision, sequential epoch and a disjoint mask. The two end prefixes identify its exact quota. It updates physical rows and accumulates the six totals locally, increments the page sequence and marks the range complete. A repeat fails. No market write occurs in an independent application transaction.

Acknowledgement applies any missing ranges, reconciles both page quotas, transfers totals to the matching market record once, advances the page cursor and clears its local counters. At completion the bank checks collections, matching exposure, residue and funded backing. A page with every bit set still requires acknowledgement. This intentionally separates expensive parallelizable work from the shared journal update.

## Writer and reader rules

A later review skips already applied groups while consuming their exact prefix share. A virtual read cannot skip any intervening generation. Normal test financial edits require a completely acknowledged page. The narrower unified route requires a current group for both participants and checks the page sequence. Its two rows share the group. Risk stamps bind the input revision, generation, page sequence and mark. A missing, changed or expired witness requires refresh before reliance.

A market with a missing page or unsupported identity stays pending. The program has a fixed membership directory, a synthetic market authority, test transfers and a local 1,200-slot quote deadline. There is no token custody, production oracle, general holder registry or permission to lift a release hold.

## Alternatives beyond this layout

A sharded directory could keep independent page acknowledgements and aggregate only reconciled shard totals. A tree could carry ordered capacity and required prefixes, with sums at parent nodes. Either must preserve age order, completeness and atomic revision checks. Updating ancestors for every trade could recreate the same shared write. These are unmeasured designs. The measured concurrency claim concerns only page-local work and [native queue observations](OPERATIONS.md).
