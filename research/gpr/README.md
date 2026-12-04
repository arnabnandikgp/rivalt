# Generational Profit Recovery experiments

## Current checkpoint

The GPR experiments run in a separate worktree. The review stack preserves release A at `a668ef58` as the v0.3 comparator. Each row identifies the evidence available and the gate that still matters.

| Phase | Verified | Remaining gate |
|---|---|---|
| GPR-0 · Baseline | Pinned release, insurance coverage/refusal, and unrelated BTC activity during ETH containment reproduced. | Use these same controls for further signed comparisons. |
| GPR-1 · Fixed proportional recovery | Independent ledger and bounded proofs. Signed isolated markets sealed, reopened, traded, redeemed and replayed across two defaults. Ordinary fills and native redemption contention measured. | A bounded final seal independent of population, signed receipts and cross-margin dependencies, plus full lifecycle and contention at scale. The financial seal needs all positions writable and the registry holds eight. A separate signed check now prices all owners with a fixed final account list. |
| GPR-2 · Claim index | Off-chain claim and equity buckets matched direct sums through 1,028 generated states and 257 signed snapshots. | Host discovery helped homogeneous books. Both signed controls still required every verified page. Keep on-chain claim pages disabled. |
| GPR-3 · Exposure | Existing ADL control, signed common-mark pair, whole-lot eager reference, divisible factor comparisons, and a signed read-only eligible-cohort planner. | Actual atomic multi-counterparty proportional closure and tick updates, full-generation settlement and disruption comparison. General lazy whole-lot reduction has no qualified implementation. |
| GPR-4 · Selection | Reviewable evidence for individual candidates. | Select the smallest qualified design, document deferrals, rerun integration and decide activation and migration boundaries. |

The next foundational experiment is enforcing a coherent snapshot across transactions. The signed account-budget experiment below shows exactly where two matching page passes can become stale. An economically authoritative bounded seal must also reserve funds exclusively and prevent stale face value from being spent. Prioritize this before promoting any exposure replacement. Existing ADL remains available.

The research input is GPR-R1 dated 4 December 2026. Its five source documents were copied byte-for-byte into the separate research worktree. The governing v0.3 documents are now under [design](../../docs/design/README.md). The [current financial contract](../../docs/design/01-architecture-and-math.md) and [decisions](../../docs/DECISIONS.md) govern release A.

## Baseline and differences to qualify

| Operation | Release A | Research gate |
|---|---|---|
| Negative-equity isolated takeover | A solvent backstop can take exposure only when the historical deficit is covered. A one-atom short draw or late instruction error rolls back. | W-G09 needs a separately specified transition to carry uncovered debt. Backstop capacity cannot be counted as cash for creditors. |
| Market containment | A successful observation gates ETH payouts. An independently healthy BTC account closed and withdrew in the same bank. | Preserve that outcome while processing and after a permanent impairment, including flat ETH claims on cross accounts. |
| Exposure and losses | Full-pair ADL can charge current opposing unrealized profit at the aggregate bankruptcy notional. | Report that sacrifice per owner alongside any subsequent impairment. Disable unsupported pairs and report an unresolved case when A cannot finish. |
| Registry and payouts | The signed default evidence names a case. Risk tick membership, finalized indexer projections and receipt records do not constitute a complete canonical list of all payout rights. A implements neither final proportional impairment nor automatic isolated-market reopening. | Prove active, flat and receipt obligations are counted once and historical funding is exclusive before sealing. Record A's absent seal/reopen as unsupported. |
| Evidence and clocks | The two signed workloads record financial effects, finalized logs, transaction bytes, CU and account sets. | Record gate, exposure resolution, seal, first fresh fill, and final claim independently. Use a native scheduling workload for contention and throughput. |

## Reproduction

Use the [pinned local toolchain](../../docs/operations/local-development.md). This run used arm64, Rust 1.97.1, Anchor 2.0.0-rc.2, Agave CLI 4.1.2, Surfpool 1.7.0, Node 24.22.0, pnpm 10.23.0, Python 3.15.2 and PostgreSQL 18.6. The clearing, maker, oracle sources and Cargo lockfile match the previously built `90198739` tree. We reused its cached schema-6 release. The harness deployed on fresh loopback ledgers and compared each dumped ELF byte-for-byte. No fresh SBF compilation is claimed for this run.

```sh
source ops/env.sh
pnpm install --frozen-lockfile
pnpm build:programs
python3 -B -m unittest discover -s tests/reference
RIVALT_RPC_PORT=19851 RIVALT_WS_PORT=19852 RIVALT_PG_PORT=19853 RIVALT_RUN_DIR=.local/gpr0-takeover RIVALT_V03_INSURED_TAKEOVER=1 bash ops/qualify-local.sh
RIVALT_RPC_PORT=19841 RIVALT_WS_PORT=19842 RIVALT_PG_PORT=19843 RIVALT_RUN_DIR=.local/gpr0-containment RIVALT_V03_SETTLEMENT=1 bash ops/qualify-local.sh
python3 -B research/gpr/baseline.py .local/gpr0-takeover .local/gpr0-containment
```

Both runs need fresh output directories. The settlement workload finalized 67 transactions including 15 expected refusals. Its ETH default was 30 quote atoms. An independent BTC withdrawal credited 9 atoms. The insured workload finalized 53 transactions including three expected refusals. Of a 200,000,000-atom deficit, insurance paid the full amount after one missing token atom was added. The backstop took the lots. The prior short draw and the late failure preserved the original exposure and custody. The previously run 68-test independent suite passed again. The [machine-readable measurements](baseline.json) distinguish finalized CU from simulated loaded bytes. This baseline measures individual transactions. It provides no new throughput, contention, latency percentile or GPR performance result.

## Economic decisions for the experiment

On 5 December the owner selected collection of due funding from available funded cash before applying the recovery haircut. With 20 atoms of Alice's cash, a 100-atom open gain and 20 due funding, collect 20. With Bob's flat claim of 100 and 90 previously available atoms the resulting reserve is 110 and the total eligible face amount is 200. Alice has a locked 55 and Bob has a payable 55. This decision concerns recovery cutoff ordering. Baseline ordinary liquidation and payout rules continue to apply to A.

## GPR-1A · Exact cutoff tests

The Rust oracle uses arbitrary-precision rationals and an exhaustive in-memory market book. Python builds cutoff states from successful v0.3 reference-ledger deposits, matched fills, price/funding changes, payments and verified defaults. Its fixtures use one million input units per quote atom. The fine-index release additionally scales each external price subatom by one million. Fractions remain exact inside the oracle. Redemption moves value from an exclusive reserve to the owner's internal allocation.

