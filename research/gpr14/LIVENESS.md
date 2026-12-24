# Late writers and progress

The earlier failure arose because every page needed a proposed entitlement using a common denominator. GPR14 keeps current per-page contributions and calculates no individual award before the seal. A changed page loses its contribution. Other pages retain their completed review. A changed mark, funding index or peer input invalidates every page.

## Observed on native Agave

On the 10,000-row activity replay, 250 reservation writes competed with 250 reviews in one burst. Of 250 pages, 246 needed another review. GPR13's fresh comparison saw the same count. Open reservations prevented the decision. After all cancellations, a full review was required. The first late edit dirtied one page and the seal failed. This happened four times. The three intervening reviews each repaired one page and the final repair was in the commit transaction.

The fresh parent trial spent 164,540,588 CU on 1,000 discarded proposal transactions. GPR14 issued no proposal transactions. The four seal attempts still failed and repair still cost work. The GPR14 late-repair group used 19,398,526 CU including the full review after cancellation. The subsequent successful first seal including a final page cost 179,147 CU.

A separate **combined cancellation** trial had 249 dirty pages after the burst. The final reservation remained active until a transaction combined authorized cancellation, review and seal. The transaction consumed 180,131 CU. It closed the race between those three instructions for one pending page. A different dirty page, an unresolved reservation elsewhere or changed prices can still block completion.

## Host service model

[Model](service.py) · [Observations](evidence/service.json). Each turn has a budget of 400 row valuations. Writers go first for 500 turns and then cease. A full restart resets all pending work. The page policy invalidates forty rows per touched page. The row policy invalidates a single valuation. The optimistic writer policy pays for synchronous updates separately. Results are completion turns, not slots.

| Pattern | Restart | Pages | Rows | Writer refresh |
|---|---:|---:|---:|---:|
| Quiet | 25 | 25 | 25 | 25 |
| One repeatedly edited row | 524 | 26 | 26 | 25 |
| Twelve scattered changes | 524 | 502 | 26 | 25 |
| 400 moving changes | 524 | 520 | 512 | 16 |
| 360 changes, miss every eighth service turn | 524 | 522 | 522 | 18 |
| Global revision every seven turns | 521 | 521 | 521 | 521 |

A result above 500 required the writer stream to stop. In the writer column the apparent speedup can come from doing more total work each turn. This model assumes immediately serviceable writes and no remaining orders. It cannot predict actual bank throughput.

## Conditional conclusion

With a valid fixed revision, positive net review capacity, no blocking authorizations, adequate history and an admissible final batch, the pending set can drain. If every seven turns a global input invalidates 25 turns of work, no local repair rule tested here can finish. A stable interval, greater capacity or a proven live repricing method would be required. The 1,200-slot synthetic quote horizon is not an approved freshness policy. A timeout confers no permission to settle.
