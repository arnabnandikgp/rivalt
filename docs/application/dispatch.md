# Dispatch and signed route comparison

`Queue.dispatchReady` accepts up to 256 original request identifiers, dependency identifiers and integer deadlines in a common unit. Include each prerequisite in the plan and persist it before its dependents. Reconstruct the operational plan after restart. The database retains the original signed bytes, genesis binding, account declarations, reservations and results. A deadline affects priority only. Rebuilding the plan cannot change a signature or grant economic authority.

A database snapshot determines readiness. Only a finalized success satisfies a prerequisite. A held original is reconciled first and is observation-only if its dependencies are unconfirmed. A prerequisite inherits its earliest dependent deadline. Skip blocked and conflicting candidates while choosing up to two independent operations. A cycle or duplicate plan fails before dispatch. Fresh work still passes the queue's transactional account locks and FIFO conflict checks. The scheduler cannot reorder a conflicting earlier original or guarantee earlier landing. A returned ID means a worker attempted a step. Re-read its stored status before admitting dependents. Existing single-request calls have no priority hints.

## Signed comparison

Run the [unified native fixture](../verification/unified/README.md) with `RIVALT_MATCHED_MENUS=1`, then `python3 tests/performance/unified-locks.py "$RIVALT_RUN_DIR/fills/native" "$RIVALT_RUN_DIR/locks.json"`. Run the PostgreSQL replay against that same directory. A failed, incomplete or over-budget wave aborts the test. Each wave offers the same eight wallets six lots apiece with a 625-atom all-in ceiling and a one-atom fee cap. Menu entries come from the discovery ranking with explicit split hints. The executable inventory and fees are verified after every wave. Each trader pays one fee. All 40 filled. Zero expired and the pool allocation did not change.

| Policy | Average cost | Lots by lane | Median CU | Bytes | Independent pairs of 28 | Signed to confirmed p50 / p95 in ms |
|---|---:|---|---:|---:|---:|---:|
| Explicit single | 589 | 48 / 0 / 0 | 146,076 | 1,056 | 0 | 521 / 523 |
| Explicit spread | 600.25 | 18 / 18 / 12 | 158,726 | 1,056 | 18 | 518 / 520 |
| Strict Best | 589 | 48 / 0 / 0 | 444,558.5 | 1,672 | 0 | 532 / 536 |
| Menu 8 | 589 | 48 / 0 / 0 | 474,046 | 1,904 | 0 | 527 / 530 |
| Menu 16 | 589 | 48 / 0 / 0 | 595,668.5 | 2,096 | 0 | 434 / 437 |

Agave 4.2.2, unified schema 7, clearing SHA256 `bcde5822b4f4b369c7b1d7405884489744f2fc0edbd0de9e955f027d426bee9f`. The spread wave used three scheduler workers. Each other wave used one. Both menus and Strict Best locked the same nominee set. Spreading cost 90 extra atoms in aggregate against the best preview. The observations are sequential with refreshed constant prices and cumulative inventory. The same traders and limits do not imply identical bank states. With eight samples nearest-rank p95 and p99 both equal the maximum. Timing is sensitive to slot phase. There is no evidence here to switch a trader's signed policy, predict production fill rates or price a voluntary exit. No wallet withdrawal is part of a fill burst. Measure cash delivery separately in the recovery fixture.

The finalized capture contains 498 blocks, 42 fills including two additional firm executions, 18 menu executions and one fee fold. Reopening the PostgreSQL connection and replaying the chain twice reproduced the same journal totals. No claim of native application throughput or sustained service availability follows.
