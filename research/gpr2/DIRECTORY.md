# Finding outstanding work after a keeper restart

A recovery counter can prove **how many** reviews remain. It cannot tell a restarted keeper which accounts to fetch. For example, a count of one can mean either Alice or Bob. A count plus a stale client database can safely refuse a premature seal while remaining stuck indefinitely. This experiment asks whether a clearing-owned, enumerable directory would be a practical discovery aid.

## What belongs in the directory

Store canonical source addresses and their incarnations at account enrollment. A flat row with unpaid profit stays enrolled. Preserve old rights during retirement. Only remove a source after clearing verifies that its financial obligations, historic rights and reservations have all been discharged or moved to authenticated successors. Increment the incarnation on reuse. Freeze relevant membership changes during capture, or reconcile them against a qualified versioned writer protocol.

After a restart a keeper reads every populated page at a consistent snapshot, fetches the listed sources and submits unvisited exceptions. The keeper cannot supply an editable registry. Clearing checks program ownership, market, generation, current account state, phase and pending work itself. A directory omission still stalls progress if the review count is correct. A writer that fails to register **and** count a debtor can defeat both mechanisms. Keep an independent census in the qualification suite and verify each writer's effect.

Registration-time indexing avoids a new page write on every fill. Its cost is potentially reading the entire population off chain during recovery. A continuously updated set of debtors would add new shared writes when membership changes and still needs correctness under moving marks. The existing [risk page experiment](https://github.com/arnabnandikgp/rivalt/blob/f95fb6c4/research/risk-directory/README.md) concerns allocated page ranges. A risk page has no complete directory of individual flat claims. None of those accounts can be repurposed as a complete recovery roster without a new contract.

## Signed comparison

One [SBF kernel](directory/src/lib.rs), one [signed LiteSVM runner](directory.ts) and an independent expected list compare three 64-entry pages. Capacity is a fixture choice. Each layout stores the same 32-byte key and u64 generation. Every test source has an 80-byte record containing its page, signing authority, generation, membership byte and padding. Direct access uses that byte as a stable slot. The other two store only presence there and search by key. The [Sokoban red-black tree](https://github.com/Ellipsis-Labs/sokoban) uses the pinned [lib-sokoban 0.3.3](https://docs.rs/lib-sokoban/0.3.3/sokoban/) implementation.

| Layout | Page bytes | Join CU median / p95 | Remove CU median / p95 | Lookup CU median / p95 |
|---|---:|---:|---:|---:|
| Direct slots with occupancy mask | 2,576 | 1,337 / 1,337 | 1,371 / 1,371 | 1,328 / 1,328 |
| Sorted packed array | 2,576 | 1,503 / 1,527 | 1,565 / 1,588 | 1,509 / 1,511 |
| Sokoban red-black tree | 3,632 | 1,646 / 1,948 | 1,646 / 1,959 | 1,478 / 1,509 |

[Per-operation observations](evidence/directory.json). Each layout has 128 insertions, 64 removals and 128 lookups. Each successful transaction was 266 bytes, v1. The six negative controls per layout cover a truncated generation, the 65th insert, duplicate enrollment, atomic rollback on a second removal and two stale-incarnation attempts. A [separate reader](directory/src/main.rs) reconstructed all 978 post-transaction page images, including empty pages, after a full removal and slot reuse cycle. We compared the ordered identity and generation bytes against a map built from successful actions. The tree was checked for structural validity. Identical output on a second run.

This is a data-structure microbenchmark. No funds, price, keeper RPC latency, end-to-end recovery, native scheduler measurement, multi-page allocation or tree resizing was involved. Preloaded authorized test enrollment simulates a lifecycle transition. A real clearing adapter must validate retirement itself. The tree's layout-specific overhead includes its node allocator. The fixed direct page has a 16-byte header including a u64 occupancy mask. The tree has the same header and its own tree metadata. Mixed layout branching is part of each measurement. The reader assumes validated program-owned layouts. No untrusted tree image should become spending authority.

## Recommendation

Use direct slots if an explicit directory proves necessary and the financial source can retain its stable page and slot. Assigning a direct slot to an address already known at account creation is simple. The tree did save 31 CU on median lookups against the sorted array, but stable slots saved 150 CU against the tree while occupying 1,056 fewer bytes. Ordered range queries over arbitrary keys do not help this enumeration workload. Reconsider Sokoban when dynamically ordered search is genuinely required.

First test complete discovery from the existing account types against a finalized bank with stopped keepers. Measure missing accounts, provider limits and restart time. If that falls short, prototype canonical page enumeration including financial creation, generation changes, claim-bearing retirements and repeated restarts. No new venue directory, global fill lock or dependency on this crate is proposed by this experiment.

## Reproduce

Use the environment and JS test dependency link in [EVIDENCE](EVIDENCE.md). From `research/gpr2`, run

```sh
cd directory
cargo fmt --check
cargo clippy --locked --features bank --all-targets -- -D warnings
cargo build --locked --bin rivalt-gpr2-directory
cargo build-sbf --arch v0 --tools-version v1.52 --features bank -- --locked --lib
cd ..
../../node_modules/.bin/tsc --noEmit --skipLibCheck --strict --target es2023 --module esnext --moduleResolution bundler --types node directory.ts
node --import tsx directory.ts
cmp directory/target/report.json evidence/directory.json
```

Local fixture program `AjNFrsuq6KPAidqkpSF5eSwPnYiu4QJSQvTaCmdwF38G`. SBF ELF SHA-256 `b29926578b830fe257dec9d811517084db6246854f79718cf1bcf53fbcbe4719`. The directory crate is isolated from the release and both financial experiments.
