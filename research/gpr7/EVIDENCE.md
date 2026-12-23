# Evidence and reproduction

[Decision](README.md) · [Accounting and assumptions](CONTRACT.md) · [Compact native evidence](evidence) · [Verifier](verify.py)

## Source and environment

* Release control `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`. GPR6 base `bad991556cd87c9faa9ee38e9ea6f73faa25ca3a`. GPR7 experiment `4853bb8b650884b965503472bd1b68468e027aa1`. The new [assembler](assemble.py) reuses GPR5's explicit review and receipts, specializing both group directions in [mixed.rs](mixed.rs). The older image and release remain separate controls.
* Disposable genesis-preloaded local banks, schema 7 local-unified with experimental fields in pilots only. Instrumented Agave 4.2.2, c9c6f328, feature set 21b0d33a, validator SHA-256 `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e`. Inline V1 transactions throughout. No lookup tables. The SBF compiler architecture flag is independent of transaction version.
* Verified hashes of reused release and GPR6 images. GPR7 compiled twice with identical program hashes. Clearing hashes in [verify.py](verify.py), full program and validator hashes in each bank file. Research clearing `e32cc6f0903d092b13909ffe28a2857b6458f4a89131fa9b3a37d6c1a2e26248`. Builds produced warnings, with no matched SBF stack error. No fresh loader deployment or production migration tested.
* Node 24.22.0, pnpm 10.23.0, Rust 1.97.1, Python 3.15.3, Kani 0.68.0 and CBMC 6.11.0. Reused local tool and dependency installations. [Signed harness](../../tests/rpc-contract/gpr7.ts), [shared driver](../../tests/rpc-contract/gpr3.ts), [summary extraction](../gpr3/summarize.py). All results are local or synthetic.

## Signed local results

The 500-member runs have identical starting positions, shard distribution, fee, insurance and pre-seal vault balance. All start with an isolated deficit at 90, reject ordinary payment of a real flat gain and allow an independent BTC fill. The mark falls to 88 before the attempted resolution.

| Image | Grouped positions | Finalized burst tx | Labeled observations | Result |
|---|---:|---:|---:|---|
| [Release](evidence/release.json) | 500 | 1,000 | 43 | Insurance insufficient, 6037, 44,525 CU |
| [GPR6](evidence/previous.json) | 500 | 1,000 | 43 | Cross record refused by the earlier isolated review, 6013, 56,413 CU |
| [GPR7](evidence/mixed.json) | 500 | 1,498 | 63 | Mixed takeover, 174,881 CU |
| [GPR7 with capital changes](evidence/wide.json) | 1,500 | 4,498 | 66 | Mixed takeover, 174,933 CU |

Refusal cost measures a different outcome than settlement. The prior image was fed the same extended witness set as the candidate. It cannot process the wallet. The release ran the ordinary insured instruction. The control observations do not exhaust other possible remedies on unrelated books.

* Both candidate transactions used 43 static keys, 25 writable, 1,588 bytes and 2,509,135 simulated loaded bytes. Confirmed latency samples were about 508 and 507 ms. The preceding earned-insurance sweep cost 17,833 CU on each candidate. Reporting the seal separately excludes setup, default observation, fee sweep, later fills, payments and projection.
* In the larger run the active maker moved one atom from its lane to its root under the hold, rejected replay with a stale sequence and recommitted the atom. The successful changes cost 59,240 and 31,419 CU. This was internal capital movement. The host separately exercises deposits and withdrawals.
* On the matched 500 books median long/short fill CU was 155,961 / 157,868 for release, 158,709 / 160,374 for GPR6 and 158,523 / 160,434 for GPR7. The pilot includes census work and a different layout. There is no isolated attribution of the difference to any single feature.
* Omitting BTC risk (6027) or a winning page (6022) failed. A later sweep in the same transaction failed at instruction 1 (6009). The harness compared raw financial, risk, receipt, vault and wallet state with the pre-attempt snapshot before permitting success. The first untouched grouped row stayed byte-identical through the seal.
* A stale fill failed (6023). In a batch of three individual projections, the repeated winner failed at instruction 2 (6023). The receipt and sampled debit matched their pre-transaction bytes, and both accounts subsequently processed successfully. Another repeated winner failed under the later hold. All grouped positions were read from the bank and checked for lots, basis, cash, trading claim, funding and lock. Compact files preserve assertions' inputs and aggregate outcomes rather than full per-holder account dumps.
* The continuing long projected, then bought one more lot at 88. The maker closed at 88, unlocked and claimed its award. After a fall to 55, the receiver's new deficit was recorded. A flat creditor claimed 3 from G1 while G2 stayed pending. At 96 a previously untouched short still projected from 88. The remaining owners processed in reverse order without changing the newer default record, ledger or active cells.
* Serial debit and winner updates cost 22,319 + 25,904 CU (500) and 22,319 + 25,918 (1,500). The remaining 498 / 1,498 projections cost 11,717,977 / 35,294,996 CU. Their median / p95 / p99 / max were 23,019 / 25,920 / 26,261 / 26,602 and 23,019 / 25,918 / 26,600 / 27,964. Each burst shared three writable keys, spanned two slots and recorded assignments to worker 0 only. The harness uses a common payer and writable receipt. Repeated assignments can exceed signature count. These traces do not establish sustained throughput or intrinsic serialization of all projections.
* Lifecycle receipts check signed wire version, WebSocket errors against finalized outcomes and RPC history. Bursts check signatures, confirmations, finalization and scheduler records. No per-burst WebSocket requirement. The first exploratory inputs missed an already attached market on the BTC fill. The second prepared an existing BTC page twice. Both setup runs were excluded. The final fixture supplies the complete peer context and reuses the prepared page. Stopped disposable ledgers were cleared after extraction.