| Cutoff case | Verified result in quote atoms |
|---|---|
| Flat Alice and Bob each have 50, debtor has 80 | Collect 80, write off 20, reserve 80/100. Each receives 40 in either order, including split requests. |
| Alice has cash 20 and owes funding 20 on a 100 open gain | Collect 20 before sealing. Reserve 110/200. Alice's 55 unlocks only after a matched close. Bob can redeem 55 immediately. |
| Alice has zero cash and still owes 20 against that open gain | Offset her 20 against her historical gain. Reserve 90/180. Alice remains locked for 40 and Bob can redeem 50. |
| Receipt includes 100 funded principal and 120 trading gain | Keep 100 for principal, reserve another 100 against 120 of profit. The winner ultimately receives 200. |
| BTC portfolio depends on a flat 50 ETH claim | With 60 cash, a BTC loss of 100 and maintenance of 5, normal surplus falls from +5 to −5 when the ETH claim falls to 40. The BTC-only peer's health is identical before and after. |
| Earlier claimant received 20 before a later price move | Available reserve is zero. The later 50 claim absorbs the full impairment. The earlier claimant retains its 20 payment. |
| No outstanding gains or more funding than gains | Excess funding stays available under its original allocation. Where all winners were paid and the debtor still owes 20, the owner’s later common-mark decision keeps the 20 pending. |

Every committed action verifies signed lots per market, disjoint custody allocation and per-market signed claims. Write-offs use the exhausted debtor's remaining debt, and impairment postings use each original face times its loss fraction. Failed actions compare the complete pre/post book. The exact examples also exercise replay, claimant authority, open-gain locking and a late second-side close failure. A separately seeded Python workload derives each creditor's entitlement directly from executed lots and verified collectible collateral in 64 markets. The Rust comparison splits requests in thirteenths and varies redemption order.

```sh
python3 -B research/gpr/reference/fixtures.py | diff - research/gpr/reference/fixtures.json
cargo test --locked --manifest-path research/gpr/reference/Cargo.toml
cargo clippy --locked --all-targets --manifest-path research/gpr/reference/Cargo.toml -- -D warnings
kani --target-dir .local/gpr1-proof research/gpr/reference/src/bounded.rs
```

Kani 0.68.0 and CBMC 6.11.0 passed the two finite-width candidate harnesses with 69 checks and all four feasibility covers. They cover full ranges of integer reserve and gross inputs from 0 through 15 and all feasible partial face values in those ranges. The partial-debit harness includes positive first, intermediate and final debits. The host comparison also exercises a full-width product rejection. Large production bounds, SPL withdrawals, certificate refresh, repeated generations, sharded custody and signed recovery performance still require qualification.

### GPR-ADR-06 · Category ordering for fixed-cutoff experiments

