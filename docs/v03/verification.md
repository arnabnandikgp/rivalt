# Successor verification and release boundaries

The accepted local profiles use new accounts, signing domains and finalized projections. The enabled schema-6 release rebuilt with the pinned toolchain matches the P12 measured artifact byte for byte. The default release is a separate binary. Neither build has been deployed to a funded venue.

| Release | SHA-256 | Test boundary |
|---|---|---|
| Default features | `ad8bd7e9952cddc3904d18945c02af7072bdcd0f69e8d7921c2cce625c860d3c` | Signed local bootstrap refused with 6000. Depositing, moving funded cash between accounts, allocating isolated capital and withdrawing also refused with 6000 on genuine funded prestate. The local-custody control executed the same four requests. |
| `local-durable-intents` | `ec375bfd59f41d58e0af13fb5dc18dde2e8fa81198657e5c57958febbfc22a2e` | Local schema 6 with funded maker lanes, three-candidate JIT, at most two executed legs, full-pair isolated emergency ADL, cross sessions and durable orders. |

## Stress results

| Case | Reproducible outcome | Evidence |
|---|---|---|
| A09, correlated mark and funding shocks | Two independently capitalized maker lanes held one long each from 100 with 11 atoms of cash. At 86 with a +2 funding index both had −5 equity. One market drew its own five insurance atoms and transferred the lot. The other refused until its fund received its own five atoms. The first receiver became insolvent after the second shock to 70 and +3. The position remained owned and the unrelated account withdrew its 60 funded atoms. | Independent journaled ledger, per-commit exposure, custody and claims audits |
| A10, keeper interruption across a large gap | Thirty-two successive generations opened at 60,000 and closed at 30,002. The keeper went offline with sixteen old entitlements outstanding. Rebuilding from committed actions and retrying the last acknowledgment released exactly two atoms per member. A stale commit and a claim against the wrong generation refused. A separate signed order test recovered its original transaction after process restart. | Exact per-member model and replay, separate signed Surfpool and PostgreSQL durability exercise |
| A11, trusted report bias and omission | At a 100-atom authenticated mark, both sides at the configured ±25% deviation bound produced funding of +1 or −1 atom per lot under the 1% hourly cap. At the mark the index stayed zero. Half an hour of omitted reports yielded 1,830 seconds of coverage, refused early finalization and finalized at zero after grace. An out-of-bounds report refused. Every accepted report preserved the authenticated risk snapshot bytes. | 420 accepted signed reports, four epoch finalizations in LiteSVM, plus the independent rational integrator |
| A12, competing creditors | Two creditors each earned 50 and an insolvent short contributed its 80 funded atoms. The default gate blocked either payment order. A single nominated creditor could not certify the denominator for impairment. Both retained 50 in claims and their original 100 in funded collateral. Before the voluntary close the full-pair ADL rule rejected pairing a two-lot debtor with either one-lot creditor. | Independent full-pair and default ledger. The signed schema-6 run also rejected a three-lot against a one-lot position with 6040, preserved all compared accounts, then settled the eligible full pair. PostgreSQL replayed 1,944 finalized blocks. |

The cumulative schema-6 signed regression recorded 185 cross-session transactions, 712 cohort-population transactions, 64 individual-takeover transactions and 57 settlement transactions in fresh Surfpool and PostgreSQL state. The 149-transaction durable-order workload also exercised keeper restart. The independent suite passed 63 tests. The coarse and schema-6 Rust core suites passed 65 and 66 tests. Seeded differential checks covered 8,640 transition attempts per precision and compared 40,082 coarse and 40,059 fine Rust outputs. The 1/2/4/8/16-leg LiteSVM benchmark reproduced all P12 metrics exactly on the rebuilt release.

A separate native run exercised every input to the bounded reversal and destination-page harnesses on schema 6. All 2,048 paired-position input combinations and all 512 page cases passed. The K21 symbolic page proof also passed 527 checks and reached both long-to-short and short-to-long destinations.

## Financial and authority review

* Custody transfers require a funded allocation and the configured vault authority. The withdrawal handler checks the active liquidation session, then requires the profile gate appropriate to a flat or occupied margin before moving tokens. The default build has an empty Cargo feature set. The release Cargo profile enables overflow checks.
* The execution guard binds the signed schema, domain, nonce, generations and candidate epochs. The nominated maker CPI receives only its book and price, both read-only, with no forwarded signer. Clearing validates the registered program identity, returned request, gross, remaining depth, sequence and anchor before committing the fill. Tick changes and both executed legs share one transaction. The signed missing-page, stale-order and rollback cases exercise these checks.
* Full isolated emergency ADL requires a current permit, a verified unresolved default, two actual opposite positions with equal absolute quantity, and sufficient current opposing trading profit. Exact aggregate notional is shared by both closing legs. The owner’s earlier realized credit remains owed. Cross liquidation rechecks exact normal maintenance before each forced step.
* Recovery valuation can restrict later actions that depend on a claim. It cannot alone authorize forced liquidation. Debt collection uses market-ID order. A temporary payout restriction covers the involved markets until committed collection attributes the deficit.
* Funding uses the approved trusted local reporter and relaxed freshness. The A11 experiment quantifies the value that a biased but admissible report can transfer within that model. The stronger verification path described in the handoff remains a separate trust-model change.

## Disabled functionality and external gates

Partial ADL, cross-account ADL, spreading loss across unrelated markets, a claimant haircut factor and finalizing a recovery denominator from incomplete enumeration have no enabled paths. The pure arithmetic for a known single creditor does not authorize a production write. K16 would gate a future complete-cohort payout-factor instruction. Changes to loss allocation or liquidation eligibility need an explicit economic decision.

Production and funded deployment require independent review, calibration and authorization. The independently operated maker gate and the 24-hour endurance qualification are outstanding. The P12 mixed measurements describe short local bursts. The [scaling report](scaling.md) records the offered workload, measured limits, search refusals and unsupported alternatives.

## Formal verification

All 44 bounded Kani harnesses passed on the local durable-intents profile. The verifiers reported zero failures across 17,735 generated checks, including 303 unreachable checks. All 117 feasibility covers were reached. Eighteen harnesses gained explicit witnesses in `4db3937d`. The other 26 retained their verified bodies. An optional Z3 cross-check of K21 stopped during CBMC’s SMT conversion with `map::at: key not found`. The recorded route result uses Minisat. The paired-position proof used Minisat. [Per-harness counts](proof-inventory.csv)

## Reproduction

Run `python3 -B -m unittest discover -s v03/reference` for the independent arithmetic and seeded Rust comparisons. With the local schema-6 clearing and oracle ELF paths, run `node --import tsx tests/rpc-contract/v03-funding-schedule.ts --report-bounds`. The default local guard uses `RIVALT_V03_DEFAULT=1 node --import tsx tests/rpc-contract/v03-custody.ts svm` with the feature-free clearing ELF.

Run `python3 -B ops/v03-proof-inventory.py --run "$RIVALT_RUN_DIR"` with Kani 0.68.0, CBMC 6.11.0 and Z3 on the verification PATH. The inventory discovers Rust proof harnesses, uses Z3 for the two bounded recovery products and Minisat for the other harnesses, and checks every feasibility cover. Use `--logs` with the complete transcripts to regenerate the compact results. Independently run `z3 v03/reference/recovery-valuation.smt2` for the general recovery inequality and its two witnesses. The observed answers were `unsat`, `sat`, `sat`.
