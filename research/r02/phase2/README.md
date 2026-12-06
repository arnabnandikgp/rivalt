# R02.2 decision checkpoint · Binding liquidity and live maker quotes

**Decision held open.** A binding publication let the gateway quote two very different books exactly, at substantially lower cost, even when a live maker returned an error. Its main limitation is economic expressiveness. An independent maker can offer 4 lots and decline 3 through batched CPI. Neither binding format in this experiment can encode that choice. Retain batched read-only CPI as a strong research candidate, scalar CPI as the comparator, and the two binding formats as controls. R02.3 requires a separate checkpoint decision.

## What ran

The gateway priced the **same requested quantities**, atom for atom, from each of four sources. B uses an authenticated publication evaluated inside the gateway. C calls a registered external maker once per quantity. D calls the same maker once for the entire vector. The release clearing program remains the control at `1c42cc8b`, with its earlier [signed release baseline](../decision.md). The research crate is `r02-quote-probe 0.1.0`. R02.2 builds its gateway with `binding` (which enables `gateway`). Live producer profiles are `canonical`, `contextual` and the independent `stepbook`. The latter replaces the canonical program at genesis **on a separate bank** for the four-level comparison. The contextual producer is also used in failure and strategy tests. [Publication contract and equations](contract.md) · [ELF identities](results/elf.json)

| Matched book | Binding ladder | Binding spline | Independent live producer |
|---|---|---|---|
| 64-lot ramp | 64 single-lot levels per side | One affine marginal-price region per side | Canonical curve uses Rivalt’s existing maker math, with marginal offset increasing one atom per lot |
| Four-level step book | Four constant-price regions per side | The same four regions, each with zero slope | Reads eight independently published end/offset pairs. Bid offsets change under an owner-signed update |

Inputs include exact sizes, buy/sell side, anchor, inventory +2 lots, consumed bid/ask depth 2/1, side-specific capacity, synthetic signed size 64, gross limit 100,000, fee ceiling 20, and the original generational checks. For example, at anchor 1,000, buying four lots of the ramp after one ask lot has been consumed costs 1,002 + 1,003 + 1,004 + 1,005 = **4,014 atoms** in each representation. The fixture verifies quote status and exact gross against an independent BigInt prefix integral and, for small sizes, against individual lots. All transactions use v1. These are quote observations and publication writes. There are zero executed legs and zero transfers of trading collateral. Financial admission, clearing journals, risk ticks and FOK execution remain under the existing release contract. [Fixture](../../../tests/rpc-contract/r02-surface.ts) · [Oracle and book parameters](reference.ts)

## Quote costs

Median **whole quote transaction CU**, including gateway authentication, validation, dispatch and return data. Each cell has 30 measured signed transactions after one excluded warm-up. Width is the number of requested quantities **at one maker**. It does not count candidate makers.

| Book and runtime | Width | Binding ladder | Binding spline | Scalar CPI | Batched CPI |
|---|---:|---:|---:|---:|---:|
| Ramp · Surfpool | 1 | 1,332 | 1,310.5 | 26,259 | 26,257 |
| Ramp · Surfpool | 4 | 4,468.5 | 2,636.5 | 47,194 | 38,747 |
| Ramp · Surfpool | 8 | 7,952.5 | 4,404.5 | 75,424 | 55,719 |
| Ramp · Surfpool | 16 | 10,616.5 | 7,941.5 | 131,885 | 89,660 |
| Ramp · Surfpool | 32 | 16,679.5 | 15,015.5 | 244,807 | 157,547 |
| Four-level · native Agave | 8 | 4,429 | 4,438 | 35,904 | 19,191.5 |

At width eight all three runtimes produced the same ramp medians. Native Agave p95 was 12,658 CU for the ladder, 4,428 for the spline, 75,541 for scalar CPI and 55,822 for batch CPI. Fractional medians come from the middle pair of integer CU observations. At eight points, batching saved **26.1%** of median scalar cost on the ramp and **46.5%** on the four-level native book, exceeding the roadmap’s 20% screening target in both. The spline’s ramp advantage shrank to a nine-CU difference in the ladder’s favor on the four-level book. Prices and availability agreed at every matched point. Across the six bank/book combinations, ten extra transactions each compared all four outputs, including their slot, within **one transaction**. The individually timed transactions have the same economic state within each quartet and can land at different slots. [Per-runtime distributions including p95/p99](results/runtime.json) · [Signed attempts, cases and replay hashes](raw/)

