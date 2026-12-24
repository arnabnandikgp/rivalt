# GPR12 verification record

[Decision](README.md) · [Financial contract](CONTRACT.md) · [Host results](MODELS.md) · [Audited metrics](evidence/audit.json)

The release control is `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`. The unmerged parent is [GPR11, PR 361](https://github.com/arnabnandikgp/rivalt/pull/361) at `7c8b0f92fe6f706e43987caa6b29028fe7a595dc`. GPR12 sources are recorded at `065891236e370657edb06204a0c9b93a67fb758e`. The fixtures were developed incrementally. Earlier trials ran before later scenario switches and the 10,000-position quote renewal were added. All GPR12 image trials pin the same clearing SHA-256 of `47c92b61fca2a1b9abae85f53e9f89d505170e8aab20e5d440af980e1a8e3f7b`. Regenerating the overlay from that revision matched the tested clearing sources byte for byte.

## Evidence hierarchy

* **Native.** Disposable, loopback-only Agave 4.2.2 from c9c6f328 with scheduler tracing. Local unified schema 7, local freshness, instrumented maker pricing, test marks and signed V1 messages. Each case used a fresh ledger. Compact summaries preserve local signatures, transaction metadata, pinned programs, burst counts and the successful emitted event. A successful simulation alone never supplies an observed commit.
* **Independent replay.** [Audit](audit.py) checks program hashes, validator pin, coverage, changed cash, review controls, burst stages, expected refusals, receipts and event fields against [P01 reconstruction](replay.py). Offline checks replay summaries. They cannot independently reverify every raw signature without the retained local run files.
* **LiteSVM.** Each new bank forks pre-seal account data from confirmed RPC and runs a signed double seal and a signed single seal under the same ELF. The first fails on instruction two with 6034. Snapshot data must roll back. The second matches native CU and all compared account data after commit. Fee payer, absent accounts and executables are excluded. This checks execution equivalence on the same code, independent of the economic reference.
* **Host and proofs.** Separate from the signed bank. [Models](MODELS.md) documents all assumptions, four new Kani harnesses and five reachable covers. The parent replay separately verified its four harnesses and six covers. The financial suite passed 68 tests, 13,540 Rust comparisons over 2,880 actions and 19,200 fee bundles. The unified core passed 74 tests. The additional host control checked 12 order transitions and complete-wallet arithmetic. TypeScript strict checking, Rust formatting, shell parsing and the SBF stack-frame guard passed.

## Signed controls and commits

The [other-root GPR11 control](evidence/other.json) held with 6027 after 1,000 burst transactions. It matched the original GPR11 control report. The [new root bank](evidence/root12.json) reproduced every field preceding the offset, including the shard string. Its commit event matched the all-canonical direct control. The late short, receiver, cross wallet, earlier generation, flat claim and supporting accounts are additional to the population column.

| Signed case | Sources | Seal CU | Keys | Bytes | Confirmed ms | Burst transactions | Expected refusals | LiteSVM accounts compared |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [GPR10 reset](evidence/restart12.json) | 500 | 151,032 | 41 | 1,638 | 407 | 1,623 | 25 | — |
| [GPR11 direct](evidence/direct.json) | 500 | 152,416 | 41 | 1,638 | 508 | 1,623 | 20 | — |
| [Canonical](evidence/clean12.json) | 500 | 153,902 | 41 | 1,638 | 403 | 1,623 | 20 | 36 |
| [Alternate root](evidence/root12.json) | 500 | 169,462 | 45 | 1,770 | 405 | 1,623 | 23 | 39 |
| [Extra atom](evidence/cash12b.json) | 500 | 168,008 | 44 | 1,737 | 511 | 1,623 | 23 | 39 |
| [Shared owner](evidence/shared12b.json) | 500 | 176,780 | 46 | 1,803 | 555 | 1,623 | 23 | 41 |
| [Shared plus atom](evidence/pair12.json) | 500 | 191,101 | 49 | 1,902 | 408 | 1,623 | 24 | 44 |
| [Six longs](evidence/many12.json) | 500 | 233,522 | 59 | 2,232 | 408 | 1,623 | 24 | 54 |
| [Root plus atom](evidence/mixed12.json) | 1,500 | 179,992 | 48 | 1,869 | 404 | 4,873 | 24 | 42 |
| [Root plus atom](evidence/large12.json) | 5,000 | 179,821 | 48 | 1,869 | 432 | 16,248 | 24 | 42 |
| [Root plus atom](evidence/wide12b.json) | 10,000 | 180,494 | 48 | 1,869 | 405 | 32,498 | 24 | 42 |

One observation per row. Confirmed milliseconds span signing through confirmation for the emergency transaction. They exclude the pre-seal review, market preparation, retries and all later work. Some independent validators ran concurrently. There is no production latency, scheduler scalability, block packing or contention claim.

The [GPR10 reset control](evidence/restart12.json) deliberately reviews ten rows and releases one atom from B. The saved next batch, new next batch and zero-cursor reset fail with 6023. Mode zero with cursor 10 rechecks the first ten rows, followed by 49 batches. The 51 successful review calls used 6,429,159 CU. The observed interval including the release and failed attempts was 27.013 seconds. The event is byte-identical to the GPR11 direct event. An incorrect reset call explained the earlier apparent permanent blockage. A stream of writes can still outrun full rescans.

The new cases use no prior G2 holder scan. Each tests three live releases to the same short's free margin, including a seal prepared before those changes. A stale close and a solvent receiver at 60 both prevent execution. Required sources, prior allocations, wallet completeness, repeated settlement, projection and payment are checked again. See [the exact contract](CONTRACT.md) for the coupled owner case and the six-source bound.

## Financial and lifetime costs

Amounts other than dust are quote atoms. Dust uses internal units of 10⁻¹² atom. Collection excludes old reserves. Whole credits can exceed new collection because they also release prior awards. Later CU combines projection and payment, including the individually measured calls. Opening CU covers the initial long and short bursts. Neither includes the whole market lifecycle.

| Case | Sources | Matched lots | G1 protected | G2 collected | Gap | Whole credits | Dust | Opening CU | Later CU |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| GPR10 reset | 500 | 751 | 3,000 | 19,907 | 4,909 | 22,821 | 14 | 79,467,077 | 11,242,687 |
| GPR11 direct | 500 | 751 | 3,000 | 19,907 | 4,909 | 22,821 | 14 | 84,813,330 | 11,246,136 |
| Canonical | 500 | 751 | 3,000 | 19,907 | 4,909 | 22,821 | 14 | 84,826,205 | 11,245,389 |
| Alternate root | 500 | 751 | 3,000 | 19,907 | 4,909 | 22,821 | 14 | 84,816,261 | 11,243,700 |
| Extra atom | 500 | 751 | 3,000 | 19,908 | 4,908 | 22,822 | 19 | 84,816,569 | 11,245,389 |
| Shared owner | 500 | 751 | 3,000 | 19,907 | 4,909 | 22,821 | 14 | 84,814,672 | 11,243,343 |
| Shared plus atom | 500 | 751 | 3,000 | 19,908 | 4,908 | 22,822 | 19 | 84,805,036 | 11,243,343 |
| Six longs | 500 | 751 | 3,000 | 19,913 | 4,903 | 22,826 | 46 | 84,773,923 | 11,245,389 |
| Root plus atom | 1,500 | 2,251 | 9,000 | 59,658 | 14,658 | 68,447 | 224 | 254,758,864 | 33,764,179 |
| Root plus atom | 5,000 | 7,501 | 30,000 | 198,783 | 48,783 | 228,134 | 1,082 | 849,343,733 | 112,611,517 |
| Root plus atom | 10,000 | 15,001 | 60,000 | 397,533 | 97,533 | 456,259 | 1,860 | 1,698,608,950 | 225,032,083 |

GPR11 direct and GPR12 clean at 500 preserve the same economics. The clean GPR12 seal adds 1,486 CU and the opening bursts add 12,875 CU versus the local direct control. All normal GPR12 seals write 20 accounts. Account count and wire size grow with the exact tail. A six-source case here contains six extra longs. Six alternate roots need more witnesses and have no such fit result.

## Reproduction

Use the repository's [local setup](../../docs/operations/local-development.md) and the [instrumented validator](../gpr9/EVIDENCE.md). The toolchain was Node 24.22.0, pnpm 10.23.0, Python 3.15.3, Rust 1.97.1, SBF tools v1.52 and Kani 0.68.0 with CBMC 6.11.0. The two controls reused hash-checked GPR10 and GPR11 images. The commands below rebuild them when needed. The overlay lives under the ignored target directory.

```bash
source ops/env.sh
export CARGO_NET_OFFLINE=true CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0
pnpm test:financial
cargo test --locked -p rivalt-v03-core --features unified
bash research/gpr11/check.sh
bash research/gpr12/check.sh

bash research/gpr10/build.sh
bash research/gpr11/build.sh
bash research/gpr12/build.sh
# Set RIVALT_AGAVE_VALIDATOR to the instrumented local test validator.
unset RIVALT_GPR12
bash research/gpr11/native.sh direct 500 direct12 30400
bash research/gpr11/native.sh other 500 other12 30500
bash research/gpr12/native.sh restart 500 restart12 30600
bash research/gpr12/native.sh root 500 root12 30700
bash research/gpr12/native.sh cash 500 cash12b 31200
bash research/gpr12/native.sh shared 500 shared12b 31400
bash research/gpr12/native.sh clean 500 clean12 31500
bash research/gpr12/native.sh pair 500 pair12 31300
bash research/gpr12/native.sh many 500 many12 31100
bash research/gpr12/native.sh mixed 1500 mixed12 31000
bash research/gpr12/native.sh mixed 5000 large12 31700
bash research/gpr12/native.sh mixed 10000 wide12b 31800
python3 -B research/gpr3/summarize.py .local/other12 >target/other.json
for run in direct12 restart12 root12 cash12b shared12b clean12 pair12 many12 mixed12 large12 wide12b; do
  python3 -B research/gpr10/extract.py ".local/$run" >"target/$run.json"
done
```

Choose unused names on an existing workspace. Use a scratch checkout to compare fresh observations with [the audit](audit.py), mapping direct12 to direct and other12 to other. Regenerate the derived audit JSON after collecting observations. Signatures, times, slots and assignments vary. The offline script checks committed evidence without starting a validator.

**Run notes.** The original cash and shared scripts resumed at a changed wrapper offset after their validator children finalized. Their extracted financial and CU results matched clean reruns. Only the clean reruns supply those rows. The first 10,000 attempt returned 6026 during the preliminary BTC cross trade. Between the original BTC publication and the last preparation transaction the observed block times had already advanced 148 seconds, exceeding the 120-second offer window. The new large fixture republishes the same 98 anchor and advances the subsequent publication sequence. No price, expiry limit, funding boundary or admission rule was relaxed. That incomplete run contributes no recovery measurement. Local validator databases were disposable. Receipts, program dumps, traces and local keys remain outside the PR.
