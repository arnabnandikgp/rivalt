# Independent replay and limits of the checks

## Whole-book replay

[The eager ledger](eager.py) reuses the parent's fixture generator, P01 average-entry legs and row encoding. Those shared inputs limit independence. The financial calculation is separate from the SBF code. The ledger realizes funding explicitly, matches distressed positions in order against individual opposite positions, closes lots at the mark, checks the surviving positions and immediately calculates each owner's award and lock. It computes the expected bytes for each page's reduction quotas from the resulting trades. It checks net exposure, claim conservation and backing.

[Extraction](observe.py) decodes the actual committed and applied account images, including the pending budget, prefix assignments, economic totals and final dust. [Audit](audit14.py) compares those observations with the eager ledger at every generation. The full row digest covers all bytes after each page header, including padding. The 28 common books also match the published GPR13 opening and both end-of-generation row digests. The [prior payment case](ENTITLEMENTS.md) has a separate physical digest and an explicitly adjusted comparison image. See [the compact results](evidence/audit.json).

## Beyond the balanced fixtures

[Screen](screen.py) applies an integer survivor threshold and page prefix to the [GPR13 stress population](../gpr13/stress.py). It checks classifications against the earlier direct evaluator. The inputs span four sizes, six mixtures of varied sources and six combinations of mark and funding. Ordering uses the synthetic ordinal. Expanding eligibility includes maker debtors and opposing maker positions in this host comparison only.

| First classification | Trader-only | Expanded |
|---|---:|---:|
| No deficit | 28 | 28 |
| Maker deficit | 94 | 0 |
| Covered by allowance | 2 | 2 |
| Insufficient opposite capacity | 4 | 11 |
| Weak survivor | 3 | 70 |
| Passes economic screen | 13 | 33 |

These are 144 deliberately selected valuations, including cases with no need for emergency recovery. They give no estimate of real incidence or approval to include makers. Changing the commitment schedule does not fix a missing counterparty or an underfunded survivor.

The same [host study](evidence/screen.json) checks shared-owner aggregation across pages in 2,000 seeded schedules and enumerates [partial locks](ECONOMICS.md). The [work model](service.py) compares four [incremental strategies](INCREMENTAL-STATE.md) and six [activity patterns](LIVENESS.md). Its unit is a row valuation or model turn. It models neither Solana fees nor transaction scheduling.

## Bounded Kani results

[Five harnesses](proofs.rs) passed with all six cover conditions reached. The runner copies the [bank math](bank/src/math.rs) into the proof directory.

| Harness | Claim and domain |
|---|---|
| maintenance_minimum | Every proposed reduction of 0 to 4 lots agrees with the minimum for 8-bit cash, positive price and peer input. |
| local_prefix | Two successive supplies totaling at most 160 lots have the same combined allocation and survival threshold as a prefix, for 16-bit demand and older supply. |
| pool_suffices | Two faces partitioning a positive gross up to 15, with a strictly smaller integer budget, leave zero or one unit after flooring. |
| history_window | With 16-bit epochs and at most four unapplied generations, the next ring slot collides with a needed entry exactly when it is the oldest of four. |
| cash_reconciliation | Signed 16-bit trading and funding with unsigned 16-bit cash reconcile gain, shortage and collections without overdrawing cash. |

These bounds do not prove the full instruction sequence, unbounded arithmetic, market completeness or eventual progress. The host unified-core checks separately exercised wallet cash and peer repricing and twelve order transitions. [Signed LiteSVM and native execution](EVIDENCE.md) have their own scope.
