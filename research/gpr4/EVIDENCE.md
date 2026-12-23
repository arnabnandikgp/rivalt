# GPR4 evidence and reproduction

[Decision](README.md) · [Contract](CONTRACT.md) · [Run verifier](verify.py) · [Eager reconstruction](evidence/replay.json) · [Moving books](evidence/markets.json)

## Scope and provenance

The independently qualified release is `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`, tree `208e9415b716011353d260a4f0b32c288fdf2de6`. The research parent is [#353](https://github.com/arnabnandikgp/rivalt/pull/353), `b52181cb2d612272f995b98bc656835d26f3628b`, tree `966f7f24a9099c4c4fc1797dff474210bfcc98dd`. The [original signed release comparison](../gpr3/EVIDENCE.md) remains the baseline. [control.json](evidence/control.json) in **this** directory reruns the GPR3 experimental executable. It reproduces the refusal at changed prices, completion at 90, and the second hold blocking an earlier payment. All 18 burst signatures finalized. The wrapper attempted to assign zsh’s read-only status variable afterwards, so we rely on finalized records and the matching GPR3 result for this control.

The bank generators, Rust additions, reference code and signed fixtures are pinned at `4c8ffb02a36c0fa464084c0915dc01aadc53b05c`. The two new executables are generated separately in ignored build output. No release program, crate, SDK, on-chain account or public deployment changed. The harness extends the local schema-7 decoder only for the selected research image. Test-market IDs 14 and 15 enable the overlays. GPR4 uses 14. Account suffixes and instruction reuse make these images unsuitable for an existing bank.

Local arm64 macOS, Cargo 1.97.1, cargo-build-sbf 4.1.0, pnpm 10.23.0, Node 24.22.0, Python 3.15.3, PostgreSQL 14.25, Kani 0.68.0 and CBMC 6.11.0. Clearing 0.3.0 with local-unified, two local-pricing makers and the timed local-marks oracle. Both images retain the GPR3 comparison toolchain, platform tools 1.52 with SBF target v0. **Every transaction is version 1 with inline addresses.** SBF target and transaction version are independent. Fresh genesis-preloaded upgradeable programs on loopback Agave 4.2.2 at c9c6f328, feature set 21b0d33a, instrumented central greedy scheduler. No new loader, pinned v3 SBF target, upgrade or public-cluster qualification.

| Component | SHA-256 |
|---|---|
| GPR3 control | `cbb29f86f486e0b444931bdb675f772bb8a8056b9aeb3ed395eb53e6573903c2` |
| GPR4 explicit review | `e4230e1d10697844277c404b1d12be6295eebaf5490c287b99f50b4a87f8f732` |
| GPR4 grouped review | `6c628ea2c1b48ced5bbc5a1645a697fde8bc0613b572e0713af0c3269d5be95e` |
| Maker A | `3bfcaee865bd2348ca83f340332407fcd440731adb78942f02b83f9f383ddcaf` |
| Maker B | `d353c37e25bf03bf6d1b2c0d6d3a9da6e91d955e361142409a0888fc7a1dcb50` |
| Oracle | `d321bd4da1dfa3f8aa0ab0cd83415d541fa070ac6e693bf9b52f9567509d2423` |
| Validator | `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e` |

## Signed experiments

All amounts below are quote atoms. A holder is a separately funded trader with its own signer, position and execution record. The debtor, maker, later borrower, receivers and test actors are additional. The harness uses real mint, deposit, margin, order and risk instructions. A liquidation observation uses current authenticated market inputs. A later transaction rechecks current economics. Each row below is one bank.

| Book | Signed burst transactions | Observed result |
|---|---:|---|
| [GPR3, six flat](evidence/control.json) | 18 | 180 face, 120 reserved at 90. G2 held G1. |
| [Six flat plus a live gain](evidence/gain.json) | 24 | At 89, 180 flat and 6 open. 91 collected and 2 insured. Six owners received 15 each, the active maker 3 after closing. Its tick offset moved from 1 to 0. |
| [Six flat plus a live loss](evidence/repeat.json) | 23 | At 91, receipts of 180/126 and 174/120. Paid the first creditor during the second hold, then the maker after close and the remaining five in reverse order. |
| [1,500 flat](evidence/repeat1500.json) | 5,999 | 45,000/31,500 then 43,500/30,000. The second draw was zero. Both receipts ended at zero face and zero reserve. |
| [Six open shorts](evidence/band6.json) | 17 | 192/96. All projected. First award paid, 81 still protected. |
| [1,500 open shorts](evidence/band1500.json) | 4,499 | 48,000/24,000. Trade before first projection, all projected, one close and payout. 47,970 face and 23,985 protected remain. |

The six- and 1,500-trader books use different risk widths where needed. The explicit six-holder test intentionally crosses a tick. The large grouped run deliberately packs the active side into one wide tick. At 89 the grouped book would need a 16/31 ratio. Neither entry group has an integral award. The instruction refused it. At 88 exact distribution was possible. No fractional amount was rounded away to make the test pass.

**Journal checks.** For the two large overlapping receipts, 500 insurance − 27,500 written off + 27,000 impaired = 0. For the large open book, 385 − 24,385 + 24,000 = 0. These postings come from the physical transfer, individual remaining debts and reductions in face. The tests derive each before checking signed claims. [replay.py](replay.py) also recomputes funded cash, fees, reserves, paired lots and claim ownership. It checks 6,018 intermediate states on the large explicit book. The grouped reconstruction walks original entries, recomputes rights, quantity, summed W, generation, active cash and the post-close cell. The signed harness reads all 1,500 holder accounts in both cases. The compact files retain aggregates, sample signatures, transaction digests and lifecycle receipts. They cannot replace a fresh run for independent inspection of every account byte.

## Complete transactions

Each line is **one observed transaction**. CU is taken from the landed execution. Loaded data comes from simulation. Key counts include the payer and programs. No estimate of sustained throughput follows from these rows.

| Operation | CU | Wire bytes | Keys / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| GPR3 six, at 90 | 93,399 | 1,357 | 36 / 18 | 2,437,379 |
| Six, at 89 with active gain | 119,367 | 1,390 | 37 / 21 | 2,463,593 |
| Six, at 91 with collection | 116,006 | 1,390 | 37 / 21 | 2,463,593 |
| 1,500 flat, first cutoff and transfer | 116,232 | 1,390 | 37 / 21 | 2,463,593 |
| Earlier award during second hold | 29,504 | 678 | 14 / 7 | 2,341,019 |
| 1,500 flat, second cutoff and transfer | 128,620 | 1,456 | 39 / 21 | 2,464,043 |
| Six active, grouped cutoff | 90,475 | 1,324 | 35 / 19 | 2,475,319 |
| 1,500 active, grouped cutoff | 90,309 | 1,324 | 35 / 19 | 2,475,319 |
| Fresh trade before projection | 140,016 | 1,152 | 24 / 10 | 2,453,891 |
| First member projected | 21,624 | 566 | 13 / 6 | 2,357,043 |

The first explicit transfer on the large book landed in slot 383. A new borrower traded in 392, the second hold landed in 396, G1 paid in 400 and G2 resolved in 403. The grouped commit landed in slot 359, a fresh trade in 363 and first projection in 365. These are observed orders of events. The fixture itself serializes many steps.

### Deferred work and contention

| Phase | n | CU median | p95 | p99 | Max | Total CU | Bytes | Keys / writable | Shared writable | Slots used |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Explicit open | 1,500 | 157,762 | 159,123 | 159,803 | 160,488 | 237,044,613 | 1,023 | 22 / 9 | 4 | 7 |
| Explicit realize | 1,500 | 170,294 | 171,466 | 172,149 | 172,835 | 255,609,470 | 1,023 | 22 / 9 | 4 | 8 |
| Remaining G1 payments | 1,499 | 29,487 | 30,851 | 31,533 | 32,215 | 44,697,849 | 582 | 13 / 7 | 3 | 4 |
| Short at 118 | 750 | 158,496 | 159,852 | 160,532 | 160,875 | 119,110,378 | 1,023 | 22 / 9 | 4 | 4 |
| Short at 122 | 750 | 158,660 | 160,020 | 160,703 | 161,390 | 119,156,351 | 1,023 | 22 / 9 | 4 | 4 |
| Remaining projections | 1,499 | 21,624 | 22,988 | 23,670 | 24,352 | 32,911,213 | 566 | 13 / 6 | 3 | 3 |

All 1,500 projections together consumed **32,932,837 CU**. All 1,500 G1 payments together consumed **44,727,353 CU**. The first payment required an extra signature compared with the wave. G2’s maker payment was separate. The immediate commits have bounded cost on these fixtures. The deferred work dominates total compute.

The explicit fill opens use the same maker and short page. Payouts write the common cash ledger, settlement shard and receipt. Permissionless projections share the payer, ledger and short page through the experimental use of the existing collection interface. The instruction requests write privileges even when a particular value stays constant. See the actual address intersections in `waves.common`. All measured large-wave assignments were to worker 0. A scheduler may assign the same signature repeatedly. For example, 1,499 projections generated 1,544 assignments. The harness signed before submission, sent groups of up to 35 and observed all confirmations in 2,572 ms for the projection wave and 2,733 ms for the payment wave. These timings exclude signing, later finality and individual receipt retrieval. The large runs shared a machine with other workloads.

## Same bank, separate markets

[Joint observations](evidence/controls.json) · [Cross sessions](../../tests/rpc-contract/v03-cross-session.ts) · [Packed ADL fixture](../../tests/rpc-contract/v03-adl-rpc.ts)

The joint test interleaved the six-creditor 91 book with ordinary cross liquidation and emergency ADL. All 23 burst signatures finalized. The report retains 333 labeled lifecycle transactions including 35 expected refusals. The local cross-session candidate check used PostgreSQL. The timeline demonstrates coexistence across different markets in one domain. The cross debtors and ADL pair did **not** enter market 14’s recovery cohort.

| Slot | Verified event |
|---:|---|
| 274 | Default observed in 14. |
| 562 | SOL paid a claimant while two cross-market holds remained. |
| 565–569 | Late ETH refusal rolled back BTC collection. On retry, 60 funded atoms paid BTC 50 and ETH 10. BTC paid a claimant. ETH still owed 40 and refused an ordinary payment. |
| 679–680 | Following a real one-lot takeover on another account, the rebound made further liquidation ineligible. Exit from the session did not permit a withdrawal below initial margin. |
| 701 | One atom covered 0.4 BTC debt, 0.5 SOL debt and 0.1 dust. The missing-shard withdrawal failed first. |
| 867–868 | After a late failure restored both order books, a single ADL pair on market 6 closed one lot for 99, with 101 collected and one atom sacrificed. Each side had 32 live orders. Both 33rd placements were refused. All 64 orders released atomically and a third party’s order was unchanged. The committed pair used 166,874 CU, 1,184 bytes and 31 keys, 14 writable. Replay failed. |
| 908, 924, 927 | Market 14 executed G1, paid a protected G1 creditor while G2 was pending and executed G2. Both receipts drained. The reconstructed market result exactly matched the six-holder run without the intervening controls. |

A conservative refusal on a recovery source with existing obligations is still required. This test does not authorize a GPR haircut to clear resting orders. The earlier [collective receipt and shared-row runs](../gpr3/EVIDENCE.md) and GPR4 Rust controls cover different aspects of compatibility. Neither new signed image proves GPR across all simultaneous portfolio and funded reserve types.

## Independent checks

- [Reference books](markets.py) run 8 prices from 86 through 93, 7 cumulative funding indices from −3 through +3, and three top-ups to debtor two of 0, 3 or 7. Each of the 168 books begins with separately funded lanes, two short commitments per owner, two borrowers owing two lots apiece and two independent two-lot receivers. The unmodified Python ledger handles actual pre-cutoff activity, failed ordinary transfers and collections. A research-only atomic projection uses copies of the independent ledger’s legs to match both borrowers to receivers, rebase the four continuing positions and preserve exact rational rights. It matches the grouped calculation and rechecks subsequent movements of price and funding. In 72 cases the short side paid due funding before sharing gains. This exercise uses the reference ledger’s own unit scale. No signed recovery with nonzero funding or two simultaneous borrowers is claimed.
- [Cell test](markets.py) uses seed 4217, 256 books of 128 one-lot shorts and eight snapshots per book. Prices, cash, current funding and tick width vary. Each round changes one position. Each of the 7,042 cells is compared against its exact members. A sufficient bound certifies 107,882 observations. A further 11,070 were individually acceptable but the bound was too loose. The other 143,192 belong to cells that fail at least one exact criterion. No false acceptance was observed. The test recomputes extrema. Maintaining them under concurrent writes is a separate requirement.
- [Release Rust controls](controls.rs) cover funded and reserved capacity, a matched three-lot ADL at 299 aggregate notional, protection of earlier realized credit, a collective reservation of four with a three-atom refund in either processing order, external vault accounting and proportional unlock with mixed inventory. The two equal vault owners have 60 idle, 40 committed and a 20-unit open award. Pure share arithmetic would accept a 60-unit redemption if handed NAV of 120. The controller must independently enforce the clean post-close checkpoint. This is a library test, with no signed vault permission to redeem against an open gain.
- [Kani](proofs.rs) proved three bounded properties with all five covers reached. The first uses two u8 budgets and four attempts with an independent authority, receipt and late-failure choice. The second proves a two-member half recovery at zero funding with exact even gains. The third proves the host cell bound for one symbolic member, u8 prices, cash and bounds and an i8 funding index. An attempted lower-edge example with a loose upper entry bound was unreachable. The final proof explicitly asserts that equality requires both bounds tight and reaches a valid lower-edge example. These are arithmetic and state-machine checks. No claim is made about verification of the SBF parser or all clearing writers.
- Release regressions passed 68 Python unit tests, 24 seeds, 2,880 actions, 13,540 Rust comparisons, 347 explicit refusals, unified fee checks and 74 Rust tests under unified. Four GPR4-specific Rust tests passed. Strict TypeScript checking of the fixtures, Rust formatting, shell syntax and the six original GPR3 summaries passed.

## Reproduction

Use the repository [local setup](../../docs/operations/local-development.md) with frozen dependencies. Keep the release Git object available. The commands below assume a warm tool cache. Use unique directories and non-overlapping free ports. Start inside one funding epoch with sufficient time before the next boundary. Run builds sequentially because both generators use `target/gpr-bank`. The joint fixture needs local PostgreSQL tools. It creates a private temporary Unix socket, database and fresh validator. No public endpoints are required.

```bash
source ops/env.sh
export CARGO_NET_OFFLINE=true CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0
pnpm test:financial
CARGO_TARGET_DIR="$PWD/target/controls" cargo test --locked -p rivalt-v03-core --features unified
bash research/gpr4/controls.sh
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext --moduleResolution bundler --types node tests/rpc-contract/gpr{3,4}.ts
rustfmt --edition 2021 --check research/gpr4/{cutoff,band,proofs,controls}.rs
for script in research/gpr4/*.sh; do bash -n "$script"; done
python3 -B research/gpr3/verify.py
python3 -B research/gpr4/markets.py
python3 -B research/gpr4/verify.py
export PATH="$PWD/.tools/kani/bin:$PATH"
mkdir -p target/proofs
cp research/gpr4/proofs.rs target/proofs/
(cd target/proofs && kani proofs.rs)
```

For a new signed run, supply a local validator with the [existing scheduler instrumentation](../../tests/performance/agave-4.2.2-scheduler.patch). The control below rebuilds the pre-existing GPR3 pilot. This investigation reused the already built image and verified its hash. Every run uses an empty ledger.

```bash
bash research/gpr3/build.sh pilot
bash research/gpr4/build.sh pilot
bash research/gpr4/build.sh band
export RIVALT_AGAVE_VALIDATOR=/path/to/instrumented/solana-test-validator
bash research/gpr3/native.sh pilot 6 previous 23351 0 0 1
bash research/gpr4/native.sh pilot 6 lift2 23681 91
bash research/gpr4/native.sh pilot 6 dip2 23792 89
bash research/gpr4/native.sh band 6 cohort6 23903 88
bash research/gpr4/native.sh pilot 1500 fullRepeat 24458 91
bash research/gpr4/native.sh band 1500 fullBand 24569 88
bash research/gpr4/joint.sh together 24790
```

Generate compact reports in a disposable checkout when updating the evidence. The checked-in verifier reads only the summary files. [The summarizer](../gpr3/summarize.py) checks signature uniqueness and scheduler stages on the burst inputs, and version, WS/finalized agreement and actual receipts on labeled lifecycle inputs. The RPC harness waits for every burst signature to finalize before writing its successful result. The lifecycle subset includes entries labeled `portfolio individual`. It excludes unrelated fixture setup.

```bash
for pair in previous:control lift2:repeat dip2:gain cohort6:band6 fullRepeat:repeat1500 fullBand:band1500 together:controls; do
  python3 -B research/gpr3/summarize.py ".local/${pair%:*}" > "research/gpr4/evidence/${pair#*:}.json"
done
python3 -B research/gpr4/markets.py >research/gpr4/evidence/markets.json
python3 -B research/gpr4/verify.py --save
python3 -B research/gpr4/verify.py
```

Keep the ignored raw captures and keys private. Slots, generated addresses, signatures, retries and CU can vary between runs. The verifier compares financial transitions, profile hashes and expected outcomes. For a toolchain change first review the control binary differences.

## Fixture corrections

Early runs exposed incomplete page coverage, an assertion missing nine atoms swept into insurance, an assumed 500 insurance atoms when only 385 were funded, expiry of a SOL quote during the longer cross scenario and a read-only snapshot in the setup takeover. The completed fixtures prepare the required tick, include the second sweep, size the active borrower against real insurance, refresh the SOL quote at the same price and request the writable risk snapshot only on the research bank. The reserve, fee cap, expiry, budget and account checks were retained. Failed attempts are excluded from successful-run timing.
