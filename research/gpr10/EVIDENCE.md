# GPR10 qualification record

[Decision](README.md) · [Independent replay](reference.py) · [Host observations](evidence/reference.json) · [Checks](compare.py)

The release control is `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`. Parent [GPR9](../gpr9/README.md) is `3c12cd21b64e16286c3f652be090012e82713b53`. Experiment sources are `746f0c903cc9cd3e695bdc989434dbfae888dee2`. Large-run history retention and the earlier finality checkpoint are in `437dadca3507422390b0adc2ca412df3026712b3`. The generator assembles a separate clearing program in `target/gpr-bank`. This local-unified schema-7 derivative adds 172 bytes to each experimental case and 8 bytes to each risk page. It requires freshly initialized accounts. A repeated build reproduced all four binary hashes. The clearing SHA-256 is `e12be017172cc59fd2dfc314771ee34fe58778d4c19f7b29fec3c5bf94a35784`.

## Signed, local Agave 4.2.2

The banks used validator source c9c6f328 with scheduler instrumentation, genesis-preloaded programs, local test marks, relaxed freshness and signed V1 transactions. They start with fresh accounts, deposits and fills. Each count covers the grouped long and short users. There are also separate borrower, maker, receiver, large short, flat creditor and cross-margin participants. The [1,500-row comparison](compare.py) checks the same starting vault, insurance, principal, G1 terms, membership and G2 losses against [GPR8](../gpr8/evidence/scarce.json). No new receiver, allowance, fee sweep or top-up funds this second event.

| Grouped positions | Closed lots | Healthy hedges reduced | G2 face | Collected | Shortfall | Protected G1 | Total cash credited |
|---|---:|---:|---:|---:|---:|---:|---:|
| [500](evidence/offset-500.json) | 751 | 126 | 24,816 | 19,907 | 4,909 | 3,000 | 22,821 |
| [1,500](evidence/offset-1500.json) | 2,251 | 376 | 74,316 | 59,657 | 14,659 | 9,000 | 68,446 |
| [5,000](evidence/offset-5000.json) | 7,501 | 1,251 | 247,566 | 198,782 | 48,784 | 30,000 | 228,134 |

All values after the first three columns are whole quote atoms. Cash credited includes claims from both generations and excludes the locked amount and unpaid fractions. The dust reserve receives only the difference left after flooring each distinct owner's new award in subatoms. Each run asserts zero exposure on the distressed side, one surviving lot in each direction, the opposite wallet's cash and basis, intact BTC, unchanged insurance and vault, exact liability totals and the retirement of all four cells. It reads every grouped position and record after projection and payment. It verifies the frozen mark, aggregate receipts, retained owner claims and outstanding commitment of the partial short.

| Grouped positions | Review batches | Review wall time | Review CU | Atomic CU | Member update CU | Payment CU | Burst tx | Lifecycle tx | Expected refusals |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 500 | 50 | 25.604 s | 6,304,434 | 151,032 | 9,415,109 | 1,827,578 | 1,623 | 136 | 22 |
| 1,500 | 150 | 76.145 s | 18,923,487 | 149,676 | 28,306,353 | 5,450,897 | 4,873 | 239 | 23 |
| 5,000 | 500 | 239.332 s | 63,213,739 | 150,167 | 94,481,750 | 18,102,417 | 16,248 | 589 | 23 |

Costs are sums for successful operations in each named phase. They exclude setup, price publication, destination preparation, G1, default recording and directed failures. Burst and lifecycle counts include setup and earlier stages. Refusals are included in lifecycle counts. The review timer includes a deliberate stale cursor attempt, sequential RPC calls and confirmation waits. One sample per size. The 1,500-row review costs 125,808 median and 130,386 p95 CU per ten triples. Each review uses 2,100 bytes, 55 keys and 9 writable accounts. The commit uses 1,638 bytes, 41 keys and 20 writable accounts with 2,639,744 simulated loaded bytes. A signed commit can omit grouped member accounts because the prior review and membership checks are mandatory. Full review cost grows with the population.

The matched GPR8 and GPR10 runs recorded median ordinary long fill costs of 158,713 and 158,749 CU over 1,125 orders each. Short fills measured 160,436 and 160,472 CU over 375 orders each. Both differences are 36 CU for these builds. The comparison includes code layout and instrumentation. It does not isolate the cost of the revision counter. No public network capacity, sustained throughput, scheduler fairness or economic forecast follows from these tests.

### Large-run finality

