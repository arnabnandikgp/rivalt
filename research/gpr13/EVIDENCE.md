# GPR13 verification record

The release reference is `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`. The unmerged parent is [GPR12, PR 362](https://github.com/arnabnandikgp/rivalt/pull/362) at `49b8fba2bd900b576f7fd3883b69d735c35513c0`. Program and final client sources are at `43a2659883a4a791cbba54783c1424ffe6c578cc`. Checks against the compact repeat observations and reporting of maximum CU differences followed that source commit. The client gained optional activity and hold cases during the series. All observations below use the same bank ELF. The final client repeated both endpoints.

## Runtime and evidence level

* Disposable loopback Agave 4.2.2, source c9c6f328, local central scheduler with queue instrumentation. Validator SHA-256 `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e`. SBF tools v1.52, arch v0. Loaded bank SHA-256 `c0493d2c484a5b303b9c1d165ee4d05b6bfe6770ee41fe688c4132994f04b8ce`. Each validator's dumped bank matched the local artifact byte for byte.
* [The signed client](../../tests/rpc-contract/gpr13.ts) creates new test accounts, sends V1 transactions, checks loaded RPC transaction versions, signatures, CU and expected errors at confirmation, then requires finalization for every signature. [Extraction](extract.py) joins every recorded signature to admission, assignment and worker events. Repeated scheduler events are possible. They do not imply duplicate financial commits.
* The 28 books plus one activity run contained 129,000 row instances, 17,515 finalized transactions, 327 expected refusals and 58 successful seals. The independent 120-row control added 18 finalized transactions with four expected refusals. Together these are 17,533 transactions and 331 expected refusals. Separate repeats and development pilots are excluded from these totals.
* At every seal the client forks the pre-seal root and payer into LiteSVM and loads the same ELF. Signature and blockhash checks are enabled. A signed double invocation must fail with 13006 and leave the root unchanged. A single invocation must agree with the native root byte for byte and match CU. Native double invocations also rolled back. These checks cover the root-only commit. They do not reproduce each page operation in LiteSVM.
* [Independent replay](reference.py) compares all row bytes after the page header, including padding, at opening and after both projections. [Offline audit](audit.py) checks native root totals and economic and operational observations. Raw wires, keys, page images and validator traces stay local. Summaries cannot independently reverify all signatures or reproduce transaction ordering.
* The [host and proof report](MODELS.md) records the separate 144-valuation screen, owner and capital models, dynamic registry, work simulation, four bounded Kani proofs and five reached covers. The release reference passed 68 tests, 13,540 Rust comparisons over 2,880 actions and 19,200 fee bundles. Unified core passed 74 tests. Parent offline checks matched, including 12 reservation transitions, wallet arithmetic and four earlier Kani harnesses. Parent native trials were not re-executed in this cohort.

## Signed matrix

For each of 500, 1,500, 5,000 and 10,000 rows the varied prefix was 0, one row, 1%, 5%, 25%, 50% or 100%. Every case used zero certificates. Each case began at a distinct root. Four validators ran multiple cases on their respective genesis. Concurrent local validator activity and input order can affect scheduling. The table shows all fully varied books. [Observations](evidence/native.json) and [audit](evidence/audit.json) include every mix.

| Rows | Transactions | Initialization and registration CU | Plan G1 CU | Plan G2 CU | Projection CU, both | Whole run CU | Max CU per transaction |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 500 | 102 | 303,836 | 1,977,997 | 1,665,827 | 678,312 | 7,064,477 | 161,132 |
| 1,500 | 203 | 909,591 | 5,960,447 | 5,030,362 | 2,033,134 | 18,387,758 | 162,950 |
| 5,000 | 595 | 3,029,141 | 20,151,339 | 17,051,436 | 6,775,368 | 60,897,025 | 167,346 |
| 10,000 | 1,157 | 6,057,825 | 41,135,147 | 34,933,332 | 13,550,150 | 123,007,869 | 174,397 |
| 10,000 with activity | 3,173 | 6,057,825 | 41,135,147 | 34,933,332 | 13,550,150 | 328,892,174 | 174,398 |

Plan columns include the final successful preparations only. Whole run CU includes signed controls, scans, edits, failed attempts and projection. The [activity run](LIVENESS.md) includes 1,000 discarded plan transactions. The 500-row fully varied book also has an ordinary review and a peer refusal. No row includes a release opening fill, token transfer or final payout. The 10,000-row journal requires 251 accounts of 9,600 bytes, 2,409,600 bytes total. The local rent query returned 67,706,880 lamports each, or 16,994,426,880 synthetic lamports for these accounts.

In the large quiet mixed case, the active first review while reserved took 125 transactions and 13,479,340 CU, with separate scans for restart and edits. The second full scan took 125 transactions and 13,342,298 CU. Each successful planning pass took 250 transactions. Each projection took 63. The two seals alone used 858 and 861 CU, four keys and 333 bytes each. A root seal checks already materialized totals. Citing that cost as recovery cost would omit almost all of the work. The maximum observed wire size in this run was 906 bytes and key count eight. The transaction groups in the JSON encode count, total CU, peak CU, peak wire bytes, peak keys and distinct landed slots. Monetary integers must be read with exact precision.

## Financial observations at 10,000 fully varied rows

| Value | Generation 1 | Generation 2 |
|---|---:|---:|
| Price and funding index | 70, +1 | 24, −0.5 |
| Opposing lots reduced | 7,202 | 2,402 |
| Gross new face | 341,413.900 | 173,696.000 |
| Collected | 209,227.704 | 133,346.003 |
| Deficit before insurance | 132,186.196 | 40,349.997 |
| Draw | 7 | 0 |
| Residual loss before rounding | 132,179.196 | 40,349.997 |
| Newly reserved awards | 209,234.703999998021 | 133,346.002999999384 |
| Additional units from joint owner floors | 359 | 253 |
| New dust in internal units | 1,979 | 616 |

There were 9,166 modeled owners. All monetary amounts except the final two rows are quote atoms. Four insurance atoms remained with zero draw allowance. One released atom stayed in free margin. The final reserve was 355,078.206999997405 atoms including previously allocated credit. No payouts occurred.

## Controls and repeats

The 500-row baseline at 87.99 had 188 long deficits of 0.01 each, within the seven-atom allowance. The fully varied 500-row book at 100 had no deficit. Both refused the emergency plan with 13010. A negative peer quote refused review with 13014. Other controls checked wrong pages, premature or duplicate work, stale inputs, authority, reservations, a superseded plan and repeated seals.

In the separate 120-row control there are 60 one-lot pairs at 100. The first long is a maker with 32 cash, other longs have 12, and each short has 1. The client compared the complete root and all pages before and after each failed instruction.

| Price | Observed outcome |
|---:|---|
| 102.1 | Sixty short lots needed closure, 59 trader lots eligible. Refused with 13011. |
| 70 | Fifty-nine distressed longs had adequate opposite lots. The maker retained 2 cash against 3.5 maintenance. Refused with 13012. |
| 65 | The maker itself had a deficit. The scan refused with 13014 before totals were accepted. |
| 100 | No deficit. Refused with 13010. Recovery from the economic shock gives no emergency authority. |

[Repeat trials](evidence/repeat.json) used a fresh validator and the final client for 500 and 10,000 fully varied rows. Their 1,259 finalized transactions reproduced each economic digest, financial total, per-stage total CU and overall peak. At 500, the G2 planning maximum rose by one CU and both projection maxima fell by one. [Comparison](repeat.py) records those differences. No throughput, parallel execution, deadline or mainnet inference follows.

During development, an import failed when the discovery process lived outside the RPC test workspace. The final helper resolves dependencies beside the client. The first activity attempt also tried to reserve an already flattened position and received 13009. The final fixture uses a continuing short. Neither interrupted attempt supplies positive evidence.

## Reproduction

Use [local setup](../../docs/operations/local-development.md) and the [instrumented validator instructions](../gpr9/EVIDENCE.md). Recorded versions were Node 24.22.0, pnpm 10.23.0, Python 3.15.3, Rust 1.97.1, Kani 0.68.0 and CBMC 6.11.0. The offline flag assumes a populated cache.

```bash
source ops/env.sh
export CARGO_NET_OFFLINE=true CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0
pnpm test:financial
cargo test --locked -p rivalt-v03-core --features unified
bash research/gpr12/check.sh
bash research/gpr13/build.sh
bash research/gpr13/check.sh
```

For new signed runs set RIVALT_AGAVE_VALIDATOR to the absolute path of the instrumented validator. Choose unused ports and fresh run directories. The extraction program pins the recorded validator and bank hashes. Use a new output file for each repeat. It is normal for signatures, root hashes, slots and burst scheduling to differ.

```bash
bash research/gpr13/native.sh exact13a 32200 10000-10000 1500-1 5000-250 500-250 10000-100 1500-1500 5000-1
bash research/gpr13/native.sh exact13b 32300 500-0 10000-0 1500-15 5000-1250 500-125 10000-5000 1500-750
bash research/gpr13/native.sh exact13c 32400 500-500 5000-5000 1500-0 10000-1 500-1 5000-0 10000-2500
bash research/gpr13/native.sh exact13d 32500 5000-50 1500-75 10000-500 500-5 1500-375 5000-2500 500-25
GPR13_CHURN=1 bash research/gpr13/native.sh churn13b 32600 10000-10000
bash research/gpr13/native.sh hold13 32700 120-0
bash research/gpr13/native.sh repeat13 32800 10000-10000 500-500
python3 -B research/gpr13/extract.py .local/exact13? .local/churn13b .local/hold13 >target/gpr13/new-observations.json
python3 -B research/gpr13/repeat.py .local/repeat13 >target/gpr13/new-repeat.json
```
