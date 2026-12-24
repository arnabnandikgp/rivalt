# GPR12 · What if some positions do not fit?

**Keep GPR as the candidate financial recovery architecture. Make aggregate certification optional. Keep release recovery and ADL available.** We can now settle the exact single unusual root that kept GPR11 pending. We can also settle a large book when one identity and one financial amount differ. There is still no complete on-chain recovery procedure for an arbitrary book.

[Signed evidence and commands](EVIDENCE.md) · [Contract](CONTRACT.md) · [Host models](MODELS.md) · [Alternatives](ALTERNATIVES.md) · [Decision and next work](DECISION.md)

## What changed in the signed bank

At **10,000 grouped positions**, the emergency instruction covered 9,998 sources by class and two individually. An older short used a different margin root and a cold long had one more funded atom. A receiver, late short and two-market cross wallet remained explicit. The keeper discovered the two additional sources from four experimental risk pages. The bank authenticated the supplied accounts against the current book.

The cut matched 15,001 lots per side at the live mark of 55. It collected 397,533 atoms toward 495,066 of new gain. The 97,533-atom gap reduced new profit entitlements. All 60,000 prior award atoms stayed separate. The extra atom increased collections and reduced the deficit by one relative to [GPR11](../gpr11/EVIDENCE.md). This required forced reductions of 2,500 old shorts and part of a newer short. Removing bankruptcy pricing does not preserve every hedge.

| Signed case | What happened |
|---|---|
| 500, one alternate root | GPR11 held. GPR12 settled 499 certified sources plus one exact source, with identical event bytes to the canonical outcome. |
| 500, one extra funded atom | The new deficit fell from 4,909 to 4,908. Whole payments increased by one atom. |
| 500, two roots for one positive owner | At 55 the independent floors agreed with the owner floor. With the extra long atom and mark 45 they lost one internal unit. The bank held until the live test at 55 produced exact equality. |
| 500, six extra longs | The commit used 59 keys and 233,522 CU. A declared count of seven was refused. |
| 1,500 / 5,000 / 10,000, two exceptions | Commits used 48 accounts, 1,869 bytes and 179,992 / 179,821 / 180,494 CU. All three replays include individual projection and owner payment. |

**Correction to the previous interpretation.** GPR10 can restart after a holder-page change. A reset with mode zero must supply the stored cursor of ten. Resetting from zero failed as before. The successful signed retry rescanned every position. This changes the quiet-market conclusion. It leaves the problem of continuous activity open.

## What the experiment does not settle

The directory contains hints. It is neither a complete registry nor a general recovery queue. A stale entry, a conservative undercount, a different funding profile, a joint rounding unit or too much exceptional work can keep the market pending. These research markets still refuse resting placement. Most heterogeneous states, moving funding and reservation changes were tested only as host arithmetic or service models.

The host runs also show why matching quantities cannot authorize a reopening. Out of 144 valuations, the common-mark walk matched 103 under the broader counterparty assumption. In 70 of those, at least one survivor needed more than cash alone to meet maintenance. Only a complete post-award health calculation can resolve that question. The tests establish no market frequency.

The next design target is the **zero-certificate case**. Require an exact authoritative registry, resumable per-scope updates, a way to finish under specified activity and owner receipts that handle different locks. Reintroduce summaries where they produce the same observable outcome more cheaply. No production handler, migration or economic rule changes in this branch.
