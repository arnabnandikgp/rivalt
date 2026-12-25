# R06 · Which actions survive a missing input?

**Keep the current freshness gates. Stagger two reporting processes and advance overdue funding as soon as each prior result is finalized.** Redundancy helped with a process outage. A common source failure still needs a safe wait. Both reporters can agree on a wrong price.

[Decision record](../../docs/RESEARCH.md) · [Study](study.py) · [Financial-core adapter](probe.rs) · [Results](evidence/results.json) · [Reproduction](../r08/METHODS.md)

## Funding error and availability

The Rust [publication checks](../../crates/financial-core/src/routing.rs) matched 36 pairs of slot and time offsets, including future values. Under the relaxed local profile the oracle limit is 4,000 slots and 600 seconds, while the quote and report limits are 800 slots and 120 seconds. Both clocks must pass. These values describe the fixture, with no proposed production tolerance.

The [funding calculation](../../crates/financial-core/src/funding.rs) matched an independent rational integral on **793 epochs**. Of these, 20 exercise minimum coverage and boundary age, 5 measure reporting bias and 768 compare schedules. The hour holds each sample for at most 60 seconds. Coverage of 2,879 seconds fails and 2,880 passes. A boundary price published 600 seconds before the end and accepted by the end qualifies. At 601 seconds, or accepted one second late, it fails. An uncovered or unpriced epoch can finalize with zero after 120 seconds. A later observation cannot supply historical coverage.

| Schedule | Scheduled sends | Accepted model samples | Zero fallbacks | Added grace seconds | Sum of absolute errors in atoms per lot |
|---|---:|---:|---:|---:|---:|
| Every 60 s | 11,520 | 9,888 | 64 | 7,680 | 39.471 |
| Every 30 s | 23,040 | 19,808 | 40 | 4,800 | 30.384 |
| Every 15 s | 46,080 | 39,648 | 40 | 4,800 | 30.185 |
| Two every 60 s, offset 30 s | 23,040 | 20,608 | 20 | 2,400 | 15.443 |

Each row uses the same 192 equally weighted scenarios. The two half-hour impact premiums take all four combinations of ±800 bps. The interruption starts at minute 0, 15, 30 or 45, lasts 0, 60, 600, 720, 721 or 900 seconds and affects one process or the common input. A valid boundary is supplied for this schedule comparison. The benchmark uses the whole hour at a 100-atom price. Apply one eighth of the average premium with a ±100 bps cap. The JSON uses 10¹² ticks per atom. The error column sums per-path magnitudes, so opposite errors cannot cancel.

At the same send budget as 30 seconds, staggering removed all 20 process-only fallbacks. The common-failure results matched exactly. Even the staggered schedule produced 50 covered epochs with error. Missing the first minute of an otherwise balanced +800/−800 hour can create a negative 0.016949 atom increment. A consistently biased +800 bps report can reach a full +1 atom per lot per hour, just like +2,500 bps. Faster reporting alone cannot establish truth.

## Which work can continue?

This is a **modeled dependency screen** derived from [risk inputs](../../programs/clearing/src/inputs.rs), [orders](../../programs/clearing/src/execution/resting.rs), [claims](../../programs/clearing/src/execution/settlement.rs) and [withdrawals](../../programs/clearing/src/execution/withdrawal.rs). Each cell assumes all other requirements for that particular action hold. The figures are opportunities out of 64 input combinations per column. They are not signed instruction counts.

| Action | A isolated | A+B cross | B independent | Requirement |
|---|---:|---:|---:|---|
| Owner cancel | 64 | 64 | 64 | Valid cancel authority and record. A keeper's pre-expiry risk proof is a separate path. |
| Deposit to root | 64 | 64 | 64 | Ordinary funded transfer, no revaluation. |
| Increase risk | 4 | 2 | 32 | Live quote, complete current risk, funded admission and no relevant hold. |
| Reduce | 8 | 4 | 32 | Live quote and current risk. Every restricted participant must qualify for reduction. |
| Pay ordinary claim | 8 | 4 | 32 | Current risk, no target default gate, eligible signer and backed claim. |
| Withdraw exposed cash | 16 | 8 | 32 | Complete current risk, prior collection and sufficient eligible cash. |
| Collect | 16 | 8 | 32 | Complete current risk and collectible debt. |
| Liquidate | 16 | 8 | 32 | Complete current risk, exact breach and a qualified receiver. |

The six switches are A and B marks, A funding due, A quote, A report and A pending. B has its own current quote and funding. A missed report affects future coverage. A due epoch blocks dependent valuations now. A lost quote blocks trades relying on it. Cash withdrawal from an independent cleared wallet differs from extracting margin on an exposed account.

Selective scheduling retained **678 / 1,536** opportunities. Pausing a whole affected market retained 280 and a venue-wide pause retained 24. These are constructed comparisons. Trying to use stale marks would add 362 unsupported attempts, excluded from the recommendation. In 42 modeled restart paths we compared periodic checks with checking again after finalization. Three overdue empty epochs already past grace, each taking ten seconds to confirm, cleared in 30 versus 150 modeled seconds. No backdating or skipped epochs.

## What would change the recommendation?

Verify independent source health, authority, sequence coordination, disagreement handling and a defined fail-closed response. Measure age at execution, missed intervals, signed fallback and recovery, including concurrent attempts and a missing cross leg. Until the trusted impact input has independent evidence and a selected operating profile, treat this result as a scheduling improvement only. Do not loosen the clocks or replace the independent risk mark.