## Host experiments

### Three-market collection and current review

[Market matrix](market.py) and [results](evidence/market.json) reuse [stress books](../gpr5/stress.py) and [Rust remedy checks](../gpr5/control.rs). Total ordinary trader rows per scenario are split as evenly as possible over BTC, ETH and SOL. The 1,500 population includes the original 500-trader BTC book with eight maker lanes. Scenarios cover rebound, full insurance, exact opposite, crash, squeeze, each funding direction, exhausted allowance, no free receiver and reservations. Across 120 base books the screen produced 12 recoveries, 18 insured cases, 20 potential full pairs, 10 without capacity, 12 with obligations and 48 residual candidates.

[Wallet differential](cross.rs) compared 768 directed inputs plus eight distinct inputs used by the mixed cases. It compares cash, all three pool credits, signed basis, checkpoints, realized trading and funding, equity and maintenance surplus, and re-collects for idempotence. With 60 cash, zero reservations and fixed 50 ETH loss, BTC state alone changed the ETH allocation among 7, 10, 12, 37, 40, 42 and 50. Whole-atom inputs only.

For each residual case, add two opposite, separately funded three-market wallets and a flat +4/−4 pair. Each wallet has one 300-atom budget. The book measures one market slice after complete wallet collection. Slices are independent scenarios, not a simultaneous three-market seal. Use rational owner entitlements and the release collateral order. Compare aggregate and individual collection, funding, marked claims, impairment, new keys, risk destinations and health. The 3/4 fixture restriction does not apply to this host calculation.

[Mutable review](review.py) · [results](evidence/review.json). In 64 deterministic interleavings the P01 ledger audited every committed action. Re-read current marks and funding, invalidate touched sources and both participants in a restricted close, refresh changed balances and require every peer input. Across 448 actions, 256 dirty reviews were refused, 320 source reads refreshed, 64 atomic withdrawal failures rolled back and 704 source comparisons matched. Omission, stale version and old-mark controls are host assertions. The version map assumes all writes are known.

### Risk movement

[Group calculations](market.py) partition isolated sources by side, half-open 20.5-wide tick and round-robin shard. Band certificates check cash and maintenance over marks 86–92 or 148–154 and funding indices −2 through 2. Keep the borrower and makers explicit. With haircut fraction λ and eligible face g, W increases by λg. This can move a profitable short left or a profitable long right. Paying a fully affordable loss leaves W unchanged.

| Population / lanes per market | Residual cases | Keys moving incl. makers | Candidate rows in affected cells | Over 64 with full affected cells | With 8-row leaves | With 32-row leaves |
|---|---:|---:|---:|---:|---:|---:|
| 500 / 8 | 15 | 96 | 639 | 15 | 0 | 0 |
| 1,500 / 8 | 15 | 147 | 1,910 | 15 | 15 | 15 |
| 5,000 / 16 | 9 | 4 | 0 | 0 | 0 | 0 |
| 10,000 / 32 | 9 | 0 | 0 | 0 | 0 | 0 |

For each fallback, charge two remaining accounts per explicit live nonborrower or individually reviewed holder. Exclude the fixed borrower and receiver, all pages, wallets, counters, flat sources and proof inputs. This count estimates an optimistic lower bound against the [64 remaining account limit](../../programs/clearing/src/execution/accounts.rs). Passing the screen does not establish a fit. Larger books have a different loss fraction, remainder population and lane count. No general improvement with size follows.

The full-cell fallback retrospectively knows which cells would change. Fixed-size leaves split each group by identical signed lots and entry, sort by cash, and inspect every member of a leaf straddling destinations. Across the 48 cases these visited 994 or 1,173 individual exceptions. For a common shift, ordered prefix cash makes one binary search sufficient per straddling run. Across 2,992 such runs there were 170 splits and 6,333 endpoint or search probes. All three reconstructed the eager destination aggregates. This excludes sorting, prefix maintenance and per-owner rounding.

### Do repeated entry prices explain the gains?