Collect available funded cash for due funding first. Offset any remaining unpaid funding against historical trading gain in the originating isolated account before including it in the denominator. The surviving open portion retains its close requirement. This changes no cash allocation during the offset. The [owner's decisions](../../docs/DECISIONS.md) and the two different funding fixtures document both outcomes.

### GPR-1B · Registry and activation boundary

The isolated execution record's risk membership can be absent for a flat leg or a position with a live order. Cross positions live inside their owning margin account. A collective receipt binds a tick cell and generation and has a separate settlement cursor. Enumerating tick pages or trusting an indexer-provided list misses eligible rights. [Position and cross state](../../programs/clearing/src/state.rs) · [Risk membership](../../programs/clearing/src/execution/membership.rs) · [Collective receipts](../../programs/clearing/src/execution/collective.rs)

Use a fresh local profile to measure a canonical registry established at obligation creation. Bind every page to the market, scope, snapshot and registry revision. Retain flat rights and unmaterialized receipts with unique identities. Require an unbroken cursor to the frozen extent and account for tombstones. Check the final signed lifecycle on the same bank and market with one historical reserve still unpaid, current admission on a funded new fill, failure on stale orders, authorized old redemption and replay. The current v0.3 program continues to supply the control. The signed flat-book trial below exercises this boundary for five sources in one transaction.

### GPR-ADR-07 · Smallest accounting unit

The owner approved a single downward rounding per owner and recovery generation at the internal accounting precision. In the fine-index profile there are 10¹² internal units per transferable quote atom. The reference keeps both the unlimited-precision comparison and the finite-unit policy. It sums each owner's eligible categories, computes the budget at seal, and debits the difference of cumulative floors on each partial redemption. A one-unit reserve against three distinct one-unit owners yields one unit of separately funded market dust. A single owner's two 0.6-unit shares yield one funded internal unit.

The fixed-cutoff implementation computes dust only after the exhaustive owner pass. Its dedicated journal posting removes the same amount from eligible claims and settlement resources, so its signed reconciliation adjustment is zero. Law II transfers the backing into a distinct market dust allocation. The fixture owner has one financial account. Grouping several positions under one authority must preserve the custody and retirement scope of committed lanes on chain. [Approved precision decision](../../docs/DECISIONS.md) · [Executable examples](reference/src/tests.rs)

### Frozen census and joint capital experiment

A reference cursor now walks an immutable registry in ordered batches of up to 16 entries. The registry distinguishes isolated positions, cross slots, collective receipts and retired ordinals. The cursor rejects incomplete scans, skipped pages, duplicate entries, wrong identities, stale financial sequences and changed snapshot terms. Only a complete pass can allocate a reserve. It aggregates face by owner and original capital scope and excludes receipt principal. The in-process borrow enforces the freeze in this experiment. A signed clearing adapter must enforce the equivalent condition across transactions. [Census implementation and tests](reference/src/census.rs)

The owner approved holding a jointly earned unit outside both accounts' usable margin until both capital scopes allow release. With 3 internal units available against 5 of face, Alice's free account and committed backstop each earn 0.6, and Bob earns 1.8. Alice owns one jointly reserved unit. Both of her local budgets are zero. Bob has one local unit, and the dust reserve has one unit. The tests reject notice, outstanding obligations, a foreign signer, a stale generation and repeat funding. After verified retirement and release of the free scope, one unit can be credited to Alice. The reference takes verified source statuses as inputs. Clearing must authenticate the actual source accounts before using this rule. The reference supports full release once every contributor clears. The subsequent partial-release decision and three-scope test are recorded below.

The complete research suite passed 15 native tests including the 64-case differential workload. All three bounded arithmetic harnesses passed 104 checks and six feasibility covers. The new proof covers two differently locked scopes at gross and available inputs from 0 through 15 and every nonnegative partition within that gross. All 12 existing takeover reference tests passed, including the separate cooldown and outstanding-obligation retirement gates.

A signed LiteSVM carrier experiment added four fixed read-only witness accounts and varied the number of read-only row accounts. With inline accounts, 24 rows used a 1,201-byte v0 message. At 25 rows the v0 candidate needed 1,234 bytes and the SDK selected a 1,193-byte v1 message. With 57 rows the 64-account v1 message executed. With 58 rows the 65-account message returned SanitizeFailure. These are system-transfer envelope measurements. Recovery processing CU, account data reads, sharded scheduling, confirmed throughput and the financial seal/reopen lifecycle require separate measurements. [All packet observations](census-envelope.json)

```sh
source ops/env.sh
node --import tsx tests/rpc-contract/gpr-census-envelope.ts
cargo test --locked --manifest-path research/gpr/reference/Cargo.toml
kani --target-dir .local/gpr1-proof research/gpr/reference/src/bounded.rs
python3 -B -m unittest discover -s tests/reference -p test_takeover.py
pnpm typecheck
```

### GPR-ADR-08 · Bounded flat-market clearing trial

The opt-in local clearing profile lists a fresh isolated market with the marker 2 in the existing eligibility byte. Clearing registers each trader position, maker lane and backstop position on creation. Baseline markets retain their ordinary instructions and account lists. The research market has eight lifetime registry slots. Its signed test used five. The pilot refuses collective receipts and cross positions, and requires flat lots, zero due funding, zero open orders, whole-atom claims and individually exact whole-atom awards. A guardian must have entered recovery with verified evidence. The tested insurance journal has a governance-set zero draw cap. This trial leaves insurance capacity, fractional awards, committed-lane awards and open-gain settlement to their own gates.

Clearing reads every canonical position in the transaction that reserves the cash. Its write-off equals the evidenced flat debtor’s residual after actual collection. Each positive claim becomes a fixed historical award. The active settlement pool loses exclusive access to the same amount. The seal increments source generations. A pending winning source can release existing free cash and materialize its award before opening new risk. Other funded sources trade immediately. This restriction keeps an unmaterialized historical asset out of active liquidation and admission decisions. The signed trial uses the claimant’s own signature on redemption. [Clearing](../../programs/clearing/src/execution/gpr.rs) · [Signed workload](../../tests/rpc-contract/gpr-flat-generation.ts)

Two traders each earned 50 atoms. The losing maker supplied 80 and had a verified deficit of 20. The seal fixed both awards at 40. A separate position bought one lot on the reopened market with all 80 atoms still reserved. After the first withdrawal, a new 10-atom gain could use none of the remaining 40. After the fresh loser paid, the winner received the full 10. The second historical claimant then received 40. The settlement pool, physical tokens, active cash, fees, exposure, historical rights and the write-off and impairment postings reconciled after all 47 signed actions. Eight intentional refusals included incomplete registration, a missing flat creditor, stale orders and replay. Replaying finalized events into PostgreSQL twice produced four unique award/payment postings. A seal emitted in a transaction with a late authorization failure contributed zero postings. [Measurements](flat-generation.json) · [Replay](../../packages/indexer/test/gpr-replay.ts)

The single-transaction census establishes a correctness comparator. More than eight sources, bounded processing across transactions, unrelated-market availability during this candidate’s recovery, cross collateral valuation and scheduling under contention still need evidence. The subsequent two-generation workload below covers overlap and unrelated-market continuity. No runtime throughput claim follows from these timings.

### Staged release of jointly earned units

The owner approved releasing a whole unit as soon as currently cleared capital scopes can fund it. Three scopes contributing 0.7 units each earn two for the owner. When two retire, one unit can leave the reserve. A retry pays zero. After the third retirement the final unit can leave. The exact ledger consumes only the fractions used, checks current source-specific release evidence and leaves the active lane’s 0.7 intact. An owner can specify the order of eligible source draws. This entitlement calculation is research reference evidence. Signed verification of original capital scopes remains open. [Decision](../../docs/DECISIONS.md) · [Reference cases](reference/src/census.rs)

```sh
source ops/env.sh
cargo build-sbf --manifest-path programs/clearing/Cargo.toml --tools-version v1.52 --arch v0 --sbf-out-dir "$PWD/.local/gpr-elf" --features research-gpr -- --locked
RIVALT_RPC_PORT=19861 RIVALT_WS_PORT=19862 RIVALT_PG_PORT=19863 RIVALT_RUN_DIR=.local/gpr1-flat-d RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
python3 -B research/gpr/flat_report.py .local/gpr1-flat-d
pnpm test:financial
cargo test --locked --manifest-path research/gpr/reference/Cargo.toml
cargo check --locked -p rivalt-v03-clearing --no-default-features
bash ops/generate-idl.sh --check
pnpm typecheck
```

### Overlapping defaults and an independent BTC trader

The first recovery still owed Bob 40 when a different maker incurred a 160-atom loss. That maker supplied 140, leaving 20 uncovered. The second cohort sealed with 140 exclusively reserved, while the first generation’s account remained byte-identical. The second claimant redeemed 140 first. Bob then received all 40. Both reserves finished at zero. During the second default an unrelated BTC-only trader in the same collateral domain opened and closed one lot, paid two fee atoms, and withdrew 98 of its 100 deposited atoms to its token account. The pending market, its pool, first generation and detecting evidence remained byte-identical throughout those BTC actions.

The exact replay of matched positions produces the same entitlements in either redemption order. Signed Surfpool RPC/WS and PostgreSQL exercised second-generation-first ordering, audited all three conservation laws at 63 action boundaries, and finalized nine expected refusals. Six historical postings survived two replay passes. The second seal used 22,311 CU. The signed evidence covers isolated users and a five-source census. Cross-margin health with historical dependencies and large-market pagination remain open. [Exact comparison](overlap.py) · [Signed measurements](overlapping-generations.json)

### Common-mark exposure comparison

Under the owner's experimental rule, a bankrupt long from 100 with one funded atom at a mark of 98 may close against a healthy short from 98. Both close one lot at 98. The short's funded cash change and closing-price sacrifice are zero. Classical ADL declines this pair. If price next falls to 96, keeping the short would have earned another two atoms. The mirror short-bankruptcy test produces the same result on a two-atom rally. For an opposing short entered at 100, both mechanisms close one lot. Classical ADL charges one atom at the bankruptcy price. Common-mark closure charges zero at execution and leaves the one-atom loss for recovery.

A replacement short with zero profit is consistent with balanced exposure because the earlier short earned two realized atoms before transferring its exposure. If the early winner still holds the claim, collecting one from the debtor leaves a one-atom funded award. If the early winner was paid before cutoff, it keeps its money and the one-atom debt remains pending. The exact Rust cutoff rejects a GPR write-off without eligible gains, including the earlier prepayment fixture. These six long/short comparisons use the v0.3 mathematical ADL comparator. Production ADL and the signed clearing profile retain their existing authority and eligibility rules. [Reproducible reference comparison](mark_pair.py) · [Outcomes](mark-pair.json)

```sh
python3 -B research/gpr/overlap.py
python3 -B research/gpr/mark_pair.py | cmp - research/gpr/mark-pair.json
RIVALT_RPC_PORT=19861 RIVALT_WS_PORT=19862 RIVALT_PG_PORT=19863 RIVALT_RUN_DIR=.local/gpr1-overlap-b RIVALT_GPR_OVERLAP=1 RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
python3 -B research/gpr/flat_report.py .local/gpr1-overlap-b | cmp - research/gpr/overlapping-generations.json
```

### GPR-ADR-03 · Signed canonical pagination with atomic revalidation

**Retain as a correctness comparator.** On a fresh local research market, a sponsor opens a census for a verified recovery epoch. Each transaction reads up to two consecutive registered positions. The cursor records the running digest, positive and negative totals, registry extent, settlement sequence and authenticated cutoff terms. Any worker may submit the next canonical page. A worker can recover its place by reading the committed cursor. Only its sponsor can close the cursor and reclaim rent. Multiple sponsors can prepare independent scans. Financial transfer authority remains with the existing seal and redemption handlers.

The final transaction reads and locks the complete book, checks the digest against the sources in canonical order, verifies actual backing and records the fixed awards. This makes seal the financial cutoff under the pilot’s all-flat restrictions. Concurrent position changes before seal require revalidation. The signed fixture moved one funded atom after scanning and confirmed that the attempted seal rolled back in full. Closing the stale cursor and rescanning let recovery proceed with the movement intact. A price change from 320 to 321 required another scan. A newer authenticated report at that same 321 price and funding terms permitted the seal. Wrong, duplicate, skipped or replayed rows and an incomplete denominator were refused.

Five sources took three pages. The first successful path from cursor creation through rent reclamation consumed 60,144 CU and 2,327 wire bytes across six finalized transactions. The 194-byte cursor temporarily held 1,635,760 lamports and returned that entire amount. The seal itself used 27,006 CU, 20 accounts and ten writable accounts. The one-transaction comparator on the earlier five-source fixture used 23,682 CU, 19 accounts and ten writable accounts. The two runs agreed on financial awards. Preparatory pages did not reduce the final writable set. These are individual signed Surfpool measurements. A large-population design still needs a seal whose account set is independent of the number of positions, and enforceable treatment of every source during the cutoff.

The run checked all three conservation laws at 96 signed action boundaries including 17 expected refusals. Across two generations, 220 atoms were redeemed, both reserves finished at zero, and the independent BTC trader withdrew 98. Replaying finalized RPC/WS events twice produced six PostgreSQL postings. The ordinary clearing profile retains its existing schema. [Signed measurements](paged-cutoff.json) · [Cursor and source checks](../../programs/clearing/src/execution/gpr_scan.rs)

```sh
source ops/env.sh
cargo build-sbf --manifest-path programs/clearing/Cargo.toml --tools-version v1.52 --arch v0 --sbf-out-dir "$PWD/.local/gpr-census-elf" --features research-gpr-census -- --locked
RIVALT_RPC_PORT=19861 RIVALT_WS_PORT=19862 RIVALT_PG_PORT=19863 RIVALT_RUN_DIR=.local/gpr1-paged-c RIVALT_GPR_CENSUS=1 RIVALT_GPR_OVERLAP=1 RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
python3 -B research/gpr/flat_report.py .local/gpr1-paged-c | cmp - research/gpr/paged-cutoff.json
```

### Signed common-mark selection and hedge concentration

The canonical candidate walks the registered positions on the guardian-signed transaction. It verifies an open bankruptcy against current mark, funding, generation and policy, and requires a healthy, equal-sized opposite. The bounded market has no registered backstop, no drawable insurance and no open orders or outstanding historical awards. The tested eligibility range includes zero and positive open trading profit. A separate local binary and instruction encode the profit-prioritized comparator. Each binary refuses a proposed counterparty that disagrees with its own selection.

On the same five-position book, an earlier independent trader was long one lot from 200 and a later trader was long one from 100. With the mark at 200, a short maker from 100 had 80 funded atoms and a 20-atom deficit. Canonical order removed the earlier zero-profit hedge. The comparator removed the later profitable hedge. Clearing authenticated both tick memberships and updated the two positions and risk pages atomically. Both selected traders kept their 149 funded atoms. The pair itself moved zero funded atoms. The existing loss collector subsequently collected 80. The remaining long voluntarily closed against the other maker. The verified closure linked the original evidence to the debtor’s new flat generation. One fixed award paid 80 against 100 of realized claims and the wallet withdrew those 80. Neither paired instruction required the selected trader to sign.

The signed pilot requires every position to be flat before it can seal. It refused an attempt to seal with the other hedge still open under both policies. The timing difference for a continuing hedge comes from the separate exact ledger. On twelve independently initialized books with the same four registry ranks, the identity of the profitable short rotated evenly. Canonical order removed twelve lots from the earliest rank. Profit-prioritized selection removed three from each. Three of the twelve funded award atoms were immediately payable under canonical order and nine remained locked. All twelve were payable under profit priority. After a hypothetical two-atom move favorable to the removed shorts, both rules had 24 atoms of total foregone hedge gains. Only their distribution differed. This workload measures the effect of a stable registration order on the specified books. It does not estimate how frequently either outcome would occur in a live market. [Twelve-book outcomes](selection-incidence.json) · [Signed effects and measurements](signed-mark-selection.json)

Three fresh ledgers per selector returned the same closure costs within each group. Canonical selection used 86,788 CU and profit priority used 101,803 CU. Each closure occupied 490 wire bytes, 27 total accounts and 11 writable accounts. The comparison measures the complete matched-close instruction on this single book shape. A throughput or isolated ranking-cost estimate requires a different workload.

Each signed run checked the three laws at 40 action boundaries, including seven expected refusals. A wrong counterparty, incomplete registry prefix, stale observation, missing closure evidence and a late failure all failed closed. The late failure emitted a provisional closure log that finalized replay correctly discarded. Independent replay validated the actual close quantity, exact notional, current open profit, residual deficit and absence of the selected owner's signature. Replaying the accepted reserve and redemption twice yielded two PostgreSQL postings.

```sh
source ops/env.sh
cargo build-sbf --manifest-path programs/clearing/Cargo.toml --tools-version v1.52 --arch v0 --sbf-out-dir "$PWD/.local/gpr-mark-elf" --features research-gpr-mark -- --locked
cargo build-sbf --manifest-path programs/clearing/Cargo.toml --tools-version v1.52 --arch v0 --sbf-out-dir "$PWD/.local/gpr-profit-elf" --features research-gpr-profit-comparator -- --locked
RIVALT_RPC_PORT=19861 RIVALT_WS_PORT=19862 RIVALT_PG_PORT=19863 RIVALT_RUN_DIR=.local/gpr-mark-b RIVALT_GPR_MARK_PAIR=1 RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
RIVALT_RPC_PORT=19861 RIVALT_WS_PORT=19862 RIVALT_PG_PORT=19863 RIVALT_RUN_DIR=.local/gpr-profit-a RIVALT_GPR_PROFIT_COMPARATOR=1 RIVALT_GPR_MARK_PAIR=1 RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
python3 -B research/gpr/mark_pair.py --selection | cmp - research/gpr/selection-incidence.json
python3 -B research/gpr/reference/fixtures.py | cmp - research/gpr/reference/fixtures.json
cargo test --locked --manifest-path research/gpr/reference/Cargo.toml
```

Use fresh run directories for two more pairs to reproduce the three observations. This report requires all six audited runs and the finalized ledger data in each.

```sh
python3 -B research/gpr/mark_pair_report.py .local/gpr-mark-b .local/gpr-profit-a .local/gpr-mark-c .local/gpr-profit-c .local/gpr-mark-d .local/gpr-profit-d | cmp - research/gpr/signed-mark-selection.json
```

### GPR-1 · Registry capacity and host population

On one clearing binary, five and eight registered sources produced identical awards. The eight-source book added three dormant positions. The program rejected a ninth registration and rolled back its new margin and position accounts. Both generations then completed, paid 220 atoms in total and retained independent BTC withdrawals. The eight-source fixture checked 104 signed action boundaries, including 18 expected refusals. [Signed outcomes by population](full-registry-cutoff.json)

| Signed Surfpool measurement | Five sources | Eight sources |
|---|---:|---:|
| Successful cutoff transactions including rent return | 6 | 7 |
| Total cutoff CU | 60,145 | 81,275 |
| Seal CU | 27,007 | 35,616 |
| Writable seal accounts | 10 | 13 |

Every extra source added another writable position to the final seal. The preparatory cursor therefore fails the large-market finalization gate in its present form. The next financial design needs per-source or per-page authoritative staging, protected historical ownership and a resumable seal that can complete with a bounded account set.

A separate Apple M3 host experiment scanned immutable prepared rows for 100, 1,000, 10,000 and 100,000 flat creditors plus one exhausted debtor. In each book 100,000 matched lots earned 25 million internal units with 20 million exclusively funded. Every creditor received exactly 200 units per closed lot, with zero dust. At 100,000 creditors, 6,251 pages of up to 16 rows took a median 78.785 ms to scan. Computing and auditing the awards took a median 224.622 ms. Those values span three release-mode processes, with the local signed workload also running on the host. Registration, verification and allocation timings are recorded separately. SPL debits, SVM execution, individual redemption and transaction scheduling are outside this host measurement. [Raw observations and medians](flat-census-scale.json)

```sh
source ops/env.sh
for run in 1 2 3; do
  cargo test --release --locked --manifest-path research/gpr/reference/Cargo.toml --lib census::scale::fixed_exposure_flat_creditor_population -- --exact --ignored --nocapture > ".local/gpr-flat-scale-$run.log"
done
python3 -B research/gpr/flat_scale_report.py .local/gpr-flat-scale-{1,2,3}.log
RIVALT_RPC_PORT=19871 RIVALT_WS_PORT=19872 RIVALT_PG_PORT=19873 RIVALT_RUN_DIR=.local/gpr1-capacity-a RIVALT_GPR_FULL_REGISTRY=1 RIVALT_GPR_CENSUS=1 RIVALT_GPR_OVERLAP=1 RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
RIVALT_RPC_PORT=19871 RIVALT_WS_PORT=19872 RIVALT_PG_PORT=19873 RIVALT_RUN_DIR=.local/gpr1-capacity-control RIVALT_GPR_CENSUS=1 RIVALT_GPR_OVERLAP=1 RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
python3 -B research/gpr/flat_report.py .local/gpr1-capacity-a .local/gpr1-capacity-control | cmp - research/gpr/full-registry-cutoff.json
```

### GPR-3 · Negative open trading PnL

Two fresh signed ledgers exercised the canonical binary with the earlier long funded with 149 atoms, long from 201 at a mark of 200. When a later long had 100 atoms of open profit, clearing rejected the earlier long, closed the later position and preserved the earlier position and its risk record byte for byte. The mark subsequently recovered to 201. Its owner voluntarily closed for zero trading PnL and paid the normal one-atom fill fee. The winner ultimately redeemed and withdrew 80 atoms. The run audited all three laws at 44 signed action boundaries, including seven expected refusals.

In the second book, the profitable trader had closed before the default. Clearing rejected the sole losing opposite and refused to seal. The debtor stayed short one lot with 80 funded atoms and a 20-atom deficit. The prospective counterparty retained its open lot, its 149 funded atoms and zero realized debt. All watched financial accounts and risk pages matched their bytes from before both refusals. No closure receipt or recovery reserve was created. Two finalized PostgreSQL replay passes yielded zero postings, and all three laws held across 33 signed boundaries. Fallback completion remains a separate operation. [Signed observations](signed-losing-opposites.json)

The exact comparator also runs the owner's short-side example. At 98, the broader rule closes the earlier short from 97. It preserves all 40 funded atoms at closure but crystallizes one atom of debt. Collecting that debt leaves 39. Under the selected rule the short stays open and a return to 97 erases its open loss. The counterfactual required no change to either signed selector or release A. [Exact comparison](losing-opposites.json)

```sh
source ops/env.sh
RIVALT_RPC_PORT=19861 RIVALT_WS_PORT=19862 RIVALT_PG_PORT=19863 RIVALT_RUN_DIR=.local/gpr-loss-skip-a RIVALT_GPR_LOSS_CASE=skip RIVALT_GPR_MARK_PAIR=1 RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
RIVALT_RPC_PORT=19871 RIVALT_WS_PORT=19872 RIVALT_PG_PORT=19873 RIVALT_RUN_DIR=.local/gpr-loss-none-a RIVALT_GPR_LOSS_CASE=none RIVALT_GPR_MARK_PAIR=1 RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
python3 -B research/gpr/loss_boundary_report.py .local/gpr-loss-skip-a .local/gpr-loss-none-a | cmp - research/gpr/signed-losing-opposites.json
python3 -B research/gpr/losing_opposites.py | cmp - research/gpr/losing-opposites.json
```

### GPR-1 · Ordinary fill cost of the bounded registry

Each profile traded the same one- and two-maker books at 100, with one lot of inventory capacity per maker and eight published lots of lifetime depth per side. Three cycles each opened by JIT and closed by signed explicit legs. All 36 fills finalized. Each profile executed 18 lots, charged 12 fee atoms, and left the trader flat with 138 funded atoms. PostgreSQL replayed each ledger twice, recovering twelve distinct routes and the exact legs and fees. Every financial transition in the fixture passed all three laws.

| Median finalized CU over three cycles | Release A | Ordinary market, research binary | Registered market, same research binary |
|---|---:|---:|---:|
| One-maker JIT open | 144,944 | 144,978 | 147,309 |
| One-maker explicit close | 163,105 | 163,139 | 165,470 |
| Two-maker JIT open | 254,197 | 254,231 | 256,790 |
| Two-maker explicit close | 279,848 | 279,882 | 282,441 |

Enabling the registry on the research binary cost 0.91–1.61% on the measured paths. It added one read-only account and two wire bytes to each fill, with 17 writable accounts for one maker and 24 for two. The five-source registry's bytes were identical across the twelve fills. Registration itself writes the registry. The report records those enrollment costs separately. All fills used prepared tick pages and address lookup tables. Each profile ran on its own local ledger with sequential fills. These measurements leave three-candidate repricing, cold-page preparation and actual scheduler throughput open. [Raw measurements](normal-overhead.json)

```sh
source ops/env.sh
for mode in release ordinary registered; do
  RIVALT_RUN_DIR=".local/gpr-normal-${mode}-b" RIVALT_GPR_NORMAL="$mode" RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
done
python3 -B research/gpr/normal_report.py .local/gpr-normal-release-b .local/gpr-normal-ordinary-b .local/gpr-normal-registered-b | cmp - research/gpr/normal-overhead.json
```

Release mode uses the pinned schema-6 orders binary. Ordinary and registered modes use the same `research-gpr` binary with market tags zero and two respectively. Local run prefixes must be fresh.

### GPR-3 · Whole-lot proportional reduction

The eager reference closes all verified bankrupt lots against exactly the same number of opposing lots at the common mark. It applies the approved largest-remainder rule to the complete eligible vector. Trades, funding and defaults establish the starting books. The eight long/short cases include a zero-open-gain tie, a nonuniform split, exact halves and exhausting the entire side. Each position preserves its cutoff economic claim. The close moves no cash, and the remaining deficit stays restricted. The independent ledger checks all three laws on every committed transition and verifies stale observations and late failure rollback. The tested populations contain only unencumbered, healthy eligible opposites. [Financial outcomes](proportional-books.json)

- With one lot to close against two one-lot shorts, the first loses one and the second loses zero. Each deviates by half a lot. At 100,000 such positions a one-lot target removes 100% of the first hedge. Its absolute deviation is 0.99999 lot. The bound of strictly less than one lot per owner can still allow a large effect on a small position.
- With four tied one-lot sources, four successive one-lot events without re-entry reach each source once. Four independent identical fresh books select the first source four times. Reported incidence depends on replenishment and registry order.
- For eligible sizes [1, 3] and a two-lot target, the approved result is [1, 1]. Independently recomputing two one-lot operations gives [0, 2]. A multi-transaction implementation must retain the original entitlements to close under the fixed cutoff. This example also limits what a keeper may decide when preparing batches. [Exact incidence](proportional-scale.json)

A checked Rust allocator matched a rational Python comparator on 416 vectors, including empty eligible sizes within a registry, exact and inexact targets and ties. Full-width products use u128 and overflow of the total eligible size is refused. Kani proved the pair implementation for each size from zero through three and every valid positive target. All three feasibility covers passed. The general registry partition is covered by differential testing and the full-sort comparison.

On an Apple M3, three release processes measured four book shapes from 100 to 100,000 rows. At 100,000 heterogeneous positions the median quota scan took 0.265 ms. Choosing and applying 33,334 remainder lots by partition took another 0.164 ms. The equivalent full-sort step took 2.141 ms. With equal remainders in canonical order the already-ordered sort was faster. Each sample excludes account loading, custody transitions, tick writes and redemption. An exact aggregate factor can be updated from two known totals, but does not identify who owns the remaining whole lots. [Measured host costs and errors](proportional-scale.json)

On divisible books a separate per-lot oracle matched the exact factor and funding integrals through two halvings, an intervening entrant, selective materialization and a terminal zero-factor reset in both directions. At the one-lot tie the ideal common factor produces two half-lots and is insufficient as an executable allocation. Keep the eager implementation as the whole-lot reference. General lazy reduction, signed proportional closure and production policy remain unqualified. [Factor checkpoint cases](divisible-factor.json)

```sh
source ops/env.sh
python3 -B research/gpr/proportional.py | cmp - research/gpr/proportional-books.json
python3 -B research/gpr/divisible_factor.py | cmp - research/gpr/divisible-factor.json
cargo test --locked --manifest-path research/gpr/reference/Cargo.toml
cargo clippy --locked --all-targets --manifest-path research/gpr/reference/Cargo.toml -- -D warnings
kani --target-dir .local/gpr-lot-proof research/gpr/reference/src/exposure.rs
for run in 1 2 3; do
  cargo test --release --locked --manifest-path research/gpr/reference/Cargo.toml --lib exposure::tests::registry_cost_and_incidence -- --exact --ignored --nocapture > ".local/gpr-lot-scale-$run.log"
done
python3 -B research/gpr/proportional_report.py .local/gpr-lot-scale-{1,2,3}.log
```

### GPR-1 · Historical redemption on the native scheduler

The signed Surfpool run captured 243 accounts before either 40-atom historical award was paid. These include all 232 clearing-owned accounts, eight token accounts for the mint, the mint and the two signing wallets. All three laws passed for the originating transitions, and finalized PostgreSQL replay reconciled that ledger. Each fresh Agave 4.2.2 bank loaded these identical account data bytes and the same clearing binary. The loader resets rent epochs for the new genesis. The driver checked the financial data and account owners at genesis before accepting either signature.

On each bank the two owners simultaneously submitted their own redemption. The first owner also submitted an independently signed duplicate. Both legitimate awards credited 40 funded atoms and the duplicate failed with 6012. The release of each reserve matched the credit exactly in finalized block order. On each bank, only the two margin accounts, registry, historical generation and cash ledger changed financial data. Every other captured account matched its original bytes, including the token vault and open positions. The native comparison records the reserve-to-cash reallocation and grants no new withdrawal rights.

The two independent owners shared three writable accounts, the global cash ledger, registry and generation. All three transactions in each of the three bursts landed in one slot on one worker, with three assignments and zero client retries. Successful redeems took 9,440 and 9,458 CU. The authenticated duplicate took 7,868 CU. Each transaction occupied 471 bytes with ten accounts and five writable. The three separate burst confirmation intervals were 509, 409 and 306 ms. Observed successful actions per second were 3.93, 4.89 and 6.54. Each observation contains only two successes. Sustained throughput and the benefit of a sharded reserve require larger matched workloads. [Native measurements](native-redemption.json)

```sh
source ops/env.sh
RIVALT_RUN_DIR=.local/gpr-native-source-a RIVALT_GPR_REDEMPTION_SNAPSHOT=1 RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
export RIVALT_AGAVE_VALIDATOR=/path/to/instrumented/solana-test-validator
for run in a b c; do
  RIVALT_GPR_NATIVE_SOURCE=.local/gpr-native-source-a RIVALT_V03_ELF=.local/gpr-elf/rivalt_v03_clearing.so RIVALT_RUN_DIR=".local/gpr-native-redemption-$run" bash ops/v03-native-pages.sh
done
python3 -B research/gpr/native_redemption_report.py .local/gpr-native-redemption-{a,b,c}
```

### GPR-3 · Mixed eligible and losing positions

The owner selected identical economic eligibility for common-mark paired and proportional reduction. The exact reference now shares the healthy, nonnegative-open-profit filter between the two arms. The paired pilot still requires a full-size match. The proportional arm sums eligible lots across counterparties, freezes the whole-lot allocation, and handles an insufficient cohort through fallback.

In the owner's two-lot example, the broader experimental oracle closes one lot from Alice and one from Bob, crystallizing one atom of Bob's debt. Under the selected rule, Alice closes two, Bob retains both losing lots, and his funded balance and generation are preserved. The eighteen separate long/short runs include empty and partially sufficient cohorts. When the approved cohort has only one lot against two required, an unavailable classical pair leaves the deficit and every position intact. With a funded receiver and three atoms of insurance, the existing takeover actually transfers both lots and consumes three atoms. These are independent ledger transitions. [Mixed economic cases](mixed-exposure.json)

An opt-in `research-gpr-preview` binary reads the complete five-source registry, verifies the current bankrupt source and uses the same health and open-trading-PnL predicate as the signed paired candidate. It emits the required size, eligible denominator, explicit fallback flag and planned whole lots by canonical ordinal. It accepts reversed witness order, refuses a missing source or stale observation, and compares all watched financial bytes before and after. The inspection is read-only. An independent finalized log decoder checked its output and the separate signed financial actions on each fresh ledger.

| Signed book | Required / eligible lots | Planned result | Planner CU |
|---|---:|---|---:|
| Two eligible one-lot longs | 1 / 2 | First eligible ordinal wins the remainder | 39,403 |
| Earlier long has an open loss | 1 / 1 | Later eligible ordinal receives the lot | 33,755 |
| Losing long and one eligible long | 2 / 1 | Zero planned closes, fallback required | 32,184 |

All used 15 total accounts with only the transaction fee payer writable. The three runs audited 43, 47 and 37 financial action boundaries. In the first two, the separately signed paired closure completed and 80 atoms were redeemed and withdrawn. In the third, the existing full-pair fallback refused and the two-lot short and 120-atom deficit remained outstanding. PostgreSQL replay recorded no financial posting in that case. These measurements exclude the position and tick writes a financial proportional instruction would require. [Signed evidence](signed-proportional-preview.json)

```sh
source ops/env.sh
cargo build-sbf --manifest-path programs/clearing/Cargo.toml --tools-version v1.52 --arch v0 --sbf-out-dir "$PWD/.local/gpr-preview-elf" --features research-gpr-preview -- --locked
RIVALT_RUN_DIR=.local/gpr-preview-tie-b RIVALT_GPR_PREVIEW=1 RIVALT_GPR_MARK_PAIR=1 RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
for scenario in skip shortfall; do
  RIVALT_RUN_DIR=".local/gpr-preview-$scenario-b" RIVALT_GPR_LOSS_CASE="$scenario" RIVALT_GPR_PREVIEW=1 RIVALT_GPR_MARK_PAIR=1 RIVALT_GPR_QUALIFY=1 bash ops/qualify-local.sh
done
python3 -B research/gpr/proportional_preview_report.py .local/gpr-preview-{tie,skip,shortfall}-b | cmp - research/gpr/signed-proportional-preview.json
python3 -B research/gpr/mixed_exposure.py | cmp - research/gpr/mixed-exposure.json
pnpm typecheck
pnpm test:financial
pnpm idl:check
```


### GPR-1 · Streaming an owner-level award budget

The first canonical pass establishes gross flat face and debt. The second pass revisits each registered source and updates a program-owned accumulator keyed by this run and its verified owner. Let `G` be gross face, `S` the available funding, and `f` the owner's cumulative face in internal units. For each source, replace the previous quotient and remainder of `f*S/G` with the new ones. The final instruction divides the sum of owner remainders by `G` to derive market dust, and separately checks that assigned rights plus dust equal `S`. The checked implementation uses u64 internal amounts and u128 products. Inputs outside those bounds are refused. It covers free, flat trader claims. Committed capital, mixed lockups and receipt principal still require their own ownership and release checks.

| Signed trial | Five positions | Eight positions |
|---|---:|---:|
| Final budget check CU | 8,598 | 8,694 |
| Final bytes / total accounts / writable | 390 / 11 / 2 | 390 / 11 / 2 |
| Both passes, owner records, final check and cleanup | 21 transactions, 110,889 CU | 25 transactions, 152,002 CU |
| Separate financial seal CU / writable | 27,009 / 10 | 35,618 / 13 |

Both trials used the local eight-slot registry. Its deserialization still depends on the number of members. The check writes its own completion flag. Its other writable account is the fee payer. Each trial reclaimed the rent for the budget and its owner records. Wire size, loaded-account measurements and lifecycle costs are in the [signed results](signed-streaming-budget.json).

The third signed book opened and closed three lots. Alice earned 50 atoms in each of two positions and Bob earned 51 in one. The exhausted maker had paid 80 atoms. At the 80/151 ratio, Alice earned 52,980,132,450,331 internal units and Bob earned 27,019,867,549,668. Combining Alice's two positions before rounding preserved one internal unit for her. The owner remainders independently funded one unit of market dust. The existing exact-whole-atom financial seal refused the book, the 80 funded atoms stayed in the pool and finalized replay produced zero payment postings.

The signed trials also expose a snapshot limitation. A changed source between visits made the two digests disagree. Moving one funded atom from an otherwise empty position **after both passes**, before the fixed-account check, left those two historical digests equal. The check completed and the actual financial seal rejected the change. That transfer preserves the projected awards in this example. It also demonstrates that matching historical digests cannot certify current source bytes. The check grants no authority to reserve funds, pay a claimant or reopen a market. A candidate with immutable economic snapshots or comprehensive source-writer invalidation must qualify against this trace before it can replace the financial seal.

The independent rational ledger checked 486 ordered and split-owner books, with custody and journal audits at each step. A separate host test streamed 100,000 flat rows belonging to 50,000 owners. A bounded Kani proof at `G=10, S=7` passed 102 checks and all three feasibility covers, including a whole-unit carry across an owner's sources. The signed workload used local Surfpool RPC/WS, replicated PostgreSQL projections and a fresh ledger for each book. These runs measure individual transactions and lifecycle work. Native scheduling and large-market financial finalization remain open.

```sh
source ops/env.sh
cargo test --locked --manifest-path research/gpr/reference/Cargo.toml
kani --target-dir .local/gpr-budget-proof research/gpr/reference/src/stream_budget.rs
cargo build-sbf --manifest-path programs/clearing/Cargo.toml --tools-version v1.52 --arch v0 --sbf-out-dir .local/gpr-budget-elf --features research-gpr-budget -- --locked
export RIVALT_GPR_BUDGET=1 RIVALT_GPR_CENSUS=1 RIVALT_GPR_QUALIFY=1
RIVALT_RUN_DIR=.local/gpr-budget-five-b RIVALT_RPC_PORT=20611 RIVALT_WS_PORT=20612 RIVALT_PG_PORT=20613 bash ops/qualify-local.sh
RIVALT_RUN_DIR=.local/gpr-budget-eight RIVALT_RPC_PORT=20621 RIVALT_WS_PORT=20622 RIVALT_PG_PORT=20623 RIVALT_GPR_FULL_REGISTRY=1 bash ops/qualify-local.sh
RIVALT_RUN_DIR=.local/gpr-budget-fraction-c RIVALT_RPC_PORT=20631 RIVALT_WS_PORT=20632 RIVALT_PG_PORT=20633 RIVALT_GPR_BUDGET_FRACTION=1 bash ops/qualify-local.sh
python3 -B research/gpr/stream_budget_report.py .local/gpr-budget-{five-b,eight,fraction-c} | cmp - research/gpr/signed-streaming-budget.json
```

### GPR-2 · Claim discovery against verified pagination

For an isolated unencumbered source let `Y = P − F` and `Z = B − u_trading − u_funding − J`. The positive claim is the positive part of `qY − Z`. The unfunded deficit is the negative part of `qY − (Z − c)`. The off-chain index maintains sums of quantity and intercept separately by side and signed floor bucket. It evaluates individual members when the valuation lies inside a bucket, and keeps separate positive and negative counters for flat rows. A funding-first cutoff can change both the claim and the pool. With 20 cash, 100 open gain and 20 due funding, the raw index shows 80. Collecting funding first leaves 100 of eligible face and adds 20 to the pool. Receipt principal, shared cross cash and encumbrances require their own verified processing.

| 100,000 sources at fixed exposure and deficit | Occupied claim buckets | Individual claim reads | Direct scan / index, median µs |
|---|---:|---:|---:|
| Homogeneous | 4 | 0 | 17,395 / 4 |
| All at the boundary | 2 | 100,000 | 17,180 / 14,114 |
| Mostly flat | 2 | 2 | 16,216 / 3 |
| Sparse | 1,266 | 0 | 16,664 / 218 |

Three host samples per book, 100 to 100,000 sources. Timings exclude building and maintaining the index. At both signed sizes the captured rows matched the independent scan through five openings and five closes. At five sources the first canonical pass and financial seal still required four transactions and 49,920 CU. At eight they required five and 70,948 CU. Both controls used the same ELF, signed workload and final account sets. This was passive off-chain discovery. Its projected updates required no on-chain claim pages. The measured recovery saving was zero transactions and zero CU. Keep it as a research/discovery tool. [Host sweeps](claim-index-host.json) · [Signed replay](claim-index-signed.json)

Two bounded Kani harnesses checked the signed claim/equity coordinate and collectible identity over zero and ±1/±2 lots, eight-bit financial components widened to i32, and width-four homogeneous intervals for two same-side positions. All five reachability covers passed, including a mixed bucket whose net is zero. The Rust cutoff ledger also tested the same owner's two isolated sources with opposite obligations. Source A's default stayed with A. The two eligible claimants received one atom each.

```sh
source ops/env.sh
cargo test --locked --manifest-path research/gpr/reference/Cargo.toml
kani --target-dir .local/gpr-claim-proof-b research/gpr/reference/src/claim_keys_proof.rs
python3 -B research/gpr/claim_index_report.py --sweep
export RIVALT_GPR_INDEX_CAPTURE=1 RIVALT_GPR_CENSUS=1 RIVALT_GPR_BUDGET=1 RIVALT_GPR_QUALIFY=1
RIVALT_RUN_DIR=.local/gpr-index-five RIVALT_RPC_PORT=20721 RIVALT_WS_PORT=20722 RIVALT_PG_PORT=20723 bash ops/qualify-local.sh
RIVALT_RUN_DIR=.local/gpr-index-eight RIVALT_RPC_PORT=20731 RIVALT_WS_PORT=20732 RIVALT_PG_PORT=20733 RIVALT_GPR_FULL_REGISTRY=1 bash ops/qualify-local.sh
python3 -B research/gpr/claim_index_report.py --signed .local/gpr-index-five .local/gpr-budget-five-b .local/gpr-index-eight .local/gpr-budget-eight | cmp - research/gpr/claim-index-signed.json
```
