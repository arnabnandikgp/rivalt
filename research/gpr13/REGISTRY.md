# Discovery, completeness and edits

## What is authoritative on the bank

A 9,600-byte root contains a fixed population, page count, generation, quote revision, expiry slot, financial totals, work counts and 35 bytes per page beginning at offset 640. Each entry holds a 32-byte address, state and two one-byte capacities. At 250 pages the directory ends at byte 9,390. A page has the same size, a 256-byte header and at most forty 224-byte records. At four lots per record even 160 eligible lots fit in one capacity byte.

The identity of an economic row is the market root, registered page ordinal and slot within the page. The registration payload supplies one long and one short with opposite quantity, basis, funding checkpoint and realized categories. Each row has separate funded cash. The first short in a four-row group can share an owner with the second short. In that case the first short records the joint new award. An initial credit stays on its original row. Owner grouping is predefined by this encoding. There is no general address-to-owner identity service.

The root rejects duplicate registration and requires the expected signed page for every ordinal. Every subsequent review checks program ownership, page identity, parent and ordinal. Work flags run from absent to pending, reviewed, proposed and projected. A mismatched address and an already reviewed page both failed in signed trials. A root cannot seal with an omitted page. The closed population is complete by construction only within this journal.

A [new Node process](../../tests/rpc-contract/gpr13-discover.mjs) reads the root over loopback RPC. It verifies distinct page addresses and returns pending work. At 10,000 records, two pages were reviewed and the first edited. The new process returned 249 pages. The [parent client](../../tests/rpc-contract/gpr13.ts) checked the result and a second signer submitted that work. The fixture payer still paid fees. This verifies discovery without saved cursors. It does not exercise process death during transaction submission, fork reconciliation or autonomous keeper funding.

## Writer coverage

| Event | Effect in this cohort |
|---|---|
| Register | Append a fixed page once before the first quote. Flat rows remain enumerable. |
| Place, replace, cancel and expire | Update one synthetic reservation per row under a page sequence. Expiry checks the local slot. Even a return to the old balance advances the sequence. |
| Voluntary reduction | Close one matched lot at the current mark and realize funding. The tested pair closes fully. |
| Deposit or release | Add test custody or reclassify a whole atom into free margin. Neither action is a real withdrawal. |
| Quote, index or peer update | Advance the quote revision and invalidate every page. Review and seal require the current revision within 1,200 local slots. This interval is a fixture parameter. |
| Projection | Copy the prepared row, advance the page sequence and mark it projected. |
| Dynamic changes and peer fan-out | Host only. [The lifecycle model](progress.py) retires 40 rows, pays 80 units, re-enters 40 under new generations, grows from 80 to 81, invalidates 27 peer dependents and rejects 81 obsolete observations after equal-value rewrites. |

An edit subtracts the page's old contribution at most once. More edits on an already pending page coalesce. An edit during planning discards all prepared totals, even if only one contribution changed. The earlier prepared bytes cannot authorize settlement. They must be overwritten before the next seal.

## Required for integration

A live index needs identities for market, scope type, account address and generation, owner and prior-claim sources, writer sequence, dependency set and continuing exposure age. Retirement must account for all obligations and rights before reusing an address. A change in another market can alter a cross wallet's health. Such a writer must identify all affected work or force a broader review. The current native fixture cannot infer missing external positions, arbitrary ownership relationships or undisclosed dependencies. A release inventory must cover fills, packed execution, funding, fee and cash movements, recovery, maker updates, cross-market changes, admission and all payout and retirement paths.