[Bounded tree](bounds.py) · [results](evidence/bounds.json). A separate host comparison takes 17 residual BTC books and repeats each after paired entry perturbations of up to 0.05 atom on same-size, same-lane winners. Each variant has 30,200 winner observations. For the dispersed 500-trader crash, 250 winners occupy four cells. Thirteen move. The ordered tree visits 22 nodes including two singletons. The pairing preserves summed entry notional and total face on a static ledger. No additional orders were executed. Equal-size, equal-entry groups grow from 543 to 30,137 after perturbation.

For a fully funded winning subtree, define D = P − F + max(0,qF)/q, where q has one sign. Each source maps from K to K + λ(D − entry). Bounds on K and entry give a conservative interval for every new key. If both endpoints land in one tick, use aggregate lots, basis and cash to post that subtree. Otherwise descend. In both variants the key-ordered tree visited 164 nodes including 12 singletons. Input order visited 498 nodes including 120 singletons. Every resulting count, q, W and cash matched the individual oracle.

A directed counterexample holds K = 152 constant across 512 shorts alternating entry 120 with 32 cash and entry 124 with 28 cash. At 88 and λ = 1/4 the new keys are 144 and 143, on opposite sides of 143.5. In this tie order all 1,023 nodes were visited. There is no guaranteed compression. The experiment rebuilds the tree from authoritative inputs and measures visits only. No on-chain metadata size, incremental update, contention or computation claim follows.

### A second event

[Overlapping rights](overlap.py) · [results](evidence/overlap.json). At 55 the signed history implies 376 / 1,126 negative-equity sources including the receiver. Only that receiver was recorded on the bank. Its deficit is 1,125 / 3,375. Receipt protection passed, full resolution of simultaneous defaults remains open.

To isolate ownership, a **different** host path adds 7,540 / 22,540 of voluntary funded cash to the continuing longs before the shock and supplies another receiver with 13,125 / 39,375. The previous gross cap is spent. The remaining 4 / 8 insurance atoms are unavailable in that epoch. Recompute using current losses only and keep the prior 3,000 / 9,000 locked units separate. New rational budgets of 23,691 / 70,941 cover gross claims of 24,816 / 74,316. The eager and late-projection paths agree by owner through a later mark and funding change. This is accounting evidence under additional resources, with no live second authorization or rounding mechanism.

## Reproduction

Use the [project toolchain](../../docs/operations/local-development.md). Run from the research checkout. A host check reads the compact native files and regenerates the deterministic experiments. A new bank run is separate.

```sh
source ops/env.sh
export CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0
pnpm test:financial
CARGO_TARGET_DIR="$PWD/target/controls" cargo test --locked -p rivalt-v03-core --features unified
python3 -B research/gpr3/verify.py
python3 -B research/gpr4/verify.py
bash research/gpr7/check.sh
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext --moduleResolution bundler --types node tests/rpc-contract/gpr{3,7}.ts
rustfmt --edition 2021 --check research/gpr7/*.rs
for file in research/gpr7/*.sh; do bash -n "$file"; done
mkdir -p target/lemmas7
cp research/gpr7/proofs.rs target/lemmas7/
export PATH="$PWD/.tools/kani/bin:$PATH"
(cd target/lemmas7 && kani proofs.rs)
```

Passed 68 Python tests, 13,540 differential comparisons over 2,880 actions, 19,200 fee bundles, 74 unified Rust tests, GPR3–GPR7 replay and host checks, strict TypeScript, Prettier on both GPR drivers, Rust formatting, shell parsing and Ruff on the new Python. [Kani](proofs.rs) verified three bounded arithmetic harnesses with six reachable covers. The debit proof uses byte-sized cash. The extremum proof uses an arbitrary integral byte-sized key and a 32-bit member count. The last proves only disjoint reserve arithmetic for four 32-bit amounts. No proof of the complete instruction or protocol is claimed.

For new signed runs, export `RIVALT_AGAVE_VALIDATOR` as the path to the [instrumented Agave validator](../gpr3/EVIDENCE.md). Use fresh run names, free ports and a fresh local ledger for each. The historical build scripts share a generated directory. Build in the order shown.

```sh
bash research/gpr3/build.sh control
bash research/gpr6/build.sh
bash research/gpr7/build.sh
bash research/gpr7/native.sh release 500 baseline7 26900
bash research/gpr7/native.sh previous 500 earlier7 27140
bash research/gpr7/native.sh mixed 500 joint7 27020
bash research/gpr7/native.sh mixed 1500 extended7 27260
python3 -B research/gpr3/summarize.py .local/baseline7 >target/release.json
python3 -B research/gpr3/summarize.py .local/earlier7 >target/previous.json
python3 -B research/gpr3/summarize.py .local/joint7 >target/mixed.json
python3 -B research/gpr3/summarize.py .local/extended7 >target/wide.json
for test in market review overlap bounds; do python3 -B research/gpr7/$test.py >target/$test.json; done
```

Substitute fresh native summaries in a disposable checkout and rerun `bash research/gpr7/check.sh`. Signatures, slot assignments, worker decisions, timings and CU can vary. Check pinned image identity before comparing. No public deployment, persistent main ledger or GPR activation is part of these commands.
