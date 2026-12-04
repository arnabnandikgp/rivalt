# GPR selection for Rivalt v0.3

**Retain release A for clearing. Keep proportional recovery as a gated research implementation.** Two owners with equal 50-atom claims each received 40 from an 80-atom pool in signed clearing. The independent ledger reproduced both redemption orders. A separately backed trade executed in the same market while a historical award was outstanding. The decisive limit is financial finalization. The signed program requires every source writable at seal, accepts at most eight, and covers a restricted class of flat claims. A larger market with a mixture of isolated accounts, committed lanes, receipts and cross accounts cannot use that path. [Signed payments](flat-generation.json) · [Capacity control](full-registry-cutoff.json)

This is the GPR-4 research recommendation for review. No production activation or migration accompanies it. Release A is pinned at `a668ef58`. A verified default can still remain pending on A when insurance and eligible opposite exposure are insufficient. Keeping A preserves that known limitation. [Baseline](baseline.json)

## What the evidence changes

| Experiment | Result | Selection |
|---|---|---|
| Fixed proportional payment | Five- and eight-source signed books paid 80 against 100, with exclusive custody and finalized replay. A second default left the first reserve intact and a BTC-only trader withdrew 98 during ETH recovery. The 80/151 fractional book computed the owner budgets and dust, then correctly refused the unsupported financial seal. [Overlapping cohorts](overlapping-generations.json) · [Fractional book](signed-streaming-budget.json) | Keep the economic rule, ownership tests and signed pilot. Leave broader settlement disabled. |
| Complete financial cutoff | The signed fixed-account budget used 11 accounts at both populations. A source's cash could change after both historical passes while their digests still matched. That particular transfer preserved awards. The actual financial seal reread the source and refused. A separate guarded host model allows the neutral transfer, rejects a newly funded debtor even when the pool is unchanged, and prevents spending a raw old face after the generation switch. It passed 18 mutation interleavings and 30 owner/order comparisons. [Signed controls](signed-streaming-budget.json) · [Host revision model](guarded-seal.json) | A paid seal needs complete source coverage and exclusive backing under real instruction writers. The two-pass budget remains a diagnostic. |
| Claim-key indexing | At 100,000 sources, homogeneous buckets needed zero individual claim reads. One mixed boundary needed all 100,000. Across the two signed populations, passive indexed discovery saved zero verified transactions and zero CU. The index also distinguishes raw signed gains from post-funding eligible face. [Host](claim-index-host.json) · [Signed](claim-index-signed.json) | Keep off-chain discovery. No on-chain index or additional writable destination pages. |
| Uninsured funded receiver | In each direction the independent model transferred one bankrupt lot at the mark. The receiver kept its 100 funded atoms, the opposing hedge stayed open, and the debtor contributed one atom. The two-atom historical gain received a one-atom locked award. A real matched close unlocked payment. Release A refused the uninsured takeover. [Input books](uninsured-receiver.json) · [Exact redemption](reference/src/tests.rs) | Preserve this as a separate candidate for exposure transfer. It needs its own signed transfer, custody and risk-tick qualification. |
| Classical and common-mark pairs | Classical ADL charged the current opposing profit when eligible. The signed common-mark pair could also use a zero-profit hedge. Canonical selection concentrated forced closure at the earliest eligible ordinal. In the twelve-book control, choice of counterparty changed the timing of the recovery payment. [Selection incidence](selection-incidence.json) · [Signed controls](signed-mark-selection.json) | Retain classical ADL. Keep the alternative inside the research gate. |
| Whole-generation closure | With one bankrupt lot and 49 matched healthy lots on each side, the whole-generation close removed 99 healthy lots. A targeted reduction removed one. In the 100,000-position host book, the full close removed 99,999 healthy positions. In a separate 100-market host book, 99 other markets traded, crossed a funding boundary and allowed withdrawal during the default. The model rejected a second closure after a funded takeover. It also retired affected pending orders, released their reservations and preserved the BTC order. [Economic cases](generation-close.json) · [Distinct positions](generation-population.json) | Reject routine full-market closure. The experiment grants no emergency authority to close healthy users. |
| Proportional exposure and carry | Eager largest remainder assigned the required whole lots. A shared factor alone could not select the one losing its hedge among equal one-lot positions. Reapportioning after each batch changed `[1,1]` into `[0,2]` in one two-lot case. The signed planner measured discovery and eligibility. The exactly divisible factor worked within the tested subset. [Incidence and costs](proportional-scale.json) · [Signed planner](signed-proportional-preview.json) · [Divisible controls](divisible-factor.json) | Retain eager arithmetic as the oracle. Defer multi-source financial execution, the general lazy factor and continuous generation carry. |

