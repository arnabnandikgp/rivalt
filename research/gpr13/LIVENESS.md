# Work that survives a change

**Discovery works in a closed book. The plan can still starve.** A keeper needs a current review and a way to finish before a relevant writer invalidates the decision.

## Observed on the signed bank

During the first review, a new quote invalidated two pages. A reservation then dirtied a reviewed page. Another process found the remaining work. Replacement, cancellation, a second placement, expiry, a cash release, a deposit and a reduction on the same page required one more page review. After a speculative proposal on the first page, a deposit on the last page invalidated it. The premature seal failed. Rechecking that last page restored eligibility to plan.

The [additional active trial](evidence/native.json) began from the same fully varied 10,000 positions. A burst contained 250 independently signed review transactions and 250 reservation writes sharing the root. After the burst 248 of 250 pages needed review again. Repair took 124 transactions and 13,428,814 CU. Outstanding reservations prevented a proposal. Clearing all reservations dirtied all 250 pages.

We then repeated this schedule four times.

1. Finish the review and stage 250 plans.
2. Place one reservation on a reviewed short. Exactly one page needs another review. The prepared page count falls to zero.
3. Attempt the seal. It refuses with 13008. Cancel the reservation.

The four discarded plans cost 164,540,588 CU. A single-page edit can affect global face, available resources or prior eligible lots. This implementation conservatively discards all proposals on every edit, including a reservation that is later cancelled. The first round needed a full review. Each subsequent round needed just one page rechecked. With the edits stopped, both generations reached the same row digests and financial totals as the original book. Activity raised measured lifecycle CU from 123,007,869 to 328,892,174. That includes the burst, repair and diagnostic refusals.

The schedule is reproducible, the number of pending pages after a concurrent burst is order dependent. A further last writer can always repeat this schedule. A cheap root commit and efficient revaluation of one page are therefore insufficient for a progress guarantee. The global root is also a common writable account. The local queue trace establishes landed work in this workload. It cannot establish parallel scaling.

## Service comparison on the host

[The model](progress.py) serves ten pages per turn for a 250-page book. Writers act first for 500 turns, then stop. Each turn can spend unused service on the next phase. The last work unit and commit are assumed atomic, an optimistic condition. Numbers above 500 mean the policy needed quieter conditions. A turn is a model unit with no conversion to a slot or CU.

| Pattern | Restart all | Exact page review and full plan | Commit ratio and defer receipts | Also make writers refresh pages |
|---|---:|---:|---:|---:|
| Quiet | 50 | 50 | 25 | 25 |
| One hot page each turn | 549 | 525 | 26 | 25 |
| Nine rotating edits | 549 | 525 | 241 | 25 |
| Ten at the review frontier | 549 | 525 | 25 | 24 |
| Ten one turn behind | 549 | 549 | 524 | 24 |
| Nine with each eighth service missed | 549 | 545 | 520 | 27 |
| Reprice every seventh turn | 546 | 546 | 521 | 521 |

The phase of the same ten writes changes the outcome. Touching already pending pages adds little work. Touching newly reviewed pages can replace every completed unit. Moving refresh to writers includes extra writer work outside keeper service. It cannot solve repeated global repricing here.

## What to test next

If review can establish live solvency, exact collections, the eligible age cutoff and all survivor health constraints, a commit might reserve the entire budget and freeze the ratio before computing individual floors. [The host prototype](deferred.py) preserves the tested outputs. A protocol must still prove total backing, exclusive ownership, exact protected locks, the fate of rounding dust, inputs for a second event and the right to operate on unprojected positions. It must find and price those conditions without another global pre-commit walk.

An alternative is to classify writers by their effect, so a changed reservation can block finalization while leaving an unrelated financial proposal valid. This only works if execution, cancellation, expiry and changes to funded eligibility are all covered. Unconditionally ignoring order edits would be unsound. If a stable interval is required, specify which actions remain available and who bears the cost before considering a policy change.
