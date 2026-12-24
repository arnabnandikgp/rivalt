# How GPR17 ends

[Plan](README.md) · [Financial contract](ECONOMICS.md) · [Workload definitions](RUNBOOK.md) · [Selector](decision.py)

The question is which architecture Rivalt should commit engineering resources to. **The default is to retain the current design.** A positive outcome authorizes a recommendation for implementation review only. Nothing in this plan qualifies release safety, a live venue, migration or deployment.

## Rule fixed before measurement

| Condition | Verdict |
|---|---|
| Common evidence invalid, required evidence missing at close or neither challenger qualifies | **RETAIN**. Keep the current waterfall. List any defects of the control separately. |
| Only P qualifies | **EAGER**. Use proportional settlement with immediate application. |
| Only G qualifies and P has a documented measured failure | **GPR**. Implement bounded generations. |
| Both qualify | **EAGER** unless G meets every added-value test below. |
| Both qualify and G clears all added-value tests | **GPR**. The overlap justifies its additional state. |

No averaging across hard failures. No automatic lower-capacity or isolated-only promotion. Publish the largest supported subset separately. The target includes the specified mixed book. A later product choice to narrow Rivalt's scope is independent of this decision.

The thresholds are proposed engineering preferences for this research decision. They are deliberately conservative. The prior 5%/10% overhead discussion supplies the normal cost targets. A 25% reduction is the minimum material benefit chosen here for each step up in complexity. The slot ceilings allocate a fixed local service budget. None is a measured network guarantee. Recalculate the verdict at half and twice the allowed overhead, at 10%, 25% and 40% benefit and at 150/300/600 slots. Publish sensitivity without changing the primary result.

## 1. Evidence and safety

Record each failure as a count with trace IDs. Every count below must be zero. A single unexplained atom matters.

| Scorecard field | Failure |
|---|---|
| Common replay or protocol errors | Baseline mismatch, invalid common financial model, altered A behavior, inaccurate conservation or inconsistent reporting. A valid observed scoped hold is an outcome. |
| Common missing or changed inputs | Missing required arm, absent or mismatched exogenous tape, extra candidate capital, altered admission without disclosure, unmatched clock or omitted subcase. |
| Common contaminated decision cases | Tuning after unblinding, replacing slow seeds, changing exclusions, post hoc hold classification, differing retry budgets. |
| Financial or authority errors | Any imbalance of signed lots, custody, reserves or journal, wrong loss incidence, order dependence beyond declared rounding, principal impairment, duplicate payment, unauthorized movement, rollback difference, unsupported change to ordinary economics or missed required proof or cover. |
| Unfunded maintenance or extra defaults | Any phantom or misassigned support, failure to apply collectible support, impairment counted twice, or breach caused solely by exclusion of eligible backing. Include entry, exit and later settlement. |
| Risk or projection errors | Missing maintenance candidate, stale state authorizing action, wrong exact liquidation, unreconciled cell, stale fence served as current, replay or checkpoint disagreement. Report harmless extra candidates and cost independently. |
| Coverage or progress errors | Failure of a feasible input to resolve, use of additional capital outside the tape, suppressed user operations to improve results, false reopening, unsafe intervention during an infeasible case, permanent restriction after resources return or wrong scope. |
| Unbounded state or uncovered writers | No finite account, packet, CU, storage, payer, history, retry or per-touch bound under the stated service assumptions. Also fail for bypassing a position, flat claim, maker or order writer, or requiring a disconnected user to retire history. |
| Lost normal actions or new lane conflicts | Loss of a valid ordinary capability, new write/write or write/read conflict on previously independent fill pairs, new market-wide writable dependency for ordinary execution, or price/funding publication work growing with participant count. |
| Extra healthy lots on matched cuts | More gross healthy forced lots than A on an identical feasible matched cut, or any healthy reduction solely for loss distribution when backed exposure resolution exists. Record all losses of hedge, including consenting inventory transfers separately. |
| Loss or hedge guard failures | Any failure of the full-path comparisons below. |

For every candidate publish worst-case work as a formula and at the declared cap. Include directory creation, affected cross dependencies, order pages, retries, failed and stale reviews, risk repair, insurance movement, settlement, acknowledgement, rent, cleanup and outstanding rights. Give assumptions on input stability and service explicitly. For R required pages, a guaranteed service of b completed pages per slot after outages means a pass needs at least ceil(R/b) slots. An upper bound needs a schedule guaranteeing service to **every** page, bounded invalidations, serial work and a bound on restarts. A sample average is insufficient. Report behavior and recovery route when assumptions fail.

## 2. Economic benefit

**First loss, controlled comparison.** Use one first comparable cut per scored path/book/seed. Require identical pre-cut realized and unsettled claims, available resources, residual debt, exposure quantities and eligible owner population. Include A's price sacrifice versus the common mark. Never count an ADL sacrifice twice. A matched diagnostic may hold the quantity plan fixed when lawful for all arms. Never invent consent. Exclude fully covered cases, no-pair cases and single-creditor cases from this metric only and publish the reason for each. Keep them in the service and safety denominator.

