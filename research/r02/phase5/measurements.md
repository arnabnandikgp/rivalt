# R02.5 measurements

Each native row describes finalized v1 financial transactions. Loads are bank simulation bytes. Fees in this section are network lamports and are separate from the taker’s quote-atom fee. Median uses the middle pair for even samples. Tail values use the nearest rank. The tail of a six-transaction sample is its observed maximum.

![SDK discovery completion under drift and complete-fill compute distributions](results/qualification.png)

## Matched native fills

| Instruction and workload | n | Median CU | p95 | p99 | Max | Bytes | Keys | Writable | Loaded bytes | Lamports |
|---|---|---|---|---|---|---|---|---|---|---|
| Release strict, 3 nominees / 1 winner | 8 | 291,045 | 294,684 | 294,684 | 294,684 | 1,705 | 40 | 19 | 2,174,034 | 5,000 |
| Binding menu, 3 nominees / 1 winner | 8 | 325,684.5 | 329,307 | 329,307 | 329,307 | 1,817 | 40 | 19 | 2,378,122 | 5,000 |
| Release explicit, 3 nominees / 2 winners | 12 | 307,501 | 314,805 | 314,805 | 314,805 | 1,801 | 41 | 19 | 2,174,098 | 10,000 |
| Binding menu, 3 nominees / 2 winners | 12 | 311,342.5 | 320,894 | 320,894 | 320,894 | 1,865 | 41 | 19 | 2,378,186 | 10,000 |
| Release strict, 1 nominee | 4 | 169,028.5 | 175,015 | 175,015 | 175,015 | 1,185 | 25 | 11 | 2,071,135 | 10,000 |
| Research cached strict, 1 nominee | 4 | 196,537 | 205,112 | 205,112 | 205,112 | 1,185 | 25 | 11 | 2,275,223 | 10,000 |
| Sparse + batch, 2 quoted sizes | 6 | 358,433.5 | 363,774 | 363,774 | 363,774 | 1,988 | 44 | 17 | 2,409,592 | 10,000 |
| Sparse + scalar, 2 quoted sizes | 6 | 364,628 | 369,962 | 369,962 | 369,962 | 1,988 | 44 | 17 | 2,409,592 | 10,000 |

Six two-leg round trips used the same quantities and prices on independently bootstrapped banks. Two further round trips used strict Best. All 16 poststates and prestates matched across banks, including position coefficients, isolation cash, depth and custody allocations. The mixed-interface cases are separate consecutive round trips within the research bank. Both sampled sizes from the live maker. Their starts differ in accumulated depth. The original 400k reference applies to median full fills. It provides no worst-case CU guarantee.

The initial unmetered 3/2 menu took 323,687.5 median CU across eight isolated one-winner fills. The initial release control took 290,979 on eight. These separate banks precede the stage meters, source-provenance events and sloping-book fixture.

## Where compute went

Adjacent remaining-CU markers measure complete on-chain intervals with logging overhead. The ranking interval includes cached financial evaluations. The planning interval materializes the winner with the authoritative planner. Risk planning includes prospective page resolution and validation. Entry deserialization, guard code outside the markers, final event serialization and runtime instruction overhead are included only in the complete-fill totals.

| Median interval CU | Two-leg binding | Sparse + batch | Sparse + scalar |
|---|---|---|---|
| Authentication, portfolio, nominee and old membership reads | 151,762.5 | 148,081 | 148,081 |
| Prepare cached participant snapshots | 21,873 | 22,442 | 22,441.5 |
| Prune and quote requested points | 10,622 | 42,979 | 49,173 |
| Admission and ranking | 28,293 | 49,837 | 49,840.5 |
| Authoritative winner plan | 45,894.5 | 48,759 | 48,759 |
| Plan and validate destination pages | 22,623 | 17,911 | 17,911 |
| Update memberships | 11,216 | 8,203 | 8,205 |
| Positions, consumed depth and fee accrual | 3,381.5 | 3,267 | 3,267 |

## Writable accounts and landing

| Eight independently funded traders | Landed | Intersecting pairs | Common writers | Workers | Reassignments | Burst ms | Confirmed actions/s |
|---|---|---|---|---|---|---|---|
| explicit-one-lane | 8 | 28/28 | 6 | 0 | 0 | 408.9 | 19.6 |
| explicit-three-lanes | 8 | 28/28 | 2 | 0 | 0 | 408.6 | 19.6 |
| jit-three-candidates | 8 | 28/28 | 14 | 0 | 0 | 305.2 | 26.2 |