## Financial boundary

Collect available cash for due funding within the originating isolated account first. Offset any remaining funding debt against historical gains inside that account. Then combine surviving eligible entitlements by wallet for rounding once per generation. In the approved case one Alice account owes two, a second is owed two, Bob is owed two, and the pool contains two. The first account goes through default resolution. Alice and Bob each receive one. Splitting Alice's positive face over two differently locked sources preserves her unit and its release conditions. The isolated-source import rejects an omitted, duplicate or unprepared source. The GPR Rust ledger and the new guarded host experiment independently exercise this boundary. [Approved decisions](../../docs/DECISIONS.md) · [Isolated source import](reference/src/census.rs)

The guarded host model covers one already-flat, isolated, unencumbered generation. Its final step consumes the stored scan terms, rechecks the exhausted debtor, moves actual pool money into awards and dust, and retires old face through its generation. The independent audit traverses the entire book after financial mutations. Every modeled writer that can change eligibility must advance the authoritative revision. Existing v0.3 instruction families have no such comprehensive revision contract. Multiple live generations, new exposure, taker/maker entry points, cross cash, funded principal and insurance refunds would each need a guarded adapter. The source-cash cure is an explicit same-owner transfer in the model. It demonstrates the required invalidation before collection. [Reference implementation](guarded_seal.py)

## Signed recovery clocks

| From verified default and collection | Five sources | Eight sources |
|---|---:|---:|
| Financial seal, local slots / block seconds | 199 / 10 | 226 / 11 |
| First successful new same-market fill | 219 / 11 | 247 / 12 |
| Final historical payment | 250 / 13 | 278 / 14 |
| Submitted through final payment, including refusals | 122 | 133 |
| Committed transactions / committed CU | 98 / 1,084,851 | 109 / 1,202,622 |

The last voluntary exposure close preceded the default gate in both books. These Surfpool intervals include lookup tables, tick-page setup, cash moves, negative controls, provisional budget checks, cleanup and unrelated test actions. The 80/151 book retained the pool and produced zero payment postings. Its reopen and last-payment times are undefined. [Finalized lifecycle report](lifecycle.json)

## Ordinary execution on native Agave

Each of three fresh Agave 4.2.2 banks ran eight two-trader bursts. The traders paid their own transaction fees and used different funded maker lanes. Each opened through current JIT selection and closed by explicit route, four times. All 48 fills confirmed and finalized. The harness checked funded trader cash, maker and trader exposure, realized trading claims and the three market laws after every burst. The scheduler trace recorded actual assignments.

| Per local bank | Release A | Research binary, ordinary market | Same binary, registered market |
|---|---:|---:|---:|
| Successful fills | 16 | 16 | 16 |
| Median successful fills/s across bursts | 3.96 | 4.45 | 3.97 |
| p95 signed-to-confirmed ms | 609 | 516 | 605 |
| Median JIT CU | 146,694.5 | 146,736.5 | 149,064.5 |
| Accounts per fill / writable | 31 / 17 | 31 / 17 | 32 / 17 |

Every pair shared six writable accounts and ran on one scheduler worker, with zero reassignments or client retries. The registry was read-only and added two transaction bytes to the matched fills. A preliminary release run received `QuoteUnavailable` at landing during its fifth burst after a successful simulation. The three reported runs republished the 100-atom mark and both maker quotes before each burst and reused prepared lookup tables. Quote renewal and preparation were outside the timed interval. These short samples characterize wire cost and observed locking. They cannot establish sustained throughput or a venue-wide p95 SLO. [Per-transaction measurements](normal-native.json)