| Eight-point ramp | Ladder | Spline | Scalar | Batch |
|---|---:|---:|---:|---:|
| Producer invocations | 0 | 0 | 8 | 1 |
| Producer CU, median | 0 | 0 | 41,187 | 33,719 |
| Rest of transaction CU, median | 7,952.5 | 4,404.5 | 34,237 | 22,000 |
| Signed transaction bytes | 497 | 497 | 596 | 596 |
| Static accounts, read-only + writable | 4 + 1 | 4 + 1 | 7 + 1 | 7 + 1 |
| Loaded bytes, LiteSVM | 56,641 | 55,641 | 91,003 | 91,003 |
| Outer returned bytes | 200 | 200 | 200 | 200 |

The fee payer is the only writer in the quote transaction. Live authorization hashes the registered ProgramData once per outer query and validates its lane, registration and publication. Binding authenticates a gateway-owned lane and publication. That difference contributes to the CU and loaded-byte gap. The live inner request uses `324 + 8N` bytes and its response uses `60 + 24N`. Eight scalar responses thus total 672 bytes, against 252 bytes for one eight-point batch. Binding has zero inner request/response bytes. Both RPCs charged 10,000 lamports per measured quote. Their receipts omitted loaded data size. Surfpool truncated scalar producer meter logs at width 32, although the transaction CU total is present. [Live ABI](../adr/001-quote-only.md) · [Runtime evidence](results/runtime.json)

**State decoding.** At width eight, authenticating the header, checking the request and seeking consumed depth used 865 CU on the ramp ladder and 858 on the spline. A separate diagnostic including a full scan of the selected side used 1,596 and 961 CU respectively. The full scan is performed when accepting new structural data. The read path can trust validated gateway-owned bytes. These diagnostics are standalone transactions and overlap with the full quote measurements. [Diagnostic opcodes and evaluator](../probe/src/surface.rs)

## Repricing and execution-time reliability

| Authorized action | Ladder CU / wire bytes | Spline CU / wire bytes | Live CU / wire bytes |
|---|---:|---:|---:|
| Anchor-only reprice, ramp, median of 30 | 322 / 341 | 322 / 341 | 357 / 399 |
| Full structural write, ramp, median of 30 | 1,940 / 1,392 | 685 / 392 | 358 / 431 |
| Four-level price-changing structural write, one per method per runtime | 620 / 432 | 1,147 / 464 | 426 / 431 |

The 64-level ladder costs 1,208 account bytes per publication, against 208 for the one-region spline. The four-level books occupy 248 and 280 bytes. An updater moves the anchor without a capital write. A structural update requires the owner, validates both sides and advances the epoch. The canonical live producer’s tier rewrite measures the wire/validation cost of that instruction. Its ramp remains fixed by code. The four-level fixture changes effective bid prices in **all three** publications and reads them back in fresh quotes. Each measured update writes the publication and payer, for 10,000 lamports on RPC. A writer can conflict with any transaction reading the same publication. The timed workloads were sequential. They establish cost per update and the account intersection. Required market-making frequency, adverse selection, real fill throughput and concurrent scheduling remain unmeasured. [Lifecycle and account layouts](contract.md) · [Repricing and setup receipts](raw/)

| Signed case | Observed result |
|---|---|
| Canonical producer switches to ordinary refusal | Scalar and batch abort with producer error 46. Both independently authorized binding books still return the correct four prices with zero producer calls. |
| Tight transaction budget | At 15,000 CU the live scalar query exhausts its budget. The binding spline answers the same four quantities in 2,648 CU. At 40,000 CU a separate six-point scalar query enters real producer CPI before exhausting the budget. |
| Reprice between signature and landing | A previously signed binding query reads the new anchor, 1,011. A structural change invalidates the old epoch. A fresh query accepts the new curve. |
| Invalid authority, data or time | Unauthorized updater actions, stale sequence, invalid shape, wrong lane/publication pairing and expired TTL reject. A valid update followed by an invalid write in one transaction leaves the captured publication bytes unchanged. |