The distributed explicit wave shared the market fee lane and domain cash ledger. The single-maker explicit wave additionally shared that maker’s position, lane, execution record and short page. The three-nominee wave locked all three sets of maker accounts and three short pages, giving 14 common writers. Each one-winner fill also locked six unused maker position/lane/record accounts. Different trader pages therefore could not eliminate the shared accounting locks. A maker’s active position and consumed depth genuinely change on a fill. Declaring unused nominees and their destination pages writable is a cost of the current static account preparation. The fee lane and custody ledger enforce actual release bookkeeping on every fill.

The concurrent price update and fill landed at slots 435 and 435. The writer cost 2,455 CU and 385 bytes. Their account sets had 1 writer-to-reader intersection(s) and 1 writer-to-writer intersection(s). The shared payer in this directed fixture is distinct from a market accounting dependency. Each wallet was its own payer in the eight-trader waves. These short bursts qualify scheduler behavior and give no sustained throughput estimate.

The extra partially overlapping menu wave used four wallets signing makers 100/200 and four signing 200/300. All eight completed. The two groups selected different winning lanes. All 28 pairs shared writes, and all 16 cross-group pairs locked maker 200’s lane, position and record even though that maker was unused by the first group. Median CU was 244,249, p95/p99/max 254,960. All eight landed in 1,510-byte v1 transactions with 33 inline accounts, 15 writable. The scheduler recorded worker IDs 0. The signed sets, worker trace and per-wallet bytes are in the [partial-overlap archive](results/overlap.json.gz).

## Discovery within three nominees and two legs

Each condition uses 240 offers with 165 independently feasible at landing. ‘Signed feasible’ allows every two-leg split among the nominated makers. ‘Landed’ restricts them to the actual signed vectors. Shortlist and allocation omissions below count feasible orders lost at each boundary. Price regret is the absolute difference in all-in cost divided by the reference all-in cost, in basis points. Rejections are excluded from the price distribution and included in the completion denominators.

| Landing inputs | SDK | Signed feasible | Landed | Shortlist omissions | Menu omissions | Full completion | Signed completion | Full p95 bps | Signed p95 bps |
|---|---|---|---|---|---|---|---|---|---|
| Stable | depth | 66 | 59 | 99 | 7 | 35.8% | 89.4% | 66.3 | 55.7 |
| Stable | multisize | 72 | 59 | 93 | 13 | 35.8% | 81.9% | 77.0 | 69.3 |
| Stable | financial | 164 | 163 | 1 | 1 | 98.8% | 99.4% | 51.7 | 42.4 |
| Stable | alternatives | 164 | 163 | 1 | 1 | 98.8% | 99.4% | 51.7 | 31.0 |
| Drift | depth | 65 | 57 | 100 | 8 | 34.5% | 87.7% | 235.9 | 81.9 |
| Drift | multisize | 69 | 56 | 96 | 13 | 33.9% | 81.2% | 195.3 | 100.3 |
| Drift | financial | 154 | 146 | 11 | 8 | 88.5% | 94.8% | 202.6 | 76.3 |
| Drift | alternatives | 157 | 152 | 8 | 5 | 92.1% | 96.8% | 200.7 | 43.2 |


| Registered makers | Full feasible / 48 | Landed | Median quote observations | Median financial points | Median SDK ms | p95 SDK ms |
|---|---|---|---|---|---|---|
| 4 | 13 | 9 | 15 | 11 | 0.066 | 0.262 |
| 8 | 26 | 24 | 30 | 23.5 | 0.125 | 0.362 |
| 16 | 31 | 28 | 57.5 | 50 | 0.220 | 0.795 |
| 32 | 47 | 44 | 115.5 | 102.5 | 0.424 | 1.394 |
| 64 | 48 | 47 | 222 | 207.5 | 0.803 | 3.287 |

The depth control starts with one maximum-depth observation per maker. Bounded sample counts include that observation. The financially aware policy reads the isolated financial snapshot of each registered maker and one trader snapshot of 1, 4, 8 or 16 portfolio rows. The worker receives inventory, cost and claim coefficients represented by the fixture, cash, fractional units, reservations, base cap, restricted status and the market inputs. Quote acquisition is local. Production socket latency, RPC consistency, cache invalidation and real maker availability require separate measurements. Alternative-route generation helped on these books. Its measured economic gain is specific to these strategies and drift assumptions.

The [summary](results/summary.json) retains every group, including refusal labels, quantiles, fees, stage intervals and worker assignments. The [per-offer archive](results/discovery.jsonl.gz) records seed, market family, quantities, policy, sampled work, nominations, vectors, optimum and landed all-in amounts.