The first 5,000-position attempt completed its financial assertions, including the individual payout checks, then timed out waiting for historical burst finality. It is excluded from the evidence table. The retry retains up to 1,000,000 local ledger shreds in place of 10,000 and requires finalized status for the opening signatures before the long review. It confirmed all 10,000 funding and opening signatures, then confirmed all 6,248 burst signatures for deferred member accounting and payment. The 589 lifecycle records separately reconcile signed execution with the finalized WebSocket observations. The SBF image, review width, financial rules and transaction format are identical. The first timeout alone does not establish the precise cause of missing finality evidence.

### Refusals and reconciliation

The [signed harness](../../tests/rpc-contract/gpr10.ts) checks ordered ownership and replay, stale market sequence, a recovered receiver at 60, incomplete fee and peer context, absent destination page, a second seal in the same transaction, repeated finalization, repeated projection, missing owner authority, an extra atom beyond the award, a repeated payment and the lock on B's last lot. Transaction failure requires unchanged writable financial accounts. Projection preserves the combined claim before any payment. The old short's payout spans both generations and the recent short can withdraw only its unlocked whole amount. The controller then reads all balances. The [extractor](extract.py) retains the signed commit event and the existing GPR3 transaction and scheduler summaries. The comparator decodes the event independently and verifies exact required refusal codes and failing instruction indices.

## Host-only controls

* The [released full-pair arithmetic](control.rs) finds zero matches for the named R across all three reconstructed books. Optimistic unrelated one-lot pairings cover 125, 375 and 1,250 lots. This grants each small borrower a hypothetical independent permit for an upper bound. These are arithmetic comparisons. The signed GPR8 and GPR9 hold results are separately identified above.
* The eager ledger replays P01 positions, fees, old awards and the second event. It independently calculates owner-level rational awards, subatom floors, the retained lock, payments, physical backing and journal postings. It also checks the earlier GPR8 sequential mark-pair model. The executable checks compare the results with the Rust primitives and the signed event and receipts.
* A seeded mixed-book model compares selection by oldest eligible exposure with an independent expanded lot list on 4,096 synthetic books across both directions. There are 1,263 full matches and 2,833 holds for insufficient eligible exposure. It excludes 3,707 healthy losing rows and forces 194 zero-profit positions to reduce. Those counts are rows, not lots. These deliberately generated books test selection only.
* In a modeled 1,500-member review, mark-only changes permit completion after 150 batches. A watched page change before every seventh batch for the first 300 batches takes 443 batches including 42 restarts. Continuous changes prevent completion in 600 attempts. The signed banks test stale marks and recovery. The restart schedule is a host workload.
* Four bounded [Kani harnesses](proofs.rs) passed with all eight covers reached. They check two-tier lot conservation or refusal, proportional rounding for a fixed 3 + 17 book with symbolic budget, prior and current payout decomposition, and the write-off, cut and dust identity. They establish no general account, scheduling or liveness guarantee.
* Regression gates passed for the GPR9 replay, 68 financial reference tests, 13,540 independent Rust comparisons across 24 seeds, 74 unified Rust tests and strict TypeScript checking of the affected fixtures.

## Reproduce

Use [local setup](../../docs/operations/local-development.md) with the instrumented validator from [GPR9](../gpr9/EVIDENCE.md). Tested with Node 24.22.0, pnpm 10.23.0, Python 3.15.3, Rust 1.97.1, SBF tools v1.52, Kani 0.68.0 and CBMC 6.11.0. Start each validator in a fresh directory. Raw local keys and transactions stay outside Git.

```sh
source ops/env.sh
export CARGO_NET_OFFLINE=true CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0
pnpm test:financial
CARGO_TARGET_DIR="$PWD/target/controls" cargo test --locked -p rivalt-v03-core --features unified
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext --moduleResolution bundler --types node tests/rpc-contract/gpr{3,7,8,9,10}.ts
mkdir -p target/lemmas10
cp research/gpr10/{math,proofs}.rs target/lemmas10/
export PATH="$PWD/.tools/kani/bin:$PATH"
(cd target/lemmas10 && kani proofs.rs)
bash research/gpr10/check.sh
bash research/gpr10/build.sh
# Set RIVALT_AGAVE_VALIDATOR to the instrumented local executable.
bash research/gpr10/native.sh offset 500 c10 28300
bash research/gpr10/native.sh offset 1500 b10 28100
bash research/gpr10/native.sh offset 5000 e10 28700
python3 -B research/gpr10/extract.py .local/c10 >target/offset-500.json
python3 -B research/gpr10/extract.py .local/b10 >target/offset-1500.json
python3 -B research/gpr10/extract.py .local/e10 >target/offset-5000.json
```

Compare new summaries by replacing the three files in a scratch copy of the evidence directory and running the checks there in the same repository layout. Signatures, wall times, worker assignments and slots vary. The replay checks the financial values, program identity, successful operations and refusal set independently of these variable fields.
