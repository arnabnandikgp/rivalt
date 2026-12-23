# Evidence and reproduction

The research target is **time to safely resume a limited matched trade with independently funded inventory**. A secondary measurement includes moving deferred history to its owners. Neither measurement represents a production end-to-end latency guarantee.

## Pinned inputs

- Main `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`, tree `208e9415b716011353d260a4f0b32c288fdf2de6`. The first [selection record](https://github.com/arnabnandikgp/rivalt/blob/de122255/research/gpr/selection.md) used release `a668ef58` and a different wire format. Its reported CU is historical. No research stack is imported.
- Local, standalone SBF test bank. Rust 1.97.1 host, Kani 0.68.0 with CBMC 6.11.0, Python 3.15.3, Node 24.22.0. The experiment links `rivalt-v03-core` 0.3.0 with `unified` and 10¹² internal units per token atom. [Locked dependencies](Cargo.lock). SBF tools v1.52, cargo-build-sbf 4.1.0, SBF instruction architecture v0. All **transactions** use v1 and inline accounts via the [canonical compiler](../../packages/sdk/src/canonical-transport.ts).
- Program `6QGxNcHW3vsNrdd9hE4tcgBaQw3Vfa2z2ciGztkDi6MJ`, ELF SHA-256 `0ffb9246e14ea91243e2e6b081e11e06b881e5687545f8da9b44441e95cad62a`. Native Agave 4.2.2 `c9c6f328` local instrumented validator, fresh genesis, verified executable bytes. [Native small runs](evidence/native.json) and [larger runs](evidence/native-large.json). [Signed LiteSVM 1.6.1](evidence/svm.json). These are local tests, with no public deployment or paid services.
- Test keys are deterministic and have no use outside the disposable local ledger. Market, exact account layouts, source rows, initial counters, wallet records, oracle state, mint, vault and token accounts are preloaded. New matches, fees, the takeover, debt collection, seal, materialization and SPL transfers execute through signed instructions. The fixture never changes a balance out of band after initialization. No claimed measurement of prior deposits, account creation, keeper discovery, owner registration, production account authentication, live prices or normal JIT routing.

## What the bank actually does

[bank.ts](bank.ts) holds the complete account encoder, independent byte-level audit, test inputs and v1 harness. [src/bank.rs](src/bank.rs) implements this fixed instruction surface. Default build has no entry point. No dependency from production workspaces.

| Opcode | Authenticated inputs | Committed effects |
|---|---|---|
| 1 | Synthetic current market, debtor, registered receiver, stripe | Verify negative equity and funded acceptance, actual signed takeover, collect, retain debt, gate snapshot |
| 2 | Read-only capture market, canonical stripe and distinct eligible sources | Prepare positions at cutoff, collect real cash, separate face, decrement outstanding work |
| 3 | Market and all four stripes in canonical order | Complete the proof, freeze ratio, reserve, extinguish old debt and impair old face semantically |
| 4 | Market with source and wallet pairs | Activate once per source, refresh W and tick, attach eligible rights or preserve the close condition |
| 5 | Two positions and same owner signature | Move a free atom while normal, used to exercise the late-cure race |
| 6 | Market, wallet, claimant, vault, destination, reserve authority, SPL Token | Signed whole-atom transfer to claimant, retain representable fraction |
| 7, 8 | Two financial sources, one fee stripe and both signatures, expected phase, direction and optional wallet | One-lot matched entry or voluntary full close at fixture mark, charge the first side's aggregate fee, update post-fill risk and release closed historical face |

Each one-time market has n nonnegative flat rows, m additional open lots, and eight fixed accounts. The fixed accounts cover the distressed source, committed receiver, opposite, a collectible flat debt of 3, two initial and two fresh match participants. Alice holds two eligible flat sources. A normal signed pair creates two more live positions before verification. The second pair enters after reopening and before Alice's payment. The original opposite later voluntarily closes its entire lot against the receiver. Both winners use real token transfers. The m other holders stay invested. Their locked awards are materialized but unredeemed. All unwithdrawn whole and fractional balances stay protected in the fixture.

The dense control requires every source. The debt candidate excludes flat nonnegative rows. The band candidate can exclude an additional subset of open holders. The comparison uses identical economic books, controlled transaction shapes and the same executable. We sent up to 24 sources per capture and 18 source and wallet pairs per materialization. These are fixture packing choices. Distinct signer and PDA addresses can affect CU.

## Results

| Native variable population | Strategy | Through reopening, successful tx / CU | Reopening interval in local slots | All successful fixture tx / CU | Intentional refusals / CU |
|---|---|---:|---:|---:|---:|
| 64 flat | All | 7 / 486,366 | 15 | 19 / 787,826 | 19 / 122,266 |
| 64 flat | Debt | 7 / 160,027 | 16 | 19 / 462,139 | 20 / 118,616 |
| 64 open | Debt | 10 / 1,819,793 | 19 | 19 / 1,936,382 | 20 / 118,615 |
| 64 open | Band | 7 / 165,398 | 16 | 20 / 1,164,210 | 20 / 151,820 |
| 1,500 flat | All | 67 / 7,693,439 | 75 | 159 / 12,230,688 | 19 / 122,266 |
| 1,500 flat | Debt | 7 / 160,028 | 16 | 99 / 4,775,473 | 20 / 118,616 |
| 1,500 open | Debt | 150 / 39,176,629 | 159 | 159 / 39,299,219 | 20 / 130,615 |
| 1,500 open | Band | 7 / 165,398 | 16 | 100 / 20,510,387 | 20 / 121,820 |

Slot span runs from successful takeover to the last mandatory risk refresh. It includes intervening negative controls, local client reads and full audits. The client submits sequentially. One trial per cell, no saturation, TPS, lock-contention or reliable latency quantiles. A 64-flat run saved CU with no slot benefit. Counters are writable, and concurrent touches of a common stripe can contend. Charges and release use a single reserve. No claim of parallel redemption.

In the large open band case the transfer used 37,608 CU, the four capture calls used 6,540, 18,272, 34,610 and 23,396, the seal used 3,641 and the mandatory refresh used 41,331. The seal always named seven accounts, two writable including the payer, and used 356 bytes. The maximum successful transaction over the four large fixtures used 39 keys by count, 1,412 bytes by size and 380,584 CU by compute. Per-transaction keys, writable counts, errors, CU, bytes, signatures and slots are in the native files. Deferred visits substantially reduce the initial savings. Relative to their controls the two large fixtures saved about 38% and 37% of successful transaction count respectively over the whole workload. Neither clears the original 50% lifecycle transaction target. The band case also falls short of the 50% lifecycle CU target.

**Counterexamples.** With 64 open positions at 102, beyond the example range, the LiteSVM band path used 1,894,602 CU to reopen versus 1,820,097 for individual processing. With nonzero funding and a 41-atom trading loss the bank collected one funding atom from an open winner first, protected the remaining open gain and fixed 83/123. Every open position required review. A market full of debtors, unsettled cross portfolios or mixed capital locks can still require linear work. Fast-path hits on synthetic books say nothing about their incidence in real trading.

## Checks and evidence quality

- Native executions totaled 752 unique finalized signatures, 594 successes and 158 expected refusals. LiteSVM covered 16 books with 734 successful transactions and 316 expected refusals. For every shared case the measured CU, shape, labels and errors match. Signed wire bytes are compared to finalized RPC bytes. The test reads written accounts after each transaction, rechecks every modeled position and wallet against cached unaffected accounts and rereads the complete bank at finality. Rejected transactions must leave every touched financial account byte-identical. Network fees are separate.
- Negative controls include a cured borrower, substituted receiver, rollback after takeover, omitted debtor, wrong and duplicated stripe, duplicate source, passive substitution, blocked late transfer, failure after seal, repeated seal, stale risk, unconverted old credit, duplicate conversion, locked profit, unauthorized claimant, substituted token destination, rollback after token CPI and repeated withdrawal. The 41-atom loss test cures with 40 separate one-atom movements in one signed transaction.
- [Independent full traversal](reference.py) sums actual eligible faces and uses rational arithmetic. [Differential runner](verify.py) compares 73,952 Rust outputs, including wide products, 2,500 books, exact cross health and aggregate market-ID collection. [Output](evidence/verification.json). The 15 population arrays are [percent open, percent paired clean among open, rows needing debt review, rows after sign certificate, G, R] for 100,000 generated rows plus a separate debtor. These are host visit counts. The [direct Rust controls](tests/compat.rs) cover both transfer directions, refusal without insurance, full funded insurance, ADL, receipt normalization, protected refunds and an illustrative partial close, addition and reversal.
- The 125,000 synthetic tick cases had 47,630 actual nonpositive adjusted surpluses. An uncorrected old-key check missed 8,143. The bound flagged all true breaches, with 2,234 extra candidates. These counts describe that seeded sample. Exact checks remain mandatory.
- [Kani](evidence/kani.txt) passed four harnesses and nine covers. The count lemma assumes distinct valid visits and three signed i8 stripes. The denominator lemma uses u16 totals and draw ≤ loss. Split rounding uses G=31, S=17, two faces from 1 to 15 and unwind 1 for the non-overflow branch. The tick lemma uses q=±1, ρ=2/3, width 4, X,Y,W from −8 to 7 and c from 0 to 15. Its quotient is characterized by the Euclidean remainder. The broader bit-vector trial was interrupted for runtime. No general proof of the u128 slow path, source completeness in real clearing, or actual page traversal.
- Main's `pnpm test:financial` passed 68 Python tests, 13,540 Rust comparisons over 2,880 actions with 347 explicit refusals, and the 19,200-bundle fee differential. These control tests cannot qualify a new release feature.

## Reproduction

Use the repository's [local tools](../../docs/operations/local-development.md), a frozen pnpm workspace install and a writable local build directory. The experiment imports only already pinned JS dependencies from the RPC test package. Use a relative test dependency link if one does not already exist.

```sh
source ops/env.sh
pnpm test:financial
export PATH="$PWD/.tools/kani/bin:$PATH"
cd research/gpr2
test -e node_modules || ln -s ../../tests/rpc-contract/node_modules node_modules
cargo fmt --check
cargo test --locked --features bank
cargo clippy --locked --all-targets --features bank -- -D warnings
cargo build --locked --bin check
python3 -B reference.py | cmp - evidence/oracle.json
python3 -B verify.py | cmp - evidence/verification.json
cargo kani --lib
../../node_modules/.bin/tsc --noEmit --skipLibCheck --strict --target es2023 --module esnext --moduleResolution bundler --types node bank.ts
bash build.sh
node --import tsx bank.ts svm
cmp target/svm.json evidence/svm.json
python3 -B summarize.py
```

Use the instrumented local Agave 4.2.2 validator documented by the [existing harness](../../ops/v03-native-pages.sh). Each command creates a new ledger under ignored `target/` and stops only its own validator.

```sh
export RIVALT_AGAVE_VALIDATOR=/absolute/path/to/solana-test-validator
bash native.sh
GPR_SIZE=1500 GPR_PORT=21681 bash native.sh
```

The harness prints each new report path. Native signatures and slot spans change. To compare a new run, use its two rpc.json files as native.json and native-large.json in a scratch copy of the evidence directory and run summarize.py from its parent. Neither a public endpoint nor a mainnet key is required.

## Resource priority and mixed inventory extension

The original population bank remains byte-identical. The [second standalone crate](extension) links the lab math with the entrypoint disabled and provides a separate feature-gated entrypoint. Its only dependencies are local code and the locked Solana, Borsh and SPL components. Program `6KVaP6kVMaEDM7MhyUhAGnakp9LGea8DndJccopbRg13`, ELF SHA-256 `ba84db8d7089669aa936cdeca7a22c0af09ef302943c81ca094eed694070cd0a`. Same tools, transaction domain and local runtime as above.

- [Finalized Agave](evidence/waterfall-native.json) and [LiteSVM](evidence/waterfall.json) each executed 120 signed v1 transactions in 12 separate synthetic cases. 40 successes, 80 intentional refusals. The [runner](waterfall.ts) checks identical wire, errors, consumed CU and book plus vault bytes at confirmation and reads finalized state again. In RPC mode the mirror verifies signatures while Agave validates the RPC blockhash. Standalone LiteSVM verifies its own local blockhash. Across the two programs the tracked native files have 872 unique finalized signatures, 634 successes and 238 expected refusals.
- Eight successful position transfers including dry, fully insured and partially insured cases used 42,255–56,339 CU. Two sweeps used 12,192 each. Five small seals used 5,384–5,545. Twenty-five subsequent signed matches used 27,962–33,628. One run per case. Refusals include a swapped fund, missing sweep, replay, excess capacity demand, rollback after SPL transfer, owner substitution, displaced sequence, already-covered debt, possible full ADL pair, insufficient receiver, regressing epoch and unbacked insurance. The [resource cases](RESOURCES.md) describe the policies and the [attribution tests](MIXED.md) cover the remaining locked entitlement.
- This book hardcodes the common price at 100, funding at zero, three non-distressed participants with 1,000 atoms each, and ordinary post-rebase trades at the mark. It stores four pending balances **inside the book**. It does not authenticate four release fee accounts, perform JIT, rewrite risk pages, execute a privileged ADL, withdraw a partially released amount or concurrently mutate the funding epoch. It validates eligibility, uses actual matched financial transitions and real verified SPL transfers between two PDA-controlled accounts. It encodes the pre-cutoff basis through loss and signed lots, and encodes post-cutoff basis through signed lots at the fixed mark. The credited right is cumulative and remains backed inside settlement.
- [Bounded Kani](evidence/insurance-kani.txt) checked release drawable capacity for u8 funded balances, surplus, limit, spent and refund units with spent ≤ limit. It checks the same epoch, a later epoch and rejection of a prior epoch. Three non-vacuous covers. The proof does not cover phase transitions or account authentication.
- [Two-market test](evidence/portfolio.json) compares 22,011 collection, denominator and proportional award outputs with integer reference calculations. [Exact mixed tests](evidence/mixed.json) and [interval comparison](evidence/envelope.json) use independent Python fractions. The exact trial compares every accepted step, verifies that overflow refusals concern additions only and leaves the refused position unchanged. The interval trial replays desired quantities even after exact storage fails. The separate constructed counterexample is excluded from the metrics labeled original.

Run these commands in `research/gpr2` after the population build and local setup above.

```sh
python3 -B portfolio.py | cmp - evidence/portfolio.json
cd extension
cargo fmt --check
cargo test --locked --features bank
cargo clippy --locked --all-targets --features bank -- -D warnings
cargo build --locked --bins
cargo kani --lib
cargo build-sbf --arch v0 --tools-version v1.52 --features bank -- --locked --lib
shasum -a 256 target/deploy/rivalt_gpr2_extension.so
cd ..
python3 -B mixed.py | cmp - evidence/mixed.json
python3 -B envelope.py | cmp - evidence/envelope.json
../../node_modules/.bin/tsc --noEmit --skipLibCheck --strict --target es2023 --module esnext --moduleResolution bundler --types node bank.ts waterfall.ts
node --import tsx waterfall.ts
cmp target/waterfall.json evidence/waterfall.json
GPR_PORT=21881 bash native.sh waterfall
python3 -B summarize.py
```

For a fresh native comparison use the final new rpc.json as waterfall-native.json in the same scratch evidence set. The checked-in summary reads the committed evidence by default. All fixture setup is local. No program or account was deployed to a public cluster.