A binding book removes the maker executable from the quote’s dependency chain. It can still refuse because of expiry, stale epochs, unavailable depth or a failed transaction. The maker bears the risk of its last authorized prices until an update lands or the publication expires. A live producer may instead report an honest per-quantity Unavailable, but a CPI error or an exhausted transaction budget can abort the enclosing operation. The independence result applies to a transaction that reads the binding book without invoking the failing producer. In a mixed route, invoking that producer elsewhere in the same transaction can still abort the entire route, including work on a healthy binding book. No fallback was installed or exercised. [Signed cases](raw/) · [Earlier producer-failure experiments](../decision.md)

## How much maker behavior fits

- **Continuous available size and monotone marginal impact.** Both publications bind exact integer-lot prices through their supported depth and directional capacity. Piecewise affine marginals compress a ramp. Constant levels encode discrete spread changes. The live stepbook shows that a public ladder can be an authoritative choice made by the maker, with an independent executable implementing the same economics.
- **Approximation at a fixed depth budget.** On a 10,000-lot unit-slope ramp, the one-region spline is exact. A 64-bin midpoint ladder matches the target at only 11 of 10,000 sizes on each side. Maximum absolute error is 3,744 quote atoms. The worst relative error is 7.70 bps and the p95 is about 0.37 bps. This is one documented approximation. Publishing it authorizes the approximated price.
- **Sparse sizes, discounts, age and inventory.** In the signed Surfpool ask at slot 1,212 the contextual maker declined 3 lots and quoted 4,048 atoms for 4. It can discount multiples of 7, move its center with inventory and widen its spread as its publication ages. A prefix book cannot represent a hole followed by an available size. To imitate an age-dependent spread, a publisher must submit updates, and a single anchor move cannot widen bid and ask in opposite directions. In 1,024 host observations across two sides, two inventories, four ages and sizes 1–64, a flat book calibrated to the initial one-lot quotes offered 200 sizes the live producer declined. Of the 800 jointly available quotes, 27 matched exactly. The largest errors were 1,116 atoms and 183.30 bps. Those rates apply to this calibration, while the hole at size 3 is a structural limitation. [Experiment](expressiveness.ts) · [Inputs and errors by side, age and inventory](results/expressiveness.json)
- **Capacity and privacy.** A separate signed regression uncovered an R02.1 research-preview discrepancy. With inventory +102 and a +100 long cap, selling one maker lot reduces inventory to +101. The deployed canonical producer and binding scheme both quote 1,002 atoms. The earlier research adapter incorrectly required an immediate return inside both caps. At `97571109` its preview now agrees with binding, scalar and batch on increases and reductions in this fixture. The 13 Surfpool signatures finalized, and the same fixture passed in LiteSVM. A financial planner is still required for either. Binding exposes executable terms in public state. Live programs can compute a proprietary strategy off-chain and publish derived parameters, but executable code and on-chain inputs remain public. Both experiments use synthetic strategies. Real-firm adoption, update cadence and independent feeds have no evidence in this phase. [Cap-edge observations and receipts](results/cap-edge.json)

## Phase gate and open decisions

| R02.2 requirement | Status and evidence |
|---|---|
| Same quantities and economics for scalar, batch, ladder and spline | Passed on the ramp and the independent stepped book. Full per-size status/gross parity, same-bank digest, both sides, consumed depth, and independently checked arithmetic. |
| Cost, decode, wire size and accounts | Measured in signed LiteSVM, Surfpool and native Agave. Separate E2E quote, producer, decode and update meters. Large-size binding case returns exactly 99,999,999,900,000,000 atoms at 100,000,000 lots. |
| Reliable operation under producer faults | Demonstrated for a separately authorized binding publication while an equivalent live producer fails. Data updates, expiry, revocation policy and the economics of stale liquidity remain material dependencies. |
| Financial and release boundaries | Release program and SDK sources unchanged. No new routing mode, executable financial instruction, fill, funding change or capital transfer. Cached financial admission and full-plan parity belong to R02.3. |
| Default-bank loader deployment | **Open blocker.** All new native tests used the default feature set and genesis-preloaded ELFs. The pinned SBF v0 image runs there but its fresh deployment was rejected. The prior SBF v3 rebuild was rejected with `invalid file header`. A signed binary replacement previously succeeded only on the explicit compatibility bank. Both transaction version and feature profile are recorded independently. [Loader results](../results/upgrade.json) · [Verifier output](../proofs/loader-verifier.txt) |

