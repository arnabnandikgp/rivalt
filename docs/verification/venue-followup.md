# Venue qualification after VQ02

These local tests retain the financial code at `516bbd1f`. The [first 15 banks](venue-qualification.md) remain a separate, frozen baseline. All balances and demand are synthetic. For replay use the repository root, `source ops/env.sh` and the private inputs from the named run. Rebuilding a bank requires a fresh output directory.

## VQ03 · Concurrent BTC and ETH losses

**Passed for this portfolio on schema 7.** One new Surfpool bank finalized 483 numbered transactions including setup, with 415 commits and 68 expected refusals. Three cross sessions projected through PostgreSQL twice. This adds `record_cross_deficit` to the signed inventory.

Start with two one-lot longs at 100 and 26 cash before two fees. Both clearing marks change in one transaction after a separate paired oracle publication. At 90 the account has four atoms of equity. Liquidation can begin, but recording a deficit fails. At 30 the debts are 70 each against the same 24 cash. A premature collection fails. Recording the deficit once and repeating the stale step produces one transition.

| Checkpoint | Cash | BTC and ETH cross holds | Isolated BTC hold | Pool increase |
|---|---:|---|---|---:|
| Below maintenance | 24 | 0, 1 | No | 0 |
| Deficit recorded | 24 | 1, 2 | No | 0 |
| Isolated case joins BTC epoch 2 | 24 | 1, 2 | Yes | 0 |
| Deposit 116 | 140 | 1, 2 | Yes | 0 |
| Collect in one transaction | 0 | 0, 1 | Yes | 70 each |

The initial ETH hold belongs to a different cross margin. Both markets still refuse payment. A third market pays. Both positions remain open and this session is incomplete. The deposit supplies the exact shortfall externally. These results establish neither loss absorption without replenishment nor full cross resolution. The offline check compares five selected decoded snapshots against independent cash, pool, custody, epoch and hold deltas and joins both collection events to one signed original. It trusts the fixture's snapshot reads. It does not scan every account between steps.

