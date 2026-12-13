# Maker recovery and live capital checkpoint

On the schema-7 integration profile, a maker can now unwind through another willing producer, release funded principal while keeping a historical claim, and move whole atoms into or out of a live lane. The same operations serve an independently funded firm or an external capital controller. Clearing stores positions, funded balances and claim ownership. External applications retain responsibility for their beneficiaries.

Implementation commit `2112852e196fa2fa299ad2f3383f13e17b3a5234` starts from `origin/main` at `ce64373a429fd00c7ea5b37281c0ed627d8f3900`. PR #346 at `8b677c92c7223ed51e89b64e4774629b1e651bef` supplied the qualified recovery transitions and the external controller fixture. The integration retains the existing explicit planner, risk membership writer, fee counters, settlement shard and custody transfer. It adds the active-capital planner and signed adapters. [Instruction and account contract](../design/03-instructions-and-transactions.md#ordinary-maker-recovery-and-live-capital) · [Numerical economic decision](../DECISIONS.md#12-december-2026--maker-recovery-and-live-capital)

## Signed native lifecycle

A trader bought one lot at 98 from a maker with 2,000 funded atoms. At the authenticated 98-atom mark, its 10% IM rounded up from 9.8 to 10 and its 2% maker stress rounded up from 1.96 to 2. The owner released exactly 1,988 atoms, leaving 12, then put the 1,988 back. The 2,000-lot exclusive limit and consumed depth remained intact. Clearing refused one atom above the admissible release, a missing destination page and a reused execution-record sequence. When the second instruction of an atomic pair failed, the first transfer and both risk pages rolled back.

A rotation of the source producer's loader authority invalidated its approval. The owner-authorized recovery delegate bought one lot at 96 from a different funded maker, paid one atom in fees and left the source flat with 1,999 funded atoms and a two-atom unpaid gain. The source producer, ProgramData, price and book were absent from the unwind transaction. The delegate could neither increase nor reverse the position, and could not release capital. The owner released 1,999 atoms while the historical claim remained on the lane. The counterparty later closed at 98, settled its two-atom debt when releasing 10 of its own atoms, and funded the original owner's payout. Clearing then retired the original lane without returning its capacity twice. The test checked actual positions, vault backing, fee counters, signed claims, old and new tick contributions, account sequences and rollback. The finalized unwind also passed the indexer's policy-3 decoder.

| Successful transaction | CU | V1 wire bytes | Static keys | Writable keys |
|---|---:|---:|---:|---:|
| Ordinary opening fill | 128,581 | 1,152 | 24 | 10 |
| Release live principal across risk pages | 52,039 | 716 | 15 | 7 |
| Top up live principal across risk pages | 28,903 | 650 | 13 | 7 |
| Maker unwind against a different producer | 142,361 | 1,218 | 26 | 10 |
| Release flat principal and park claim | 6,345 | 460 | 8 | 5 |
| Collect debt and release capital | 30,872 | 716 | 15 | 7 |
| Pay original claim | 23,993 | 641 | 13 | 6 |
| Retire after payment | 6,344 | 460 | 8 | 5 |

The native suite recorded 25 directed actions after setup, with 13 successful commits and 12 expected refusals. One finalized observation per table row on private Agave 4.2.2, source `c9c6f328`, static-key V1. Writable counts include the payer. Debt-free live transfers touch the maker's own accounts and risk pages. The unwind writes the normal partitioned fee counter. The bank tests did not measure sustained throughput. The raw signature, slot, packet size, error and CU for each directed action are in the [receipt index](maker-capital.json).

## PR review regression

At `cf72e620`, the generated Kit instructions for live adjustment, flat release and unwind accept additional read-only and writable accounts. The plugin regression checks the account roles and the six-account flat-release form. The finalized native suite recorded 13 successful commits and 13 expected refusals on the revised clearing ELF. The original table above records the standalone instructions at `2112852e`.

- A maker owner topped up the lane by one atom and its delegate unwound one lot in the same signed transaction. This used 168,190 CU and 1,361 V1 bytes. The top-up advanced the lane sequence once. The unwind consumed the post-top-up position, preserved the source depth and appeared at instruction index 1 in finalized replay.
- Signing for the pre-top-up sequences instead produced error 6025 at instruction 1. The test compared both participants, custody, fee counters and risk pages before and after the transaction to verify rollback.
- A release of ten atoms with a two-atom debt emitted the committed lane cash and the matching execution-record sequence. The signed test decoded `ClaimChanged` from clearing's finalized log frame and compared it to the stored position and record.

