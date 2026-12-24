# Keeping an exact review across mark changes

GPR14 discarded every reviewed contribution when a global input changed. GPR15 permits one specific fast path. A synthetic authority declares a low and high mark at a fixed funding index and peer input. Each reviewed position must prove that all relevant tests stay in the same branch throughout that interval. A move outside the interval refuses. A full fresh quote remains available.

## Derivation

In the [financial notation](FINANCIAL-SPEC.md), owed and a are fixed, and y has slope q in price. Let F be gain, D uncovered loss and C collection.

| Region at both endpoints | dF/dp | dD/dp | dC/dp |
|---|---:|---:|---:|
| y ≥ 0 | q | 0 | 0 |
| Negative face fully collectible | 0 | 0 | −q |
| Uncovered loss | 0 | −q | 0 |

[The classifier](bank/src/interval.rs) checks the sign of face, strictly positive deficit, nonnegative open trading profit, strict maintenance surplus and the minimum required reduction at both endpoints. Maker and peer conditions must pass. Inside a single collection branch, each fixed-size survivor inequality is affine. If both endpoints share the same minimum k, k passes throughout and the preceding size fails throughout. Zero, infeasible and flat cases retain their separate tests. A change of branch refuses certification even where a more detailed representation might work.

The market aggregates three slopes. A price move adds the slope times the exact price difference to each aggregate. For an edit to an already reviewed page, remove its original contribution **and** its accumulated change since that page's price anchor. Remove its slopes too. Its next review uses the current price. The original freshness deadline is never extended by this fast path. Old revisions cannot authorize new work.

## Signed observations

At each size an eight-page partial review first lost all progress on a funding revision. A stale request failed. The next review used the interval [60,80], a funding index of +1 and peer value 2. It alternated endpoints twenty times, including a late reservation and cancellation on an already reviewed page, rejected 81 and moved to 70. The [independent check](reconcile.py) priced the exact reviewed subset from scratch at all 21 accepted marks per size. Every gross, gap and collection total agreed. The final two generation projections also agreed with the corresponding quiet runs.

| Rows | Review transactions inside interval | Review CU | All 21 mark moves CU | Final seal CU |
|---:|---:|---:|---:|---:|
| 10,000 | 135 | 64,844,326 | 29,309 | 103,008 |
| 25,000 | 313 | 161,714,929 | 29,309 | 255,996 |

The 10,000-row ordinary review while reserved cost 20,234,418 CU. Proving the interval costs about 3.2 times that scan, including one page repair and different batch packing. It can pay off if it prevents repeated reviews. The sweep also included ordinary controls. See [the run record](EVIDENCE.md) for total costs. These were scripted price updates between completed transaction bursts. They give no guarantee for arbitrary oracle timing.

A 500-row continuation moved the second mark from 23.999 to 24, invalidated an old review request, applied a deposit, then moved to 24.001 **inside the commit transaction**. A double invocation rolled back the price and commitment. The single invocation used 7,742 CU after the separate reviews. Replaying only the original 24 would produce the wrong financial result.

## Where progress ends

A proposed [50,110] review failed on the first tested page. In the [host sensitivity analysis](study.py) at 10,000 distinct inputs, [60,80] had no unstable terms. At [50,90] there were 2,224 unstable rows across 247 of 250 pages. At [40,100] there were 6,807 across all 250. These synthetic pairs are unusually well separated around 70. Their stable width is not a prediction for a live book.

The host alternative prices the unstable rows directly and uses slopes for the rest. It matched fresh monetary totals. Preserving age order and all affected exposure minima after those exceptions change is still a separate obligation. A threshold index could track the breakpoints, with writer costs and identity validation still to measure. A class of identical terms can share a slope calculation, but grouping cannot certify a unique position without verifying its own inputs.

With 400 evaluation units per model turn and a revision every seven turns, full restart stayed pending through 500 turns. Stable price certification completed on turn 50, using two evaluations per row. The model with 800 recurring exceptions finished on turn 110. All three stalled on repeated funding changes. Model turns do not represent slots. An inadmissible or stale review must keep the affected market pending.
