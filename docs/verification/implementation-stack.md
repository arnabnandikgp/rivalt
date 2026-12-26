# Implementation stack qualification

The [implementation sequence](../implementation.md) keeps the release profiles and the private recovery experiment separate. All balances are synthetic. The application and native captures use the working changes committed through `b8914a2f`. The signed clearing artifacts were built before the later host-only capacity planner. Identify them by the hashes below. A different financial writer, account set or build invalidates this evidence for that change.

## What passed

| Gate | Evidence | Scope |
|---|---|---|
| Private recovery | [Two-creditor payment](../design/recovery.md#i03e--payment-under-a-hold) and [second incident](../design/recovery.md#i03f--governance-requalification) | Three separate Agave banks. 6, 8 and 12 finalized checkpoints. No cross-market or general reopening claim. |
| Reference | `pnpm test:financial` | 80 Python tests, 13,540 Rust comparisons and 19,200 transaction bundles. The inventory test initially caught an omitted governance writer. Added it and reran the suite. |
| Quote parity | `pnpm test:makers` | Rust and SDK each matched 1,547 exact quotes and 1,625 expected refusals. |
| Capacity | [Two-market host planner](../design/capacity.md) | Simultaneous BTC/ETH scenarios with 3,005 whole-atom coverage checks. Supplied stresses, no signed correlated shock qualification. |
| Signed application | `pnpm build:programs` then `RIVALT_V03_FUNDING=1 pnpm qualify:local` | Surfpool 1.7.0 RPC, WS and PostgreSQL. 443 numbered receipts, 372 successes, 71 expected refusals. The separately recovered original survived worker exit after broadcast with one event and no duplicate. |
| Signed in-process | [Funding forks](../application/funding-cohort.md) | LiteSVM reporter and hourly results are separate from the 443 receipts. |
| Native scheduling | [Matched comparison](../application/dispatch.md#signed-comparison) | Agave 4.2.2, 40 matched fills, 42 total including two firm trades. All 498 blocks reprojected twice with one fold. |
| Bounded proofs | [Earlier fixed two-creditor harness](../design/recovery.md#i03a--settlement-only-accounting) | No new proof of the register writers, governance adapter, funding scheduler or capacity planner. |

The application receipt count comprises 47 custody, 18 risk-input, nine reserve, 200 fill and portfolio, 96 order and 73 funding transactions. The restart worker uses a dedicated receipt. The second full run exercised the new dispatch path. Do not sum repeated runs as independent observations.

| Signed artifact | SHA256 |
|---|---|
| Schema 6 orders | `3fc86b7c33b6632cdc002da8e5418f7b6df42310523d3a49d2f7a735e357af98` |
| Schema 7 unified | `bcde5822b4f4b369c7b1d7405884489744f2fc0edbd0de9e955f027d426bee9f` |
| Private payments | `43d5a63782d791c92ae91d69487aa0930cf135fb39f28da4ec6193642bb6daa7` |
| Private reopening | `abcaf337bef51725808b1aae563c05a4d07c009c90d3ddb9b785fd9a6b8337f9` |

For unified clearing, the build wrapper rejected the installed toolchain. The native run used the pinned v1.54 platform compiler directly with `cargo build --offline --locked --release --target sbpfv3-solana-solana -p rivalt-v03-clearing --features local-unified`, checked the compiler output for stack overruns and stripped the ELF with that toolchain's `llvm-objcopy --strip-all`. Maker and oracle binaries came from the pinned unified control. The validator dumped each loaded program for byte comparison.

## Review checks

The SDK test pins the 32 register addresses for market 8 using the Solana CLI and checks account order and roles for all 63 claimant choices across the six shard counts. CI runs `cargo test --locked -p rivalt-v03-clearing --features local-recovery` separately from the ordinary builds. Run `python3 -B ops/test_implementation.py` for the offline evidence regression cases.

The application verifier requires each fixture's numbered receipts to match its summary, including the last entry, original signatures, versions and transaction outcomes. The native verifier uses the repository's Node and tsx dependencies to decode `finalized-blocks.jsonl` with the indexer. It checks the block chain, matches each of the 40 distinct wave originals to a finalized fill under the expected policy and reconciles policy totals with the PostgreSQL replay. Retain the per-wave files in `fills/native`. Endurance verification reconstructs cycle start times from UTC completion timestamps and durations, checks spacing and the run window, and rejects gaps. Interrupted runs can establish relative timing only.

## Unified regression at `22834a69`

Run `bash ops/qualify-unified-application.sh` with the schema-7 binary above, a fresh `RIVALT_RUN_DIR` per case and `RIVALT_UNIFIED_SCENARIO` set to the indicated value. Each case used a separate loopback Surfpool bank with 50 ms slots and a new local PostgreSQL database. The totals include the repeated custody, risk, reserve and fill fixtures. Refusals are expected transaction results within successful runs.

| Scenario | Numbered receipts | Successful | Refused | Scenario-specific replay |
|---|---:|---:|---:|---|
| `cross` | 465 | 402 | 63 | 1,164 blocks |
| `adl` | 561 | 493 | 68 | 1,232 blocks |
| `insured` | 339 | 286 | 53 | Common projections only. The signed fixture checks the 200-atom gap and rollback. |
| `orders` | 452 | 381 | 71 | 1,061 blocks |

The first order attempt stopped after 450 receipts. The last cancellation landed at 02:00:00 UTC on December 26, 2026. The next placement simulation returned `FundingDue`. This oracle fixture does not advance funding at the hour. The completed row uses the same binary on a fresh bank within a single funding interval. It qualifies the order path within that interval. The separate [funding runs](../application/funding-cohort.md) do not establish automatic rollover for this configuration.

## Endurance evidence and limits

**Deferred for an uninterrupted host.** The complete 24-hour gate remains open. Local review can use the completed cycles below. They measure signed custody round trips and duplicate handling under light load. They do not establish sustained availability or trading throughput.

| Revision | Completed cycles | Finalized movements | Cycle p95 / max | Outcome |
|---|---:|---:|---:|---|
| `22834a69` | 119 | 238 | 13.054 / 19.420 s | Host sleep interrupted minute 119 |
| `88349706` | 4 | 8 | 19.120 / 19.120 s | Fresh bank stopped at the owner's request |

Ticks start at zero. The first bank covered 118 minutes between the first and last scheduled pairs. Its last completed pair returned the wallet and ledger to baseline. macOS entered maintenance sleep for 966 seconds during the next deposit. On timeout, the original was confirmed with no error at slot 34,779 while the finalized slot was 34,764. There is no finalized receipt for that deposit. Exclude it from the totals. Each completed cycle passed the live ledger, vault, event and PostgreSQL checks.

Inspect one interrupted capture offline with `python3 -B ops/check-implementation.py --inspect-interrupted "$ENDURANCE"`. This reads consecutive completed pairs, matches the saved original signatures and rechecks the wallet and vault token deltas. It reports `qualified: false`. It cannot establish the status of a pending original or add separate runs into one interval. The full verifier rejects both interrupted runs.

## Endurance procedure

After building, run `bash ops/qualify-endurance.sh` on a fresh local path. Allow at least two GiB of spare space beyond expected growth. This uses the schema-6 orders build on one loopback Surfpool bank with 200 ms slots and a private PostgreSQL container. Every minute, including the start and end, a separate synthetic margin receives one to seven atoms and returns them to its wallet. New RPC, WS and database connections are opened each cycle. Each signed movement must finalize, the ledger and vault must reconcile at each step and inserting the same receipt twice must leave exactly one database entry. A missed checkpoint, changed bank, changed local binary, insufficient space or failed assertion aborts. A restart begins a new interval.

Run the native comparison with `RIVALT_MATCHED_MENUS=1` and regenerate `locks.json` using [the comparison command](../application/dispatch.md#signed-comparison). Then run the PostgreSQL replay. Point the verifier to the three retained run roots.

```sh
python3 -B ops/check-implementation.py --application "$APP" --native "$NATIVE" --endurance "$ENDURANCE"
```

A rehearsal uses `RIVALT_ENDURANCE_MINUTES=1` and the explicit `--rehearsal` verifier option. Keep raw captures, database directories and keys local. Endurance measures a continuing low-rate custody and projection workload. Native scheduling, continuous order-book stress, keeper outages, independent maker participation and real liquidity quality are separate questions.
The fixed one-minute rehearsal passed two complete cycles, four finalized movements and duplicate projection checks. Initial harness attempts exposed package boundaries between RPC and database code. Split them into two modules. A subsequent rehearsal completed the movements but failed during shell exit after an in-place launcher edit. Only the fresh run with unchanged scripts counts.
