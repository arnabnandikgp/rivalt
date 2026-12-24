# Effective state versus physical bytes

Every page records its last applied generation. For a market review, the reader starts from physical lots and cash, then replays each outstanding price, funding checkpoint, debit and committed exposure quota in order. It rebases surviving positions at each cut. It does not need an award floor to determine those quantities because award credit cannot fund these synthetic exposures. Each page-local quota must be consumed exactly.

A physical application replays one generation for an entire page and additionally calculates all owner floors, locks and cumulative rights. It verifies the expected next generation, advances the cursor, accounts for materialized amounts and closes the budget only at the last page. Duplicate or out-of-order requests fail with 14016. Permissionless normalization processes up to three pages per client transaction here.

| Continuation model | Evidence |
|---|---|
| Normalize every page first | Signed 10,000-row control. G2 reads cost 18,631,163 CU. |
| Read virtual state | Signed 10,000-row control. G2 reads cost 45,175,493 CU while all G1 pages were pending. |
| Normalize on write | Untouched-page writes failed. Applying a page and calling the unified route planner together succeeded. |
| Hybrid | Two of thirteen pages caught up first. Reservation edits and a qualified older credit were exercised before full catch-up. Remaining work finished later. |

The two 10,000-row schedules produced identical economic hashes. Leaving G1 pending through G2 cost an extra 26,544,330 CU in review. Early normalization shifts the work ahead of G2 and can delay the second commitment. A future implementation should prefer background progress and preserve the ability to reconstruct a page when necessary.

Normalizing a page before a trade makes the user or keeper pay for up to 40 positions. [The integration control](INTEGRATION.md) measured this directly. Reducing page width may reduce a user's catch-up cost while increasing directory width and commit work. No production read path may use stale physical quantities as current margin or exposure.