Use the four unified ELF variables in the [initial reproduction instructions](venue-qualification.md#reproduction).

```sh
RIVALT_RUN_DIR=.local/vq-shock RIVALT_UNIFIED_SCENARIO=shock bash ops/qualify-unified-application.sh
python3 -B ops/venue-extended.py shock .local/vq-shock
```
## VQ04 · Funding interruption

**Passed on a signed schema-6 LiteSVM fork.** The private VQ01 funding snapshot, original binaries and synthetic keeper roles were reused. The fork clock advances by instruction. Nine tracked financial account images ended unchanged. The test checks the epoch, prior index, increment, reason and coverage in each reported event. On refused sends it also compares the risk, funding and accumulator bytes.

| Epoch | Covered seconds | Result |
|---|---:|---|
| 1 | 2,910 | Missing boundary, zero |
| 2 | 3,480 | +10¹² index units |
| 3 and 4 | 0 each | Two separate zero increments after silence |
| 5 | 3,480 | Fresh inputs resume, +10¹² |
| 6 | 2,879 | Insufficient coverage, zero |
| 7 | 2,880 | Exact threshold, +10¹² |

One second before the second lost epoch's grace deadline, the first can finalize. The SDK waits on the second. Clearing rejects both an early send and a subsequent duplicate. Total activity including setup and freshness controls was 2,101 accepts and seven expected refusals. A separate control reproduced the original 864 accepts and four refusals. Service tests cover alternating sample windows and disagreeing observations separately. This leaves real provider availability, market representativeness and concurrent operator recovery open. Silent hours do not create retroactive payments.

```sh
bash ops/venue-outage.sh .local/vq-local .local/vq-outage
pnpm test packages/services/src/funding-cohort.test.ts
```
## VQ05 · Same signed demand, two quote schedules

**Passed on two fresh schema-7 Agave 4.2.2 banks.** The steady bank had 220 numbered transactions, 190 commits and 30 refusals. The moving bank had five additional successful price updates. All 80 comparison orders filled. Each wave has eight six-lot buys with an all-in ceiling of 625 and a one-atom fee. The decoded intent and menu match across runs after excluding genesis and expiry. The comparison also matches trader, wave, policy and simulated net. It does not reuse signatures across banks.

| Policy | Steady mean cost | Moving mean cost | Extra per order over best moving quote |
|---|---:|---:|---:|
| Explicit first maker | 589 | 619 | 24 |
| Explicit round robin | 600.25 | 611.50 | 16.50 |
| Three-candidate JIT | 589 | 595 | 0 |
| Eight-vector menu | 589 | 595 | 0 |
| Sixteen-vector menu | 589 | 595 | 0 |

Asks started at 98, 99 and 104. On the second bank the first maker moved to 103 after each set of eight signatures and simulations, before broadcast. The landing best became 99. JIT and both menus switched the full 48 lots per wave from maker 100 to maker 200. Each saved 192 atoms over the fixed first maker in the moving wave. All eight allocated to the same winner. Neither menu earned an additional atom in this linear book.

Two more fills per bank exercised two binding families and a mixed canonical and binding order. A post-signing reprice changed the first simulated 202 to 201 including the fee. Revoke and republish ended at generation 3, sequence 4, with the selected balances and depth unchanged by replacement. Each bank had 18 committed menu instructions, three refused and one rolled back. The receipt decoder also checks enrollment, publication, reprice and revocation. Publication terms alone do not establish capital sufficiency.

The Python opening-position book replays all 42 successful fills per bank in finalized order, including individual maker allocations and the two extra orders. It checks zero net lots and basis, zero trading and funding, cash and fees, and the final custody partition. The fold left 32 protocol atoms, carry 2, no pending fees and seven surplus atoms. The tests use funded, stationary synthetic makers, a single market and the same order of policies. They cannot estimate maker participation, adverse selection, production fill probability or sustainable spreads.

Use the [unified program paths and native environment](unified/README.md#reproduction) including the instrumented validator. Each iteration needs its own private ledger.

```sh
export RIVALT_UNIFIED=1 RIVALT_V03_NATIVE_ORDERS=1 RIVALT_V03_DURABLE_INTENTS=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_COHORT_PAGES=1 RIVALT_V03_EXACT_LANE=1
export RIVALT_CLEARING_SCHEMA=7 RIVALT_V03_ORACLE=1 RIVALT_V03_FILLS=1
export RIVALT_MATCHED_MENUS=1 RIVALT_VENUE_FIRM=1
for schedule in firm shift; do
  export RIVALT_RUN_DIR=".local/vq-$schedule" RIVALT_VENUE_SHIFT=0
  if [ "$schedule" = shift ]; then export RIVALT_VENUE_SHIFT=1; fi
  bash ops/v03-native-pages.sh || exit 1
  python3 -B tests/performance/unified-locks.py "$RIVALT_RUN_DIR/fills/native" "$RIVALT_RUN_DIR/locks.json" || exit 1
  bash ops/replay-unified-capture.sh || exit 1
  python3 -B ops/venue-extended.py firm "$RIVALT_RUN_DIR" || exit 1
done
```
## VQ06 · Native scheduling and service dispatch

**Measured on the same 80 wave originals.** Both Agave banks have an admission, assignment and worker event for every signature in the comparison. Recompute read/write intersections from each transaction and join the validator trace by signature. The service planner independently classified all 280 pairs the same way. The host exercise treats all originals as pending with no dependencies and ranks them in fixture order. Only the validator trace measures actual scheduling.

| Policy | Writable | Common writers | Independent pairs of 28 | Workers steady / moving | Median CU steady / moving | Median admission to worker in ms, steady / moving |
|---|---:|---:|---:|---:|---:|---:|
| Explicit first maker | 10 | 4 | 0 | 1 / 1 | 146,076 / 146,073 | 3.40 / 4.54 |
| Explicit round robin | 10 | 0 | 18 | 3 / 1 | 158,726 / 158,717 | 1.59 / 5.58 |
| JIT | 18 | 12 | 0 | 1 / 1 | 444,558.5 / 443,771 | 7.30 / 11.14 |
| Menu 8 | 18 | 12 | 0 | 1 / 1 | 474,042 / 480,795.5 | 8.42 / 7.95 |
| Menu 16 | 18 | 12 | 0 | 1 / 1 | 596,031.5 / 593,621 | 9.72 / 9.19 |

**Interpretation.** The round-robin write sets permitted independent execution on both banks. Only one wave used three workers. Changing the winner alone did not relieve contention on the three shared nominees. Each JIT and menu order also requested write access to the lane, position and record accounts of both unused makers. Their financial state did not change for that order. Keep JIT as the local baseline and explicit routes as a comparison. Test a measured improvement in contention together with its price cost before changing defaults. There is one wave per cell. No throughput, latency guarantee or causal timing claim follows.

```sh
python3 -B ops/venue-extended.py scheduling .local/vq-firm
python3 -B ops/venue-extended.py scheduling .local/vq-shift
pnpm test packages/services/src/ready.test.ts
```
## VQ07 · Restart and custody rehearsal

**Passed the controlled restart. Endurance remains open.** Each VQ05 capture first passed the usual two database projections. On a fresh private database the test then stopped the indexer after the JIT wave, restarted PostgreSQL with a clean shutdown and started a new Node process. It verified the entire prefix before resuming, repeated the boundary block to model a missing acknowledgment, finished the chain and replayed the complete chain once more.

| Schedule | Persisted blocks | Persisted entries | Final blocks | Final entries |
|---|---:|---:|---:|---:|
| Steady | 322 | 24 | 500 | 43 |
| Moving | 324 | 24 | 504 | 43 |

All block hashes, manifests and journal entries matched. Each bank retained 42 fills and one fold. The projection and replay oracle share the journal decoder. The VQ05 position calculation is separate. This is evidence of recovery at a committed boundary, with a complete local block source. It leaves mid-commit failures, missing history and provider failover untested. The original VQ01 worker restart remains separate.

A fresh schema-6 Surfpool rehearsal covered four wall-clock minutes and five checkpoints including time zero. Deposits of one through five atoms returned to the same baseline after each withdrawal. All ten movements finalized, with one accepted SQL insertion and one ignored duplicate apiece. The slowest round took 18.957 seconds. The result explicitly has `completed24h=false`. Do not add this to the [interrupted runs](implementation-stack.md) or use it to qualify prolonged trading load.

Use fresh native capture directories for restart outputs. The restart option controls only the disposable database started by the script. Run the custody command in a separate shell with the [schema-6 local build](../operations/local-development.md).

```sh
for schedule in firm shift; do
  RIVALT_RUN_DIR=".local/vq-$schedule" RIVALT_VENUE_RESTART=1 bash ops/replay-unified-capture.sh || exit 1
  python3 -B ops/venue-extended.py restart ".local/vq-$schedule" || exit 1
done
RIVALT_VENUE_SOCKET=1 RIVALT_RUN_DIR=.local/vq-soak RIVALT_ENDURANCE_MINUTES=4 bash ops/qualify-endurance.sh
python3 -B ops/venue-extended.py rehearsal .local/vq-soak
```
## VQ08 · Decision

**Continue local engineering. Keep public and funded deployment closed.** The [combined report](venue-followup.json) covers 5,515 numbered originals across 18 banks, with 4,635 commits and 880 expected refusals. The VQ01–02 replay reproduced its original report byte for byte. The new runs added the last six names, bringing the union to 88 of 88 clearing entry points. Repeated setup, support instructions and private experimental handlers count. The hourly fork, custody rehearsal, separate keeper original and repeated database passes stay outside those totals.

The report lists each wave in trader order. Each row gives simulated all-in cost, best feasible cost among signed makers, actual cost and best cost among all three funded makers. All 80 orders achieved the signed best for this linear fixture. Five steady and 13 moving orders had a better maker outside the explicit nomination. In the moving schedule 35 of 40 landed above simulation. Even the best live route paid six more atoms per order than the initial JIT estimate. The observation supports keeping strict JIT as the comparison baseline. The two menu sizes showed no price advantage here. A more complex maker curve can change that comparison.

| Decision area | Result | Remaining limit |
|---|---|---|
| Isolated recovery and paired losses | Selected accounting checks passed | The newly stressed cross portfolio still needed an external deposit. Unfunded closeout and repeated recovery with mixed holds remain open. |
| Funding | Zero increments through two silent hours, then normal recovery | Local synthetic input and clock. No independent price or availability evidence. |
| Execution and contention | Same demand, two schedules, five policies | One linear book with a deliberate update. No independent maker behavior, refusal-rate estimate or sustained capacity result. |
| Operations | Resume from a committed prefix, duplicate replay and short custody rehearsal passed | Uninterrupted 24 hours and operational failover remain open. |
| Release | Hold | Schema 6, opt-in unified schema 7 and private recovery are separate executables. No single release candidate has passed the combined suite. P15B and P16B still require independent participants. |

**Next decision.** Select one candidate build and enumerate its enabled financial writers. Re-run the applicable cases against that exact binary with a full independent reconciliation on its mixed cross and isolated paths, including the point at which replenishment is unavailable. Document which claims and lots remain and what can reopen. Keep unresolved economic choices explicit. Run sustained load and the uninterrupted endurance gate on an always-on host once authorized. Seek independent maker and operator results separately. No financial rules, release switches or deployment permissions changed here. There was no new Kani run.

### Replay the combined report

First regenerate the baseline into a fresh file using the [VQ01–02 replay](venue-qualification.md#reproduction). Use the same schema-6 source for the hourly fork. Supply the outputs from the commands above. Offline review rejoins receipts, decoded events, traces and stored results. It does not run validators or PostgreSQL. The compact CI tests check report consistency and incomplete comparisons without private captures.

```sh
python3 -B ops/venue-review.py --baseline .local/venue.json --local .local/vq-local \
  --shock .local/vq-shock --outage .local/vq-outage --firm .local/vq-firm \
  --shift .local/vq-shift --soak .local/vq-soak > .local/followup.json
python3 -B ops/test_implementation.py
```
