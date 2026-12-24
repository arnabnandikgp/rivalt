# GPR17 · Which recovery design should Rivalt implement?

**Decision · RETAIN the current waterfall.** Read the [decision memo](RESULT.md) and [verification record](EVIDENCE.md). Both experimental journals needed an additional involuntary BTC reduction on a matched ETH loss. The development stop left the large confirmation matrix unrun. The original plan follows for comparison.

[Financial rules and worked examples](ECONOMICS.md) · [Execution runbook](RUNBOOK.md) · [Predeclared gates](DECISION.md) · [Manifest](manifest.json)

## What would change our minds

There are two decisions. Does proportional loss sharing improve outcomes enough to replace bankruptcy-price ADL? If it does, must Rivalt maintain multiple live recovery generations to deliver that improvement? Answer both on the same books. A fairer first haircut alone cannot settle the second question.

| Choice | What must earn the engineering commitment |
|---|---|
| **A · Retain existing ADL** | Default outcome when neither challenger clears the gates or the evidence is incomplete. Document every situation where A remains restricted. |
| **P · Settle proportionally and apply immediately** | Close or transfer at the mark and distribute actual residual losses proportionally. Complete all financial and risk changes before reopening. Preserve unpaid rights in current source records. Prefer this when both challengers work comparably. |
| **G · Commit to GPR** | Identical economic decisions to P at equivalent inputs. Allow a subsequent decision while older applications remain unfinished. Win by qualifying where P demonstrably fails, or by materially faster recovery under the additional cost and complexity limits. |

Two controls isolate the award rule. **L** replays the original GPR16 banks. **F** uses the old exclusion of awards from maintenance on the broader host simulations. Neither may win the implementation decision. Aggregate certification stays off during scored comparisons. It can optimize a future implementation independently.

## The decisive example

[GPR16](../gpr16/README.md) split a ten-atom shortfall between B and D as six and four. D retained an 18-atom award that could not support its own continuing short. When the market rebounded, D had ten active atoms and owed twelve. Other winners lost two while D kept eighteen. The original control ended after the first pair, so no downstream advantage over ADL has been established.

The owner [approved testing](../../docs/DECISIONS.md#24-december-2026--test-backing-for-the-same-continuing-exposure-in-gpr17) a funded award as backing for the exposure that earned it. GPR17 requires D to retain sixteen atoms of maintenance equity at that rebound, with an enforceable claim on the backing and no extra withdrawal or leverage. A separate case adds a new genuine debtor. It forces G2 even when D remains healthy, with 34 collectible against 36 of current face. The [evidence](EVIDENCE.md) distinguishes these model predictions from the signed journal observations.

## Size of the comparison

| Evidence | Preregistered work |
|---|---|
| Calibration | Three pinned GPR16 banks, fourteen minimum examples, eight directed sweeps and the earlier 144 valuation cases |
| Economic comparison | 96 development tasks and 1,536 held-out paired paths across 12 market trajectories, two books and 64 capital/service seeds |
| Correctness | Independent per-source ledger, five bounded proof suites, fourteen LiteSVM batteries and eight signed RPC integrations |
| Operations | Six native 500-position batteries including interrupted keepers, repeated cuts, capital exhaustion and hedge impact |
| Scale | 72 native comparisons across 100, 1,000 and 10,000 real open primary positions, four stress profiles and six balanced run orders |
| Ordinary service | 72 comparisons across six action classes, two offered loads and six run orders |
| Review | Four independent checks covering completeness, resource bounds, comparison integrity and reproduction |

The [matrix generator](matrix.py) produces **1,838 matched tasks**. The counts describe work packages. A package contains multiple arms and may include several nested tests. They do not count successful runs or independent market observations.

## Minimum case for changing direction

1. Every applicable financial, authorization, backing, risk, availability and bounded-work check passes. No recovery-induced default solely from exclusion of a collectible pledge. Preserve the current qualified product capabilities, including isolated maker lanes and cross dependencies.
2. Reduce the largest proportional loss borne by an eligible owner by at least 25% on the predeclared paired statistic. Measure downstream shortfalls, hedge disruption, healthy forced reductions and access to unrelated funds. A lower headline haircut cannot override failures there.
3. Show a real successful post-event trade within 300 serviceable local slots at the tested ceiling. Restore current risk and demonstrate bounded retirement with inactive owners. Report full lifecycle work through owner payment and actual token exit.
4. Keep measured normal fill and order compute within 5%, cash actions within 10%, goodput at least 95% and p95 confirmation time within 10% of A. Introduce no new conflict between previously independent lanes.
5. If both qualify, G must reopen at least 25% faster than P on the median matched ratio in every 10,000-position stress profile, with at most 10% extra total lifecycle CU and submissions. Require a real overlapping second decision and measure the first ordinary interaction with pending history.

These are proposed comparison thresholds for Gate A, the engineering choice. See [the exact rules](DECISION.md) for the complete scorecard. Gate B, enabling a release, still requires approved economics, a production implementation, exhaustive writer coverage, full qualification and separate activation authority. A finite synthetic comparison cannot predict real liquidity supply or guarantee recovery when capital and keepers disappear.

## Run the planning checks

From the repository root, using Python 3. No validator, release build or database is needed for these checks.

```bash
mkdir -p target/gpr17
python3 -B research/gpr17/matrix.py
python3 -B research/gpr17/matrix.py --csv > target/gpr17/tasks.csv
python3 -B research/gpr17/decision.py > target/gpr17/blank.json
python3 -B research/gpr17/decision.py target/gpr17/blank.json
python3 -B research/gpr17/test_plan.py -v
```

The blank index returns INCOMPLETE. Populate a separate reviewed copy with measurements, report digests and evidence from the runbook. Only at closeout run `python3 -B research/gpr17/decision.py --close target/gpr17/reviewed.json`. With incomplete evidence closure returns RETAIN. The [selector](decision.py) applies declared thresholds to reviewed inputs. It does not run an experiment or attest the underlying data.

## Why these controls matter

[GPR15](../gpr15/MODELS.md) demonstrated that adequate opposite quantity can coexist with inadequate survivor health. [GPR16](../gpr16/EVIDENCE.md) tested real clearing with immediate risk updates on six enrolled positions. A previously measured large synthetic journal and a small integrated bank cannot jointly establish large integrated throughput.

The distinction between sharing financial loss and restoring matched exposure also appears in the [CPMI–IOSCO recovery report, sections 4.2 and 4.5](https://www.bis.org/cpmi/publ/d162.pdf). Its discussion of gains haircutting and forced position changes motivates separate loss and hedge measurements. The report provides context only. Rivalt's rules and thresholds stand on their own.

Finish with one memo, one verdict, all failed gates and the smallest reproducer for each. No automatic new cohort.