The revised ELF also passed fresh private-bank deployment, upgrade and authority revocation. The signed Surfpool order suite and all five PostgreSQL replay projections passed. The reproduction commands below run these suites. The [receipt index](maker-capital.json) records the revised ELF hash, selected maker signatures and loader stages.

## External controller on the original qualification build

A second private Agave bank ran the sponsor controller binary from PR #346 against the implementation ELF. The archive contains 123 finalized V1 receipts including setup and expected refusals. The [receipt index](maker-capital.json) includes the executable hashes, both terminal account snapshots and eleven selected receipts.

| Funded PDA scenario | Observed result |
|---|---|
| ETH, registration 512 | The lane went flat and realized a positive funding claim. The PDA released 1,002 whole funded atoms through CPI and withdrew the principal to its own token account. Its wallet held 1,102 atoms including prior idle cash. The original lane retained 4,166,666,666 internal units, or 0.004166666666 quote atom. An attempted retirement and a repeated release both failed. |
| BTC, registration 504 | After the source producer's authority rotated, the PDA granted its delegate recovery-only permission. The delegate closed the source short at 101 against another willing maker. The independent trader stayed long one lot. A one-atom trading loss and one-atom fee reduced the controller's original 1,100 atoms to 1,098. The source quote depth stayed unchanged. |

The external controller exercised principal release, recovery delegation and subsequent withdrawal. The owner-wallet suite exercised live-lane top-ups and releases. An external controller adopting the live adjustment must add its discriminator and permitted accounts to the controller's own CPI interface and qualify that integration.

To reproduce the controller comparison, use the research fixture at the pinned revision, the implementation SDK and the measured clearing ELF as `PL_RESEARCH_CLEARING`. Enable `PL_SHORT_ETH=1`, start the private bank with `research/open-liquidity/start-bank.sh`, and deploy the pinned sponsor ELF with its `deploy.ts`. Run these scenarios on that bank.

```sh
PL_REGISTRY_ID=512 PL_FUNDING=1 PL_CLAIM_EXIT=1 node --import tsx research/open-liquidity/lifecycle.ts
PL_REGISTRY_ID=504 PL_ROTATION=1 PL_UNWIND=1 node --import tsx research/open-liquidity/lifecycle.ts
python3 research/open-liquidity/capture.py "$PL_RUN"
```

The compressed ETH fixture needs time to enroll before the next minute boundary. Start the bank at the beginning of a UTC minute and launch `funding-keeper.ts` as soon as the first opening trade confirms, concurrently with case 512. Two earlier setup attempts crossed the epoch boundary (6019). Another reached the close after the binding quote expired (6026). For the successful replay the authorized publisher refreshed its price after funding finalized and before the signed close, using `getRepriceBindingInstruction({signer: operator, publication, expected: quoted.sequence, anchor: quoted.anchor})` with the current decoded publication. Wait for the last observation slot to finalize before capturing receipts. These adjustments affected fixture timing and the publication transaction. Clearing enforced its ordinary freshness rules throughout.

## Independent and formal evidence

- The new Rust differential exercises 12,000 deterministic cases. Its independent balance sheet uses integer tenths of a quote atom and computes collection, debt netting, funding, fractional cash, dust, margin and stress separately. It compares acceptance, post-state and custody and claims conservation. A directed case checks the 88/89-atom boundary, cash reservations, reserved lots and zero amount.
- Kani 0.68.0 and CBMC 6.11.0 verified the actual release planner at a 100-atom mark, either one-lot direction and every eight-bit starting balance, reservation and requested amount. All three covers were reached. None of 1,120 checks failed, and 24 were unreachable. The proof covers this family of states. The signed tests separately exercise authority, custody accounts, missing pages and rollback.
- The existing independent ledger passed 68 tests, 13,540 Rust comparisons across 2,880 actions, and 19,200 fee bundles. Both maker quote implementations matched 3,172 vectors apiece. TypeScript and generated interface checks passed. The signed Surfpool orders workload completed its custody, risk, execution, portfolio and durable-order PostgreSQL replays.
- On a separate fresh private default-feature Agave bank, the loader deployed and upgraded the clearing ELF, verified the initialized protocol account across the upgrade and revoked the fixture upgrade authority. The image SHA-256 was `192baf1b64720bb8439ef3ad68a8be6da406061fa9e185c854041ffe4b82207d`. The receipt index includes the loader stages.

