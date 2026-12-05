# Local scaling measurements

For current v1 transaction sizes and the rerun execution workloads, see the [v1 transport qualification](transaction-v1.md). The measurements below retain their original revision and transport.

The schema-6 clearing program was built from `f3fd784b`. The [numerical baseline](../../tests/performance/baselines/v03-schema6.json) includes its SHA-256, transaction sizes, compute, writable locks, rent and landing-slot counters. Repeated numerical series store their column names once alongside the rows. Native measurements used instrumented Agave 4.2.2 at `c9c6f328` with four banking workers and separate fee payers. Rates count confirmed successful actions. The harness verifies finality and reconciles financial state separately.

![Compute cost by population and portfolio width, writable conflicts by shard count, and confirmed fill rates by execution path](scaling.png)

| Experiment | Observations | Evidence |
|---|---|---|
| L01–02, trader population | Opening a probe position cost 137,268–137,934 CU with 1, 100 and 1,000 open traders. At 10,000 funded positions the common funding sample and finalization cost 9,542 and 8,069 CU, with two and four writable accounts. All 20,005 financial accounts reconciled. | Signed LiteSVM |
| L03, order fan-out | Sixteen orders on one account used 31,342–32,997 CU per placement and 12,069–12,104 CU per cancellation. The seventeenth placement refused. One order requires 390 bytes and 2,631,440 lamports. Maker indications create no binding reservation under this profile. | Signed Surfpool |
| L04–05, write contention | In 32-way preparation bursts, striping across 32 shards reduced pairs sharing writable accounts from 496 to zero. Four workers handled the striped burst. In the separate fill experiment all 96 fills and one concurrent listing finalized. All 28 fill pairs in each eight-trader burst shared the custody ledger and fee lane. One explicit lane used 169,934–177,036 CU, three explicit lanes used 169,947–178,847 CU and three-candidate JIT used 289,658–298,624 CU per fill in the measured rounds. | Native Agave, one warm-up and three measured fill bursts per configuration |
| L06–07, listings and portfolio width | A one-leg withdrawal cost 30,543 CU, 682 bytes and 14 accounts after 0, 1, 10, 100 and 1,000 additional listings. A listing added 134 bytes and 1,981,200 lamports. At the supported maximum of 16 active legs, opening a cross liquidation session cost 374,308 CU, 486 bytes and 39 accounts. | Signed LiteSVM, funded listing sweep and separately provisioned portfolio-width fixture |
| L08, packed risk snapshots | Thirty-two independent updates used four workers with dedicated buffers. Packing 32 snapshots into one buffer produced 496 overlapping writable pairs and used one worker. Widths 8 and 16 also ran. All 512 signed copies matched their authenticated 243-byte source snapshots. The host comparison includes decoded reads and stale-input refusal. | Native scheduler experiment on measurement buffers. Clearing authenticates dedicated market accounts. |
| L09–10, cohorts and queues | At 1, 10 and 100 members a fixed 100-lot takeover used 44,711, 45,357 and 44,388 CU. Total lazy materialization grew from 21,747 to 2,171,478 CU. A separate host sweep held 10,000 lots fixed through 10,000 members. With 1,000 distinct breached cells and 500 lots of capacity, 500 waited until a second funded receiver accepted them. | Signed Surfpool through 100 members, Rust host through 10,000. Each frozen obligation was materialized once. |
| L11, cross discovery | The 100,000-portfolio run found all 44,140 exact breaches and retained 14,286 flat dependencies. The cost of exact rechecks depends on how many accounts the index nominates. | Host discovery and independent portfolio scan |
| L12, payout contention | Two 50-atom claims shared 80 funded atoms. A payment race paid 30 and 50. When verified default detection landed between requests, the first claimant received 50 and the remaining 30 stayed in the pool. | Signed native P06 schema-2 races with separate schema-6 signed settlement coverage. Exclusive payout shards have no enabled instruction. |
| L13, keeper cadence | At 100 staggered markets all 300 measured samples met the 30-second deadline. Confirmation took 317 ms at the median and 612 ms at p95, at 3.33 samples/s. A separate logical hour exercised 11,940 samples and 100 finalizations, including an intentionally under-covered market. | Native Agave for wall time and RPC, serial LiteSVM for the full epoch |
| L14, sparse price drift | Moving BTC from $60,000 to $120,000 left eight allocated pages, 44 directory nodes and 68 tracked accounts byte-identical. Page and directory rent stayed at 183,733,440 and 36,210,240 lamports. PostgreSQL replayed 482 finalized blocks and recovered the exact full and boundary candidates. | Signed schema-6 Surfpool and finalized PostgreSQL replay |
| L15, mixed financial traffic | Six bursts submitted 48 JIT fills and six each of deposits, withdrawals, order placements or cancellations, funding samples and price publications. All 78 valid actions finalized. All five stale orders refused. Each burst also sampled exact maintenance for eight traders in one RPC bank. Measured bursts after warm-up drained at 31.64–42.01 successful actions/s, with p95 confirmation of 309–411 ms. No client queue remained at a burst boundary. | Native Agave, signed transactions, dedicated fee payers, exact health, custody, tick, fee and reservation checks. The offered workload drains before the next burst. |
| L16, transaction envelope | A two-maker reversal used 301,217 CU, 835 bytes, 46 accounts, 23 writable and 2,196,948 loaded bytes. A winning quote crossing from simulated page 1 to actual page 0 cost 283,121 CU and 707 bytes with complete coverage. Omitting the winning page refused with 6022. Broad reversal bounds exceeded the eight-page SDK budget. Narrowing to two pages permitted execution. A stale generation refused with 6023 and preserved all 15 compared accounts. | Signed Surfpool, SDK page planner and separate LiteSVM generation fault |
| L17 / E11, allocation quality | Across 768 orders all 440 committed fills matched exhaustive allocation and explicit replay. The bounded search refused 232 feasible orders and 96 infeasible orders. Three-candidate JIT locked six unused lane, position and execution-record accounts when one maker won, plus any distinct prepared pages. | Independent exhaustive per-lot oracle in Rust and paired native bursts |

