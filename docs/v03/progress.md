# Rivalt v0.3 implementation progress

| Milestone | Status | Evidence and dependencies |
|---|---|---|
| P00 | In review, `2e797a1d`, [PR 274](https://github.com/arnabnandikgp/rivalt/pull/274) | Source survey, pinned program and harness baselines, format boundaries, ADR-011–015 and phase gates. [Baseline](baseline.md) |
| P01 | In review, `84cb6c79`, [PR 275](https://github.com/arnabnandikgp/rivalt/pull/275) | Pure Rust position, risk, funded transfer and claims-delta plans. Python arbitrary-precision ledger checks signed exposure, physical allocations including dust, and T/S/X after every accepted action. [Economic experiments](collection.md) |
| P02 | In review, `ab5d4974`, [PR 277](https://github.com/arnabnandikgp/rivalt/pull/277) | Separate local clearing program and collateral domain, signed SPL custody, closed identities and capacity checks. See measurements below. |
| P03 | In review, host planner `d3e39794` ([PR 278](https://github.com/arnabnandikgp/rivalt/pull/278)), maker adapter `f3fb00a9` ([PR 279](https://github.com/arnabnandikgp/rivalt/pull/279)), funded lanes `02d9046a` ([PR 280](https://github.com/arnabnandikgp/rivalt/pull/280)), authenticated marks `a5690180` | Independent weighted accounting, actual maker search with complete participant plans, page coverage and signed transport probe. Atomic routes at `5c321233` ([PR 284](https://github.com/arnabnandikgp/rivalt/pull/284)) and E07 signed mixed-market exposure, ordinary withdrawal and below-IM reduction. The portfolio gate is in review at `d9a24ebb`. [PR 285](https://github.com/arnabnandikgp/rivalt/pull/285) |
| P04 | Gates passed locally, in review | Fine-index arithmetic and rational boundary-holder model at `6f8a0156` ([PR 286](https://github.com/arnabnandikgp/rivalt/pull/286)). Fine financial core `57bd91d2` ([PR 287](https://github.com/arnabnandikgp/rivalt/pull/287)). Fresh schema-2 clearing at `44840348` ([PR 288](https://github.com/arnabnandikgp/rivalt/pull/288)). The local reporter and FU07/L02 passed at `d406601e` ([PR 289](https://github.com/arnabnandikgp/rivalt/pull/289)). Signed service restart and original-signature reconciliation passed at `098bacd4` ([PR 290](https://github.com/arnabnandikgp/rivalt/pull/290)). |
| P05 | Gates passed locally, in review | Primary cells and K08/K09 passed at `215e01ad` ([PR 291](https://github.com/arnabnandikgp/rivalt/pull/291)). Finalized risk replay `40c0ece0` ([PR 292](https://github.com/arnabnandikgp/rivalt/pull/292)) and signed JIT pages `7b1a497a` ([PR 293](https://github.com/arnabnandikgp/rivalt/pull/293)) passed. Active maintenance and sparse drift passed at `23b7059e` ([PR 294](https://github.com/arnabnandikgp/rivalt/pull/294)). Clustered population and the bounded fill probe passed at `c570ab89` ([PR 295](https://github.com/arnabnandikgp/rivalt/pull/295)). Native page preparation and competing allocation passed at `5474d8b8` ([PR 296](https://github.com/arnabnandikgp/rivalt/pull/296)). The cross-candidate prototype passed at `a5d3855d` ([PR 297](https://github.com/arnabnandikgp/rivalt/pull/297)). Twenty-four native financial fills and the P05 gate summary passed at `5d317fd2` ([PR 298](https://github.com/arnabnandikgp/rivalt/pull/298)). |
| P06 | Gates passed locally, in review | Default valuation and K20 at `15116eba` ([PR 299](https://github.com/arnabnandikgp/rivalt/pull/299)). Signed isolated-default containment and claimant-only payments passed at `53dda6a3` ([PR 300](https://github.com/arnabnandikgp/rivalt/pull/300)). The physical insurance fee sweep passed at `970920d0` ([PR 301](https://github.com/arnabnandikgp/rivalt/pull/301)). The owner’s cross-account settlement and withdrawal passed at `05d11f34` ([PR 302](https://github.com/arnabnandikgp/rivalt/pull/302)). Signed T06/E04 passed in [PR 303](https://github.com/arnabnandikgp/rivalt/pull/303), and the partial close and scarce pool passed at `695d929b` in [PR 304](https://github.com/arnabnandikgp/rivalt/pull/304). Signed funding and cross-market debt checks passed at `d0061f61` in [PR 305](https://github.com/arnabnandikgp/rivalt/pull/305). The flat insured-default journal passed at `f5da6a3f` in [PR 306](https://github.com/arnabnandikgp/rivalt/pull/306). Signed restricted closes, insurance renewal and the native payout/default races passed at `79d43c06` in [PR 307](https://github.com/arnabnandikgp/rivalt/pull/307). |
| P07 | Gates passed locally, in review | Independent ledger and Rust takeover valuation at `fd476cad`. Signed backstop registration, capital, notice, retirement and finalized replay passed in [PR 308](https://github.com/arnabnandikgp/rivalt/pull/308). Signed E05 transferred actual exposure and protected the trader’s residual. Signed insured deficits and retained claims in an existing default passed. A02 passed with 30 BTC and 25 BTC. Schema 3 signed maker and backstop takeovers, locked fractional settlement and retirement passed. A valid signed reduction lost its authority when takeover committed. |
| P08 | Gates passed locally, in review | [PR 309](https://github.com/arnabnandikgp/rivalt/pull/309), stacked on P07. Receipt arithmetic and exact page accounting at `124cdd3c`; signed transfers, member settlement, refund and the 1/10/100-member workload at `cd5530bd`. All five Kani harnesses and the signed CONS07/CONS08 cases passed. |
| P09 | Gates passed locally, in review, [PR 310](https://github.com/arnabnandikgp/rivalt/pull/310) | Signed full-pair ADL, scoped Recovery, flat insurance and finalized replay passed. Signed DEF06 and the exact portfolio K20 proof passed. General valuation ordering also passed the independent mathematical check. |
| P10 | Gates passed locally, in review in [PR 311](https://github.com/arnabnandikgp/rivalt/pull/311) | Planner at `d2778a5a`, scoped reference decisions at `d19d6b1c`, signed program and durable discovery at `8c3bb319`. Fresh local schema 5 required. |
| P11 | In progress | Durable orders, direct cancellation, keeper restart and finalized replay. The owner approved fixed placement-time reservations with current execution admission. Partial-fill remainder treatment is under review. |
| P12–P13 | Dependent gates pending | Trading requires the explicit local-fills build and activated funded market. Collective liquidation requires the explicit local schema-4 profile. Emergency ADL requires the local emergency profile. Cross-case attribution requires the local session profile. Partial ADL and final claim impairment remain gated. |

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

### Fresh clearing account and signing revision

The `local-fine-funding` build requires clearing account, event and signature revision 2 and cash-ledger revision 4. Oracle publication, maker account and quote CPI encoding remain revision 1. Oracle prices and configured cell widths remain in 10⁻⁶-atom units per lot. Financial positions, checkpoints, settlement, dust and risk W use 10⁻¹²-atom units. The page loader and SDK convert external widths consistently. Each financial cell update enforces the all-price/index aggregate bound, including removals. A fresh validator and new zero-balance domain are required. There is no deployment migration.

Signed Surfpool run `.local/v03/fine-clearing-20261202T035718Z` completed 231 route and portfolio transactions (205 successes and 26 expected refusals). Old intent schema and signature version each failed with error 6025, with all tracked financial bytes intact. In a separate LiteSVM bank forked from signed state, an old risk-entry version failed with 6004. The correct signed order passed simulation just before funding was due, then failed with 6019 at the boundary. Twelve writable accounts matched before and after. PostgreSQL replayed 43 route/fill and 39 portfolio events twice. Signed JIT used 306,251 CU, 703 bytes, 42 accounts, 19 writable and 1,136,723 loaded bytes. Fractional withdrawal used 28,480 CU, 662 bytes, 15 accounts, six writable and 1,051,357 loaded bytes. These executions used a zero common index. Reporter, nonzero publication and boundary finalization are the next P04 gate.

### Trusted impact reporting and permissionless finalization

Governance enrolls a fresh, pending market with an approved maker set, impact notional, deviation bound and hourly cap. Clearing authenticates market-scoped report authority, both clocks, the current oracle sequence and a monotonic sample cursor. The SDK rounds required lots upward, prices both sides from the same bank and binds the reported routes to a digest. The epoch uses the latest qualifying pre-boundary oracle mark. A permissionless finalization advances exactly one boundary. Missing coverage or a missing boundary price produces zero after grace. The explicit local reporter feature requires fine schema 2. Builds without the feature refuse enrollment. See the [funding contract](../liquidity/funding.md#successor-funding).

The signed Surfpool E03 run `.local/v03/reporter-20261202T042346Z` accepted 63 transactions and recorded 13 expected refusals. At a $100 mark, the $150 target sampled two lots. Gross bid 200 and ask 220 gave zero premium. After repricing, bids totaled 208. Thirteen samples covered 60 seconds. The common index advanced 7,916,666,666 fine ticks per lot using the boundary mark of 100 after the current mark had reached 120. Reporting and finalizing preserved nine financial accounts byte for byte. Withdrawal transferred one atom to the owner, settled 7,916,666,666 ticks to the market and allocated 992,083,333,334 ticks to dust from a second funded atom. The open long retained its entry and the short accrued the opposite amount. PostgreSQL reproduced 15 finalized rows on both passes and excluded a reverted finalization.

| E03 signed operation | CU | Bytes | Accounts / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| Positive premium report | 9,709–9,712 | 736 | 11 / 2 | 1,029,078 |
| Covered permissionless finalization | 8,246 | 420 | 8 / 4 | 1,028,747 |
| Withdrawal with due fractional funding | 32,013 | 715 | 15 / 6 | 1,131,325 |

Market funding configuration uses 283 bytes and 2,087,880 lamports. The accumulator uses 150 bytes and 1,412,240 lamports. In a signed LiteSVM fork, the same JIT close passed simulation at boundary minus one second, refused at the deadline, and passed revalidation after funding. Seven negative samples produced a capped −20,833,333,333-tick increment at mark 125. Restarted decisions observed the on-chain sequence and advanced missed boundaries one at a time. Across ten markets, refresh used 6,392–7,385 CU with the same 445 bytes and nine accounts. The standard hourly schedule accepted reports at exactly 120 seconds and 800 slots and refused either overrun. With 2,910 covered seconds and a stale boundary mark it advanced zero at grace. With 3,480 covered seconds and a current mark it charged the 1% hourly cap, one atom per lot. In the E07 three-market fork, a stale ETH leg rejected withdrawal with 6018. Refreshing only ETH admitted the same amount.

FU07/L02 used real signed SPL deposits and fills in one growing LiteSVM bank. There were 1, 100 and 10,000 open trader positions, each with its own margin account. Positions shared a test wallet and an isolated market maker. At 10,000, the maker was flat and the positive and negative trader lots balanced. At each size the test reconciled signed exposure, market claims and funded allocations before and after the index change. At 10,000 it hashed 20,005 financial accounts. Refresh used 6,416 CU, sample 9,514 CU and finalization 8,035 CU at every size. Each finalization used 420 bytes, eight accounts, four writable including the payer, and loaded 1,028,747 bytes. Real scheduler contention and retry rates still require the P05/P12 runtime workloads.

The fine core has 26 native tests and the feature-enabled clearing library has ten. Fourteen independent Python tests, nine focused TypeScript tests and two bounded K07 Kani harnesses passed. The K07 proofs cover epoch catch-up and equal-and-opposite funding, with the separate holder-transition proof in PR 287. The [validation guide](../operations/validation.md) gives the reproduction commands.

### Durable funding originals

The successor funding worker reuses the predecessor's signed-wire queue, account-access reservation, finalized receipt checks and content-addressed source archive. Its expiry witness authenticates the exact v0.3 market and accumulator and combines the epoch and sequence. The SDK uses the confirmed RPC bank slot for subsequent RPC reads and the authenticated Clock for economic freshness.

On `.local/v03/reporter-20261202T043327Z`, one process persisted a signed sample, a second resumed and exited immediately after the validator accepted it, and a third reconciled the original finalized signature. PostgreSQL held one original and the chain emitted one premium event. Epoch 1 advanced from sample zero to one, all nine tracked financial accounts matched and the 14 persisted input accounts reproduced the route digest offline. The transaction used 9,514 CU. Thirty-seven focused TypeScript tests passed across signed witness binding, successor and predecessor funding, dispatch and historical queue behavior. The same run repeated signed E03, replay, hourly/grace and the ten-market fork. P05 starts with exact sparse-tick classification, membership proofs and a finalized risk projection. Group takeover, default payments and emergency ADL remain gated.

## P05 primary risk cells

Clearing groups the old and new contributions of all selected isolated positions by physical page and offset. Each touched cell receives one net update. A sole member that resizes or releases cash in place retains its generation. A complete exit and subsequent replacement advances it. The earlier two-pass removal and insertion could advance a sole incumbent's generation during an ordinary withdrawal. Signed position records, cell encoding and page addresses remain compatible with the fresh schema-2 deployment. The bounds reject stale membership and over-cap growth. Overflow cohorts and page reclamation remain deferred under document 02.

Independent rational member enumeration checked 4,096 updates in each denomination, with 1,881 coarse and 1,915 fine expected refusals. K08 proved member, generation, Q, W, funded cash and occupancy updates in two bounded harnesses. K09 verified that all members of a fully breached interval are eligible and all members of a safe interval are healthy. Four reachability checks passed, including healthy and eligible members in a boundary interval. The exact short lower endpoint remains a boundary.

Signed local run `.local/v03/p05-cohort-20261202T044110Z` passed 231 route and portfolio transactions, including 26 expected refusals. A sole isolated member withdrew 15 atoms and retained generation one. Only the W and cash fields were allowed to differ in its 3,881-byte page. PostgreSQL replayed 43 route/fill events and 39 portfolio events twice. The combined release and withdrawal used 52,588 CU, 626 bytes, 18 accounts and eight writable, with 1,158,963 loaded bytes. The corresponding P04 run used 54,209 CU. Three-candidate, two-maker JIT used 307,728 CU versus 306,251 CU previously, with the same 703 bytes, 42 accounts and 19 writable. These are sequential measurements.

The next gate is reconstruction of authoritative per-cell aggregates and memberships from finalized history, including shared-page and changed-destination cases. Actual scheduling and contention remain open.

### Finalized membership replay

Clearing emits a prepared-page identity and both sides of every isolated membership change. The indexer authenticates the emitting frame, follows the complete finalized block chain and binds the projection to the genesis, program, schema and starting block. A block transaction records the journal, advances the per-position sequence and updates current members and historical cell generations together. The aggregate view sums live positions by cell. Empty prepared pages and emptied generations remain discoverable.

Signed run `.local/v03/p05-projection-20261202T045155Z` replayed 636 complete blocks twice, including 12 page events and 37 membership changes. An independent finalized account scan matched all 256 cells after the first JIT fill and all 768 cells at the end. Three and five members were live respectively, with six emptied cells at the end. All three membership logs from a reverted transaction were excluded. The replay rejected a missing parent and conflicting block hash. JIT used 309,800 CU, 703 bytes, 42 accounts, 19 writable and 1,252,691 loaded bytes. Isolated release and withdrawal used 53,409 CU, 626 bytes, 18 accounts, eight writable and 1,163,395 loaded bytes. Each 3,881-byte page held 20,365,720 lamports on this local runtime. The next gate exercises shared physical cells and live cross-page repricing.

### JIT risk-page qualification

The signed fixture uses a tick width of 10.9375 quote atoms and a page span of 700 atoms. Maker C carried 600 funded atoms. Its quote moved from 104 during simulation to 97 before landing. An incomplete signed order failed with MissingPreparedPage despite maker B offering 109 within the signed limit. All tracked economic accounts matched their pre-order bytes. With full coverage, C entered short page 0 at offset 63 alongside A, which sold at 98. Their single physical cell held two members, Q of −2, W of −1,395 quote atoms and 1,200 funded atoms. A repeated logical maker was rejected. A wide reversal envelope exceeded the SDK budget. An explicit signed trade bought two lots for A, moved it from short one to long one, and left C in the original cell. Later funded trades closed both positions. The separate LiteSVM stale-generation check used actual finalized accounts and a deliberately mismatched generation on one nominee. Its signed instruction refused with 6023 and all 15 writable state accounts matched.

In `.local/v03/p05-jit-pages-20261202T050045Z` 47 of 51 main transactions succeeded, with four expected refusals and three separately signed price changes. JIT used 276,465 CU, 707 bytes, 44 accounts, 21 writable and 1,260,581 loaded bytes. The explicit reversal used 166,924 CU, 618 bytes, 28 accounts, 13 writable and 1,158,674 loaded bytes. These routes had different economic workloads. PostgreSQL replayed 289 finalized blocks twice and matched 384 then 512 canonical cells, including four emptied cells. K21 verified shared and distinct winning pages with 278 checks and both cover goals. The signed-allocation proof passed 1,025 checks. The next task is a synchronized active-market maintenance change under R06.

### Active maintenance and sparse discovery

Governance changes the active market's uniform maintenance rate with an expected revision. Market, market state and authoritative risk entry update together. The price, publication clock, funding index, IM and settlement policy retain their values. The operation touches no positions, ticks or custody accounts. The off-chain discovery API reads one finalized projection at the supplied block fence. It returns a complete cohort for a fully breached cell and exact member hints for a boundary. A settlement restriction requires individual review.

Signed run `.local/v03/p05-maintenance-20261202T051321Z` completed 64 of 72 main transactions with eight expected refusals. At a mark of 650 quote atoms, shorts from 98 and 97 held 600 atoms each. Maintenance at 5% left surpluses of 15.5 and 14.5 atoms. At 10% they became −17 and −18 atoms. No position was liquidated. At 5% and a mark of 664.285714, only the short from 97 was eligible. PostgreSQL reconstructed 503 finalized blocks twice and returned the expected zero, one complete cohort and one individual boundary candidate. It rejected discovery against a different block fence. Unauthorized, excessive, stale and rolled-back maintenance revisions preserved state. The successful update used 4,694 CU, 511 bytes, nine accounts and 1,056,727 loaded bytes.

With the BTC fixture's million lots per BTC and million quote atoms per USDC, the signed oracle sweep from $60,000 to $120,000 left all eight allocated pages and 44 directory nodes byte-identical. Page rent stayed at 162,925,760 lamports and directory rent at 36,210,240. The fixture prepared sparse page indices −1,024 and 4,096. Sixty-eight tracked financial, directory and page accounts retained their bytes. The fine K21 reversal-page harness also completed all 527 checks with zero failures. The next P05 workload is clustered isolated positions and measured scheduling on Agave.

## P05 clustered population and isolated fill cost

Run `RIVALT_V03_CLUSTER=1 RIVALT_V03_RISK_SHARDS=32` with the fine-profile signed fills runner. In `.local/v03/p05-cluster-20261202T052512Z`, Surfpool finalized the market, three funded lanes and a lookup table. A signed LiteSVM fork then minted and deposited 1,001 atoms per wallet. Each of 1,000 independently signed one-lot purchases paid one atom in fees. Their longs occupied the same signed tick across all 32 shards, with 22–44 users per shard. The funded maker held the opposing 1,000 lots. Independent account sums, signed claims at the test mark, fee allocations and the physical vault reconciled. The 1,001st user retained all deposited collateral after the capped cohort refused the fill with error 6024. Every prepared page and both parties' financial records in the refusal snapshot were byte-identical.

| Other open traders | Probe open CU | Probe close CU | Signed bytes | Total / writable accounts | Loaded bytes |
|---:|---:|---:|---:|---:|---:|
| 1 | 133,231 | 156,922 | 645 | 26 / 11 | 1,167,784 |
| 100 | 133,898 | 157,568 | 645 | 26 / 11 | 1,167,784 |
| 1,000 | 133,898 | 157,571 | 645 | 26 / 11 | 1,167,784 |

The probe used a separate funded maker and the same trader, instruction, collateral and page identities at each checkpoint. The R08/L01 measurements cover serial in-process execution. Fresh immutable layouts can select 32 shards for L04. Existing layouts retain their configured hash mask. Five SDK preparation tests and ten clearing host tests passed.

## P05 native scheduler and canonical page preparation

Agave 4.2.2 (`c9c6f328`, central greedy scheduler) ran 11 bursts of 32 independent signed transactions on a new local ledger in `.local/v03/p05-native-20261202T053123Z`. All 320 distinct page preparations finalized successfully. At each shard count, the one-leaf burst shared a writable leaf across all 496 pairs and used one worker. The striped bursts produced these observations. Goodput uses the time from first submission until the client observed all 32 confirmed outcomes, with a 100 ms status poll.

| Configured shards | Striped writable pairs that intersect | Assigned workers | Confirmed pages/s, one leaf | Confirmed pages/s, striped |
|---:|---:|---:|---:|---:|
| 1 | 496 | 1 | 63.0 | 62.9 |
| 4 | 112 | 4 | 62.9 | 78.0 |
| 8 | 48 | 4 | 78.6 | 62.9 |
| 16 | 16 | 4 | 78.9 | 78.6 |
| 32 | 0 | 4 | 63.2 | 78.2 |

One additional burst raced 32 signatures for the same canonical page. One created the account and set the leaf bit. The other 31 finalized with the system program's account-already-in-use error. Reconciliation found one page at incarnation one, zero occupied cells and one rent allocation of 27,902,640 lamports. Successful instructions took 3,793–7,243 CU, 347 signed bytes, six total keys, three writable and 1,056,030 simulated loaded bytes. All 352 signatures were assigned exactly once. The corresponding landing slots reported zero unschedulable conflicts and zero runtime retries. Shared writes serialized onto one worker even when these counters were zero. The short preparations establish lock placement and BK16 outcomes. Mixed trading throughput and unused candidate locks require financial workloads.

## P05 cross candidate discovery

The off-chain prototype evaluates the full bounded portfolio from a single finalized bank. It maintains reverse dependencies for active legs and flat claims. Equal virtual shares use signed integer arithmetic in maintenance numerator units, with the remaining units assigned to the final active market by ID. These allocations never enter funded cash or transfer instructions. A restricted market or changed policy routes the entire portfolio to individual review. P10 owns the persistent service and sorted certificate optimization.

With `RIVALT_V03_CROSS_CANDIDATES=1` on the fine-profile signed fills runner, `.local/v03/p05-cross-20261202T053908Z` produced 241 main signed transactions, 215 successful and 26 expected refusals. Two PostgreSQL projections reproduced 43 route/fill events and 39 portfolio events. With 60 funded atoms and positions long BTC from 99, short ETH from 101 and long SOL from 102, the exact maintenance surplus was 44.9 atoms at entry. BTC at 79 breached its virtual leg while the portfolio retained 25.9 atoms of surplus. Moving only ETH to 145 reduced whole-portfolio surplus to −20.3 atoms. The same portfolio stayed in the discovery set throughout. A later flat nine-atom ETH debt remained a dependency until actual collection. All seven observations used finalized margin, market-state and market-risk account bytes from one RPC response at a recorded blockhash.

The deterministic grid compared 3,906 combinations of BTC, ETH and funded cash against direct independent equity and maintenance equations. Rebuilding from the current accounts reproduced the exact surplus and complete dependency set. Stale revisions, closure, policy invalidation and unrelated portfolios have separate tests.

## P05 native financial fills and acceptance

The 32-shard local Agave 4.2.2 run in `.local/v03/p05-fill-locks-20261202T054638Z` bootstrapped fresh custody, risk, insurance and three funded maker lanes using two distinct maker program binaries. Eight wallets each minted and deposited 1,001 quote atoms. Each wallet signed one purchase in each of three bursts. All 24 landed, finalized and reconciled. Total signed exposure, per-side cost basis, realized claims, actual vault tokens, active cash and the 24 fee atoms matched the independent expected values after each burst.

| Eight simultaneous purchases | CU range | Signed bytes | Accounts / writable | Simulated loaded bytes | Workers | Confirmed fills/s |
|---|---:|---:|---:|---:|---:|---:|
| Explicit, one maker | 134,982–154,834 | 487 | 25 / 11 | 1,167,720 | 1 | 0.56 |
| Explicit, distributed across three makers | 148,563–173,931 | 487 | 25 / 11 | 1,167,720 | 1 | 19.70 |
| JIT, three candidates and one execution | 288,869–294,349 | 607 | 41 / 19 | 1,269,627 | 1 | 15.54 |

The first burst landed 30 slots after simulation, while the later bursts landed one slot after simulation. Each rate covers barrier release through observation of the last confirmation. Single bursts at different warm-up states do not establish a throughput ranking. The distributed explicit fills still shared the custody ledger and fee lane across all 28 pairs. The three-candidate route also locked both unused makers’ lanes, isolated positions, records and short pages. The confirmed slots recorded 8/8 scheduled and finished, zero runtime retries, and 14,763/13,738/15,516 unschedulable-thread indications. These scheduler indications are repeated attempts to assign work during a slot. No signature was reassigned. P12 owns sustained workload sweeps and alternative fee/cash packing.

P05's signed page and JIT gates, exact cell/risk checks, K08/K09/K21, R09/R10 prototype and L01/L04/L14 smoke have passed locally. Primary-cohort overflow remains a verified refusal. Collective liquidation, receipt resolution and payout authorization require their later phase gates.

## P06 default valuation and claimant authority

On 2026-12-02 the owner selected claimant-authorized ordinary profit payments. A claimant or its expressly authorized, unexpired payment delegate may request funding into the claimant’s own balance. A trade/cancel grant alone has no payment authority. The owner signs a withdrawal. In the independent ledger two funded shorts each owe 50 atoms to a different flat claimant. Collection from one short gives the market a pool of 50. An unrelated keeper cannot spend it on Alice’s claim. Bob’s authorized delegate pays Bob 50. Alice’s subsequent 50-atom minimum fails while the market stays Normal. An expired grant and self-appointment by the keeper also fail.

The Rust policy plan derives a strictly positive deficit from current isolated equity. At equality it refuses to open a case. A successful observation increments both market default epoch and policy revision without a money transfer. Exceptional monitoring deducts positive net unsettled value once on each restricted market, retains negative values in full, and reports normal maintenance alongside the conservative figure. The independent reference also checks the first default observation rolled back by a later failing instruction, an independent BTC-only fill and withdrawal, and protection of already funded cash with a flat unpaid ETH claim. A verified gate preserves q, T/S/X, custody and original claim principal.

Both local denominations passed (32 coarse and 33 fine Rust tests), and 18 independent Python tests passed, including 1,024 arbitrary three-market portfolio comparisons against the Rust adapter. The ordinary-transition regression used 7,680 actions per denomination and 35,768/35,742 comparisons, including 767/755 expected refusals. K20 passed both bounded fine-profile harnesses with 455 and 480 checks and two feasible covers per harness. These cover strict evidence, equality, a restricted positive claim turning normally healthy surplus negative, and full retention of negative debt. Ten clearing host tests passed. The first P06 milestone covered reference policy and verified math.

## P06 signed containment and ordinary settlement

The `local-settlement` program verified a real ETH short with 30 funded atoms, opened at 100. At 130 its equity was exactly zero and the default request failed. A permissionless caller collected 30 atoms at that price and preserved its net equity. At 160 the short owed another 30 atoms with zero cash. A successful default observation recorded that deficit, its canonical risk evidence and the new market policy revision. A later instruction error rolled the evidence and status back together. Ordinary collection of a verified negative-equity isolated account requires the committed market gate first.

A separate claimant bought ETH at 100 and closed at 150, leaving a flat 50-atom claim. A payment delegate requested three atoms and the owner requested the remaining spendable six. The half-atom reserve alone could fund zero full atoms and the market stayed Normal. Following loss collection, the pool had 30.5 atoms when default was recorded. The claimant retained 41 unpaid atoms and could withdraw one previously funded atom. Its flat ETH claim blocked a new BTC risk increase. An independent BTC-only trader closed and withdrew nine atoms.

The fresh Surfpool RPC/WS workload finalized 50 successes and ten expected refusals. PostgreSQL replayed twice, found four committed financial/status events and excluded the reverted observation. No protocol fees, insurance or market dust funded profit. Native tests passed at both scales (34 coarse and 35 fine) plus ten clearing tests. Receipt recovery, cross-default attribution, collective liquidation and ADL remain disabled. Safe reductions for restricted portfolios, comprehensive settlement and fee/insurance qualification remain open.

| Finalized signed operation | CU | Bytes | Accounts / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| Delegated three-atom payment | 19,898 | 443 | 13 / 5 | 1,162,783 |
| Permissionless 30-atom collection | 52,929 | 369 | 14 / 7 | 1,175,121 |
| Verified ETH default | 22,356 | 408 | 14 / 3 | 1,174,914 |
| Unrelated BTC release and withdrawal | 30,025 | 658 | 17 / 7 | 1,280,314 |

The evidence is in the ignored run `.local/v03/p06-gate-20261202T062256Z/settlement`. This signed workload is sequential. The scheduler results above belong to P05.

## P06 market insurance fee sweep

A permissionless sweep transfers only the originating market's accrued insurance share from the domain custody vault into its canonical insurance vault. It preserves the sub-atom fee carry, protocol fees, market settlement pool, dust, margin cash and default evidence. The program re-reads both physical token balances after CPI and checks the gross and allocated balance changes. Directly donated surplus stays unallocated. Insurance draws still require a verified liquidation or default transition.

On the signed run `.local/v03/p06-fees-20261202T063733Z`, the finalized route events independently reconstructed 16 BTC and eight ETH fee atoms. Sweeps transferred four atoms to BTC insurance and two to ETH insurance. BTC's seven surplus atoms remained separate from funded insurance. A wrong market vault, each empty repeat, and a late failure after an actual SPL transfer all preserved balances and claims. The 66 signed settlement transactions included 14 expected refusals. PostgreSQL replayed six committed events twice and excluded a reverted gate and a reverted sweep. The independent ledger passed 19 tests, including two successive sweeps across eight one-atom fees and a corrupted market allocation. The original coarse/fine differential workloads passed 35,768/35,742 comparisons.

Each sweep consumed 14,831 CU, 14 accounts and six writable accounts. BTC used 554 transaction bytes and 1,291,206 simulated loaded bytes. ETH used 520 and 1,282,958 respectively. These are individual signed measurements.

## P06 atomic owner withdrawal

The SDK builds a claimant payment and an exact owner-authorized SPL withdrawal from the same margin and ledger. The signed cross-account case had 101 funded atoms and 47 atoms of eligible ETH credit before payment. The pool held 6.5 atoms. A request for 47 with minimum one paid six. A withdrawal of 108 failed and restored the payment, pool, dust, original margin and wallet. With a six-atom signed withdrawal, the wallet gained six, the vault lost six, the margin retained 101 funded atoms and 41 unpaid atoms, and 0.5 remained available in the pool.

The fresh run `.local/v03/p06-atomic-20261202T064508Z` finalized 67 transactions including 15 expected refusals. PostgreSQL replayed twice and excluded a reverted payment, default observation and fee sweep. The successful bundle used 42,086 CU, 633 bytes, 18 accounts, seven writable and 1,285,308 simulated loaded bytes. The isolated release handler has separate signed coverage. Combined payment and release from an isolated trader with a positive claim remains to qualify.

The owner selected a separately funded neutral maker for the signed A/B/C test. Each opposing pair signs two trader orders at the same price in one transaction. The maker must finish the pair flat and both taker fees must be recorded. The independent direct three-account example remains the arithmetic comparator. The v0.3 maker lane and trader order authority stay as specified.

## P06 signed A/B/C lifecycle

Three independent owners funded isolated positions in the successor and signed both sides of each pair through a separately funded $2,000 maker. Each order used the ordinary 2 bps fee and the explicit signed route. The maker held the opposing 100,000 lots between instructions and finished each transaction with zero base, zero claims and its original cash. The two orders paid $2.00 each at 100,000, $2.10 each at 105,000 and $1.98 each at 99,000. Lifetime fees totaled $12.16. The reference also retains the direct three-account example with zero fee and with $6.08 in fees.

B’s $500 loss funded A’s closed $500 claim. A withdrew $1,500 in one successful payment, release and SPL withdrawal transaction. C’s $600 loss then entered the pool. B’s open $600 trading gain remained ineligible until the final B/C close. B finished with $1,100, C with $450 and the market pool at zero. Separate deposits covered both parties’ fees. At each committed financial snapshot the harness independently checked signed lots, participant and vault cash, fee and pool allocations, T/S/X, exact member W, generation, occupancy and per-cell cash sums. Eleven signed states matched the independent Python ledger. A deliberately failing second order preserved the initial state, including maker depth for the subsequent valid pair.

The full fresh run `.local/v03/p06-golden-20261202T070054Z` finalized 57 T06 transactions, including two expected refusals. PostgreSQL replayed 22 financial events twice and excluded one route and its two position events from the rejected pair. Twenty reference tests and workspace TypeScript checking passed. The preserved zero-fee comparator runs in the independent ledger. The deployed ordinary profile charges its approved fees.

| Signed operation | CU | Packet bytes | Accounts / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| A/B pair | 282,274 | 878 | 31 / 15 | 1,290,896 |
| C/A pair | 293,512 | 912 | 31 / 15 | 1,299,144 |
| B/C pair | 309,620 | 912 | 31 / 15 | 1,299,144 |
| A's payment, isolated release and withdrawal | 54,225 | 661 | 19 / 8 | 1,285,517 |

The lifecycle is in [PR 303](https://github.com/arnabnandikgp/rivalt/pull/303) at `a1e6d2fe`.

## P06 payout limits

A fresh market started with $10 million of funded custody allocations. The physical vault also held seven previously observed surplus atoms. With a zero pool, a one-atom payment failed, a zero minimum made no payment, and market status stayed normal. After $350 of B's loss was collected, A received $350 against a $500 closed claim. The $150 remainder stayed on A's position until the next collection. The unrelated depositor retained its entire allocation.

C later closed 40% of a profitable position and could collect the resulting $200. C withdrew $591.10 after payment, leaving exactly $660 of required IM on 0.06 BTC. The $300 open gain remained ineligible. Requesting one additional atom reverted the preceding payment. The independent ledger reconciled all three laws and the finalized harness matched 12 checkpoints. The local run `.local/v03/p06-limits-20261202T070816Z` finalized 69 transactions including seven expected refusals. PostgreSQL replayed 24 committed events twice and excluded the reverted claim change. All 21 reference tests and workspace TypeScript checking passed.

| Signed operation | CU | Packet bytes | Accounts / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| Pay $350 against $500 | 24,810 | 445 | 14 / 6 | 1,184,392 |
| Pay remaining $150 | 24,812 | 445 | 14 / 6 | 1,184,392 |
| 40% close through the neutral maker | 307,485 | 912 | 31 / 15 | 1,299,144 |
| Pay $200, release and withdraw to exact IM | 110,437 | 698 | 20 / 9 | 1,297,710 |

## P06 funding and cross-market payment eligibility

The signed local run `.local/v03/p06-portfolio-claims-20261202T072859Z` passed both PAY04 workloads. PostgreSQL replayed the finalized histories twice. The changes extend the tests and the independent ledger. They use the existing local settlement binary.

- A trader and maker held opposing positions of 2,000 lots through a 60-second test epoch. Thirteen accepted observations covered the full epoch. Independently integrating them reproduced the common index increment of 7,916,666,666 fine ticks per lot. The short earned 15.833333332 funding atoms. A checkpoint at a favorable mark left 2,000 atoms of open trading gain unrealized. At the next mark a four-atom trading loss reduced eligible funding. Clearing paid 11 atoms and retained 0.833333332 on the leg. A payment request one atom above the eligible amount reverted. The funding workload finalized 85 signed transactions including 16 expected refusals. Its 17 projected events matched the finalized history, and the Python ledger reproduced both claim states.
- A cross trader had a 50-atom flat ETH credit and a five-atom BTC loss. The ETH pool had 9.5 atoms available. Clearing refused the payment with an outstanding open loss, a missing flat BTC slot, and an unpaid flat debt. An explicit BTC collection followed by a six-atom ETH payment committed in one transaction. Shared cash went from 96 to 97, BTC resources rose by five, and ETH resources fell by six. Asking for 50 reverted the preceding BTC collection. PostgreSQL projected both committed events from the same signature and excluded the reverted collection. The cross workload finalized 42 transactions including four expected refusals.
- All 23 independent reference tests passed, as did workspace TypeScript checking. The earlier isolated-default and insurance-sweep projection also passed when replayed against its retained database.

| Signed operation | CU | Packet bytes | Accounts / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| Funding checkpoint with positive open trading PnL | 55,746 | 723 | 15 / 7 | 1,180,089 |
| Fund net credit on an open maker position | 56,142 | 723 | 15 / 7 | 1,180,089 |
| BTC collection and ETH payment | 59,920 | 536 | 16 / 6 | 1,193,000 |

## P06 insurance draws, refunds and debt cancellation

The local `local-flat-insurance` build can fully cover a verified, cash-exhausted, already flat isolated debt. Governance configures the market’s gross draw allowance. Each transfer uses actual SPL custody. The fund owns any unused fraction. The new 204-byte per-market, per-custody-shard journal required 1,686,560 lamports of rent exemption on the measured runtime. Existing account layouts, signing domains and SDK instruction ordinals retain their prior encoding. This bounded case brings fully insured flat debt cancellation forward from P09. Open-position takeovers, collective receipts, creditor impairment and reopening a defaulted market still require later gates.

Three separately funded ETH shorts actually opened, closed, paid taker fees and exhausted their position cash. Each owed 0.4 atom. The first two drew one whole token each. After the second draw, one whole atom returned to the originating SPL vault, 0.8 atom was available for eligible ETH settlements and 0.2 remained reserved for the fund. The two-atom gross cap refused the third debt even after the refund. The market remained Pending. Wrong-market insurance, stale generation, positive remaining cash, a repeated claim and a late rollback all left prior financial state intact.

| Signed operation | CU | Packet bytes | Accounts / writable | Simulated loaded bytes |
|---|---:|---:|---:|---:|
| Draw one atom and cover the first 0.4 debt | 28,848 | 653 | 22 / 10 | 1,368,187 |
| Draw one atom, cover the next 0.4 and refund one atom | 36,535 | 687 | 22 / 10 | 1,376,435 |

The insurance workload finalized 64 signed transactions, including six expected refusals, in `.local/v03/p06-insure-flat-20261202T082456Z`. PostgreSQL independently checked actual SPL transfer instructions, physical balances and the canceled claims. Replaying twice produced two committed insurance rows and excluded the reverted event. The deployed clearing ELF SHA-256 was `686159a36dece3fa71f7da1046453868aafebd4541086519e70571903b4799a5`. The signed fixture exercised one funding epoch. The phase acceptance run below subsequently crossed the hourly boundary.

The Rust suites passed 37 coarse and 38 fine cases, the clearing host suite passed 10 and the independent ledger passed 27 tests, including 512 insurance and impairment differential comparisons. Three new K17 harnesses verified epoch rollover and the gross cap (149 checks), impairment bounded by unpaid credit and independently verified debt (269), and source-specific reserve and refund accounting (463). All nine feasibility covers were reached. The alternative creditor impairment remains a model scenario.

## P06 voluntary reductions under a verified default

The owner approved a voluntary close at a worse price when both parties strictly reduce their existing affected exposure and the resulting portfolio passes fully funded admission. Below IM, exact maintenance surplus under both face-value and default-aware valuation must be non-worsening, including funded fees and the existing safeguards against deepening negative equity or admission shortfalls. A cross account with an occupied flat claim remains dependent on its current market policy. The `local-restricted-reductions` build applies the rule to each actual participant of either execution route.

In `.local/v03/p06-reductions-20261202T084141Z` the restricted and insurance workload finalized 110 signed transactions, including nine expected refusals. A long with 100 cash closed at 94 against a mark of 100, paid one atom and retained 99 cash with a six-atom debt. The explicit fill took 149,691 CU. A second trader with one funded atom and two lots from 1 faced a mark of 10. A sale at 12 improved face-value health but worsened conservative maintenance by 0.5 atom, so clearing refused it. At a mark and price of 30 the trader sold one lot through JIT at 161,909 CU. Both maintenance surpluses improved by 0.5 atom and the remaining lot stayed below IM. Both successful orders used 615 packet bytes, 25 accounts including 10 writable, and 1,381,167 simulated loaded bytes. Risk-increasing and reversing orders also reverted.

Finalized PostgreSQL replay matched all four participant postings from the two successful reductions across two ingestion passes. It excluded all three refused orders. The independent ledger passed 29 tests, including all six serial orders of two 50-atom claims competing for 80 atoms and default detection. The bounded restricted voluntary-reduction K20 proof passed 913 checks and reached all three covers. The signed binary SHA-256 is `13a20f08ff2179070734ee364bd31d20cad9ac6b1223da6aa181a5b20ad5227a`. The following native races and signed funding rollover complete the local P06 acceptance evidence.

## P06 acceptance and P07 handoff

Two fresh instrumented Agave 4.2.2 banks ran the same two funded claimants, two 50-atom unpaid claims, an 80-atom pool and a separately verified one-atom deficit. Each contender used a different fee payer and simulated successfully before broadcast. In the three-way race, the finalized block ordered A, detection, B. A received 50, detection committed and B refused with error 6020. The pool retained 30. In the two-way race B received 50 and A received 30. Subsequent detection preserved both funded allocations and a later payment refused. Each burst landed in one slot on one worker, with zero scheduler retries or reassignments. The three-way burst had one write/write pair and two read/write pairs. The two-way burst had one write/write pair. These L12 smoke runs measured 4.92 confirmed successful actions/s in each short window. Sustained throughput, comparisons across exclusive pool shards and high receipt volumes belong to P08/P12. Raw data are in `.local/v03/p06-agave-gate-20261202T090030Z` and `.local/v03/p06-agave-payments-20261202T090400Z`.

The combined Surfpool run finalized 116 signed insurance and restricted-execution transactions, including 11 expected refusals. After two draws exhausted the two-atom cap, the harness advanced only the local clock beyond the hourly funding boundary and grace period. Without finalization the draw refused. A transaction that finalized twice rolled back. A separately committed, zero-coverage finalization advanced the funding epoch with zero index change, and the third debtor received coverage while the default remained Pending. Three draws and one physical refund left 1.2 atoms of additional market resources and a backed 0.8-atom insurance refund. The third draw used 28,853 CU, 687 bytes, 22 accounts (10 writable) and 1,382,715 simulated loaded bytes. PostgreSQL checked the finalized funding event and ingested three valid insurance events and four valid participant postings twice. Raw transactions and ledger snapshots are in `.local/v03/p06-renewal-20261202T091430Z`.

| P06 acceptance | Evidence |
|---|---|
| F06/F10, BK09/BK13/BK14, T05/T06/T15/T16/T24, PAY01–06, E04 | The earlier signed A/B/C, fee/insurance, scarce-pool, partial-close, funded payment, portfolio debt and atomic withdrawal workloads are recorded above. |
| CONS01–06, K04/K05/K17/K18/K20 | Independent signed-claim and custody ledgers, bounded proofs, signed draw/refund/write-off and actual token reconciliation. The final creditor impairment remains model-only until P09. |
| DEF01–03, L12 smoke | Empty pool stays Normal, unrelated BTC remains live, flat ETH claims require current policy, failed restrictions roll back, and actual competing payment/default signatures serialize legally. |

P07 starts with the individual receiver and the trader’s funded residual. With cash 10 and a long from 100 taken over at 90.6, allocate 9.4 atoms to the settlement pool and reserve 0.6 for that trader. The entitlement stays protected and can accumulate into whole atoms for the same trader. Individual takeover, collective liquidation, emergency ADL and cross-default extensions remain gated pending their respective proofs and signed tests.

## P07 individual takeover arithmetic

The reference ledger transfers actual signed lots from the distressed trader to a separately funded receiver at the same mark and funding index. The Rust core values both inventories independently, nets any receiver exposure, checks the exact normal maintenance threshold and requires receiver IM plus its committed stress reserve. Unsettled debt is explicit in the host allocation preview. Actual transfer and insurance instructions require signed verification before enabling individual liquidation.

The 10-atom trader’s long from 100 taken over at 90.6 leaves 0.6 atom funded for that trader. With two traders sharing the same market, the independent ledger keeps their residuals separate. Two 0.6-atom allocations for Alice credit her one whole atom with 0.2 still backed, while Bob retains his own 0.6. Normal funding checks for actual pool liquidity. During an existing verified default, a different trader with one funded atom, one atom of net unpaid gain and five atoms of maintenance transfers the lot while keeping one funded atom. The unpaid gain remains on the flat leg in the same default cohort, and the market keeps its pool atom. The independent losing account remains flat with a verified one-atom deficit.

A receiver remained available during its notice interval. At expiry a flat, unencumbered receiver could release its commitment, while a receiver assigned a lot during notice remained locked. The model also exercised a 0.1 BTC gap from 95,000 to 88,000, a funded 200-atom insurance draw, rollback with 199 available, and competing 30- and 25-lot transfers into a 45-lot receiver. Only an additional independently committed receiver could take the second position.

The host suites passed 42 coarse and 43 fine Rust tests, plus 38 independent Python tests. The latter include 1,024 seeded Rust-versus-rational comparisons across the two precisions, covering valuation, inventory netting, funded residuals, default cohorts, cash movement and expected refusals. The three fine-profile Kani harnesses passed K06 (397 checks and six feasibility covers) for individual takeover eligibility and capacity, K10 (87 checks and three covers) for fractional funded allocation, and K20 (504 checks and two covers) for protection of a frozen positive claim.


## P07 funded backstop capital

The local backstop-capital build uses a fresh isolated backstop root. Governance and the owner sign its lot limit, stress reserve and cooldown. The owner commits real funded cash to the isolated position. Registration reserves an exclusive share of the ordinary maker and backstop market budget. Retirement checks the position, risk record, remaining cash and base obligations before returning the capital to the owner’s root.

Signed Surfpool RPC/WS with PostgreSQL passed 21 transactions, including 11 expected refusals. Three ordinary makers already had six lots assigned. A new backstop received 45 lots and 60 atoms from its owner’s 100-atom deposit. Registration failed when funding or shared capacity was insufficient. Early release failed. A duplicate release in the same transaction rolled back both the cash move and the capacity change. Two owner withdrawals totaling 100 matched finalized SPL transfers and both token-account balances. Replaying the signatures twice produced five custody movements and three backstop changes. Three event logs in failed transactions produced zero committed rows.

| Successful signed action | CU | v0 bytes | Accounts | Writable | Loaded bytes |
|---|---:|---:|---:|---:|---:|
| Register and commit | 13,592 | 774 | 14 | 7 | 1,316,753 |
| Request exit | 3,432 | 410 | 6 | 2 | 1,316,256 |
| Release capital | 7,005 | 509 | 9 | 5 | 1,316,793 |

The capacity PDA occupied 127 bytes with 1,295,400 lamports of local rent exemption. Raw evidence is in `.local/v03/p07-capital-20261202T095032Z/backstop`. These are serial instruction measurements.


## P07 signed individual takeover

The fine local profile `local-individual-takeover` transfers an eligible ordinary isolated trader’s actual signed lots to a dedicated funded backstop at the authenticated price and funding checkpoint. It checks both records, the target generation, normal exact maintenance, the current default policy, receiver IM, its stress reserve, lot capacity and notice. The canonical closure identifies the old generation. A separate trader entitlement PDA holds the owner’s funded fraction across isolated trader accounts in the same domain and shard.

Signed E05 used a long of 100,000 lots opened at 100,000 atoms per lot. After the fee the trader had 1,002,100,000 funded atoms. A mark of 89,979.000006 produced a loss of 1,002,099,999.4 and equity of 0.6. Clearing collected the loss into the market settlement allocation, kept the 0.6 exclusively for the trader, and transferred all lots to a backstop with 2,000,000,000 committed atoms. The opposing trader and ordinary maker accounts were byte-identical before and after. An occupied receiver could not release its committed cash after cooldown.

Of 56 signed transactions, 50 succeeded and six produced expected refusals. These covered a healthy trader, an uncovered deficit, stale policy, missing pages and two refused releases. A late release after a valid takeover rolled the entire transaction back. Two PostgreSQL replay passes produced one removal, one addition and one closure. The finalized transaction and signature WS agreed on the rollback. Surfpool’s log subscription returned a null error for that failed signature, so replay uses finalized transaction status.

| Signed action | CU | v0 bytes | Accounts | Writable | Loaded bytes |
|---|---:|---:|---:|---:|---:|
| Individual takeover during notice | 57,856 | 388 | 23 | 13 | 1,424,918 |
| Takeover and failing late release | 61,133 | 502 | 25 | 15 | 1,425,122 |

The closure occupied 183 bytes (1,579,880 rent-exempt lamports), and the reusable trader entitlement occupied 100 bytes (1,158,240 lamports). The signed ELF SHA-256 was `0c56261f5feb5a85b007ba7f73d8dee98da5aff71b3d2f52fc17254e65cfbae5`. Raw evidence is under `.local/v03/p07-individual-20261202T100418Z/individual`. The local profile refuses an uncovered deficit. P07 acceptance still requires signed insurance coverage, default-cohort retention, capacity exhaustion and the remaining adverse gates.

## P07 active lane fractions and individual insurance arithmetic

Signed ordinary trader E05 is available at `d8d25597` in [PR 308](https://github.com/arnabnandikgp/rivalt/pull/308). The owner approved separate ownership and valuation for residuals of committed makers and backstops. In the independent ledger, a 0.6-atom lane fraction and a 0.6-atom trader entitlement remained separate through notice. Verified retirement released one whole atom and retained a 0.2-atom entitlement for the owner. A lane with 5 whole atoms plus a 0.6 funded fraction at 5 atoms of maintenance stayed healthy. In separate scenarios a 0.4 trading loss and a 0.4 funding obligation consumed the lane’s own fraction, each leaving 0.2. The ledger audited custody, exposure and signed claims after each committed action.

Rust provides exact funded health and separate subatom-denominated member and cohort types. The existing schema-2 page still stores its historical whole-atom cash amount. Enabling a liquidated maker or backstop on chain requires enforcing the exact funded representation in every affected fill, payout, collection, risk, retirement and replay path. The current local trader transfer requires a trader as its target. The insurance planner independently calculates draw, actual write-off and refund postings for a same-transaction transfer at the verified mark in either Normal or DefaultPending. Its local on-chain transfer gate still requires actual SPL evidence.

The coarse and fine Rust suites passed 44 and 45 tests. The Python suite passed 40 tests including 2,048 seeded takeover comparisons across both precisions. Kani proved the lane’s exact equity, risk membership and fractional loss collection with 464 checks and three feasibility covers. Five existing insurance and settlement harnesses matched by `k17_` passed after sharing the physical draw and refund arithmetic. The unit tests include a 0.4-atom deficit at default epoch zero, exhausted insurance, a gross epoch limit and a refund owed exclusively to the source fund.

## P07 signed insurance and default-cohort retention

The final signed build used `local-insured-takeover` and SHA-256 `2767c2c5305342a874b019e26a43e89cf8ba269564b25b965e8e96db5fa4d011`. Surfpool RPC and signature subscriptions plus PostgreSQL replay covered 56 solvent, 57 insured and 60 pending-scenario transactions, including six, three and two expected refusals respectively. The P06 flat-insurance regression passed 64 transactions, including six expected refusals, on the same binary. Raw receipts and replays are in `.local/v03/p07-covered-20261202T102129Z`.

A01/A04 opened 0.1 BTC at $100,000 with $1,000 in funded collateral after fees. At $95,000 the account was healthy. At $88,000 it owed $200 more than its funded cash. Insurance one atom short refused the transfer. With full coverage the two token vaults showed a 200,000,000-atom SPL transfer and the market pool received 1,200,000,000 atoms. A subsequent failing instruction in a separate test reverted the insurance draw, both tick updates and the closure. Four committed events survived two PostgreSQL replay passes. The market stayed Normal.

With another debtor already in default epoch 1, a rebound refused forced closure while the trader was healthy at face value. A later breach transferred all 100,000 lots and left a 4,000,000-atom claim on the trader’s flat leg in the same epoch. The owner withdrew exactly 42,080,000 funded atoms through SPL. A claim payment was refused. Both operations preserved the 1,010,000,000-atom pool. Five typed events reconciled in PostgreSQL.

| Signed takeover on this build | CU | v0 bytes | Accounts | Writable | Loaded bytes |
|---|---:|---:|---:|---:|---:|
| Solvent trader | 58,888 | 388 | 23 | 13 | 1,453,158 |
| Fully insured deficit | 74,296 | 436 | 30 | 17 | 1,562,726 |
| Existing default with retained gain | 60,448 | 422 | 23 | 13 | 1,461,406 |

These serial measurements cover ordinary isolated traders as liquidation targets. Signed remaining-capacity contention between two takeovers and exact funded fractions for a distressed committed lane are still open.

## P07 backstop capacity under two liquidations

A02/T19 passed on the insured ELF from `92f6b320`. Two independent trader wallets opened 30 BTC and 25 BTC at $100,000 against a third trader through a neutral maker. Each held $10,500 per BTC after its taker fee. Both breached exact maintenance at $92,000 but retained positive funded equity. The first receiver committed 45 BTC of capacity and $650,000. The other owner committed 25 BTC and $300,000 to a separate receiver. The neutral maker held the remaining 30 BTC of the 100 BTC market budget.

The first receiver took 30 BTC. Asking it to take 25 BTC with 15 BTC remaining failed with `Capacity`. All tracked balances, records, pages and entitlement accounts remained byte-identical. The second receiver then took exactly 25 BTC. Across both transfers the pool gained $440,000 from the two traders. The third trader retained the opposing 55 BTC and the neutral maker stayed flat. Independent signed claims, exposures, cash and pool deltas reconciled after each transfer. Two PostgreSQL passes reproduced six committed events. This serial scenario checks shared capacity. It does not measure scheduler contention.

| Signed action | CU | v0 bytes | Accounts | Writable | Loaded bytes |
|---|---:|---:|---:|---:|---:|
| First 30 BTC | 59,768 | 388 | 23 | 13 | 1,453,158 |
| Refused 25 BTC | 28,394 | 456 | 23 | 13 | 1,469,654 |
| Alternate 25 BTC | 59,733 | 490 | 23 | 13 | 1,477,902 |

The signed workload finalized 62 transactions, including the expected capacity refusal. Raw evidence is under `.local/v03/p07-capacity-20261202T103309Z/individual-capacity`. The next P07 gate applies the approved fractional funding policy to distressed maker and backstop lanes on a fresh account and signing schema.

## P07 signed committed lanes and exact funded cash

The fresh local `local-exact-lane-cash` profile uses clearing and order-signing version 3 and cash-ledger version 5. An isolated position grows from 145 to 153 bytes. The 60-byte tick cell stores funded cash in accounting units, with 10¹² units per quote atom. Existing schema 1 and 2 deployments retain their layouts. The SDK selects the matching isolated account decoder, shard mapping, JIT risk bounds and keeper deployment identity.

A signed backstop retained 5 whole atoms and 0.6 atom after takeover. On a later lot it remained healthy against 5 atoms of maintenance. Collecting its own 0.4-atom trading loss reduced funded cash to 5.2 and preserved its risk key. After another takeover, notice expiry and verified retirement, the owner combined two separate 0.6 entitlements, withdrew one SPL atom and retained 0.2 in custody. Wrong capacity, premature retirement and a missing carry account all rolled back.

A signed ordinary maker retained 5.6 atoms from a 20-atom commitment and retired immediately once flat. Another maker lane of the same owner opened at 50 with a mark of 49.6. Its exact 5.2 admissible equity passed the 5-atom rounded requirement. At 44 it used all 5.6 funded atoms against a 6-atom loss. Insurance transferred one SPL atom for the 0.4 deficit. The other 0.6 remained accounted to the originating insurance fund. The owner’s earlier 0.6 from retirement was untouched.

| Signed instruction | CU | Transaction bytes | Accounts | Writable | Loaded bytes |
|---|---:|---:|---:|---:|---:|
| Backstop takeover with positive residual | 59,399 | 422 | 23 | 12 | 1,522,313 |
| Collect a lane's fractional loss | 49,247 | 338 | 14 | 7 | 1,507,329 |
| Backstop retirement crossing one atom | 10,008 | 428 | 12 | 7 | 1,503,099 |
| Ordinary maker takeover, market 10 | 62,372 | 388 | 23 | 12 | 1,514,129 |
| Ordinary maker retirement | 8,748 | 455 | 10 | 6 | 1,502,968 |
| Insured ordinary maker takeover | 80,414 | 538 | 30 | 16 | 1,648,441 |

Surfpool finalized 99 transactions in the backstop scenario and 123 in the maker scenarios, including four and three expected refusals. Each replay inserted nine committed events twice into PostgreSQL and checked idempotence. Raw evidence is in `.local/v03/p07-exact-20261202T104335Z/committed-backstop` and `.local/v03/p07-maker-20261202T174904Z/committed-maker`. Both used SHA-256 `32e3a7c946a9dacd4898822e76557f4fd1bc0357d497f393125da180d69a0a6e`. These timings are serial instruction measurements. The independent ledger and Kani also require exhaustion of the lane's own fraction before any flat write-off or insurance draw. The Kani harness `individual_flat_lane_exhausts_only_own_funds_before_insurance` passed 417 checks with nine unreachable and three of three covers.

In the E05 ordering test, a wallet signed and successfully simulated a 50,000-lot reduction. Before that wire was broadcast, a real takeover transferred the entire 100,000-lot position and advanced the order nonce and position generation. The original 581-byte wire then finalized with error 6025 and consumed 14,943 CU. The 386-byte takeover consumed 57,129 CU, and its three committed events replayed in PostgreSQL. The dedicated run finalized 56 transactions including seven expected refusals. See `.local/v03/p07-interleaved-20261202T175451Z/individual`. P11 owns live resting orders and their cancellation. P07 refuses any outstanding reservation and invalidates signed immediate orders upon transfer.

P07 passed its local individual-takeover gate. The applicable BK08/BK17, K06/K10, T07/T19, A01/A02/A04 and E05 evidence is recorded above. On the fresh schema, a signed funding regression finalized 85 transactions, including 16 expected refusals. The common index advanced by 8,055,555,555 fine units per lot. Finalized RPC/WS and PostgreSQL replay reproduced the independent funding result, including the fractional withdrawal and claimant-authorized payment. The core passed 46 coarse and 47 exact-profile tests, the host clearing program passed 10 tests and the independent reference suite passed 41. The SDK, keeper and risk-discovery regression ran 14 tests. Collective closure, emergency ADL, cross-default, and resting orders retain their separate phase gates. Next is P08 receipt reserve arithmetic and independent reconstruction of frozen signed equity.

## P08 collective receipts and custody

P08 builds on P07 at `9d58bd4e`. At the same frozen mark, the mixed cohort has one member with +100 atoms of equity and another with −100. With 200 atoms of member cash and a gross insurance draw of 125, the receipt earmarks 125 for positive members and 125 for a possible refund. Materializing in either order pays 100 to the positive member, writes off the named 100 debt and returns 25 to the originating insurance. The market finishes with 200 available atoms. The Python ledger audits exposure, funded custody and signed claims after each transition, including a second generation in the same tick and a market restriction after closure. The randomized comparison uses 2,048 seeded samples across both precisions. The K11, K12 and K19 harnesses verified the whole-atom split, one-time historical membership and source refund, with every cover reached.

The fresh local schema 4 distinguishes per-member whole active allocations from backed lane fractions already held in settlement. Two positions holding 5.6 atoms each and a pair holding 6.2 and 5.0 have identical exact funded cash. Their whole active allocations are 10 and 11 atoms respectively. Each tick therefore maintains a separate sum of whole member atoms under the same atomic movement as its exact funded aggregate. The page grows by 512 bytes to 4,393 bytes. Clearing accounts, event envelopes and order domains use version 4 and the custody ledger uses version 6. Prior profiles remain independently buildable.

The schema-4 page workload in `.local/v03/p08-pages-20261202T181352Z` finalized 232 fill-suite transactions and 99 committed-backstop-suite transactions. PostgreSQL risk replay checked two raw RPC page captures across 623 finalized blocks. A same-cell withdrawal removed 15 whole atoms and the corresponding exact funded units while preserving all 4,353 bytes outside the three affected fields. The committed-backstop replay reproduced nine events and four expected refusals. The page-only clearing ELF SHA-256 was `67b04e7523d2f6de60b6b1289c89232df1408e6335fa1e6638d27ad1095d1eda`. The core passed 52 tests and the independent suite passed 46.

On 2026-12-02 the exact aggregate bankruptcy notional was approved for emergency full-pair ADL. Both sides use that same amount, and the event records its exact value and closed quantity. The three-lot example from 100 with one funded atom closes for 299 at a mark of 99. The independent ledger exercised the long at 299 atoms and its short-side mirror at 301. Each used exactly one atom of debtor cash, produced one atom of unpaid counterparty credit, and reconciled all three laws with zero insurance. Ordinary orders refused both off-tick per-lot quotes and the independent suite passed 47 tests. Emergency ADL remains gated.

The explicit local `local-collective-receipts` test build added three receipt instructions. In `.local/v03/p08-collective-20261202T182256Z`, two untouched member positions with 75 whole atoms and four long lots transferred to an independently funded backstop. Clearing earmarked 11 claim atoms and 12 refundable insurance atoms. A later rebound preserved the frozen +1 and −2 outcomes. Finalized SPL metadata showed a gross draw of 12 and a return of 10 to the same insurance vault. The settlement pool ended with 76 available atoms. The signed harness exercised six refusals, including a late failure after the transfer and draw. Replay of 781 finalized blocks twice in PostgreSQL reproduced the spent reservations, two-atom write-off and exactly-once finalization. The binary SHA-256 was `609e828a5c3d95a0cbfdd1b4ae0db1937989f8ca737ceb1b6a8589f20e30dae2`.

| Signed operation | CU | Bytes | Accounts | Writable | Loaded bytes |
|---|---:|---:|---:|---:|---:|
| Two-member commit | 53,997 | 438 | 26 | 13 | 1,748,858 |
| Negative member | 21,754 | 398 | 12 | 7 | 1,650,892 |
| Positive member | 21,760 | 367 | 12 | 7 | 1,650,892 |
| Finalize and refund | 22,268 | 343 | 17 | 8 | 1,742,086 |

The initial adapter declares canonical insurance accounts on every aggregate transfer. This adds locks to positive-only commits and remains a workload cost to measure. The standard build keeps the instructions disabled.

A second signed bank verified a separate 60-atom short-side bankruptcy after the receipt committed. Previously earmarked member payments and the actual source refund still settled at the frozen mark. Additional K10 and K11 harnesses passed 188 and 523 checks respectively with zero failures and all nine covers reached. K10 compared both signs on both sides of the frozen mark. K11 varied the receiver's existing inventory, funded capital and capacity, available cohort cash and insurance independently. The 1- and 10-member runs completed. In the first 100-member attempt, the resting maker publication expired during setup. The workload now republishes the same quote during population setup under the existing freshness limits.

### Fixed-quantity P08 population sweep

The signed workload at `.local/v03/p08-collective-20261202T183049Z/cohort-population` kept aggregate Q at 100 lots and committed each population with the same 26 accounts and 13 writable accounts. No member financial account or membership record appeared in the commit instruction. The receiver acquired all 100 lots. An independent trader subsequently entered the retired cell, then all historical members collected in a seeded permutation. The amount available after finalization was 1,600 atoms in each run. Measured wires used address lookup tables. These are signed Surfpool measurements. Scheduler contention requires a scheduling runtime.

| Members | Commit CU | Wire bytes | Loaded bytes | Total CU for member payments |
|---:|---:|---:|---:|---:|
| 1 | 44,621 | 438 | 1,748,858 | 21,719 |
| 10 | 45,267 | 506 | 1,765,354 | 216,834 |
| 100 | 44,298 | 506 | 1,765,354 | 2,168,678 |

The 370-byte receipt required 2,529,840 rent-exempt lamports. The 103-byte settlement account required 1,173,480. In the single-member ordering test the original signed reduction simulated successfully, the cohort closure committed, and the original wire finalized with stale membership. The two-member workload in this bank also rejected a withdrawal and new signed order against a retired member. Stale maker nomination, exact 200-atom insurance reconciliation and the remaining receipt gates are being qualified on the stricter local binary.

The final P08 bank at `.local/v03/p08-collective-20261202T184020Z` passed both signed acceptance cases on the clearing binary with SHA-256 `68ccc03c1d4b13f329792ae94c5e249f3c873beaaf88b8b95f5c797f6c08b45c`. The exact CONS07 case ran 87 transactions including eight expected refusals. PostgreSQL replay of 829 finalized blocks reconstructed the four (T,S,X) changes in atoms: (+200,+325,+125), (+100,0,−100), (−100,−100,0), (0,−25,−25). The 25-lot transfer used 58,077 CU, 440 bytes and 27 accounts, 14 writable. The 66-transaction maker case included three expected refusals, retired the maker's generation, netted the receiving backstop flat with 19.4 atoms of unpaid profit, and excluded the retired maker from both live matching and funding depth. After the funding epoch advanced, final settlement charged insurance 0.4 atom and returned one whole atom, preserving 0.6 for that fund. The transfer used 60,062 CU and 474 bytes. Final K10/K11/K12/K19 runs passed all five harnesses and reached all 19 covers. The local path admits only unreserved positions. P11 must prevent or track cohort reservations atomically before combining resting orders with collective liquidation. P12 owns the larger population and scheduler-contention sweeps. Next is P09 full-pair ADL using the exact approved bankruptcy notional.

## P09 emergency full-pair ADL

P09 starts from the accepted P08 revision `b59d8e01`. The Rust plan closes equal and opposite isolated lots against one exact aggregate notional. At a mark of 99, a long three from 100 with one funded atom closes for exactly 299. The debtor's one atom goes to the pool and the short retains one unpaid atom. The T17 case closes ten 0.01 BTC lots for 9,000 quote atoms, collecting 1,000 and sacrificing 200 of opposing profit. The Rust and rational Python implementations compared 2,048 seeded input pairs across both precisions. Fractional committed cash, funding checkpoints, ineligible pairs, replay and bounds have separate regressions. The reference suite passed 49 tests. K13 had zero failed checks out of 343 and reached all seven covers. The exact-profile Rust suite passed 58 tests, including gross insurance draw capacity and the DEF06 maintenance surpluses of +20, 0 and −30 at face, 60% and zero claim valuation. Admission stayed −10. The 60% figure is a scenario observation; the established live conservative policy continues to value affected positive claims at zero.

The approved eligibility rule requires enough unrealized trading profit on the current opposing exposure to cover the full sacrifice. Earlier realized profit and funding receipts cannot qualify it. Net remaining profit must also cover prior obligations. The one-lot short from 98 with a previous two-atom trading gain is ineligible at 98; the matching short from 99 can close at 99 and retains the two-atom claim. An ineligible pair leaves the default pending for insurance or explicit recovery.

The local `local-emergency-adl` program (SHA-256 `7ac62937d9635ac8af8a8a3373f2d5a903ac7255a423a50c3d7f250ab3724374`) executed 206 signed transactions in the pair workload, including nine expected refusals. The 299-atom three-lot close used 55,699 CU, 386 bytes, 26 accounts (12 writable), and loaded 1,787,624 bytes. T17 used 56,378 CU and 454 bytes. The exact-profit boundary with a named backstop used 69,667 CU and 494 bytes across 29 accounts (12 writable). The defaulted trader's funded cash moved into its market pool. Earlier opposing gains survived both refusal and successful liquidation. A revoked guardian, new sufficient insurance, duplicate close and late recovery failure rolled back. Replay of 1,118 finalized blocks into PostgreSQL twice agreed on each permit, exact quantity and notional, the pending permit and market-scoped recovery. The flat workload rejected a phantom ADL permit and projected two insured debts plus a reverted draw. Raw evidence is under `.local/v03/p09-adl-20261202T190210Z`. DEF06 K20 passed for all 10,001 recovery rates on the specified portfolio with three reachable covers. The emergency feature is opt-in for local schema 4. The current gate excludes partial pairs, cross ADL, claim impairment and automatic reopening. Lock contention and sustained throughput are P12 measurements.

DEF06 used two actual signed long fills and two fees to leave 40 atoms in shared cash. At the authenticated marks the first leg owed 50, the second had a 50-atom open gain and combined maintenance was 20. A separately funded isolated short then supplied verified default evidence on the second market. Complete finalized reads at slots 1925 and 1957 had identical cross-margin bytes. Read-only recovery scenarios returned +20, 0 and −30 at 100%, 60% and zero. The live policy valued affected gains at zero and clearing refused a one-atom withdrawal with admission equity −10. The workload ran 69 signed transactions, including one expected refusal, at `.local/v03/p09-valuation-20261202T190751Z/default-valuation`. The independent rational ledger constructs the same funded positions. The full suite passed 50 reference tests, 58 coarse Rust tests and 59 exact Rust tests. The two-leg K20 proof over signed gains and losses passed 487 checks with two reached covers. Five cross-indexer tests and ten related SDK and service regressions passed. The general interpolation proof is checked separately from portfolio composition.

P09 passed local acceptance on the signed program at `1b2b9fc3` and the finalized DEF06 workload at `bd9bc047`. The final native regression exercised 256 claim sizes at all 10,001 rates in each precision profile. K20 verified the production valuation at every ordered pair of rates on 0, 1, 7 and 255 units of affected gain with a symbolic signed maintenance endpoint. The initial SAT and SMT runs each reported 97 checks with zero failures and reached one witness per exposure class. The final harness reached all four consolidated covers. The compositional K20 proof also passed for all 256 gain sizes, arbitrary signed bounded maintenance and all rates (69 checks, two covers). A separate proof verified every adjacent rate increment for all 256 gains (five checks, two covers). Separately, Z3 4.13.3 found no counterexample to the unbounded mathematical formula and found both requested witnesses. The model-only mathematical check uses exact integers. The native and Kani tests exercise the checked Rust arithmetic. Earlier single-run attempts combining arbitrary cash, gains and rates took too long to qualify and supply no evidence. The release profile continues to exclude partial ADL, cross ADL and pro-rata claim impairment. [P09 review](https://github.com/arnabnandikgp/rivalt/pull/310)

## P10 cross-margin liquidation

The parent is the locally accepted P09 commit `d235e8e3`. Before each forced assignment the financial planner recomputes normal and conservative maintenance on every current slot, including flat obligations. Positive normal maintenance ends forced transfers immediately. Initial margin still governs admission. In a 10-lot book at 100 with 47 funded atoms and 5% maintenance, a one-lot reduction restores a two-atom surplus and the remaining nine lots stay with the trader. In the independent reference ledger, actual trades produced the six-atom rebound case. A stale keeper retry preserved the first committed transfer. In the two-market flat-debt test, 60 funded atoms paid 50 then 10, leaving the final 40 owed until recapitalization. These scenarios check all three conservation laws at every committed step.

The native exact suite passed 62 tests and the independent ledger passed 53. The L11 CPU workload at 10,000 portfolios found all 2,045 exact breaches on the first move and all 4,419 on the second. The first move produced 3,222 healthy candidates. All 1,429 holders of a flat claim entered review when that market became restricted. The 10,000-portfolio projections took 24.1–39.2 ms in this local run. This measures deterministic in-memory discovery. The signed session, fresh account layout, restart and on-chain budgets remain open. After clearing verifies negative equity on the complete cross portfolio, each market with a current net collectible debt on that portfolio pauses ordinary claim payments. A market with no such obligation stays open. Collection spends shared funded cash once in ascending market-ID order. Each committed collection removes this case’s restriction from a market only after its obligation settles. Other unresolved cases continue to restrict that market. With 60 funded atoms and BTC and ETH debts of 50 each, both markets pause. BTC receives 50 and can reopen, ETH receives 10 and stays pending for 40, and unrelated SOL stays open. The pause protects funded collateral and permits safe exposure reductions.

The full independent reference suite passed 54 tests. It paid and withdrew an unrelated SOL claim, preserved overlapping cross and isolated cases, permitted a safe reduction and rolled back a BTC collection followed by a refused ETH payout in the same transaction. K14 passed 543 checks with all four covers reached. Signed execution of this policy remains a P10 acceptance gate.

Fresh schema 5 binds `local-cross-sessions` to signature version 5. The packed margin grows from 1,626 to 1,634 bytes and stores the active session ID. A market risk entry adds a cross-case count and an independent isolated-default flag. Cash-ledger layout 6 and the schema-4 cohort page tail remain compatible. The opt-in SBF build has SHA-256 `92ee1da1feee6853fc14fd688824d9e3e764b2f8e8e0c9a5ada7cae533926acd`. The schema-5 native financial suite passed 62 tests; 14 client regressions passed. An initial signed harness incorrectly derived cash-ledger version 7 from the clearing schema. The corrected fixture checks the actual cash version. Local storage exhaustion interrupted the first database and host test runs. Signed P10 acceptance and its resource budgets are pending.

The signed schema-5 workload at `8c3bb319` completed 185 transactions, including ten expected refusals. In `.local/v03/p10-session-20261202T194615Z/cross-session`, the BTC/ETH case spent 60 funded atoms exactly once. It rejected a keeper’s attempt to collect ETH first. A late refused ETH payout rolled back an otherwise valid BTC collection. The next BTC collection and claimant-authorized payment succeeded, ETH stayed pending for 40 and an unrelated SOL claimant was paid. A flat ETH claimant entered the durable policy-review queue and remained ineligible for forced liquidation. A new PostgreSQL connection rebuilt each candidate from its saved reference bank and latest finalized snapshot. A second portfolio transferred one lot before its mark recovered. Its nine remaining lots stayed open and its below-IM withdrawal refused. Two replays over 1,290 finalized blocks reproduced both committed sessions, the single outstanding ETH hold, and zero risk events from failed transactions.

| Signed operation | CU | Transaction bytes | Accounts / writable | Loaded bytes |
|---|---:|---:|---:|---:|
| Begin with two debtor markets | 73,068 | 436 | 11 / 5 | 1,894,956 |
| Collect BTC and release the case hold | 102,620 | 421 | 12 / 6 | 1,903,642 |
| Collect ETH while the deficit remains | 98,014 | 421 | 12 / 5 | 1,903,642 |
| Transfer one marked lot | 61,716 | 405 | 15 / 7 | 1,901,706 |
| Finish after recovery | 14,277 | 375 | 8 / 3 | 1,894,680 |

Eleven program host tests passed. The L07 LiteSVM sweep used synthetic portfolios at exact maintenance equality. Beginning a session for 1/2/4/8/16 legs used 31,462/54,037/98,996/187,399/373,880 CU with three writable accounts each. The 16-leg transaction used 486 bytes and 39 accounts, and created a 167-byte session PDA. One additional funded atom prevented each begin. A stale entry, omitted snapshot and duplicate witness all refused. The R12 host experiment compared aligned 8/16/32-entry buffers with individual entries and independently calculated exact equity and surplus. Staleness in a middle entry invalidated the book. Alternate packed market accounts remain a research layout. Runtime contention qualification remains in P12.

## P11 durable intents

The funded reservation model uses the placement mark, signed price and fee ceiling. A two-lot order with 20 atoms of risk and two fee atoms holds 22. After a one-lot execution at 100 against an 80 mark, ten risk atoms and one fee atom stay locked. In the independent ledger a sibling order kept all 12 of its atoms. At 52 funded atoms the first chunk succeeded, the second failed and an 18-atom deposit allowed it to complete. Failed replacement preserved the original order. The reference ledger checked all three conservation laws on each committed operation.

The core suite passed 66 native Rust tests with `cargo test --locked --offline --manifest-path v03/core/Cargo.toml --features cross-sessions`. The independent suite passed 58 tests with `python3 -B -m unittest discover -s v03/reference`. K15 terminal and partial-fill harnesses reported zero failures across 125 and 140 properties respectively and reached all five covers. The terminal harness had two unreachable checks. These results cover the pure order plan and financial route. Signed instruction execution, order event replay, keeper recovery, T22 and the load gates are pending.
