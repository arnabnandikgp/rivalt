# GPR5 evidence and reproduction

[Decision](README.md) · [Financial contract](CONTRACT.md) · [Verifier](verify.py)

## Control and environment

* Release `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`, tree `208e9415b716011353d260a4f0b32c288fdf2de6`. Reused the checksum-verified [control binary](../gpr3/EVIDENCE.md) and ran fresh signed transactions. Research parent [#354](https://github.com/arnabnandikgp/rivalt/pull/354) at `fd8f660be7bb75255d0f7943270b06637f3eba50`. GPR5 fixture, generator, proof and replay sources at `282539d306d9e79ac0f47b4b64a9538984795efd`.
* Local arm64 macOS, instrumented Agave 4.2.2 c9c6f328, central scheduler, fresh banks, genesis programs verified by dump and comparison. One v1 transaction per observation with inline addresses. No lookup tables. Clearing 0.3.0, schema 7 local-unified with incompatible test suffixes on the research bank only. Maker local-pricing A/B and timed test oracle. SBF platform tools v1.52 with SBF architecture v0 match the research control. The latter is a compiler target, independent of transaction version. This is neither loader qualification nor throughput evidence.
* Clearing SHA-256 `aa6b6ed07c6f6d8275d78cd6062fd20d4957189310c691831aca70b0eedf5dae` in the release run and `83f4991ce1e678231012871ef1492f8d08703021050b50b1a70696ab57cc24cd` in all three experimental runs. The research executable rebuilt byte-identically. A formatting trial changed its bytes, so the tested [Rust fragment](groups.rs) keeps two manual line wraps that differ from rustfmt. Validator SHA-256 `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e`. The compact files contain all four program hashes.

## Signed local banks

| Run | Finalized burst signatures | Additional selected lifecycle receipts | Financial result |
|---|---:|---:|---|
| [Baseline](evidence/baseline.json) | 14,976 | 34 | Ordinary insured takeover refused with 6037. No recovery reserve created. |
| [Overlapping awards](evidence/overlap.json) | 19,967 | 71 | Two funded transfers, half reduction, final close and all awards paid. |
| [Two shards](evidence/hybrid.json) | 4,499 | 62 | 1,500 funded mixed-size shorts, two price groups, three explicit exceptions. All projected, one closed and paid. |
| [Prior receipt and cross account](evidence/history.json) | 18 | 83 | Two verified holds remain. The older receipt materialized and finalized. An unrelated BTC trade landed. |

Lifecycle receipts include intentional refusals. The counts exclude general bank initialization and other unselected activity. The fixtures check confirmed accounts, finalized outcomes and WS errors. [Summarization](../gpr3/summarize.py) checks unique burst signatures, scheduler admission, assignment and worker traces. The compact files retain lifecycle signatures, first and last samples, distribution summaries, signature digests and financial observations. Raw keypairs, full wires and validator state stay outside Git. Rerun for direct account inspection.

### Repeated awards

A borrower buys 4,992 lots at 120 with 75,712 funded atoms after the 120 fee. Independently funded holders sell one at 120, buy one at 90 and retain 40 cash plus a 30-atom flat claim each. The maker is now short 4,992 at 90. Default is observed at 90, then both banks execute the comparison at 89. The maker has 4,992 of open gain. The flat face is 149,760. Gross face is 154,752. Loss less borrower cash is 79,040. Insurance has 2,527 but only 1,664 of allowance.

* G1 reserves 77,376, split into 74,880 on the receipt and 2,496 assigned to the maker. Each flat holder is entitled to 15. A new borrower buys 4,992 more at 120 while G1 remains outstanding. A second fee transfer adds 30 insurance atoms. The epoch still has zero remaining allowance. During G2's hold, an authorized flat G1 owner claims 15. A wrong receipt, replay and failed second instruction leave the tested balances unchanged.
* G2 transfers the new borrower's position to another funded receiver, takes 99,840 cash, draws zero, and assigns the entire 99,840 to the maker against 154,752 of **new** face. The remaining G1 reserve is unchanged. The maker's 102,336 combined award is locked against 9,984 lots. Selling 4,992 lots twice into that short at 89 leaves 51,168 locked after the first close and zero after the second. Payment while open, an outdated receipt after closure and a partial request all fail. The maker finishes with 401,856 cash. Both funded receivers hold 4,992 longs against the new 9,984 short. All 4,992 original creditors finish flat with 55 cash apiece.
* The oracle derives G1 journal postings +1,664 −79,040 +77,376 and G2 postings 0 −54,912 +54,912. Final excess settlement is zero. [books.py](books.py) uses independent average-entry legs, matched-pair and payment checks at each local change and full audits at event boundaries. It checks 14,981 local changes and 13 complete snapshots in this replay.

### Mixed group and direct review

The borrower has 3,000 lots from 120 and 47,605 funded atoms. Each group has 750 traders alternating one and two short lots, 41 cash each, with entries of 118 or 122. Two additional shorts entered at 86 and 154, offsetting the maker's realized losses and gains. A live conditional order removes one member from the first collective cell. The attempt to skip it fails. The actual owner cancels. The test also refuses a missing shard, an omitted explicit record, double inclusion and a later failing instruction.

At 88 the low-entry exception contributes 2 and keeps 143 cash. The high-entry exception receives 33 and changes ticks. The remaining 748 maker shorts receive 11,968. The groups have 72,000 of face. In total 47,607 collected plus 394 funded insurance gives 48,001 reserved against 96,002 face. The 1,000-atom cap is larger than the funded balance. The oracle derives +394 −48,395 +48,001.

| Short cell | Before (members, q, W, cash) | After revaluation and explicit moves |
|---|---|---|
| Shard 0 | 771, −1,157, −170,469, 31,611 | 772, −1,158, −152,125, 31,667 |
| Shard 1 | 729, −1,093, −161,031, 29,889 | 729, −1,093, −143,552, 29,889 |

Each cell advanced once. The verifier reconstructs both from individual sizes, entries, cash and recorded shard assignments. The old cohort rows initially remained untouched. A stale trade and a second projection of one member failed. Projecting all 1,500 moved 36,000 of rights from the receipt to their sources, with no second aggregate change. A real close and payment of 15 left 47,986 protected. The other grouped sources are still open.

### Same-market limits

Markets 14 and 15 each contain an open row of the same cross account and a three-lot borrower short of 31 atoms. Market 14 also has a prior collective liquidation. The candidate refused both seals with 6012. The fixture checks the borrower, receiver, default evidence, cross margin, settlement, insurance journal and physical vaults byte-for-byte. Existing materialization on 14 credited 2 and finalized the old receipt without releasing either hold. The first market combines two unsupported conditions. The other demonstrates the cross limitation separately.

## Host comparisons

[stress.py](stress.py) constructs ten matched cutoff scenarios per population, split equally into BTC, ETH and SOL with 8, 12 and 16 maker lanes respectively. There are 1,500 or 4,992 synthetic trader entries per three-market scenario and 64,920 entries across 60 market books. Each book is an independent snapshot. Concurrency remains unmeasured in this comparison. Entry prices depend on lane. Random quantities, 50–76 cash per ordinary lot and one deliberately distressed position exercise rebound, coverage, exact ADL, falling and rising prices, both signs of funding, a spent cap, absent receiver and reservations.

[control.rs](control.rs) uses the release matched fills, ordinary portfolio health, aggregate fees, portfolio collection, full-pair ADL predicate, gross insurance and receiver planner. Python constructs the opposite side independently. It compares fees, deficit, eligible pair count, total collected, remaining face, residual debt, available draw and receiver result in every book. Here the word *release* in [the data](evidence/stress.json) labels a planner screen with a conservative outstanding-obligation stop. It does not claim guardian approval, actual execution or uniqueness of an ADL outcome.

| Planner screen | Market books |
|---|---:|
| Recovered before intervention | 6 |
| Ordinary funded receiver and sufficient insurance | 9 |
| Financially eligible full pair | 12 |
| No receiver and no eligible pair | 5 |
| Outstanding reservation, stop | 6 |
| Gap after insurance, no eligible pair, receiver available | 22 |

For only the last group, compute the exact rational counterfactual, including loss collection from continuing accounts. Preserve the receiver's commitment and all signed lots, check resulting health, physical allocations and journal. No rounding is performed to manufacture a viable seal.

| Traders per market | Books | Explicit rows at least | Other accounts owing cash | Debits changed since observation |
|---:|---:|---:|---:|---:|
| 500 | 10 | 428–514 | 252–514 | 252–258 |
| 1,664 | 12 | 1,376–1,679 | 791–1,679 | 791–882 |

The explicit count optimistically allows every individually qualifying simple short to be grouped even if the cell, ratio or census would fail. It counts each remaining record once before adding its financial account, pages or fixed accounts. The cash column separately counts every continuing owner owing an actual debit, including funding. Even the most favorable case exceeds the 64 remaining-view limit under this adapter. This conclusion does not depend on fractional payout policy. None of these 22 rational plans demonstrates a signed mixed-market seal.

[joint.rs](joint.rs) composes release planners on a separate matched example at 98, index −2. The old receipt draws 4, uses 1 and refunds 3 in either materialization order. Gross allowance falls from 8 to 4. A cross account pays 6 to BTC and 4 to ETH. With only 8 cash, the second obligation would retain debt of 2. Each of two short makers pays 4 of due funding before haircut. After the old receipt finishes, 20 released settlement, 4 cross collection, 8 funding and 48 borrower cash supply 80. Insurance adds 4. Face [20, 4, 44, 44] becomes [15, 3, 33, 33]. A vault owning the last maker has 46 committed cash, 61 idle and a protected 33. The vault supplies the maker side of the final close. The taker fee and other unaffected balances are outside this planner example. Its 70-atom redemption is underfunded until a matched close and authorized payout. This tests planner composition and epoch arithmetic. No signed vault or synchronized cross seal was implemented.

[locks.py](locks.py) compares source totals with independent rational weights for each original lot across [2,048 histories](evidence/locks.json). It observed 3,567 awards, 1,403 additions, 1,113 mixed partial states and 312 exactness refusals. At the fixed seed 2,046 sources closed and paid, two stayed open. An independently representable lock can still require fractions on individual virtual lots. The oracle tests only the release schedule for these histories, including reversals.

## Repeat the experiments

Use a clean research checkout with the control commit available locally, the [repository tools](../../docs/operations/local-development.md) and installed workspace packages. Here Cargo was 1.97.1, cargo-build-sbf 4.1.0, Python 3.15.3, pnpm 10.23.0 and Node 24.22.0. Workspace tooling and installed JS packages were linked locally for these runs. No package migration was necessary.

```sh
source ops/env.sh
export CARGO_INCREMENTAL=0 CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0
pnpm test:financial
CARGO_TARGET_DIR="$PWD/target/controls" cargo test --locked -p rivalt-v03-core --features unified
python3 -B research/gpr3/verify.py
python3 -B research/gpr4/verify.py
bash research/gpr5/check.sh
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext --moduleResolution bundler --types node tests/rpc-contract/gpr{3,4,5}.ts
for script in research/gpr5/*.sh; do bash -n "$script"; done
mkdir -p target/proofs
cp research/gpr5/proofs.rs target/proofs/
export PATH="$PWD/.tools/kani/bin:$PATH"
(cd target/proofs && kani proofs.rs)
```

* 68 Python tests, 24 differential seeds, 2,880 actions, 13,540 Rust comparisons, 347 explicit refusals and the unified fee simulation passed. The Rust unified financial-core command passed 74 tests. Both prior research checks, the strict fixture typecheck, shell syntax and GPR5 check passed. The latter builds four prior control tests, the combined Rust case, and repeats the two host experiments and independent bank reconstructions.
* Kani 0.68.0, CBMC 6.11.0. Three bounded arithmetic harnesses passed with all five cover conditions reached. [proofs.rs](proofs.rs) covers two-receipt exclusivity over four moves, proportional release over at most eight lots and the short-cell inequality on bounded inputs. These harnesses do not verify the full program, authorization, or termination under arbitrary market activity.

Set `RIVALT_AGAVE_VALIDATOR` to the existing [instrumented local binary](../gpr3/EVIDENCE.md). Use previously unused run names and available local ports. The first build command reconstructs the cached baseline. The generators write into ignored target directories.

```sh
bash research/gpr3/build.sh control
bash research/gpr5/build.sh
RIVALT_GPR4=89 bash research/gpr3/native.sh control 4992 baseline 25200
bash research/gpr5/native.sh stack 4992 repeated 25970
bash research/gpr5/native.sh hybrid 1500 twoShards 25860
bash research/gpr5/native.sh history 3 history 25750
python3 -B research/gpr3/summarize.py .local/baseline >target/baseline.json
python3 -B research/gpr3/summarize.py .local/repeated >target/overlap.json
python3 -B research/gpr3/summarize.py .local/twoShards >target/hybrid.json
python3 -B research/gpr3/summarize.py .local/history >target/history.json
```

To replay fresh summaries, copy those four JSON files over their namesakes in `research/gpr5/evidence` in a disposable checkout and run `bash research/gpr5/check.sh`. The verifier pins the tested executable hashes. Investigate a different build before comparing observations. New slots, timings and signatures naturally vary.

Preliminary runs caught an observation bug in which the reader divided raw signed lots by the cash scale. The final reader uses raw lots and verifies divisibility for scaled fields. Two early wrappers also re-entered the launch step after an edit while running. The fresh-directory guard stopped them after transaction finalization. Published results use complete reruns with the final wrapper. No economics were inferred from an incomplete run.

## Native execution costs

Each lifecycle line is one observation. CU, static key counts and writable counts come from landed transactions. Loaded account data comes from simulation. Control refusal and successful experimental recovery have different outcomes.

| Bank and operation | CU | Wire bytes | Keys | Writable | Loaded bytes |
|---|---:|---:|---:|---:|---:|
| baseline · ordinary insurance insufficient (refused) | 45,061 | 1,093 | 28 | 16 | 2,389,564 |
| overlap · live cutoff and takeover G1 | 118,096 | 1,390 | 37 | 21 | 2,476,841 |
| overlap · pay sealed G1 during pending G2 | 29,171 | 678 | 14 | 7 | 2,354,235 |
| overlap · live cutoff and takeover G2 | 130,040 | 1,456 | 39 | 21 | 2,477,291 |
| overlap · close half the combined inventory | 160,324 | 1,119 | 23 | 9 | 2,450,706 |
| overlap · pay unlocked maker | 27,960 | 678 | 14 | 7 | 2,354,235 |
| hybrid · fund order rent and reserve one short | 58,249 | 959 | 16 | 7 | 2,358,162 |
| hybrid · reserved member cannot be skipped (refused) | 104,413 | 1,555 | 42 | 26 | 2,482,198 |
| hybrid · owner removes reservation | 25,212 | 579 | 11 | 6 | 2,363,928 |
| hybrid · hybrid transfer and seal | 198,514 | 1,555 | 42 | 26 | 2,482,198 |
| hybrid · project first member | 24,096 | 566 | 13 | 7 | 2,358,371 |
| hybrid · pay assigned claim | 27,625 | 678 | 14 | 7 | 2,354,235 |
| history · cross row remains outside isolated proof (refused) | 66,519 | 1,423 | 38 | 21 | 2,478,603 |
| history · keep receipt and cross obligations separate (refused) | 56,882 | 1,555 | 42 | 21 | 2,479,503 |
| history · settle still protected older generation | 21,192 | 499 | 11 | 7 | 2,353,771 |
| history · retire historical reserve | 13,386 | 664 | 16 | 8 | 2,461,489 |

Burst percentiles use nearest ranks. Bytes and key counts are medians. Common writes are the intersection over all transactions in the wave. Each wave used a single observed scheduler worker. This describes the shared accounts and payer in these fixtures. There is no sustained-throughput claim.

| Wave | n | Median CU | p95 | p99 | Max | Total CU | Bytes | Keys / writable | Common writes | Slots |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| baseline · fund | 4,992 | 30,422 | 32,377 | 33,380 | 36,394 | 153,399,277 | 1,008 | 16 / 9 | 4 | 34 |
| baseline · open | 4,992 | 155,438 | 156,766 | 157,455 | 159,492 | 777,425,492 | 1,023 | 22 / 9 | 4 | 23 |
| baseline · realize | 4,992 | 166,575 | 167,926 | 168,615 | 170,658 | 832,900,519 | 1,023 | 22 / 9 | 4 | 22 |
| overlap · fund | 4,992 | 30,539 | 32,486 | 33,490 | 36,497 | 153,973,327 | 1,008 | 16 / 9 | 4 | 34 |
| overlap · open | 4,992 | 158,169 | 159,493 | 160,179 | 162,220 | 791,035,086 | 1,023 | 22 / 9 | 4 | 22 |
| overlap · realize | 4,992 | 170,670 | 172,023 | 172,708 | 174,749 | 853,352,157 | 1,023 | 22 / 9 | 4 | 24 |
| overlap · redeem | 4,991 | 29,494 | 30,517 | 31,199 | 33,245 | 147,242,405 | 582 | 13 / 7 | 3 | 5 |
| hybrid · fund | 1,500 | 30,539 | 32,448 | 33,217 | 34,882 | 46,225,210 | 1,008 | 16 / 9 | 4 | 10 |
| hybrid · entry118 | 750 | 160,607 | 161,640 | 162,330 | 163,012 | 120,248,528 | 1,023 | 22 / 9 | 4 | 4 |
| hybrid · entry122 | 750 | 160,562 | 161,633 | 162,334 | 162,951 | 120,245,641 | 1,023 | 22 / 9 | 4 | 4 |
| hybrid · assign | 1,499 | 24,066 | 25,119 | 25,801 | 26,483 | 35,587,491 | 566 | 13 / 7 | 3 | 2 |

Observed median overhead on the matched first book was 2,731 CU for opening and 4,095 CU for realizing. These differences include the entire test adapter. The two-shard seal used 198,514 CU. Subsequent projection of all grouped records used 35,611,587 CU including the first standalone projection. Account assignment moves the bookkeeping cost out of the immediate takeover. It also creates a shared mutable receipt until all assignments finish.