## Initial local settings

Use three signed candidates and at most two executed legs. If the bounded search refuses or the page envelope is too wide, the trader can sign an explicit route with narrower coverage. A missing winning page must reject atomically on chain.

Use dedicated risk snapshots. For new hot markets with independently distributed page writers, select 32 shards when the additional page rent is justified. Existing layouts retain their configured shard count. Page sharding improves independent preparations. Ordinary fills still share the custody ledger and fee lane. These short bursts do not establish a sustained throughput ceiling.

## Reproduction

The collector verifies the clearing binary across the six supplied schema-6 runs. Supply the full source revision and measured host description with `--clearing-revision` and `--host`. Archived schema-2 settlement races retain their original profile.

Run against fresh local state with the schema-6 ELF and the pinned maker and oracle binaries. Give each validator its own ignored directory for the ledger and signed transactions. Reproduce the selector and cohort sweeps with:

```sh
cargo test --locked --offline --manifest-path programs/clearing/Cargo.toml --features local-durable-intents --test route_quality -- --nocapture
cargo run --locked --offline --release --manifest-path crates/financial-core/Cargo.toml --features collective-pages --example cohort_scaling
```

Use `ops/v03-native-pages.sh` with `RIVALT_V03_NATIVE_ORDERS=1 RIVALT_V03_SCALING=1` for paired bursts or `RIVALT_V03_NATIVE_FUNDING=1` for cadence. Add `RIVALT_V03_NATIVE_MIXED=1` to the order profile for mixed traffic. The [validation guide](../operations/validation.md) describes the signed page-route and maintenance workloads. To regenerate the chart with Matplotlib:

```sh
python3 tests/performance/v03-scaling-report.py render tests/performance/baselines/v03-schema6.json docs/v03/scaling.png
```