**Questions for the decision checkpoint.** Which maker strategies would voluntarily bind a public monotone curve over its full TTL? What update rate and bandwidth would be needed to maintain competitive spreads? Which revocation and consumed-depth rules should a future integrated candidate qualify before it can bind real capital? Quote CU leaves these open. R02.2 supplies evidence for a later financial/full-route comparison and makes no production architecture selection.

## Reproduction

The research worktree is `research/r02-binding-surfaces`, based on approved R02.1 commit `1cbe7c4c`. The original ramp harness and gateway are `e4cfe421`. The separate four-level producer and harness extensions are `ad209c8b`. Every timed row records the harness commit, program mode, input seed, actual sizes, public signature, account permissions and point vector. Later harness extensions rebuild the **same gateway ELF**. See [checks and environment](results/verification.txt) and [the four ELF hashes](results/elf.json).

The ramp runs 31 groups (one warm-up) at widths 1, 4, 8, 16 and 32 on all three runtimes. Even-numbered groups query contiguous sizes from one. Odd groups sample distinct sizes up to 48. The seed is `0x23c195 + (rep+1) × 7919`. Each group shares an authenticated anchor in [900,1100]. The timed mode order and width order are shuffled. The four-level LiteSVM sweep retains all five widths. Its RPC sweeps concentrate on eight points and have a different sequence of sampled size vectors from LiteSVM. Every environment still includes the ten same-bank diagnostics across all widths and sides. The two RPC runtimes each finalized 925 ramp and 185 four-level transactions, including the expected refusals. A first native ramp attempt exhausted local disk during the update series. Its partial measurements are excluded in full.

Run from the research checkout. Build the pinned R02.1 canonical and contextual ELFs at their original source revision, then supply their folders via `R02_CONTROL_DIR` (default `.local/r02`). Follow the R02.1 [reproduction instructions](../README.md). Each RPC command starts a new loopback bank. Set `RIVALT_AGAVE_VALIDATOR` to the v1-capable Agave 4.2.2 executable. Retain space for the native validator ledger and its RocksDB write-ahead log.

```sh
source ops/env.sh
bash research/r02/phase2/build.sh --steps
export R02_PHASE=2 R02_REPS=30
R02_RUN_DIR=.local/r022 node --import tsx tests/rpc-contract/r02-quote.ts litesvm
R02_RUN_DIR=.local/r022 R02_PORT=25621 bash research/r02/scripts/run-rpc.sh surfpool
R02_RUN_DIR=.local/r022 R02_PORT=25421 bash research/r02/scripts/run-rpc.sh native-agave
R02_BOOK=steps R02_RUN_DIR=.local/r022-step node --import tsx tests/rpc-contract/r02-quote.ts litesvm
R02_BOOK=steps R02_RUN_DIR=.local/r022-step R02_PORT=26221 bash research/r02/scripts/run-rpc.sh surfpool
R02_BOOK=steps R02_RUN_DIR=.local/r022-step R02_PORT=26021 bash research/r02/scripts/run-rpc.sh native-agave
node --import tsx research/r02/phase2/expressiveness.ts > research/r02/phase2/results/expressiveness.json
mkdir -p .local/r022-cap
for role in gateway canonical contextual; do ln -sfn "../r022/$role" ".local/r022-cap/$role"; done
R02_BOOK=cap-edge R02_RUN_DIR=.local/r022-cap node --import tsx tests/rpc-contract/r02-quote.ts litesvm
R02_BOOK=cap-edge R02_RUN_DIR=.local/r022-cap R02_PORT=26621 bash research/r02/scripts/run-rpc.sh surfpool
python3 research/r02/phase2/report.py
```

To regenerate the statistics using only the committed public evidence, run `python3 research/r02/phase2/report.py --verify-archives`. The exporter checks identical economic inputs and outputs across each quartet, signature uniqueness inside each bank, v1 version, actual invocation meters where available, expected sample counts and exact equality with finalized signature sets on RPC. The JSON reports contain min, median, p95, p99 and max. The public archives contain each observation and SHA-256 over the uncompressed file is recorded in the report. Private keys, WALs and serialized signed transactions are local fixture artifacts.