For each economic owner j define face fⱼ as the eligible positive current profit immediately before loss allocation. Measure the imposed sacrifice lⱼ at the same price and index, including any price concession, explicit impairment and attributed rounding exactly once. Payments and changes of container have zero sacrifice. A positive charge on zero eligible face is a separate financial failure. The observation is the largest lⱼ/fⱼ among owners with positive face. Publish absolute amounts, impairment dispersion, number touched and effects by trader, maker and backstop. Include splits under common beneficial control in off-chain sensitivity.

Require at least **128** valid matched comparisons spanning **six** or more of the 12 path families. Show both isolated and mixed books. Select the common sample for P and G before reading the rate outcomes. A failure to obtain comparable coverage is insufficient evidence, never an automatic G win.

* Compute each arm's mean of the per-case peak rates within each represented family. Give the families equal weight. Divide the resulting candidate mean by A's. Use the same set and weighting in numerator and denominator.
* Resample the 64 seed indices as matched clusters with replacement 10,000 times, preserving all related families, books and arms. Use Python 3.15 `random.Random(17017).randrange(64)` in replicate-major order. Include repeats. Missing represented family or zero denominator in a replicate yields an infinite upper ratio. Use the larger of the point estimate and the nearest-rank 95th percentile of the ratios.
* Require this upper ratio to be **at most 0.75**. Report the full distribution, including loss relative to posted capital for one-atom owners. The resampling measures sensitivity to the chosen synthetic inputs. It does not establish real-world default frequencies.

**Full path, endogenous outcomes.** Run the scheduled arm, including all missed fills, secondary events and the terminal mark. Separate loss already charged, remaining uncovered debt and ordinary trading PnL. For a given original shortfall, deduct recoveries once and reconcile the remainder to selective sacrifice, haircut and still uncovered debt. Never add the same charge as both debt and impairment. Include an unresolved hold's unpaid deficit. Report remaining equity, collectible assets, locked awards, protected principal, insurance used, receiver resources and unpriced contingent obligations separately. Trace from each first state difference.

For each family and book, compare paired completed paths at the same horizon. Require the mean and worst-decile mean of cumulative unbacked loss and gross healthy lots forcibly closed to be no higher than A. Use the worst ceil(n/10) observations per arm. Count any extra default from the pledge rule as a hard failure regardless of averages. A may be unable to complete. In that case separately report the failed service rate, blocked notional × turns, and loss at the common last executable prefix and at terminal valuation. Never credit avoiding activity as zero losses. Do not impute a hypothetical resumed A. A candidate may not lose a serviceable case where A succeeds. If no completed A comparison exists within a family/book, require the independent least-loss, minimum-forced-lot feasibility witness for its matched cuts and report the downstream comparison as unavailable. At least half of all scored paths and six families must have completed comparisons across both books. Include every missing comparison in the published coverage table.

**Maker impact.** At each maker fill maintain an opposite synthetic external position for the hedged variant. Rebalance at the next exogenous mark after an exposure change. Include an unhedged control, zero delay and a three-turn delay. Price replacement at the frozen depth curve plus 0, 5 and 25 bp external cost. Record net economic loss versus an uninterrupted hedged inventory, separately showing haircut, replacement slippage, funding, lost fees, duration unhedged and locked capital. Compare within an identical quote tape, then repeat with depth reduced by 25%, 50% and 75% and spreads widened 5 and 25 bp on the same triggers. Never send a hedge.

Require pooled worst-decile hedged maker loss per unit of starting lane capital at the one-turn, 5 bp setting to increase by at most 50 bp of starting capital versus A. Require executed eligible notional across the stressed depth schedules to remain at least 95% of A where A trades, with no additional unexplained refusal. Report results by lane and the replacement-cost level where the decision changes. This is a risk tolerance selected for the comparison. Even a pass cannot establish willingness of real firms to supply liquidity.

## 3. Native execution and complexity

Use actual signed receipts, local slots and scheduler traces. Report cold and warm p50/p95/p99/max, samples, run order, paired medians, attempts, failed CU and resource limits. Use nearest rank. Treat each repeat as a replicate. Never pool a large easy market with a difficult smaller cell to hide a regression.

| Selector field | Construction and gate |
|---|---|
| Fill and order CU | Worst workload's median over paired repeats of candidate / A p95 CU, by action, including each one- and two-leg path. ≤1.05. |
| Cash CU | Same for deposits, eligible funding and withdrawals. ≤1.10. |
| Goodput | Minimum across workloads and loads of the median paired confirmed successful operations per second ratio. ≥0.95. |
| Latency | Maximum of the corresponding median paired p95 confirmation latency ratios. ≤1.10. |
| Extra retries | Maximum nonnegative increase in attempts requiring retry as a share of offered intents, across workload medians. ≤1 percentage point. |
| Gate | Worst slots from first authenticated verifiable default to committed scoped restriction under available keeper service. ≤16. |
| Reopen | Worst slots from restriction to confirmed normal two-sided eligible fill on the affected market, with current exposure, complete discovery and successful risk checks. ≤300. |
| Resume | Worst slots from restored inputs and service to the same successful fill, including stale work replacement. ≤300. |
| Cleanup | Worst slots after first normal fill to all automatic application, servicing every cold account and retirement plus all requested redemptions on the fully interacting fork. ≤1,800. For idle owners preserve their rights in bounded, directly usable state. |
| Overdue history | No generation reuse before complete retirement. Zero commitments blocked for more than 300 serviceable slots by unreclaimed previous work. |

