# R07 · How much risk can funded receivers carry twice?

**Size against successive losses and the departure of a receiver.** When the next position is already visible, preserve a separate lane that can accept it, then favor the better funded first receiver. Treat ordinary quote depth and a hoped-for R04 sale as zero guaranteed backstop capacity. Use the figures below to choose a design for qualification. They are not live limits.

[Decision record](../../docs/RESEARCH.md) · [Book generator](study.py) · [Rust adapter](receiver.rs) · [Evidence](evidence/results.json) · [Reproduction](../r08/METHODS.md)

## What changes after the first shock?

Each row covers 19,008 matched books. A clean completion transfers both positions whole and leaves every receiver strictly above maintenance at the second mark. A missed first transfer keeps both original exposures marked through the second shock. No sale, later rescue, ADL, replenishment or pooling across markets is assumed.

| Availability | First transfer possible | First feasible, clean | Tightest fit, clean | Preserve a lane, clean | Exhaustive ceiling |
|---|---:|---:|---:|---:|---:|
| All stay | 16,284 | 10,858 | 11,713 | **11,889** | 11,889 |
| First lane under notice, exits window between shocks | 16,284 | 6,977 | 5,678 | **6,977** | 6,977 |
| First lane already unavailable | 9,804 | 2,971 | 2,971 | **2,971** | 2,971 |

The first lane has the largest commitment, breaking ties by order. Notice makes it unavailable for new transfers after the deadline. Its existing exposure and backing stay in the ledger. The comparator enumerates each admissible first choice and checks whether any second assignment succeeds. The proposed rule uses only known size, notice and the predeclared price bound of 1,310. It never reads the realized second mark. Matching the ceiling here is specific to this two-arrival grid. For unknown demand it cannot claim the same result.

**Counterexample to optimizing fit alone.** A four-lot short and a one-lot short enter at 1,000. The marks rise to 1,120 then 1,310. A six-lot lane has 1,500 cash and a four-lot lane has 1,000. Both assignments draw the same 90 insurance atoms and transfer both victims. Tight fit puts four into the smaller lane. Its equity falls to 240 against 262 maintenance. The larger lane would have retained 740. Counting only second transfers hides the difference.

| All lanes stay | Both transferred | Receiver breaches¹ | Gross insurance used | Remaining negative equity |
|---|---:|---:|---:|---:|
| First feasible | 11,189 | 464 | 1,487,560 | 3,166,520 |
| Tightest fit | 12,285 | 800 | 1,609,640 | 3,044,440 |
| Preserve a lane | 12,285 | 548 | 1,609,640 | 3,044,440 |

¹ Includes paths where a receiver took the first position and the second could not transfer. Capital and debt columns sum atoms across independent paths. Breaches can occur with positive equity. Keeping a lane improves completion versus first feasible while using more insurance and producing more receiver breaches overall. It improves both completion and breaches relative to fit. A deployment should bound residual risk even on incomplete paths.

With all receivers available, 1,008 first attempts lacked insurance and 1,716 more had enough total room but no single receiver that could take the whole position. After the largest departure those figures are 1,008 and 1,980, with another 6,216 lacking total room. We classify insurance first when multiple constraints bind.

## Capital decision

Hold total eligible resources fixed at 2,600 atoms per market and ten lots of receiver limits. Deduct insurance, then allocate remaining cash proportional to lane limits. A bound of four requires **every** tested split of two positions totaling up to four lots to finish cleanly through all 48 shocks. Zero means no guaranteed two-position book under this definition. It says nothing about a single lot by itself.

| Split at 400 insurance | Intact | Under notice | Largest away |
|---|---:|---:|---:|
| 10 | 5 | 0 | 0 |
| 6 + 4 | 5 | 5 | 3 |
| 5 + 5 | 5 | 5 | **4** |
| 4 + 3 + 3 | 4 | 4 | 3 |

At 100 insurance no split met this test. At 600 the 5 + 5 result fell to 4 / 4 / 3. Moving collateral to insurance can also remove a receiver's ability to hold risk. In an exploratory sweep of **81 insurance amounts** from 100 through 900 by ten, 5 + 5 achieved four after departure from 290 through 400, and five intact from 370 through 550. The overlap of 370–400 is the strongest *illustrative* balance for those two criteria. One ten-lot lane could reach seven intact at 530–540 but always failed when it left. Choose the objective before choosing capital.

Both markets would need distinct resources to claim the same simultaneous coverage. No dollar of insurance, pending exit, unused market budget or future hedge can be counted twice. A separate filter in the evidence counts robust books whose individual opening sizes fit a hypothetical remaining four-lot quote lane. It does not simulate a quote or guarantee any fill.

## Scope of evidence

The primary grid has 33 ordered size pairs of one to six lots each with sum at most ten, 48 paths, four splits, three insurance levels and three availability states, giving 57,024 books per rule. Each is long or short, with a first adverse move of 120 or 160 and a cumulative second move of 230, 270 or 310. Post-fee collateral per lot is 110 or 150 for the first and 230 or 260 for the second. Each crosses maintenance on its assigned wave. There is no funding drift. Initial margin is 10%, maintenance 5% and receiver stress two atoms.

The Python model and [Rust receiver](../../crates/financial-core/src/takeover.rs) agreed on **63,552 distinct** admission and health inputs across both grids. The independent ledger audited 432 selected paths and 690 executed takeovers, including notice, collection and insurance. These are host tests. They do not demonstrate timely discovery, real receiver commitments, correlated cross losses, a third shock, a hedge, a fee subsidy or a signed reopening. Retain [R04's voluntary exit](https://github.com/arnabnandikgp/rivalt/pull/370) as a contingent tool only.
