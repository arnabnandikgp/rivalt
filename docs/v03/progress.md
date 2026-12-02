# Rivalt v0.3 implementation progress

| Milestone | Status | Evidence and dependencies |
|---|---|---|
| P00 | In review, `2e797a1d`, [PR 274](https://github.com/arnabnandikgp/rivalt/pull/274) | Source survey, pinned program and harness baselines, format boundaries, ADR-011–015 and phase gates. [Baseline](baseline.md) |
| P01 | In review, `84cb6c79`, [PR 275](https://github.com/arnabnandikgp/rivalt/pull/275) | Pure Rust position, risk, funded transfer and claims-delta plans. Python arbitrary-precision ledger checks signed exposure, physical allocations including dust, and T/S/X after every accepted action. [Economic experiments](collection.md) |
| P02 | In review, `ab5d4974`, [PR 277](https://github.com/arnabnandikgp/rivalt/pull/277) | Separate local clearing program and collateral domain, signed SPL custody, closed identities and capacity checks. See measurements below. |
| P03 | In progress, host planner `d3e39794` | Independent weighted accounting, actual maker search with complete participant plans, page coverage and signed transport probe. Signed financial JIT and explicit execution gates remain open. |
| P04–P13 | Dependent gates pending | Successor markets remain non-trading. Collective liquidation, emergency ADL, cross-default attribution, partial ADL and final claim impairment remain unavailable. |

## P01 evidence

The mathematical ledger stores average entry as a rational and recomputes claims per market. Rust stores signed B/J. Stateful differential traces compare both legs, realized categories, portfolio equity, full-precision maintenance, admission, key intercept, pool, cash and dust, including expected refusals. P01 runs on the host. Position algebra and single-market planning do not grant custody or order authority.

- `cargo test --locked --offline --manifest-path v03/core/Cargo.toml`: seven Rust tests, including T01–05/07–12, partial closed-quantity payment, paired reversal, funded fee, exact equality and the final fractional debt.
- `python3 -B -m unittest discover -s v03/reference`: reference corruption, fee admission, final dust, independent cross certificate and economic scenarios.
- `python3 -B v03/reference/differential.py --seeds 48 --steps 160`: 7,680 seeded actions, 33,651 comparisons, 496 expected refusals. Every accepted reference action checks all three laws. Golden T06 runs with zero fees and with 2 bps, with risk-increasing accounts separately funded to cover fees.
- `cargo run --locked --release --manifest-path v03/core/Cargo.toml --example host_cost`: on this arm64 host one 100,000-call release run measured 26 ns/partial fill and 16 ns/single-leg health. Successor transaction CU, packet size, loaded data, lock retries, rent and confirmed goodput await on-chain measurements.

The owner approved exact maintenance for liquidation and tick classification and upward rounding of aggregate required funded collateral for admission and withdrawal. For a final fractional debt in a flat account, collect one funded atom and allocate the exact excess to market dust. The [math contract](../../rivalt-handoff-v0.3/01-architecture-and-math.md) and [custody contract](../../rivalt-handoff-v0.3/02-accounts-and-custody.md) record both decisions. Market-ID collection remains active in the reference; proportional allocation is an experiment. Pool shortage, claim completeness and cross-default attribution cannot authorize impairment.

**Formal evidence at `84cb6c79`.** Kani 0.68.0 / CBMC 6.11.0 verified all six harnesses with zero failed checks, using `cargo kani --manifest-path v03/core/Cargo.toml --output-format terse --jobs 2 --solver kissat` and unwind 6. K01 covers both sides, signed floor and flat rejection. K02 covers symbolic fee remainders and overflow rejection. K03 opens, adds, partially reduces, fully closes and reverses paired positions. K04/K17/K18 cover accepted collection, nonzero cash, invariance, and exclusion of open gains. K14 checks two active legs, one flat claim and signed allocations, including feasible unhealthy portfolios. A separate K17 harness checks nonzero external recovery and final fractional-debt collection/replay. Cash/debt and prices in these harnesses are bounded scalars, primarily u8; K14 uses a smaller explicit domain. The harnesses unwrap feasible plans. Some library and error branches are unreachable in a given bounded case. These proofs establish the listed arithmetic properties within their harness domains.

## P02 evidence

The new clearing program `CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p` ran only on an isolated local validator, with one SPL mint and one physical vault. The SBF required `local-custody`; a separately built default SBF rejected the signed bootstrap with error 6000 and left the registry absent. A role grant includes its market in the PDA so the same reporter can receive independently revocable grants. Market configuration and status have separate accounts. Governance may configure pending markets, halt them and restore Pending. Risk publication, maker/backstop authority and order execution require later gates. A closed margin retains its identity and rent to prevent replay.

The same 47 signed transactions ran in LiteSVM and through Surfpool 1.7.0 RPC and WebSocket. Fourteen expected refusals included incorrect collateral mint, unauthorized withdrawal, stale configuration, premature activation, atomic overspend, closed-identity reuse and a seventeenth occupied cross market. A new market attached to an existing account with no resize. The fetched deployed binary matched the build byte-for-byte. PostgreSQL 18.6 replayed seven movements twice, excluded one movement from a reverted transaction, and reconciled each committed step to actual token balances. Final wallet 1,999,993 atoms, unallocated vault surplus seven atoms, funded MA/IP allocations zero. Both K05 harnesses passed with zero failures. Raw signed receipts, SQL data and metrics are in the ignored run directory.

| Finalized signed operation | CU | Bytes | Accounts / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| Deposit | 13,135 | 608 | 12 / 5 | 348,228 |
| Withdraw | 13,223 | 608 | 12 / 5 | 348,228 |
| Cross root to isolated root | 4,060 | 410 | 6 / 3 | 248,523 |
| Allocate to isolated child | 3,484 | 411 | 6 / 3 | 247,042 |
| Attach 15 slots in one transaction | 44,288 | 1,046 | 20 / 2 | 249,038 |

A 16-slot MA used 1,626 bytes and 8,910,320 lamports of rent-exempt funding. The IP used 145 bytes and 1,386,840 lamports. The final run measured 1.30 confirmed custody actions per second across the entire sequential scenario, including setup and rejection checks. Surfpool exposed loaded data in simulation. Scheduler contention and retries require the concurrent runtime workload.

## P03 route planning

The owner selected exact route-weighted execution for the trader on 2026-12-02. A short at $100 buying one unit at $90 and one at $110 realizes zero before fees and reopens at $100 in either maker order. Makers retain their actual execution terms. A three-lot buy for seven subatoms against a one-lot short entered at one subatom realizes minus two subatoms and opens long two with a total basis of four. The funded fee is computed once on the route. All portfolio legs, including flat claims, contribute to post-fill admission. The below-IM reduction exception checks exact maintenance surplus and rejects increases in unbacked debt. The historical P01 reference compared negative face equity alone; the P03 model also checks whether a loss can be covered by free cash when positive unpaid claims are excluded.

- Thirteen Rust financial/route tests, seven independent Python cases and 48 seeded traces of 160 actions passed. The differential checked 35,034 Rust rows and 450 explicit refusals, including exact aggregate notionals across two makers.
- The predecessor maker-interface passed 28 tests. The successor selector tests and the 27-case independent predecessor curve suite passed. The successor calls the predecessor's bounded curve search with v0.3 post-route admission; no predecessor maker funding clamp enters the callback.
- K06 verified the actual funded one-maker admission and matched execution over symbolic balances, reservations, side and nonzero sizes. Both K21 harnesses verified signed participants, aggregate fee and required winning pages in their bounded cases. The host checks for nonce, generation, signature domain, due funding and independently aged oracle/quote inputs do not establish on-chain authority.
- Five signed v0 LiteSVM system transfers measured the incremental declaration cost for destination-page addresses. The base transfer was 277 bytes with two writable accounts. Signed exact/two-maker pages were 376 bytes/five writable; two dispersed candidates 442/seven; three clustered candidates 376/five; three dispersed candidates 508/nine. Each used 600 CU for the system transfer. These figures measure page-address overhead alone. The successor fill's price CPI, financial compute, prepared account data and concurrent retry rate still need their own evidence.
- Unresolved predecessor compatibility questions concern its fixed ±10% execution band and 1,000-atom minimum. The underlying search exposes the two filters independently. Selecting a live successor policy requires the owner's decision. The predecessor entrypoints retain their original values.

Next action: bind the selected plan to authenticated maker publications and funded lanes, then submit signed JIT and explicit routes with second-leg rollback and page validation.
