# Risk page directory on native Agave

**Keep Rivalt's sparse radix directory.** Packing the directory helps allocate a first or distant page. It also makes unrelated page preparations in one shard compete for the same write lock, and a bounded root can run out of space even when every allocated page is empty. Neither trade-off buys a saving on ordinary fills. For a client that currently splits a single path across transactions, first try batching the existing instructions.

This comparison follows the [durable-order experiment](https://github.com/arnabnandikgp/rivalt/pull/349). Orders for one position already contend on that position and have a defined live limit. Different page ranges need neither a shared writer nor a small shared capacity limit. The two decisions are independent.

## What changes

The [risk layout](../../docs/design/02-accounts-and-custody.md#51-sparse-signed-radix-directory) separates allocation from live occupancy. Each market, side and shard has its own directory. The [SDK](../../packages/sdk/src/v03-preparation.ts) flips the sign bit of a signed 64-bit page ID for indexing. One directory word is a 64-bit mask for 64 consecutive **page IDs**. Each physical page in turn holds 64 **ticks** and its own exact occupancy mask.

In [clearing](../../programs/clearing/src/ticks.rs), `root`, `child` and `page` create the directory path and publish the allocation. `apply_cell` and `retire_cell` operate on the physical tick page. A known page has a directly derivable address. Fills and collective takeovers do not traverse the directory. The [indexer](../../packages/indexer/src/v03-risk-projection.ts) also has a separate event projection. Timing a directory search cannot establish a speedup for liquidation.

| Run | Directory layout | Preparation |
|---|---|---|
| sdk | Stock schema 7, eleven levels of 34-byte PDAs | Four instructions per send as in the [local demo](../../packages/local-demo/src/server.ts) |
| radix | Same stock ELF | All missing instructions for one page in one signed message |
| sorted | One 1,064-byte root, 64 sorted prefix/mask pairs | Binary search, shift on insertion |
| tree | One 2,120-byte root, 64 pairs in a lib-sokoban 0.3.3 red-black tree | Tree lookup and insertion |

Both overlays use a 34-byte header, padding to byte 40, and in-place updates of the remaining bytes. The count replaces the root mask. Child creation is disabled. The physical tick PDA, owner, page shape, incarnation and event are unchanged. See [overlay](clearing.patch) and [implementation](packed.rs). These are incompatible **fresh-bank fixtures only**. Reusing a production root with either interpretation is invalid. There is no production dependency or layout change.

## Signed preparation costs

At page zero in a fresh namespace, eleven directory nodes and the tick page fit in a single V1 transaction with the stock program. Counts below are unions across sends, including the payer. Bytes, CU and transaction fees are totals.

| Layout | Sends | Wire B | Accounts (writable) | CU | Fee, lamports | Directory rent, lamports |
|---|---:|---:|---:|---:|---:|---:|
| Demo grouping | 3 | 1,427 | 16 (13) | 38,652 | 15,000 | 12,402,720 |
| Radix batched | 1 | 927 | 16 (13) | 38,652 | 5,000 | 12,402,720 |
| Sorted | 1 | 357 | 6 (3) | 6,829 | 5,000 | 8,296,320 |
| Sokoban | 1 | 357 | 6 (3) | 6,879 | 5,000 | 15,646,080 |

The common 4,393-byte physical page separately required 31,466,160 lamports per allocation. Rent is the funded account balance. It is distinct from the transaction fee. The measured cold saving from batching is two signatures, 500 wire bytes and 10,000 fee lamports on this bank. Total CU matched across both stock groupings for every successful page. The grouping belongs to the demo client. Other callers can already batch. A client must still check its actual transaction budget and re-read a raced path before retrying.

| Further allocation, in order | Radix CU | Sorted CU | Sokoban CU |
|---|---:|---:|---:|
| Page 1, same word as 0 | 3,701 | 3,818 | 3,841 |
| Page 63, same word | 3,352 | 3,469 | 3,492 |
| Page 64, neighboring word | 7,149 | 3,865 | 3,957 |
| Page −1, first negative | 36,747 | 3,880 | 3,957 |
| 58 sparse new words, median | 10,248 | 3,598 | 4,236.5 |
| Same 58, p95 | 11,984 | 4,972 | 5,402 |
| Page 2 after testing capacity | 3,352 | 3,545 | 3,492 |

The 58 observations use different prefixes and insertion positions, with nearest-rank p95. Each named page is one observation. The two extreme signed IDs and negative boundaries are included in [results](results.json). Sparse growth benefits from packing. On an existing word all layouts use a 306-byte transaction, and the radix path is cheaper on these examples. Program size also changes. For page 1 the simulated loaded bytes were 2,139,616 / 2,141,670 / 2,148,030 for radix / sorted / tree, including the program. The signed receipts supply CU and fees. Loaded bytes are from preflight simulation.

## Space, capacity and search

After the same 67 long pages spread across 64 different words in shard zero, the radix directory held 157 accounts totaling 5,338 data bytes and 177,020,640 lamports. The two packed roots retained their original sizes and rent. These are deliberately sparse page IDs. A clustered book need not see that rent difference.

- Both packed versions refused a 65th distinct word with `Capacity` (6011). A new bit in an existing word still succeeded. Radix admitted both. A root with 64 words can cover up to 4,096 densely placed pages but can run out after just 64 scattered ones. The bound is a property of these layouts, not an inherent 64-entry limit in Sokoban.
- Preparation is payer-funded and allocation is monotone. Removing a position frees no directory capacity. This is an availability problem even at zero active positions. A production replacement would need growth, partitioning or overflow rules, new account preparation and a version boundary.
- [Independent Python readback](readback.py) compared inclusive predecessor and successor searches with a sorted list of requested page IDs across 24 actual account snapshots. All 99,596 directional probes agreed. They include repeated probes across modes and snapshots. At 64 words the worst observed search visited 21 radix nodes in 21 directory accounts, 14 sorted-array entries in one account or 16 tree nodes in one account. These are host traversal counts on decoded data. There is no measured RPC latency, on-chain search CU or claim about finding **occupied** pages. A known page requires none of these searches.

## Independent page preparation

Each burst sent eight V1 transactions with eight funded payers and distinct short-side pages. The necessary directory words already existed. Intersections use finalized message permissions. A conflicting pair shared exactly its directory writer. There were zero write/read intersections. Worker counts are distinct assigned workers in the scheduler trace for the one burst per cell.

| Pattern | Radix conflicting pairs / workers | Sorted | Sokoban |
|---|---:|---:|---:|
| One word, one shard | 28 of 28 / 1 | 28 of 28 / 1 | 28 of 28 / 1 |
| Eight words, one shard | 0 of 28 / 4 | 28 of 28 / 1 | 28 of 28 / 1 |
| Eight shards | 0 of 28 / 4 | 0 of 28 / 4 | 0 of 28 / 3 |

All eight landed in one slot in every burst. The second stock run using demo grouping had identical intersections and two workers on each disjoint pattern. Assignment varies across runs. These bursts show lock dependencies and scheduling, with no sustained throughput estimate. Cold creation of missing ancestors may also contend on the stock layout. The experiment did not run trades or change the financial engine.

## Checks and reproduction

[Workload](workload.ts) and [extractor](summarize.py) checked 476 finalized signed V1 receipts across four independent genesis-preloaded banks. Of these, 470 succeeded, including setup, and six failed deliberately. One late instruction failure per bank restored the previous directory bytes and left no new page. Both capacity refusals did the same. Subsequent permitted allocations succeeded. The driver checked each new page's namespace, incarnation, zero occupancy and zero body. Independent readback checked all nine final namespaces per bank, child links, exact allocated page sets, row ordering or red-black tree invariants. The [observations](transactions.csv) include setup, refusals, signatures, slots and scheduler assignments. Signing inputs and raw transactions remain local.

Control [ca98156e](https://github.com/arnabnandikgp/rivalt/commit/ca98156ef43e798de4cf9cbd53ca49efd36d1888), tree `4ec800f3f3597e4894c1c43d2ae2bd2c2fdcec83`. Use [local tools](../../docs/operations/local-development.md), Node 24.22.0, pnpm 10.23.0, Python 3.10+, platform tools v1.54 in the Solana cache, SBF v3, `local-unified` and [instrumented Agave](../../tests/performance/agave-4.2.2-scheduler.patch) 4.2.2 c9c6f328. The tree overlay also enables `directory-tree`. Validator and installed program SHA-256 values are in [results](results.json). Each bank dumps and compares the installed executable. No lookup tables, public deployment, migration, release qualification or production orders are involved.

```sh
source ops/env.sh
pnpm install --frozen-lockfile --ignore-scripts
d=research/risk-directory
bash "$d/prepare.sh"
pnpm exec tsc --noEmit -p .local/dir
bash "$d/build.sh"
export RIVALT_AGAVE_VALIDATOR=/absolute/path/to/instrumented/solana-test-validator
bash "$d/run.sh" sdk    19801 .local/dir/sdk1
bash "$d/run.sh" radix  19501 .local/dir/radix1
bash "$d/run.sh" sorted 19701 .local/dir/sorted2
bash "$d/run.sh" tree   19601 .local/dir/tree2
python3 -B "$d/summarize.py" .local/dir/sdk1 .local/dir/radix1 .local/dir/sorted2 .local/dir/tree2 --out .local/dir/report
```

Run in a fresh checkout with the pinned production files. Preparation creates an ignored staging tree and uses the validator setup from [the existing harness](../../ops/v03-native-pages.sh). Each run requires a fresh output path. Local runs used the frozen offline pnpm store and cached Cargo crates. New signatures, slots and worker assignments are expected on rerun. The extractor requires assertions enabled.