## Decisions against the handoff

| GPR ADR | Disposition and evidence |
|---|---|
| 01 · Exposure fallback | Keep the funded backstop, insurance and classical ADL in release A. Sole losing opposites or insufficient capacity can leave a case pending. Experimental common-mark pairing changes whose hedge closes. [Signed adverse books](signed-losing-opposites.json) |
| 02 · Claim index | Keep exact coordinates and flat counters off-chain. The verified transaction saving was zero in the signed comparison. On-chain write contention and JIT destination preparation for a hypothetical claim index are unmeasured. [Discovery](claim-index-signed.json) |
| 03 · Completeness | Use canonical verification and atomic rereads in the bounded pilot. Reject two historical digests as authority for final payment. A revision-tracked host model supplies a test oracle for a future writer contract. [Budget](signed-streaming-budget.json) |
| 04 · Cutoff and continuation | Freeze historical value at authenticated price and funding. Permit fresh independent traffic only inside the qualified signed pilot. Keep open historical gains locked until real closure. A general carry would need every live reader, stale order and risk certificate to resolve the old generation. [Open-gain controls](reference/src/tests.rs) |
| 05 · Reserve sharding | Retain one exclusive reserve in the pilot. Three native redemption races serialized on three shared writable accounts. Both owners received 40 every time and each duplicate failed. Sharding requires a backed allocation per shard and a larger matched scheduler trial. [Native redemptions](native-redemption.json) |
| 06 · Categories and eligibility | Apply the approved funding-first, source-local debt rule and protect funded principal. Historical open profit retains its close condition. [Financial decisions](../../docs/DECISIONS.md) |
| 07 · Discrete units | Round once per owner and generation, retain the applicable capital locks and journal final unrepresentable residue to market dust. For the exposure experiment use canonical largest remainder on one frozen plan. [Award comparison](signed-streaming-budget.json) · [Whole-lot comparison](proportional-scale.json) |
| 08 · Shared cash | Keep v0.3 market-ID priority, aggregate rounding and scoped holds. The host reference repriced a flat ETH claim in BTC portfolio health. A general signed GPR cross-account adapter remains unqualified. [Reference cases](reference/src/tests.rs) |
| 09 · Emergency rights | Preserve present release authority and the scoped pending state. Full-generation closure stays a host comparator. The model refuses an additional close once a backstop has taken exposure. [Emergency controls](generation-close.json) |
| 10 · History and migration | Preserve generation-specific reserves and claimant authorization. Two overlapping signed generations qualified within the pilot. Long-lived compaction, pruning unclaimed rights and reinterpretation of existing balances have no migration specification. [Overlapping defaults](overlapping-generations.json) |

## Acceptance and reconsideration

| Gates | Evidence and remaining boundary |
|---|---|
| GR-I01–I04, I14–I15 | Release containment, signed isolated census, correct small-book denominator and actual reserve transfers. Eight-source hard limit. Cross portfolios, receipt-complete registration and a bounded financial commit across real writers remain open. |
| GR-I05–I09 | Exact rational cutoff, owner rounding and cumulative redemption, committed residual locks, independent journals, open-gain restrictions and two signed cohorts. Fractional signed *payment* and general receipt principal remain outside the financial pilot. |
| GR-I10–I12 | Exact host cross-health and matched exposure, scoped BTC continuity during signed ETH recovery, real paired fills and rejection of stale signed generations. Multi-account proportional writes, mixed portfolio repricing and whole-market order invalidation lack signed financial qualification. |
| GR-I13, I17 | Boundary classification, bounded proofs and matched ordinary one-/two-maker fills. Scheduling observations use native Agave. No on-chain claim-index writes or throughput qualification at venue scale. |
| GR-I16, I18 | Signed finalized replay, overlapping generations and duplicate redemption races. Crash injection after every stage, long-lived historical references and a general lazy integer-lot factor remain open. |

