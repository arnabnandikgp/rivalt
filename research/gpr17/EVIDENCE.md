# What ran and how to reproduce it

[Decision](RESULT.md) · [Frozen witness](WITNESS.md) · [Normalized actions and observations](evidence/native.json) · [Reference grid](evidence/grid.json)

The development parent is [PR 367](https://github.com/arnabnandikgp/rivalt/pull/367). The witness revision is [41557fa7](https://github.com/arnabnandikgp/rivalt/tree/41557fa751dba39daa49105aca62ae11dbed0190). Release inputs are from 64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a. The separate journal has no token, custody or authority over release accounts. There is no transition or migration path in this change.

## Calibration

Three fresh synthetic banks used the original GPR16 drivers, instrumented Agave 4.2.2 c9c6f328, schema 7 local-unified, signed V1. The validator SHA-256 was `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e`. The pinned images were reused and the loaded dumps compared to their inputs. The [baseline record](evidence/baseline.json) matches GPR16 in images, normalized [lifecycle](../gpr16/evidence/lifecycle.json), selected costs, errors and reference output. The [independent replay](../gpr16/audit.py) checked 54 snapshots. A private PostgreSQL replay matched each snapshot and refused stale service. LiteSVM reproduced both cuts in each candidate schedule including two refusals per cut and all 20 writable data accounts. This is evidence about the old adapter.

| Bank | Signed submissions | Expected refusals | Checkpoints | Finalized blocks |
|---|---:|---:|---:|---:|
| adl17 | 74 | 2 | 6 | 129 |
| early17 | 137 | 13 | 24 | 353 |
| late17 | 137 | 13 | 24 | 379 |

## Native comparison

The [prehistory](../../tests/rpc-contract/gpr17-cross.ts) uses real local clearing with synthetic tokens, timed marks, two markets, matched maker entries, active BTC-only capacity, a committed ETH hold, an authorized isolated pair, and a refused cross liquidation. In that fixture the debtor, B and C have isolated accounts. X has two open cross legs. Z holds the other side of X's BTC. The refusal is custom 6039, after the pair. Control stops with ETH pending and a ten-atom pool. The custody check uses the existing harness’s seven-atom vault excess.

The [journal harness](../../tests/rpc-contract/gpr17-journal.ts) appends separate signed V1 transactions to the same bank. It projects the observed cross cash, BTC mark, loss and receiver capacity into the [research SBF program](bank/src/lib.rs). The remaining parameters are fixture constants that the [receipt check](receipts.py) reconciles. A signed journal owns its own 4,096-byte data account. The program never reads the clearing accounts. The measured transfer is a quantity and signed obligation posted inside that journal. A deployment would also have to authenticate the inputs, update all clearing accounts, reindex risk, emit events and service the claims. No throughput comparison is valid between the journal and clearing.

P writes the effective book at the decision. G writes a complete image for each of two pending decisions, reads the latest for the next cut and can later copy that image into current rows. The BTC quantity and obligation are part of the decision header. No old BTC application is deferred. G's full images are intentionally expensive in space. This is enough to check economic timing and can give no evidence of scalable deferred application. A signed seven-source rebound fixture represents A, B, D, R, C, X and Y. It omits the neutral, flat maker. The deposited balances and fills between G1 and G2 are fixture inputs inside the adapter. No new real trading, payer withdrawal, liquidator transfer or keeper service is implied by the journal.

Each combined history has 103 control and setup submissions followed by 28 journal submissions. There are two expected control refusals, two zero-capacity holds, six rollbacks on a repeated cut within one transaction and three rejected repeated applications. The signed LiteSVM run uses independent transactions on the same program image and checks all journal data against Agave after each submission. The reducer checks finalized error, CU, signature, recorded wire identity, simulation, WebSocket agreement and block continuity. It compares runs without assuming identical slot numbers. The [image check](reconstruct.py) recreates all eight complete decision images byte for byte from normalized rows including earlier G layers. The earlier 100-submission development control omitted the receiver. A 103-submission calibration added it. Neither is included as a decision replicate.

| Signed action, one sample per bank per arm | P CU | G CU |
|---|---:|---:|
| Matched ETH loss with BTC transfer | 182,201 | 182,202 |
| Diagnostic with three extra cash atoms | 105,817 | 105,818 |
| Original first decision | 97,864 | 97,865 |
| Independent second decision | 117,363 | 117,364 |
| Apply one final image | No deferred image | 190 |

## Host and proof scope

* [Host](host.rs) and [engine](engine.rs) use real unified-core entries, market health, the ADL pair and receiver transfer arithmetic. A temporary equivalent maintenance input models the capped ETH contribution when calling the core transfer routine. It is never booked, collected or made withdrawable. The selected BTC leg is strictly worse. The peer loss becomes a flat obligation of 29. X retains 30 of cash against it. BTC net base remains zero including the receiver and Z. The journal records the receiver increment. The full account and Z stay external to its fixed ETH rows.
* [Independent oracle](oracle.py) uses P01 legs, fractions and explicit rounding. The 6,510 rows compare admission, loss, ETH awards, maintenance and the revision's choice under fixed first-cut conditions. The [vector file](evidence/vectors.json) includes 12 rebound branches across signs, B's payment timing and presence of X/Y. Reflected A has 19 after fees to stay above the higher reflected MM. The other vector entries include arithmetic or specification examples only. They confer no integration coverage. Matching search exhausts the supplied small books, including no receiver and no eligible opposite. There is no universal six-position proof.
* The [census](census.py) repeats the 144 historical valuation screens. The old comparator ordered offers by key and treated seven atoms as a coverage threshold. The new diagnostic injects up to seven atoms and uses position-local awards on residual cases. It tests an unbacked prior and an alternative attaching every prior on a live row. Prior vintage and mandate provenance are missing. The old books do not establish executable prehistories or a particular owner aggregation rule. Full-cash controls only establish coverage of the computed debt.
* [Kani](proofs.rs) 0.68.0 and CBMC 6.11.0 passed five small harnesses with [11 reached covers](evidence/proofs.json). They check two-face floor and dust, a three-lot cumulative release and own-only use, two-bit membership, capped contribution and tick inequalities, and abstract retry and retirement. Amounts are 0–15, signed values −8 through 7, arithmetic i128. There are no loops needing explicit unwind. One overflow assertion in the standard library negative-divisor branch of div_euclid is unreachable for a divisor of four. The membership and progress models are abstract. There is no proof of full program or service correctness.
* Regression checks passed 68 reference tests, 2,880 actions over 24 seeds, 13,540 Rust comparisons, 347 explicit refusals, 19,200 fee bundles, 74 unified core tests and 3,172 maker vectors per implementation. TypeScript checking passed. No deployment, external orders, paid services or migration.

## Reproduction

Use the [pinned tools](../../docs/operations/local-development.md), local fixture dependencies, Kani and the instrumented validator. All commands start at the worktree root. Use fresh names and unused local ports for new banks. Keep the raw data in ignored paths.

```bash
source ops/env.sh
pnpm install --frozen-lockfile --ignore-scripts
pnpm typecheck
pnpm test:financial
pnpm test:makers
cargo test --locked -p rivalt-v03-core --features unified
p=research/gpr17
bash "$p/verify.sh"
python3 -B "$p/close.py" "$p/evidence" target/gpr17/review
python3 -B "$p/decision.py" --close target/gpr17/review/scorecard.json
cmp "$p/evidence/close.json" target/gpr17/review/close.json

export RIVALT_AGAVE_VALIDATOR="$PWD/.local/agave-contention/instrumented/solana-test-validator"
bash research/gpr16/build.sh
shasum -a 256 -c "$p/witness.sha256"
python3 -B research/gpr16/native.py control adl17 43500
python3 -B research/gpr16/native.py eager early17 43600
python3 -B research/gpr16/native.py candidate late17 43700
python3 -B research/gpr16/pg.py adl17 early17 late17
python3 -B research/gpr16/collect.py target/gpr17/baseline adl17 early17 late17
python3 -B research/gpr16/audit.py target/gpr17/baseline
cmp research/gpr16/evidence/lifecycle.json target/gpr17/baseline/lifecycle.json
python3 -B "$p/cross_bank.py" combined17 44400
python3 -B "$p/cross_bank.py" repeat17 44500
python3 -B "$p/receipts.py" target/gpr17/native.json combined17 repeat17
python3 -B "$p/reconstruct.py" target/gpr17/native.json
python3 -B "$p/review.py" target/gpr17/native.json
```

A fresh genesis changes block ranges, payer signatures, input digests and slots. The expected economic record, action summary and images are deterministic for this profile. The digest list intentionally includes local built images. The report generator leaves detailed raw data outside the branch.
