# GPR16 verification record

[Decision](README.md) · [Implementation blueprint](BLUEPRINT.md) · [Observed states](evidence/lifecycle.json) · [Costs, images, replay and refusals](evidence/results.json)

Research parent [PR 365](https://github.com/arnabnandikgp/rivalt/pull/365) at `14d242783d7889e67eb4e765a9188823ee6d1e33`. Control sources `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`. GPR16 executable sources and verification drivers `0f3746387b6fa14785f1a1ade9d0669431d8dfc2`. The adapter copies the pinned release inputs into an ignored build directory, applies local-only changes and requires a new genesis. The loaded dumps matched the built images. Both trials used the same candidate image.

## What was measured

Three fresh synthetic loopback banks ran the schema-7 local-unified profile. Each used Agave 4.2.2 (c9c6f328), signed V1 transactions, instrumented central scheduling, two maker images and the timed oracle. No contention benchmark was run. SBF v1.52 arch v0, Rust 1.97.1, Node 24.22.0, pnpm 10.23.0, Python 3.15.3, PostgreSQL 14.25, Kani 0.68.0 and CBMC 6.11.0.

| Artifact | SHA-256 |
|---|---|
| Instrumented validator | `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e` |
| Control clearing | `aa6b6ed07c6f6d8275d78cd6062fd20d4957189310c691831aca70b0eedf5dae` |
| GPR16 clearing | `b0958cef5c6e0aa05b717111e186d29ae5458c23975b608d630fe52406aab36d` |

| Run | Signed submissions | Expected refusals | Financial snapshots | Finalized blocks | Risk events | Execution journal rows |
|---|---:|---:|---:|---:|---:|---:|
| ADL through first pair, adl16 | 74 | 2 | 6 | 151 | 16 | 4 |
| Pay B after first loss, early16 | 137 | 13 | 24 | 347 | 37 | 6 |
| Pay B after second loss, later16 | 137 | 13 | 24 | 339 | 37 | 6 |

Counts cover the fills harness, including its setup. Custody, risk and reserve prerequisites ran separately. Each transaction was compared to simulation and its WebSocket outcome and matched to the signed wire, finalized receipt, CU limit and captured block interval. The [extractor](collect.py) checks these artifacts and omits keys, signatures and raw wires from the tracked evidence. Exact integers may exceed JavaScript safe integer range. The selected cost tuples are CU, wire bytes, loaded accounts and finalized error.

| Successful operation | CU | Bytes | Loaded accounts |
|---|---:|---:|---:|
| Control first JIT pair | 296,090 | 1,570 | 29 |
| Candidate first JIT pair | 301,212 | 1,604 | 30 |
| Candidate insured takeover | 72,909 | 1,093 | 28 |
| Control bankruptcy pair | 63,992 | 1,085 | 28 |
| G1 common mark and settlement | 179,446 | 1,382 | 37 |
| Place packed reservation | 35,829 | 926 | 15 |
| Owner cancellation | 13,465 | 546 | 10 |
| Resume trading, two nominees on buy | 397,726 | 1,912 | 38 |
| G2 common mark and settlement | 190,294 | 1,382 | 37 |
| Subsequent short takeover | 62,243 | 862 | 21 |
| Subsequent long takeover | 64,938 | 895 | 22 |

The first JIT transaction contains two fills through the same maker. The measured extra 5,122 CU and 34 bytes include enrollment and another writable account. Both recovered positions and unchanged peers are in the cut account list. The control pair does less work. Including the separate hold and permit, successful G1 processing took 105,659 CU for the control and 221,111 for GPR. G2 took 235,595 CU. Totals exclude unsuccessful attempts, later payments and the cost of finding willing counterparties. No linear throughput estimate follows.

## Financial replay

The [Python oracle](audit.py) uses [P01](../../tests/reference/ledger.py) with millionth-atom precision, translating to the execution ledger's trillionths at comparison. It applies fills at average entry, closes and reopens on the common mark, derives collections, allocates awards from collected cash and computes exact maintenance from positions. The sequence of operations and selected counterparties are fixture inputs. The oracle independently computes the financial effects of those choices. It does not model a search across unknown liquidity.

1. A, B, C, D, R and maker M start with 13, 17, 11, 11, 30 and 45. C buys and B sells at 100, then C defaults at 89. C pays 10 and insurance moves 1 into custody. R takes the long. A buys and D sells at 89. The first five snapshots match across images after excluding the candidate registry. Each trader fill costs one fee atom.
2. At 67, R cannot accept another long. A owes 22 and contributes 12. Control pairs at 77 and ends with 23 in the pool. GPR collects R's 22 too. Existing pool 11 plus 34 collected backs 45 of 55. B and D receive 27 and 18. D remains short. Its tick moves from 24 to 19 as the short coordinate moves from 99 to 77.
3. A deposits 19 and C deposits 21. C reserves 8, then cancels. A second maker posts a more expensive ask. The winning maker fills C's buy and A's sale at 67. The competing position stays byte-identical. One uncovered minute ends at zero after the required grace. Eight trusted depth samples in the next minute use two lots, bid gross 152, ask gross 154 and mark 69. The 1% hourly cap gives a +0.0115 index change. This is signed synthetic reporting.
4. At 79.0115 the index-adjusted move is 12. D owes 12 against cash 10. A can contribute the other 12. R's long nets against D. C and R each get 11 of 12. D's original 18 stays funded. Immediately after G2 the reserve is 40 or 67 depending on B's prior redemption. Either way the new pool is zero. Locked payments on D after G1 and C after G2 refused.
5. Premature liquidation of A refused. At 85.0115 A gives up its short and pays 6. At 59.0115 C gives up its long and pays 20. R closes and receives the resulting ordinary 26. The final duplicate payment refused. Both schedules ended at A 0, B 43, C 11, D 18, R 45 and M 45. The other maker retained 45. Six pending fee atoms and the pre-existing seven-atom unallocated surplus reconcile to the vault. No external wallet exit was tested.

At each recorded snapshot the oracle checks signed exposure, the active and reserved allocations, insurance, basis, funding, execution sequences, exposure generations, reservations, tick contributions and the claims equation. It derives the journal from insured write-off, insurance injection, unrecovered debt and impairment. The two losses sum to 12 and the matching impairment to 12. The trial generated zero dust. Tick incarnation values are read from the execution records and checked against their cells. They are not predicted independently.

## Runtime evidence and limits

* **Native refusal and retry.** Omitting the flat maker's execution record failed in each generation. The earlier hold remained in force and a one-atom payment request failed. A transaction containing the same cut twice failed at instruction two. The single complete cut then succeeded. These runs also include a setup refusal, exhausted capacity and insurance, early award requests, a healthy liquidation refusal and duplicate payment. Full earlier-award redemption during a subsequent hold was outside this comparison.
* **LiteSVM.** [Four pre-cut forks](../../tests/rpc-contract/gpr16-runtime.ts) exercised a missing record, duplicate instruction and single valid cut each. Both failed attempts preserved all twenty writable instruction account data buffers. All four successful transitions matched native CU and post-state bytes. This excludes payer fees and network scheduling.
* **PostgreSQL.** [The indexer test](../../packages/indexer/test/gpr16.ts) replayed each ordered block interval into a fresh deployment namespace. It compared active members, cell totals, generations, coordinates, cash and discovery against native snapshots. Restricted snapshots returned all active members for review. A disconnect and reconnect before the next projected block refused discovery at the later fence. Replaying the entire interval again left block, event and execution journal counts unchanged. At the rebound only D was due. Feeding its old cell to the classifier returned safe. Reopening in the program depends on current on-chain state. The database was checked offline.
* **Kani.** [Four bounded harnesses](proofs.rs) and four cover goals passed. Two faces up to 15 atoms bound the division remainder, small signed long and short coordinates exercise the maintenance cell inequalities, and byte-sized balances exercise separation of prior rights. These models do not verify the deployed program, every financial state or keeper progress.
* **Regression.** The release financial suite passed 68 tests, 24 seeds with 2,880 actions, 13,540 Rust comparisons, 347 explicit refusals and 19,200 fee bundles. Unified core passed 74 tests. Maker parity passed 3,172 vectors in Rust and the SDK each. The index classification suite passed two tests. The strict TypeScript check and Rust formatting passed. Both builds emitted existing warnings and passed the stack-frame check.

An earlier control without full interval capture is excluded. Three development attempts stopped on a missing short-side page, unnecessary keeper accounts on owner cancellation and premature uncovered rollover. The fixture corrections are in the driver. Complete fresh banks supply the figures above. Full release qualification, deployment, public RPC, competing keeper scheduling, general book scaling and withdrawal to an external wallet were outside this trial.

## Reproduction

Use the repository's [pinned setup](../../docs/operations/local-development.md), PostgreSQL tools, Kani and its instrumented local Agave binary. Run from the repository root. The offline check reads the committed observations, type-checks both clients and runs the bounded proofs. Fresh runs use unused local directory names and free ports.

```bash
source ops/env.sh
pnpm install --frozen-lockfile --ignore-scripts
bash research/gpr16/check.sh
pnpm test:financial
cargo test --locked -p rivalt-v03-core --features unified
pnpm test:makers
node_modules/.bin/vitest run packages/indexer/src/v03-risk-classification.test.ts

export RIVALT_AGAVE_VALIDATOR="$PWD/.local/agave-contention/instrumented/solana-test-validator"
bash research/gpr16/build.sh
python3 -B research/gpr16/native.py control adl16 42700
python3 -B research/gpr16/native.py eager early16 42800
python3 -B research/gpr16/native.py candidate later16 42900
python3 -B research/gpr16/pg.py adl16 early16 later16
python3 -B research/gpr16/collect.py target/replay16 adl16 early16 later16
python3 -B research/gpr16/audit.py target/replay16
diff -u research/gpr16/evidence/lifecycle.json target/replay16/lifecycle.json
```

The validator starts on loopback with a disposable ledger. PostgreSQL runs on a temporary private Unix socket. Raw evidence stays under ignored local directories. Genesis, signatures, elapsed blocks and raw digests vary between repetitions. Reproduction compares the normalized financial snapshots. The [blueprint](BLUEPRINT.md) describes the boundary between this adapter and a fresh release implementation.