A future adoption review needs a financial seal with a complete, scalable registry, enforceable historical rights, exclusive backing, and signed receipt and cross-margin cases. The highest-value replay is a source change after the last page followed by a seal, fresh fill, historical redemption and actual withdrawal. It should include funding debt in one of two isolated accounts belonging to the same wallet. The current selection makes no SDK, account migration or production rollout necessary.

## Reproduce the selection experiments

Run from the research worktree. The reference commands use synthesized or signed snapshots as identified in each output. The lifecycle comparison consumes the three fresh Surfpool runs documented under the [streaming budget](README.md#gpr-1--streaming-an-owner-level-award-budget). The normal-fill scheduling comparison uses the release and ordinary/registered program artifacts from the [ordinary trading controls](README.md#gpr-1--ordinary-fill-cost-of-the-bounded-registry).

```sh
source ops/env.sh
cargo test --locked --manifest-path research/gpr/reference/Cargo.toml
cargo clippy --locked --manifest-path research/gpr/reference/Cargo.toml --all-targets -- -D warnings
python3 -B research/gpr/guarded_seal.py | cmp - research/gpr/guarded-seal.json
python3 -B research/gpr/generation_close.py | cmp - research/gpr/generation-close.json
python3 -B research/gpr/generation_population.py | cmp - research/gpr/generation-population.json
python3 -B research/gpr/uninsured_receiver.py | cmp - research/gpr/uninsured-receiver.json
python3 -B research/gpr/lifecycle_report.py .local/gpr-budget-{five-b,eight,fraction-c} | cmp - research/gpr/lifecycle.json
```

Start each validator with a fresh output directory. Run the three profiles sequentially and use the instrumented Agave binary from the [scheduler setup](../../tests/performance/agave-4.2.2-scheduler.patch). Each bank verifies the dumped program bytes against its input artifact. The report’s latency and block slots depend on the local run.

```sh
source ops/env.sh
export RIVALT_AGAVE_VALIDATOR=/path/to/instrumented/solana-test-validator
export RIVALT_MAKER_A_ELF=.local/gpr-normal-release-b/maker-a.so
export RIVALT_MAKER_B_ELF=.local/gpr-normal-release-b/maker-b.so
export RIVALT_V03_ORACLE_ELF=.local/gpr-normal-release-b/timed-oracle.so
export RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1 RIVALT_V03_CROSS_SESSIONS=1
export RIVALT_V03_DURABLE_INTENTS=1 RIVALT_GPR_NATIVE_NORMAL=1 RIVALT_GPR_QUALIFY=1 RIVALT_V03_NATIVE_ORDERS=1
export RIVALT_RPC_PORT=20781
for mode in release ordinary registered; do
  RIVALT_GPR_NORMAL="$mode" RIVALT_RUN_DIR=".local/gpr-selection-native-b-$mode" RIVALT_V03_ELF=".local/gpr-normal-$mode-b/clearing.so" bash ops/v03-native-pages.sh
done
python3 -B research/gpr/normal_native_report.py .local/gpr-selection-native-b-{release,ordinary,registered}
```

The release regression ran on a fresh Surfpool ledger with the schema-6 financial artifact, WebSocket confirmations and PostgreSQL replay. It recorded 232 signed transactions in the fill suite and 149 in the durable-order suite. The default and activated Rust workspace runs passed 90 and 92 tests. The independent GPR ledger passed 23 tests, with two opt-in timed workloads. Client tests passed 41 cases. Financial differential testing passed 13,540 Rust comparisons across 2,880 actions and 347 expected refusals. Maker implementations each matched 3,172 independent vectors.

```sh
source ops/env.sh
pnpm generate:check
pnpm typecheck
pnpm test
pnpm test:financial
pnpm test:makers
cargo test --workspace --locked
cargo test --workspace --locked --features local-durable-intents,local-pricing,local-marks
RIVALT_RUN_DIR=.local/gpr-selection-release-check RIVALT_RPC_PORT=21011 RIVALT_WS_PORT=21012 RIVALT_PG_PORT=21013 pnpm qualify:local
```
