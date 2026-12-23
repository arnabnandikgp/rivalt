# Evidence and reproduction

## Baseline and boundary

Control source 64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a, tree 208e9415b716011353d260a4f0b32c288fdf2de6. Clearing 0.3.0, local unified schema 7, maker A and B local pricing, timed test oracle, fresh bank for every invocation. The [earlier experiment](https://github.com/arnabnandikgp/rivalt/tree/c0f654f2104a9936f205362980cd6edcf076713e/research/gpr2) supplies design history only. No experimental financial code was imported from a research branch.

Local arm64 macOS. Cargo 1.97.1, cargo-build-sbf 4.1.0, Node 24.22.0, pnpm 10.23.0, Python 3.15.3. The pinned unified v1.54 platform-tools installation reported a corrupt toolchain. Both images used the same available v1.52 platform tools and SBF architecture v0. **All transactions were version 1, inline addresses only.** The SBF target is unrelated to transaction encoding. These measurements do not qualify the pinned v3 SBF build, upgrade or deployment. Upgradable programs were loaded at genesis and dumped back for byte comparison.

| Image | SHA-256 |
|---|---|
| Clearing control | `aa6b6ed07c6f6d8275d78cd6062fd20d4957189310c691831aca70b0eedf5dae` |
| Clearing disposable variant | `cbb29f86f486e0b444931bdb675f772bb8a8056b9aeb3ed395eb53e6573903c2` |
| Maker A | `3bfcaee865bd2348ca83f340332407fcd440731adb78942f02b83f9f383ddcaf` |
| Maker B | `d353c37e25bf03bf6d1b2c0d6d3a9da6e91d955e361142409a0888fc7a1dcb50` |
| Timed oracle | `d321bd4da1dfa3f8aa0ab0cd83415d541fa070ac6e693bf9b52f9567509d2423` |
| Instrumented Agave 4.2.2 c9c6f328, feature set 21b0d33a | `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e` |

## Matched signed banks

[Control](evidence/control.json) · [Pilot](evidence/pilot.json) · [Independent reconstruction](evidence/replay.json)

Both runs used 1,500 new funded isolated signers, ten setup batches of 150, an opening wave and a realization wave. Each trader starts with 42 atoms, pays one fee per fill and has 40 cash plus 30 unpaid at default. Each trade is one explicit lot against the same funded maker. The source debtor and backstop are additional to this population. The pilot pays out through a further wave of 1,500 separate claimant-signed transactions. A sample trace of unrelated BTC execution uses the existing three-nominee JIT route on market 0. Runs shared a local host with varying background load.

| Wave, 1,500 observations each | Median CU | p95 | p99 | Max | Bytes | Static / writable | Common writable | Observed ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Control open | 155,407 | 156,766 | 157,449 | 158,135 | 1,023 | 22 / 9 | 4 | 3,842 |
| Pilot open | 157,373 | 158,734 | 159,417 | 160,101 | 1,023 | 22 / 9 | 4 | 3,348 |
| Control realize | 166,565 | 167,738 | 168,420 | 169,104 | 1,023 | 22 / 9 | 4 | 3,884 |
| Pilot realize | 169,906 | 171,076 | 171,761 | 172,443 | 1,023 | 22 / 9 | 4 | 3,395 |
| Pilot redeem | 27,946 | 29,310 | 29,992 | 30,674 | 549 | 12 / 6 | 2 | 3,300 |
| Separate receipt materialization | 21,161 | 22,202 | 22,896 | 23,590 | 499 | 11 / 7 | 2 | 950 |

Each wave signs first, then submits in groups of up to 35. Elapsed time runs from first submission through observing all confirmed statuses. It excludes signing, setup, finality and receipt retrieval. It includes polling. These are short local bursts under varying host load. They do not establish sustained throughput or a speedup. Execution used the instrumented central greedy scheduler. All recorded large-wave assignments went to worker 0. In the pilot there were 5,100 opening assignments, 5,709 closing assignments and 1,520 payout assignments. The same signature may appear multiple times in the scheduler trace. Assignment counts are neither additional successful fills nor client resubmissions.

Common keys are actual intersections of writable keys from landed messages. The maker lane, its isolated position, execution record and shared short page overlap in the paired waves. Payouts share the cash ledger and settlement shard. These account dependencies serialize the tested work. Ordinary fills still use the four existing fee counters. The market-0 JIT sample cost 268,784 CU on control and 268,892 CU on pilot. That sample is outside the instrumented markets and cannot measure the new JIT liability overhead.

| Single signed observation | CU | Bytes | Static / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| Pilot verified default | 19,900 | 574 | 13 / 3 | 2,318,966 |
| Fee fold and insurance transfer | 17,809 | 697 | 17 / 10 | 2,422,196 |
| Control refusal, insufficient insurance | 44,575 | 1,093 | 28 / 16 | 2,389,564 |
| Partial draw, exposure transfer and seal | 93,719 | 1,357 | 36 / 18 | 2,437,379 |
| Fresh trade before any conversion | 159,238 | 1,152 | 24 / 10 | 2,416,123 |
| With shared cross witness, market 15 | 92,946 | 1,390 | 37 / 18 | 2,439,141 |
| With shared cross and prior receipt history, market 14 | 124,384 | 1,522 | 41 / 18 | 2,439,961 |

On the pilot bank the hold was recorded at slot 349. A BTC trade landed at 370, fee sweep at 372, insurance refusal at 373, takeover and seal at 385 and new exposure at 386. The interval includes deliberately injected failures, price changes, page preparation and other tests. The three successful financial transactions for observation, sweep and seal used 131,428 CU together. The 1,500 later payments used 42,415,838 more. Neither cost includes prior trading or a withdrawal to each wallet. A 1,357-byte inline message here is a v1 transaction on a local test bank.

The refusal cases include missing counter, omitted live record, omitted shared portfolio, stale cohort, unswept fees, late mark changes, old-credit trading, partial payment request, overclaim and repeat payment. In the rollback case instruction zero performs the seal and SPL transfer, and instruction one fails with 6009. The fixture compares affected writable state and the vault to prestate. Byte parity and log notifications for lifecycle transactions are checked against finalized receipts. Bulk waves instead use v1 signed RPC, confirmed transaction details and finalized signature status for each member. They do not have per-member WebSocket or database replay evidence.

## Directed variants

- [Joint](evidence/joint.json). Two independent books of three creditors on synthetic markets 14 and 15. Each has 90 face, 59 collected and one actually drawn. A common two-leg portfolio retains 298 atoms after fees. Both markets are restricted before 15 seals. Market 14 stays restricted while 15 resumes trading and pays out. A separate one-member receipt predating the first hold retains two atoms for later settlement. A stale generation cannot serve as an active witness. These synthetic IDs do not represent production listings.
- [Second event](evidence/second.json). Six winners, first reserve 120 from face 180. The new long has 41 cash after fees at entry 90. A mark of 40 makes its equity −9. A second verified hold blocks an ordinary request for 20. The first reserve, historical sources and ledger remain unchanged. This is a successful containment test and a liveness limit.
- [Capital changes](evidence/mutate.json). A request to release 41 against 40 cash and 30 unpaid fails. The maker takes one atom out of its healthy lane (58,677 CU), fails to reuse its old revision, then returns one atom (31,421 CU). After payment a claimant releases and withdraws 60 into its own token account in one transaction (34,407 CU). Other bulk payouts were to clearing cash.
- [Large liquidation](evidence/cohort.json). In a different book 1,500 one-lot longs enter at 120 with 20 cash after fees. Each has 4 equity versus 5.2 maintenance at 104. One fully breached tick transfers +1,500 to a funded receiver, leaving the original maker at −3,000 against two +1,500 positions. The 45,139 CU, 1,038-byte takeover used 25 static and 13 writable accounts, with no member account. All 1,500 materializations honored 104 after the mark moved to 125. The 30,000 collected split into 6,000 of funded member rights and 24,000 for settlement. Member materialization cost 31,746,012 CU in total. Finalizing the receipt cost 13,386 CU. This positive-equity collective transfer tests coexistence with the census. It did not invoke GPR or draw insurance.

Only complete runs with zero exit status are in the selected summaries. Retried local attempts included a wallet fixture setup error, a missed WebSocket signature notification after collective execution, exits without a clean suite status, and two runs crossing a UTC funding boundary (6019, FundingDue). These attempts are excluded. The second-event and cohort variants were repeated with shell tracing enabled in fresh banks. No funding check was disabled to get a result.

## Independent evidence

- [replay.py](replay.py) reconstructs the homogeneous book from execution terms, separately computing fees, cash, position effects, signed settlement and journal. It checks 4,507 states on the control and 6,011 on the pilot. Some are intermediate mathematical states inside one transaction. It compares the measured checkpoints and applies the awards eagerly in reverse claimant order. It does not reconstruct arbitrary finalized event streams.
- [writers.py](writers.py) and [results](evidence/writers.json) use the release Python ledger, seed 31107 and 2,200 randomized selections. There were 434 accepted fills, 177 collections, 64 payments, 118 withdrawals, 218 checkpoints and 82 fee sweeps. Rejected operations preserve the prior state. A shared cross debtor with 60 available and 50 due to each of two markets pays 50 then 10 in ascending market order even with reversed insertion. Repetition cannot spend another atom. A failed withdrawal rolls back collection. This independent reference ledger has its own scale.
- [temporal.py](temporal.py) and [results](evidence/temporal.json) use exact rational host arithmetic and 128 seeded paths under changing marks, signed funding, deposits, withdrawal, reduction, other-market action and a funding epoch advance. All 128 eager and selective comparisons agree. The two additional reserve generations consume grants of two and three from one gross allowance of five. A later top-up increases cash only. Non-integral amounts remain held in the model. The model provides no permission to pay new types of claims. It projects matched receiver transfers without executing the SBF planner.
- `pnpm test:financial` passed 68 tests, 13,540 Rust comparisons over 2,880 actions with 347 explicit refusals, plus 19,200 bundles with 12,958 rollbacks and 1,024 fee prefixes. Kani 0.68.0 / CBMC 6.11.0 verified five transitions on three sources and four stripes with a negative-stripe cover, and exact division for two faces from 1 through 12 including success and rejection covers. All three covers reached. These proofs do not prove the completeness of the SBF hooks.
- No new LiteSVM, Surfpool, SQL, production deployment, public bank, externally managed vault or multi-epoch live funding qualification is claimed.

## Reproduction

Use the repository [local setup](../../docs/operations/local-development.md), frozen dependencies and [scheduler instrumentation](../../tests/performance/agave-4.2.2-scheduler.patch). Work at the root on this branch, with the base Git object available. The original run reused installed packages and cached platform tools. Use new run names and free ports, and begin well inside an hourly funding interval. The native helper starts only a loopback validator. It requires the instrumented validator path. The flags after the port select joint, collective, second event and capital mutations respectively.

```bash
source ops/env.sh
export CARGO_NET_OFFLINE=true CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0
pnpm test:financial
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext --moduleResolution bundler --types node tests/rpc-contract/gpr3.ts
bash research/gpr3/build.sh control
bash research/gpr3/build.sh pilot
export RIVALT_AGAVE_VALIDATOR=/path/to/instrumented/solana-test-validator
bash research/gpr3/native.sh control 1500 finalControl 22041
bash research/gpr3/native.sh pilot 1500 finalPilot 22142
bash research/gpr3/native.sh pilot 3 finalJoint 22243 1
bash research/gpr3/native.sh pilot 6 finalMutate 22647 0 0 0 1
bash research/gpr3/native.sh pilot 6 secondVerified 22950 0 0 1
bash research/gpr3/native.sh pilot 1500 receiptCurrent 23051 0 1
```

```bash
export PATH="$PWD/.tools/kani/bin:$PATH"
mkdir -p target/proofs
cp research/gpr3/statistics.rs target/proofs/
(cd target/proofs && kani statistics.rs --harness stripe_conservation && kani statistics.rs --harness exact_split)
```

The compact summaries include executable hashes, lifecycle observations, scheduler assignments, key intersections, sample signatures and per-wave signature digests. Fresh runs have different identities, signatures and timings. Keep wallets, raw signed bytes, traces and local ledger data outside version control. Run the offline checks against the committed evidence with `python3 -B research/gpr3/verify.py`. To regenerate the summaries from complete local runs use the following commands.

```bash
cd research/gpr3
for pair in control:finalControl pilot:finalPilot joint:finalJoint mutate:finalMutate second:secondVerified cohort:receiptCurrent; do
  python3 -B summarize.py "../../.local/${pair#*:}" > "evidence/${pair%:*}.json"
done
python3 -B writers.py > evidence/writers.json
python3 -B temporal.py > evidence/temporal.json
python3 -B replay.py > evidence/replay.json
python3 -B verify.py
```