Count the landing slot for successful service intervals. Report detection, hold, exposure decision, seal, effective risk, reopening, first redemption, actual withdrawal and final cleanup timestamps separately. The final redemption fork closes any surviving exposure through funded predeclared counterparties. Keep its work in lifecycle totals. Separate serviceable trials from injected outages. Record uninterrupted wall-clock delay as well. Keep charging service time during ordinary repricing and contention. Never reset a clock when a candidate retries or declares itself unavailable. Total work counts from the first verified default through cleanup, including discarded preparation. First-touch catch-up for any legal record must fit the execution format and have a documented finite cost. Include it in the after-recovery trading benchmark.

**Required for G.** Set overlap_observed to one only after an actual second decision while G1 application remains incomplete on the 10,000-position overlap tape. A diagnostic fork alone earns no credit.

**Additional hurdle for G when P also qualifies.** Require exact equivalence to P at equivalent cuts and at most two additional percentage points of lost normal goodput relative to A. In **each** of the four 10,000-position cells, take the median of six paired G/P ratios. Require time to reopen ≤0.75, total attempted lifecycle CU ≤1.10 and total submitted lifecycle transactions ≤1.10. For zero denominators, missing cells or unverified savings the advantage is unproven and P wins. No credit for deferring work past the observation window.

## 4. Closeout and evidence

Before scoring, retain an immutable input manifest and code revisions. Each report includes manifest ID, arm, build and genesis, inputs and expected class, resource profile, ordered actions, actual outcomes, exact balances, tick and liability summaries, event timestamps, attribution, measured costs, completion reason and links or digests for local raw evidence. Store exact monetary values as integers or rational pairs. Never commit keys, raw signed wires, personal data or local ledgers. Supply an independently reviewable normalized evidence set and deterministic reducers for the numeric fields.

Allow at most one repair of an identified harness or infrastructure error with an unchanged economic contract. Preserve the original trace. Rerun the entire affected matched family for all arms. A valid adverse outcome is final. Stop a candidate on a confirmed hard failure. Remaining reports for that candidate must explicitly reference the reproduced failure as blocked, with no invented measurements. Include a positive hard failure count in the corresponding zero-tolerance field, fill stopped_sha256 for that arm with a separate reviewed failure digest and provide the blocked reports. Only then may unavailable metrics for the stopped arm remain null. No candidate wins because another one was unbuilt or skipped. If qualifying evidence for a claim is missing, leave the field null. A stopped, decisively failed candidate does not need performance estimates. The other candidate must still pass independently against A with the original eligible sample. A missing premium comparison favors P if both qualify.

Use `decision.py` with the reviewed scorecard. Counters are nonnegative integers. Rates are integer basis points of a reference with 10,000 denoting parity. Round upper-bound measures up and lower-bound measures down. Use the worse value when multiple cells count. Record one report SHA-256 per task and arm and the two package digests. The fields ending in _bp use 10,000 units for a whole ratio. For relative goodput penalty use the worst positive P/A minus G/A difference on identical loads. For retries use a share of offered intents with at least one retry. A digest points to a reviewable artifact. The selector checks structure and decision logic only. It cannot verify files by digest, compute metrics from raw transactions or certify the truth of a report. Independent reproduction and review are mandatory.

### Finite stopping rule

Freeze one confirmation edition and score it once. The development set allows one baseline implementation and one revision per challenger, followed by one scored version. The revision may address a failing witness. Log the change and recheck both arms on that witness. No redesign in the confirmation set. Stop an individual service trial as soon as it fails its explicit deadline. Continue the containment observation where specified. For a stuck proof, record the assumptions and stop after two hours per harness. Set the bank setup and replay deadline to four times the longest same-size unscored setup/replay calibration plus 30 minutes, independent of the candidate. Freeze deadlines and the machine budget before launch. An unimplemented candidate or exhausted measurement budget is missing evidence. Track it as such. Preserve the strongest passing subset without extending this cohort.

At a declared stop, absent mandatory evidence yields RETAIN. Malformed data cannot produce a positive verdict. Return a decision memo naming the winner, each failed rule, the smallest reproducer, counterexamples, capital and operating limits, the best simpler alternative and the sensitivity table. There is no default successor experiment. A winning proposal still needs owner approval of economic changes, a single fresh implementation and separate full release qualification.
