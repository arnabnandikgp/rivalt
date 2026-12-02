# Rivalt v0.3 implementation progress

| Milestone | Status | Evidence and dependencies |
|---|---|---|
| P00 | In review, `2e797a1d`, [PR 274](https://github.com/arnabnandikgp/rivalt/pull/274) | Source survey, pinned program and harness baselines, format boundaries, ADR-011–015 and phase gates. [Baseline](baseline.md) |
| P01 | Host and bounded proof gates passed at `84cb6c79` on `v0.3/p01-foundations` | Pure Rust position, risk, funded transfer and claims-delta plans. Python arbitrary-precision ledger checks signed exposure, physical allocations including dust, and T/S/X after every accepted action. [Economic experiments](collection.md) |
| P02–P13 | Dependent gates pending | No successor program deployed. Collective liquidation, emergency ADL, cross-default attribution, partial ADL and final claim impairment remain unavailable. |

## P01 evidence

The mathematical ledger stores average entry as a rational and recomputes claims per market. Rust stores signed B/J. Stateful differential traces compare both legs, realized categories, portfolio equity, full-precision maintenance, admission, key intercept, pool, cash and dust, including expected refusals. P01 runs on the host. Position algebra and single-market planning do not grant custody or order authority.

- `cargo test --locked --offline --manifest-path v03/core/Cargo.toml`: seven Rust tests, including T01–05/07–12, partial closed-quantity payment, paired reversal, funded fee, exact equality and the final fractional debt.
- `python3 -B -m unittest discover -s v03/reference`: reference corruption, fee admission, final dust, independent cross certificate and economic scenarios.
- `python3 -B v03/reference/differential.py --seeds 48 --steps 160`: 7,680 seeded actions, 33,651 comparisons, 496 expected refusals. Every accepted reference action checks all three laws. Golden T06 runs with zero fees and with 2 bps, with risk-increasing accounts separately funded to cover fees.
- `cargo run --locked --release --manifest-path v03/core/Cargo.toml --example host_cost`: on this arm64 host one 100,000-call release run measured 26 ns/partial fill and 16 ns/single-leg health. Successor transaction CU, packet size, loaded data, lock retries, rent and confirmed goodput await on-chain measurements.

The owner approved exact maintenance for liquidation and tick classification and upward rounding of aggregate required funded collateral for admission and withdrawal. For a final fractional debt in a flat account, collect one funded atom and allocate the exact excess to market dust. The [math contract](../../rivalt-handoff-v0.3/01-architecture-and-math.md) and [custody contract](../../rivalt-handoff-v0.3/02-accounts-and-custody.md) record both decisions. Market-ID collection remains active in the reference; proportional allocation is an experiment. Pool shortage, claim completeness and cross-default attribution cannot authorize impairment.

**Formal evidence at `84cb6c79`.** Kani 0.68.0 / CBMC 6.11.0 verified all six harnesses with zero failed checks, using `cargo kani --manifest-path v03/core/Cargo.toml --output-format terse --jobs 2 --solver kissat` and unwind 6. K01 covers both sides, signed floor and flat rejection. K02 covers symbolic fee remainders and overflow rejection. K03 opens, adds, partially reduces, fully closes and reverses paired positions. K04/K17/K18 cover accepted collection, nonzero cash, invariance, and exclusion of open gains. K14 checks two active legs, one flat claim and signed allocations, including feasible unhealthy portfolios. A separate K17 harness checks nonzero external recovery and final fractional-debt collection/replay. Cash/debt and prices in these harnesses are bounded scalars, primarily u8; K14 uses a smaller explicit domain. The harnesses unwrap feasible plans. Some library and error branches are unreachable in a given bounded case. These proofs establish the listed arithmetic properties within their harness domains.

Next action: build the fresh P02 local domain and margin registry and verify custody with signed SPL transfers.