## Reproduction

Use the pinned repository Node, Anchor 2.0.0-rc.2, Agave 4.2.2 and Anza platform-tools v1.54, SBPFv3. From the implementation worktree run the commands below. Set `RIVALT_PLATFORM_TOOLS` and `RIVALT_AGAVE_VALIDATOR` to their installed paths. The already-qualified maker and oracle ELF hashes are in the [unified manifest](unified/artifacts.sha256).

```sh
source ops/env.sh
pnpm install --frozen-lockfile
cargo test --workspace --locked --offline
cargo test --workspace --locked --offline --features local-durable-intents,local-pricing,local-marks
cargo test --locked --offline -p rivalt-v03-core -p rivalt-v03-clearing --features rivalt-v03-clearing/local-unified
cargo test -p rivalt-v03-core --locked --features unified --test withdrawal
cargo kani -p rivalt-v03-core --features unified --harness exact_maker_release_preserves_reserved_cash_and_admission --output-format terse
pnpm test:financial
pnpm test:makers
pnpm idl:check
pnpm generate:check
pnpm typecheck
pnpm test
pnpm build:trader

bash ops/build-unified.sh
export RIVALT_UNIFIED_OUT="$PWD/target/unified-deploy"
export RIVALT_UNIFIED_ELF="$RIVALT_UNIFIED_OUT/rivalt_v03_clearing.so" RIVALT_V03_ELF="$RIVALT_UNIFIED_OUT/rivalt_v03_clearing.so"
export RIVALT_MAKER_A_ELF="$RIVALT_UNIFIED_OUT/maker-a.so" RIVALT_MAKER_B_ELF="$RIVALT_UNIFIED_OUT/maker-b.so"
export RIVALT_V03_ORACLE_ELF="$RIVALT_UNIFIED_OUT/rivalt_v03_test_oracle.so"
RIVALT_RUN_DIR=.local/maker-loader bash ops/qualify-unified-loader.sh
RIVALT_RUN_DIR=.local/maker-application RIVALT_UNIFIED_SCENARIO=orders bash ops/qualify-unified-application.sh
export RIVALT_UNIFIED=1 RIVALT_CLEARING_SCHEMA=7 RIVALT_V03_DURABLE_INTENTS=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_COHORT_PAGES=1 RIVALT_V03_EXACT_LANE=1
export RIVALT_V03_FILLS=1 RIVALT_V03_ORACLE=1 RIVALT_V03_NATIVE_ORDERS=1
RIVALT_MAKER_CAPITAL=1 RIVALT_RUN_DIR=.local/maker-native bash ops/v03-native-pages.sh
```

The three Cargo profiles above passed 93, 95 and 87 tests respectively. The JavaScript suite passed 48 tests across 13 files. All generated IDL profiles matched their checked-in contracts. The measured clearing binary was built with this direct invocation of the pinned SBF compiler. The maker and oracle roles came from the already verified unified control build.

```sh
export CARGO_TARGET_DIR="$PWD/.local/sbf" CARGO_INCREMENTAL=0
export RUSTC="$RIVALT_PLATFORM_TOOLS/rust/bin/rustc" PATH="$RIVALT_PLATFORM_TOOLS/rust/bin:$PATH"
cargo build --locked --offline --release --target sbpfv3-solana-solana --manifest-path programs/clearing/Cargo.toml --features local-unified
"$RIVALT_PLATFORM_TOOLS/llvm/bin/llvm-objcopy" --strip-all "$CARGO_TARGET_DIR/sbpfv3-solana-solana/release/rivalt_v03_clearing.so" .local/clearing.so
shasum -a 256 .local/clearing.so
```

## Integration boundaries

The enabled profile needs compatible schema-7 readers before an upgrade. Ordinary release and default profiles retain their prior gates. Unwind needs a live counterparty using a different approved canonical producer, valid signed economics, fee funding and the required pages. The signer may need to wait for liquidity. The published funding universe still requires usable quotations from its active makers. Clearing preserves the existing default, payout and liquidation rules. Trading vaults, LP ownership, redemption and public activation are outside this checkpoint. The next implementation decision is whether to proceed with program-owned ordinary traders.
