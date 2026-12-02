# Rivalt v0.3 implementation progress

| Milestone | Status | Evidence and dependencies |
|---|---|---|
| P00 | In review, `2e797a1d`, [PR 274](https://github.com/arnabnandikgp/rivalt/pull/274) | Source survey, pinned program and harness baselines, format boundaries, ADR-011–015 and phase gates. [Baseline](baseline.md) |
| P01 | In review, `84cb6c79`, [PR 275](https://github.com/arnabnandikgp/rivalt/pull/275) | Pure Rust position, risk, funded transfer and claims-delta plans. Python arbitrary-precision ledger checks signed exposure, physical allocations including dust, and T/S/X after every accepted action. [Economic experiments](collection.md) |
| P02 | In review, `ab5d4974`, [PR 277](https://github.com/arnabnandikgp/rivalt/pull/277) | Separate local clearing program and collateral domain, signed SPL custody, closed identities and capacity checks. See measurements below. |
| P03 | In review, host planner `d3e39794` ([PR 278](https://github.com/arnabnandikgp/rivalt/pull/278)), maker adapter `f3fb00a9` ([PR 279](https://github.com/arnabnandikgp/rivalt/pull/279)), funded lanes `02d9046a` ([PR 280](https://github.com/arnabnandikgp/rivalt/pull/280)), authenticated marks `a5690180` | Independent weighted accounting, actual maker search with complete participant plans, page coverage and signed transport probe. Atomic routes at `5c321233` ([PR 284](https://github.com/arnabnandikgp/rivalt/pull/284)) and E07 signed mixed-market exposure, ordinary withdrawal and below-IM reduction. The portfolio gate is in review at `d9a24ebb`. [PR 285](https://github.com/arnabnandikgp/rivalt/pull/285) |
| P04 | In progress | Fine-index arithmetic and rational boundary-holder model at `6f8a0156` ([PR 286](https://github.com/arnabnandikgp/rivalt/pull/286)). On-chain reports, finalization and fine position/risk storage remain gated. |
| P05–P13 | Dependent gates pending | Trading requires the explicit local-fills build and activated funded market. Collective liquidation, emergency ADL, cross-default attribution, partial ADL and final claim impairment remain unavailable. |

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
- K06 verified the actual funded one-maker admission and matched execution over symbolic balances, reservations, side and nonzero sizes. The full regression run completed all eleven Kani harnesses with zero failures. Both K21 harnesses verified signed participants, aggregate fee and required winning pages in their bounded cases. The host checks for nonce, generation, signature domain, due funding and independently aged oracle/quote inputs do not establish on-chain authority.
- Five signed v0 LiteSVM system transfers measured the incremental declaration cost for destination-page addresses. The base transfer was 277 bytes with two writable accounts. Signed exact/two-maker pages were 376 bytes/five writable; two dispersed candidates 442/seven; three clustered candidates 376/five; three dispersed candidates 508/nine. Each used 600 CU for the system transfer. These figures measure page-address overhead alone. The successor fill's price CPI, financial compute, prepared account data and concurrent retry rate still need their own evidence.
- On 2026-12-02 the owner approved ordinary v0.3 fills of any positive supported size and notional, subject to the signed limits, funded fee and complete v0.3 admission. Ordinary JIT and explicit fills omit the predecessor’s fixed ±10% oracle band and 1,000-atom minimum. The current authenticated oracle remains authoritative for margin. The predecessor keeps its original filters.

## P03 maker publications

The fresh maker A and B deployments each expose an owner-scoped book, a separately writable price and a read-only quote. The signed query takes only the book and price. Its inputs identify the domain, market, capital, maker and structural epoch. The clearing adapter must supply and authenticate inventory and consumed depth. Only the owner or unexpired updater can reprice. Structural changes require the owner and the clearing control PDA. A default-profile signed creation failed. Enabling maker pricing confers no custody or fill authority.

At `f3fb00a9`, 27 signed LiteSVM cases covered both producer identities, exact time/slot boundaries, expired authority and the default profile. In a separate Surfpool run, 13 signed transactions created actual isolated accounts, initialized both books and checked the original signed query after an intervening reprice. Simulation returned 2,005 atoms. Each finalized query returned 1,965 atoms from its bound program at sequence two. Each query consumed 6,490 CU, 440 signed bytes and five accounts; only the fee payer was writable. PostgreSQL 18.6 replayed four committed publications from the two producers twice and matched each final on-chain price. This test qualified price publication and read-only queries. Clearing-side consumption, fee transfer and position accounting still require signed financial execution.

## P03 funded maker lanes

At `02d9046a`, governance and the maker jointly bind a canonical isolated capital account to its maker program, upgradeable-loader ProgramData digest and published book. Opening a lane draws its base cap from the market's exclusive budget. The owner reprices through the scoped updater mechanism and changes structural terms through a clearing signer unique to that capital. A market stress revision cannot shrink the cap below its existing assignments. The owner approved ordinary maker exit immediately after a verified flat, obligation-free retirement. Committed backstop capital remains subject to its cooldown.

The market's governance-configured maker stress rate applies to risk-increasing fills. Calculate the add-on using the **post-fill absolute position** at the authenticated mark and round it up to whole funded atoms. Add it to the separately rounded IM. A one-lot maker at $100 needs $12 at 10% IM and a 2% stress rate. At a 2.01% stress rate, $12 fails and $13 passes in a whole-dollar-atom fixture. The native checks also cover increasing an existing short and reducing a long. The independent reference and production planner agreed on 1,152 stress cases, including 384 rejected offers. The combined run checked 36,186 rows and 834 refusals over 48 seeds. Fourteen Rust financial tests, eight Python tests and four clearing tests passed. Kani verified all eleven harnesses with zero failures. K06 used symbolic maker cash and tested both acceptance and rejection against an independent two-percent stress threshold. The host selector supports one to three signed candidates and reprices explicit quantities through the same funded admission.

The signed Surfpool run added 30 maker-lane transactions to the 47 custody and 13 pricing transactions. Sixteen lane transactions were expected refusals. A maker allocated 600 of its 1,000 atoms and later recovered all 1,000. A failed two-instruction retirement preserved tracked account bytes and its market cap. PostgreSQL replayed four committed custody movements and two committed budget changes twice. One reverted event of each type was excluded. The final vault contained only its original seven unsolicited atoms. The sequential lane scenario confirmed 4.26 successful transactions per second, including setup, rejection and readback time.

| Finalized operation | CU | Signed bytes | Accounts / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| Register maker | 52,569 | 700 | 12 / 4 | 460,825 |
| Fund lane | 57,766 | 845 | 17 / 6 | 463,764 |
| Change book through clearing | 58,987 | 1,020 | 10 / 3 | 461,641 |
| Retire and release lane | 6,291 | 501 | 9 / 5 | 372,500 |

The registration used 215 bytes and 1,742,440 lamports, the lane 191 bytes and 1,620,520 lamports, and the market budget 76 bytes and 1,036,320 lamports. This qualifies funded registration, published capital and retirement. Signed atomic fills, authoritative receipt and page updates, and actual scheduler contention remain open.

## P03 authenticated execution inputs

At `a5690180`, one immutable domain record binds the chain genesis and signature version. The explicitly local oracle stamps signed publications with both runtime clocks. Permissionless clearing refresh authenticates the configured producer, source PDA, sequence, price and confidence and preserves funding, settlement status and risk-policy version. The pure ordinary snapshot reader refuses restricted markets and due funding. P04 still owns funding reports, coverage, finalization and the degraded fallback.

Six clearing host tests passed. The signed Surfpool scenario added 18 transactions to the 47 custody transactions. Seven expected refusals preserved all tracked accounts. A source at exactly 100 bps confidence passed. A single subatom over the bound failed. PostgreSQL replayed the two committed observations twice and excluded the first refresh in a reverted pair. Final source sequence four produced clearing sequence two at 98,000,000 subatoms per lot. The source, risk entry and signing binding used 102, 238 and 76 bytes and held 1,168,400, 1,859,280 and 1,036,320 lamports. Signed publication cost 1,590 CU / 409 bytes / five accounts / two writable. Refresh cost 4,910 CU / 404 bytes / eight accounts / two writable, with 425,787 simulated loaded bytes. The sequential scenario confirmed 5.27 successful transactions per second. Scheduler contention remains unqualified.

### P03 primary risk pages and signed preparation

Governance fixes tick width, shard count and primary-cohort capacity. Anyone can pay rent for canonical radix nodes and pages. Position identity fixes the shard. The SDK derives the root-to-leaf path under the signed page mapping. Allocating a page sets its directory bit and starts with 64 empty cells. Individual membership stores page incarnation and cohort generation. Primary cells maintain exact signed base, weighted risk numerator and funded cash. Reusing an emptied cell advances its generation. Overflow cohorts, receipts and page reclamation remain pending.

Seven native clearing tests passed. Signed Surfpool and WS finalized 27 preparation transactions, including two expected refusals, after 47 custody transactions and their PostgreSQL replay. The signed cases allocated six pages and 52 nodes across both sides, adjacent negative pages and both signed 64-bit extremes. A bad leaf in the second instruction reverted the first allocation and the directory bit. A primary page used 3,881 bytes and held 20,365,720 lamports. Directory nodes used 34 bytes and held 822,960 lamports each. Signed single-page preparation used 3,459 CU, 347 bytes, six accounts, three writable accounts and 502,310 simulated loaded bytes. The sequential run confirmed 7.98 successful preparation transactions per second. Fill measurements and runtime lock scheduling are still open.

The signed primary-page implementation is in review at `cac6866c`. [PR 282](https://github.com/arnabnandikgp/rivalt/pull/282)

### P03 funded insurance and fee custody

Market insurance uses a separate SPL vault and a ledger of verified funder transfers. Direct donations remain unallocated. Deposits and withdrawals reconcile the domain vault against active plus fee allocations. Fee accrual moves funded trader cash to the market lane with the approved 25% insurance carry. The accrual function has native coverage. Signed fill and fee-sweep evidence remain open.

Nine native clearing tests passed, including four atoms of fees across three charges and refusal of old cash-ledger bytes. The signed reserve scenario ran nine transactions after the 47 custody cases. Six succeeded and three refused. BTC received 50 funded atoms plus seven unallocated. ETH received 13 funded atoms. The domain vault and its ledger matched their starting bytes or balances. PostgreSQL replayed three committed top-ups twice and excluded one event from a reverted transfer. A top-up took 12,161 CU, 608 bytes, 12 accounts, four writable and 639,373 simulated loaded bytes. The sequential scenario confirmed 5.23 successful transactions/s. Insurance ledger, SPL vault and fee lane used 92, 165 and 69 bytes with 1,117,600, 1,488,440 and 1,000,760 lamports respectively.

The reserve implementation is in review at `24927eef`. [PR 283](https://github.com/arnabnandikgp/rivalt/pull/283)

### P03 atomic fills

The SDK shortlisted three makers. A wallet-signed order simulated against 100 and 200, then executed against 100 and 300 after 300 repriced. Clearing committed both maker legs, the funded fee and primary tick membership. Explicit fills closed and reversed positions. The signed scenario checked the three conservation laws, current cohort generations, each maker's remaining depth and finalized event order. A second-maker CPI failure, a missing winning page and a subsequent instruction failure each preserved financial state. The last failure emitted three participant logs and one route log, all excluded from PostgreSQL. Replaying the 13 committed routes twice produced the same 43 events.

| Signed operation | CU | Bytes | Accounts / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| Two-maker JIT, three signed candidates | 294,552 | 703 | 42 / 19 | 1,081,139 |
| Two-maker explicit close with the same candidates | 264,243 | 703 | 42 / 19 | 1,081,139 |
| Single listed maker, isolated open | 132,719 | 649 | 28 / 13 | 987,122 |
| Cross open, four occupied slots | 143,055 | 627 | 31 / 10 | 988,522 |
| Cross open, sixteen occupied slots | 244,627 | 709 | 55 / 10 | 1,001,774 |

The cross measurements include one traded market and the remaining attached flat slots. Omitting a required market refused the fill. The 123-transaction Surfpool fill scenario finalized 109 successes including setup and 14 expected refusals. A separate LiteSVM fork of the signed state verified that identical signed bytes passed simulation one second before the funding deadline and refused at the deadline with all 12 writable financial accounts intact. Unused nominated accounts still consume locks. Scheduler retries and concurrent goodput remain open.

On 2026-12-02 the owner selected finer common funding-index precision and epoch-local quantization. Funding must accrue to that boundary's position holders, with no cross-epoch remainder. The owner also selected settlement of realized debt and due funding before ordinary withdrawal, with all open losses included in post-withdrawal admission and the trading basis preserved. The signed multi-market withdrawal and E07 results follow below. P04 must verify the fine-unit bounds and funding epoch transitions before producing any nonzero index on-chain.

### P03 portfolio withdrawal and E07

The new root held BTC +1, ETH −1 and SOL +1 against one funded cash balance. At marks 80/80/100 its leg claims were −19/+21/−2 atoms. Cash of 60 gave admission equity of 39 and required 26 atoms of IM. The wallet received 13. A request for 14 failed, as did a request omitting ETH. Moving ETH to 130 made a further withdrawal fail. Closing ETH later created 9 atoms of realized debt. An ordinary withdrawal settled those 9 atoms to ETH and sent one atom to the wallet. A later failure in a two-instruction transaction reverted both the collection and the wallet movement. In a different SOL account, a partial close below IM at the current mark improved exact maintenance surplus from −8.10 to −4.55. A worse execution that would create unbacked debt refused.

An isolated trader held one lot from 100 with 30 cash after the fee. At a mark of 95 the owner withdrew 15, preserving the basis of 100 and reducing the authoritative page’s funded cash by 15. At the rebound the wallet received five more. A foreign signer and an omitted current risk page both refused. On 2026-12-02 the owner extended fractional rounding to ordinary withdrawal on open accounts. The independent ledger’s 0.4-atom funding-debt example partitions one funded atom between 0.4 of settlement and 0.6 of dust. The original flat-account rule continues to govern permissionless loss collection.

The local SPL vault reconciles against version 3 active, fee and settlement allocations. Each market separately owns its settlement and dust balances. Historical 60- and 68-byte cash ledgers refuse the new layout. The default build continues to gate financial execution. Full nonzero funding, collective liquidation, payouts/default resolution and scheduler contention retain their own gates.

| Signed operation | CU | Bytes | Accounts / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| Three-market withdrawal at the dip | 43,169 | 637 | 18 / 5 | 1,045,119 |
| Cross withdrawal collecting realized ETH debt | 41,856 | 670 | 19 / 6 | 1,045,271 |
| Isolated release and wallet withdrawal in one transaction | 42,056 | 626 | 18 / 8 | 1,040,507 |
| SOL reduction below IM | 139,695 | 681 | 24 / 9 | 1,048,486 |

A signed partial close left an open lot with basis 100.5 and a realized debt of 0.5. The successful withdrawal credited 0.5 to settlement and 0.5 to dust and preserved that basis. This instruction used 25,968 CU, 662 bytes, 15 accounts, six writable accounts and 1,044,437 simulated loaded bytes. Across 230 signed scenario transactions, 206 finalized successfully and 24 refused as expected. PostgreSQL replayed 39 committed portfolio events twice and excluded a reverted collection and wallet movement. The 15 successful portfolio actions averaged 9.51 per second using their summed sign-to-confirm times. This sequential figure excludes setup and refusals. Kani separately verified the bounded open-fraction allocation and withdrawal-capacity cases. The seeded differential checked 35,768 Rust results across 7,680 actions, including 767 expected refusals. The P04 next action is verifying fine-index bounds and boundary-holder attribution before wiring nonzero funding into positions or risk pages.

## P04 funding arithmetic

A funding index tick is one millionth of a quote accounting subatom per lot. There are one trillion fine ticks per funded quote atom. The fine accumulator uses signed premiums with 21 decimal places. Each accepted sample describes both exact route notionals and a common quantity. The arithmetic compares the exact aggregate to oracle times quantity, preserving fractional VWAP. It reports the signed discarded fraction of each rate and each epoch increment. Neither remainder is input to a later epoch.

Two successive holders of ten million long lots each owe exactly six quote atoms after their own hour with a +0.6-subatom increment. The continuous short gains twelve. The independent rational ledger verifies all three laws after the transfer between holders and after both checkpoints. Other host checks cover maximum admitted price, positive and negative caps, sufficient coverage with gaps, both signs of discarded fractions, replay and bounded catch-up. The arbitrary-precision differential compares 1,152 epoch outputs, 384 impact quotes and 384 multi-lot route notionals. The integer and rational results agree on the exact remainder as well as the published tick.

The fine valuation bound uses |F| ≤ 10²¹ fine ticks/lot, |q| ≤ 10⁸ and |realized category| ≤ 10³² for the fine valuation envelope. A 16-leg portfolio’s exact maintenance numerator fits signed i128. A same-side aggregate must satisfy `|Q| × 3 × 10,000 × 10²¹ + |W_fine| × 10,000 ≤ i128::MAX` before it can qualify for every supported price and index. This is a host bound. Fine accounting requires a fresh position, risk, settlement and event boundary before accepting a nonzero on-chain funding report. The P03 layout is still the only local executable financial profile. The open implementation work includes that boundary, a scoped reporter, a retained pre-boundary price, signed RPC and PostgreSQL replay, and instruction-level measurements.

The owner selected `ceil(target_atoms × 10^6 / oracle_subatoms_per_lot)` for both reported sides on 2026-12-02. A $150 target with $100 lots requires two lots on each side. The weighted bid at $108 and $92 has zero premium against $100. The host tests refuse a one-lot report for this target, either missing side and a size beyond the supported lot bound. All 24 core Rust tests and 14 independent Python cases passed. Kani verified both K07 harnesses for boundary-holder changes, coverage, grace, replay and one-epoch catch-up. The full P03 revision separately passed all 13 of its Kani harnesses. These P04 results are host and bounded formal evidence.

### Fine position accounting

The `fine-index` financial core keeps 10¹² ticks per funded atom through funding claims, checkpoints, risk contributions, settlement and dust. Fill prices and the closed part of a weighted reversal keep the 10⁻⁶-atom price quantum. Fee and custody transfers still use whole atoms. A compile-time guard on the existing clearing program rejects linking its coarse accounts with the fine core.

The rotating-holder fixture executes actual opens, closes, funding settlement and withdrawal. The first holder closes with a 6-atom obligation. The second starts at that boundary and owes 6 atoms when withdrawing. The continuing short holds a 12-atom credit. With 110 funded atoms and 100 required IM, the second trader can withdraw 4 atoms. A 5-atom request fails. The fine core passed 25 Rust tests. The coarse core passed 24 and the coarse clearing profile passed 10. Across 48 seeds and 7,680 actions per profile, the independent rational ledger agreed with 35,742 fine comparisons (755 expected refusals) and 35,768 coarse comparisons (767 expected refusals). The fine traces include sub-price-quantum funding indexes.

Kani 0.68.0 verified the actual position transfer and lazy-versus-realized portfolio health for either side across two boundaries and 256 nonzero fine increments. The harness checks the exiting, entering and continuing holders’ signed claims and exact risk contribution. `cargo kani --manifest-path v03/core/Cargo.toml --features fine-index --harness fine_funding_holder --output-format terse --solver minisat` verified one harness with zero failures in 110.94 seconds of verification.
