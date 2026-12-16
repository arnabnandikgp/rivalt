# Durable orders on native Agave

**Decision — keep individual order PDAs for the current 16-order limit.** If higher order capacity or more ADL account headroom becomes a product requirement, take the position-local array to integration review. Skip Sokoban for this use case. Both page formats save the same number of accounts. A dense integer slot already gives direct addressing, and the hash table costs more bytes and compute without changing the locks.

At 16 outstanding orders **per side**, the array cut a signed emergency auto-deleveraging (ADL) transaction from **2,108 to 1,118 bytes**, from **42 to 12 writable accounts**, and from **156,726 to 111,045 CU**. The trade-off is an up-front rent deposit of 0.04515648 SOL even for a single open order, versus 0.00360528 SOL today. A one-order account also used less compute for ADL. We have no live occupancy distribution or ADL frequency to justify a migration.

This branch contains a local experiment. It changes no release program, signing domain, SDK, dependency lock or production limit.

## What was compared

Control revision [ca98156e](https://github.com/arnabnandikgp/rivalt/commit/ca98156ef43e798de4cf9cbd53ca49efd36d1888), tree `4ec800f3f3597e4894c1c43d2ae2bd2c2fdcec83`. See [resting orders](../../programs/clearing/src/execution/resting.rs), [ADL](../../programs/clearing/src/execution/adl.rs), [account lookup](../../programs/clearing/src/execution/accounts.rs) and the [full-book fixture](../../tests/rpc-contract/v03-adl-rpc.ts). The historical full-book case ran only on schema 6. Here the stock **schema 7** executable and both isolated overlays use the same funded scenarios.

| Layout | Addressing | Physical account | Live limit tested |
|---|---|---:|---:|
| Control | Separate PDA per margin and order ID | 390 B | 16 per isolated position |
| Array | 16 directly indexed rows and a live bitmap | 6,360 B | 4 pages × 16 |
| Sokoban | Same bitmap, [lib-sokoban 0.3.3](https://crates.io/crates/lib-sokoban/0.3.3) HashTable with 16 buckets and 16 nodes | 6,824 B | 4 pages × 16 |

The two alternatives keep each complete Borsh order including its discriminator, three candidate slots and terminal revision. Rows have two alignment bytes. Both have an 88-byte header including margin, financial position, page number and live bits. The hash table adds 80 bytes plus 24 per node. Its keys are row numbers. It handles exactly the same key domain as the array. This experiment says nothing about ordered trees, arbitrary-key workloads or other uses of Sokoban.

The PDA seeds are `bench-orders`, margin, position and a little-endian u64 page number. For positive ID `i`, slot is `(i−1) % 16` and page is `floor((i−1)/16) % 4`. At creation the existing margin authority pays to initialize a page. Access rebinds its identity to the actual financial account. A row can be reused only after termination with a strictly larger ID. The test uses ID 65 after ID 1, then refuses a cancellation addressed to ID 1 even with the new row's revision. The hash-table reader independently scans physical nodes to check the result.

This mapping deliberately bounds work. A live ID 1 blocks ID 65 even if every other slot is empty. Sparse IDs 1, 17, 33 and 49 consume four pages. The storage figures below assume **dense** IDs. A production allocator needs a collision and page-selection rule, a durable identity across reuse and page closure, and a policy for old terminal history. Deleting a page and recreating it would erase the row's replay fence. The prototype provides no page deletion operation.

## Emergency ADL

| Orders per side | Control CU | Array CU | Sokoban CU | Control bytes | Page bytes | Control accounts (writable) | Page accounts (writable) |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 62,789 | 64,117 | 65,743 | 1,118 | 1,118 | 29 (12) | 29 (12) |
| 4 | 80,251 | 71,552 | 78,056 | 1,316 | 1,118 | 35 (18) | 29 (12) |
| 8 | 107,233 | 81,648 | 94,656 | 1,580 | 1,118 | 43 (26) | 29 (12) |
| 16 | 156,726 | 111,045 | 137,913 | 2,108 | 1,118 | 59 (42) | 29 (12) |
| 32 | — | 161,662 | 215,398 | — | 1,184 | — | 31 (14) |
| 64 | — | 266,275 | 373,747 | — | 1,316 | — | 35 (18) |

The control refused the 17th funded order on each side. There is no projected control result for larger books. At 16 per side the saved 30 accounts remove 960 address bytes and 30 instruction account indices. All ADL transactions paid 5,000 lamports on these banks. Fewer CU did not lower the observed fee. Page count affects account access, while decoding, validating, releasing, writing and emitting events still scale with live orders. This is a different operation from a collective tick takeover.

Each case uses a new market, a real prior isolated takeover consuming the named receiver's only lot, and live receiver risk membership. The source is long one at 200 with 101 funded atoms after its trading fee. At mark 98 the deficit is one. The opposite is short from 99 with two earlier atoms of realized credit. Each side holds the stated count of reduce-only orders mixing limits and both trigger directions. The authorized pair closes one lot on both sides at aggregate notional 99. The verifier checks zero remaining exposure on both, zero source cash and debt, unchanged opposing cash, both earlier credit atoms preserved, 101 atoms added to settlement, unchanged insurance tokens, and matching journal deltas. A third trader's unrelated order survives byte-for-byte.

When clearing plans an ADL it enumerates live bits in supplied canonical pages. It validates signed terms, status, slot, position, market and generation, checks the authoritative open-order count **and** reservation sum, and keeps the original rule for older-generation witnesses. Released reservations, row revisions, position changes, both event batches and permission consumption commit together. Omitting a page cannot silently select a subset.

At 16 orders per side on all three layouts and at 64 on both page layouts the signed negatives include a missing live receiver tick, read-only or incomplete order witnesses, an unrelated order, standalone keeper cancellation on the healthy opposite and a second failing ADL instruction after the first would succeed. The fixture compares account bytes after each refusal, then succeeds and rejects permit reuse. It checks every cancellation event ID and revision after finality.

## Ordinary orders and account locks

The following are single observations for a 16-order book. Placement uses a prepared address. The two-lot buy reserves 22 atoms including a two-atom fee ceiling, fills one lot at 100, keeps 11 atoms reserved and then cancels the remainder. A separate one-lot buy triggers at a mark of 100. Actual trader and maker base changes, cash debits, row revisions and reservations are checked. At width one, removing the last order also requires the trader's risk page. See the CSV for those larger account sets.

| Action | Control CU | Array CU | Sokoban CU | Wire bytes, control / page | Accounts (writable) |
|---|---:|---:|---:|---:|---:|
| Place | 35,178 | 35,382 | 36,620 | 817 / 825 | 13 (5) |
| Partial execution | 156,681 | 158,024 | 158,837 | 924 / 924 | 23 (10) |
| Cancel remainder | 16,858 | 17,642 | 18,455 | 538 / 546 | 10 (5) |
| Place conditional | 35,185 | 35,937 | 36,750 | 817 / 825 | 13 (5) |
| Trigger and execute | 156,492 | 158,167 | 158,980 | 924 / 924 | 23 (10) |

Creating the first account separately cost 4,609 CU / 406 bytes on the control and 4,023 CU / 438 bytes on either page. A new ID on the control requires another account. The page pays initialization once for up to 16 dense slots. Placement and cancellation add eight bytes for the logical ID. Execution already takes that ID.

| Dense outstanding orders | Control rent, lamports | Array rent | Sokoban rent |
|---:|---:|---:|---:|
| 1 | 3,605,280 | 45,156,480 | 48,385,920 |
| 4 | 14,421,120 | 45,156,480 | 48,385,920 |
| 8 | 28,842,240 | 45,156,480 | 48,385,920 |
| 16 | 57,684,480 | 45,156,480 | 48,385,920 |

These are rent-exempt balances, separate from transaction fees. The script verifies the minimum against a real account initialization, then multiplies by the number of physical accounts. The array crosses below per-order rent at 13 occupied slots and the hash table at 14. This excludes unused historical order PDAs, churn and any future account reclamation. The existing stored row alone is smaller than either packed row. The savings at high occupancy come from fewer accounts.

The partial-fill simulation loaded 2,233,286 bytes for the control, 2,238,736 for the array and 2,250,512 for Sokoban. At 16 per side ADL loaded 2,167,825, 2,165,625 and 2,177,865 respectively. These totals include executable dependencies whose sizes differ between builds. The validator returns loaded data size in simulation. CU, account keys and errors in the report come from finalized transactions.

We submitted two pairs of concurrent owner cancellations per bank. One pair used different funded positions, owners and fee payers. The other used different order IDs on the same position. The control shared four writable addresses in that second case (payer/signer, margin, execution record and isolated position). The page variants shared a fifth, the page itself. Neither representation permits two order cancellations to bypass the common position reservation update.

Within each of the six pairs, both transactions landed in the same slot. For all three layouts, the independent transactions shared zero writable or read/write conflicts and were assigned to workers 1 and 0. Both transactions for the same position went to worker 0. This is limited scheduler evidence. There is no measured concurrency improvement from packing.

Across the three completed drivers, 2,134 signed transactions reached finality (470 control, 832 array and 832 Sokoban). The 56 expected rejections were checked, leaving 2,078 successes. These totals include setup in the driver and exclude the separate custody, risk and reserve bootstrap scripts. The CSV contains 114 selected observations. The early control and array runs with an invalid asynchronous fee-payer setup were discarded. All recorded runs use the corrected setup.

## Scope and integration consequences

- Every committed action remains atomic. A durable order persists between separate successful actions. Rows on the same page share a write lock even when different IDs are addressed. Address lookup and checking generation, count and reservation completeness remain clearing responsibilities.
- The overlay applies to isolated orders on a fresh private ledger. It reuses the existing placement, economic checks, order chunking, planner, fee counters, position accounting, risk membership and ADL, with version-incompatible test account and instruction layouts. No public deployment, upgrade, migration or production feature flag was attempted.
- Before adopting pages, define versioned addresses, instruction and signing domains, logical ID scope, client allocation, authenticated page discovery, lifecycle and replay fences. Preserve the mapping of old margin-scoped IDs to events. Test old-generation mixes, cross margin, simultaneous replacements, expiry, user/delegate authority, sparse pages, rent return and upgrade handling. Verify every other client, keeper, indexer and exit path, and repeat financial and formal release gates. This focused test does not qualify a higher production cap.
- Compare workloads at a fixed width. Widths use different markets for ADL and a growing book for ordinary fills. PDA bumps, order history, risk membership and state can affect CU. One signed observation per listed action and width establishes these paths on these fixtures. It cannot establish latency percentiles or sustained capacity.

## Reproduction

Use the pinned checkout with its [local toolchain](../../docs/operations/local-development.md), Node 24.22.0, pnpm 10.23.0, Anza platform tools v1.54, SBF v3 and the [scheduler instrumentation](../../tests/performance/agave-4.2.2-scheduler.patch) on Agave 4.2.2 `c9c6f328`. These runs used local-unified, canonical makers A and B, the local timed oracle, new genesis-preloaded banks, V1 signed messages and no lookup tables. The native harness sets a 256 KiB heap and 1.4M CU limit for the measured portfolio transactions and checks headroom. The actual maker counterparty comes from the first registered maker fixture.

```sh
source ops/env.sh
pnpm install --frozen-lockfile --ignore-scripts
d=research/durable-orders
bash "$d/prepare.sh"
bash "$d/build.sh"
export RIVALT_AGAVE_VALIDATOR=/absolute/path/to/instrumented/solana-test-validator
bash "$d/run.sh" control 19601 .local/sx/control3
bash "$d/run.sh" array 19901 .local/sx/array3
bash "$d/run.sh" sokoban 19801 .local/sx/sokoban2
python3 "$d/summarize.py" .local/sx/results .local/sx/control3 .local/sx/array3 .local/sx/sokoban2
```

Use empty directories. Each run stops its private bank on exit. After exit the summary needs the signed records, scheduler trace, program dumps and version files. The RocksDB ledger is expendable. Preserve run evidence outside Git. Signatures, slots, worker selection and bank-dependent observations can vary.

- [Clearing delta](clearing.patch) and [page implementation](page.rs) apply only to an archived source copy. The only optional Rust dependency for the hash implementation is lib-sokoban. The array also uses bytemuck. The workspace control is built separately with its own lockfile.
- [Driver delta](driver.patch) reuses the standard native setup and [workload](workload.ts) adapts the durable-order, named-backstop and ADL fixtures. The launcher reuses the pinned native script through the finalized-bank wait. The original run staged equivalent driver files beside the RPC fixtures. The packaged scripts stage them under `.local/sx/src`.
- [Extractor](summarize.py), [observations](transactions.csv) and [run summary](results.json) link each measured action to its local signature and slot, including assignments and actual lock intersections. `loaded_sim` is bytes from signature-verified RPC simulation. `fee` is lamports. `width` counts orders per position including the measured order, or starting orders per actor for the paired cancellation probes. The sum of all fixture checks includes setup and intentional rejections. Only the measured subset is in the CSV.
