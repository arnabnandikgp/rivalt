# Open Liquidity integration checkpoint

**Result.** A PDA-owned maker, an isolated PDA-owned trader and a two-market cross-margin PDA trader operated on Rivalt's merged schema-7 clearinghouse. Two independently deployed external applications used those same accounts to manage investor capital. An ordinary trader and a managed trader both filled against a liquidity vault. A professional maker provided the other leg of a split and a willing counterparty for a managed exit. Public deposits and public deployment remain gated.

**Source.** The clearing control is `fd5e4a9e43fe036a92ffd3d0aa0f0c1c753058d3` (PR #347). The SDK and PDA fixture milestone is `784dd4f6`. The external program milestone is `ec30b1ac`. PR #346 at `8b677c92` supplied the epoch arithmetic, balance-sheet and passive controller reference used for the liquidity example. Integration added live capital management, queue coverage, owner-residual protections, an independent managed program and a shared exact-rights transfer. The production clearing, producer, IDLs and migration boundary retain the merged control's bytes. [Developer interface](../application/open-liquidity.md) · [Machine-readable evidence](open-liquidity.json)

## What the signed transactions established

| Scenario | Observed state or refusal |
| --- | --- |
| Ordinary trader with PDA owner | A sponsor's PDA deposited 1,000 atoms, opened and closed one lot through a delegate and recovered 998 after two fees. The delegate could not withdraw. Revoking it invalidated both a previously signed order and an order built at the new sequence. |
| Cross margin | A second sponsor deposited 100 into a two-market root. A delegate opened and closed in ETH. Both slots ended flat without claims, the owner revoked the delegate and withdrew 98. This ran while BTC had an outstanding default and the cross root had no BTC obligation. |
| Maker live capital and queues | A short maker released seven atoms and replenished seven. A stale replay rolled back. A separate pool with 100 funded atoms paid a 50-share exit from eligible live capital, retaining 50 atoms and the original one-lot short. The attempt to force a full unwind first was refused. |
| Maker unwind, unpaid profit and continued operation | Two LPs subscribed 50 each. The original cohort retained its two-atom unpaid claim after principal release. Fresh venue enrollment committed 44 atoms for the continuing mandate and preserved the five-atom idle buffer. When the two claim atoms actually arrived they went one apiece to the historical owners. A failed enrollment rolled back the proposed capital and share changes. |
| Managed exit at maturity | An independent trader vault subscribed 100, bought from a passive vault and closed against a professional maker. Spread and two aggregate fees left 97. Each investor withdrew 48. Alice then assigned her funded half-atom to Bob, who withdrew the last atom. Seven unsolicited treasury atoms created no investor rights. The discharged cohort retired and refused to reopen. |
| Managed trading permissions | Early keeper orders, excessive price bounds, a missing revoke, a risk increase at maturity and a distribution against open exposure all failed. Publishing a quote and using it in the same transaction made the price writable and clearing refused the fill. Five captured accounts, including grant state, position and quote, were identical after rollback. Publication followed by a separately signed fill succeeded. |
| Funding and execution policy | A managed long opened via Strict Best and closed via separately signed BestOfMenu against a passive short. The independent funding reporter advanced the index from 37,499,999,994 to 41,666,666,660. Clearing recorded −4,166,666,666 and +4,166,666,666 internal funding units, with trading claims of −2 and +2 whole atoms. After fees and whole-atom debt collection, 95 funded atoms were distributed. Each investor drew 47, leaving one backed atom of fractional rights alongside the seven unsolicited tokens. |
| Liquidation | A managed position with 15 committed atoms paid a one-atom opening fee and lost ten at the authenticated mark. A funded backstop actually received the position. The root retained its 85 free atoms and the four-atom funded residual. The two investors drew 44 each with rights to the last atom. A separate passive maker takeover likewise transferred real exposure and preserved the source's exact positive equity. The passive investor configuration and treasury were byte-identical across that takeover. |
| Default containment | At BTC marks of 100 and 200, pool A's equity moved from 121 to −79 atoms. Clearing verified the deficit. Flat pool B retained its 100 funded atoms and its 12-atom gain was subject to the ordinary market payment restriction. B could publish and fill while A alone was voluntarily paused before default. ETH stayed unrestricted. |

A wider signing envelope, a shortage of viable counterparties or an illiquid claim can delay release. A positive fractional clearing residual can keep beneficial ownership alive after trading stops. The native examples exercised investor fractional cash escrow, historical whole-atom claim recovery and forced takeovers. Conversion of a permanently sub-atom clearing residual across distinct PDAs remains outside the qualified mechanism.

## Native cost and contention

Native Agave 4.2.2, private genesis `HmP9jP1BpXH3LdgCkaJhc4TJn2cshabvt3aEfYTeuWGR`. Venue programs were genesis-preloaded using the pinned schema-7 binaries. The external examples were deployed via signed upgradeable-loader instructions and checked against ProgramData. The final liquidity binary ran under the local role `liquidity-vault-release`; a clean reproduction can deploy the same binary under `liquidity-vault`. The artifact index includes SHA-256 hashes and individual signatures. Amounts in the examples are test collateral atoms.

| Individual landed V1 transaction | CU | Wire bytes | Static accounts | Writable |
| --- | ---: | ---: | ---: | ---: |
| PDA delegate opens against professional maker | 132,986 | 1,218 | 26 | 12 |
| Cross PDA delegate opens | 130,015 | 1,251 | 27 | 11 |
| Strict Best managed buy from passive maker, case 854 | 156,522 | 1,386 | 30 | 13 |
| BestOfMenu managed close after funding, case 854 | 195,104 | 1,434 | 30 | 13 |
| Professional and passive two-leg split | 348,483 | 1,430 | 33 | 15 |
| Disjoint funded pool lanes, explicit A and B | 161,266 / 149,293 | 1,122 each | 25 each | 12 each |
| Release live maker capital to fund the exit queue | 66,622 | 838 | 18 | 7 |
| Actual trading / liquidity vault takeover | 53,576 / 56,104 | 862 each | 21 each | 12 / 11 |

The two distinct fee payers submitted concurrently, and both fills landed in slot 948. They shared four writable pages, derived as the BTC long and short tick PDAs for page indices −1 and 0 in shard 0. They shared zero investor, treasury or vault configuration accounts. Passive fills use the normal maker dependencies. A managed order writes its own configuration for the one-shot authorization. The measurements above are individual transactions. They establish the actual account sets and landing behavior on this fixture. Loaded data size was unavailable in these receipts. There is no sustained-throughput estimate.

## Verification and reproduction

- **Native finalized replay.** 1,198 confirmed observations included loader writes, setup, directed refusals, intermediate fixture retries and successful lifecycles. 1,196 full V1 wires and metadata records were retrieved at finalized commitment. The indexer recovered 34 fill rows, including ten managed grant/order/revoke fills across policies 0, 1 and 2. The 124 archived failed transactions produced zero journal rows. Finalized lookup of two ETH setup transactions was pruned; the archive identifies their signatures and confirmed slots. All reported final funding, close and investor payout transactions were retained. The receipt total is not a trial-based success rate.
- **Independent financial checks.** Python exact-rational comparisons exercised 18,156 batched share/escrow cases against the Rust implementation, with 12,150 accepts and 6,006 refusals. Across 32 interleaved seeds, 5,120 actions checked custody after every step and compared 189 Rust checkpoints. The fixed-term book had 64 deterministic sequences of 100 transfers, distributions and claims checked against a separate cumulative per-investor formula. The existing venue reference suite passed 68 tests, 13,540 Rust comparisons over 2,880 actions, and 19,200 fee bundles. Rust and SDK maker pricing each matched 3,172 independent vectors.
- **Formal.** Kani verified the exact numerator reassignment function used by both vault programs, with zero of 21 checks failing and all three covers reached. The proof covers ownership conservation for that arithmetic operation. Native signed tests exercise its authority, custody, sequence and surrounding financial lifecycle.
- **Application regression.** TypeScript, 52 client tests and generated-interface checks passed. The signed schema-7 Surfpool order workload passed, followed by its custody, risk, execution, portfolio and durable-order PostgreSQL replays. The separate native vault receipts were replayed through the actual unified journal decoder. LP books are external application state and have no venue SQL projection.
- **Build.** Locked official Anza v1.54 SBPFv3 builds reproduced the three recorded hashes, with the script refusing stack overflow diagnostics. Stage-specific local programs were the only executables written to a validator. The pinned host tests and independent reference comparisons also run in PR CI.

Run these commands from the root. The [private-bank guide](../../examples/open-liquidity/README.md#reproduce-on-a-private-bank) supplies the validator environment, stage order and inputs.

```sh
source ops/env.sh
pnpm typecheck && pnpm test && pnpm generate:check
pnpm test:financial && pnpm test:makers
bash examples/open-liquidity/check.sh
bash examples/open-liquidity/build.sh
mkdir -p .local/ol
cp examples/open-liquidity/vault-common/src/rights.rs .local/ol/rights.rs
KANI_HOME="$PWD/.tools/kani/runtime" .tools/kani/bin/kani .local/ol/rights.rs --harness investor_assignment_conserves_units --output-format terse
node --import tsx tests/rpc-contract/open-liquidity/replay.ts "$RIVALT_RUN_DIR/finalized.jsonl" > "$RIVALT_RUN_DIR/replay-summary.json"
python3 tests/rpc-contract/open-liquidity/evidence.py "$RIVALT_RUN_DIR" .local/ol/bin
```

For the separate Surfpool regression set `RIVALT_V03_ELF`, `RIVALT_V03_ORACLE_ELF`, `RIVALT_MAKER_A_ELF` and `RIVALT_MAKER_B_ELF` to the same pinned venue binaries and run `RIVALT_RUN_DIR=.local/ol/surfpool RIVALT_RPC_PORT=19841 bash ops/qualify-unified-application.sh`. It uses a fresh private PostgreSQL database and separate loopback ports.

## Production activation requirements

Both examples use one isolated financial position, up to four investors, classic SPL collateral and the local oracle/funding profile. Cross-margin trading qualified at the generic controller interface. Neither example implements a cross-portfolio investor NAV. The managed reference accepts only bounded immediate orders; the release's ordinary trader delegate can use its existing resting-order API. Professional maker registration and governance approval, funding trust, insurance and existing recovery restrictions still apply.

Before accepting outside capital, qualify the intended oracle/freshness profile, collateral mint and token authorities, operational keepers, program upgrade and recovery controls, independent review of each application and its investor terms, and monitoring of unpaid claims, interruptions and escrow rights. An investor can initiate a permitted unwind without an operator at the disclosed boundary. Neither an eligible request nor a marked profit promises a cash payment by a particular time. External programs can adopt a different mandate or share policy under separate qualification. No public program address or funded migration is proposed here.

## Pre-merge review regressions

The revised external liquidity vault treats a fractional face value as a reason an eligible queue may need recovery. The ordinary checkpoint still uses whole-atom NAV. The queue threshold, deadline, price bound, fee ceiling, willing counterparty and clearing admission continue to apply. An escrow with discharged rights may return unsolicited tokens to the recorded treasury before closing. That transfer changes the physical treasury balance without crediting shares, idle capital, or the caller.

Five funded scenarios on a fresh private Agave bank exercised the revised binary. The earlier joint qualification and measurements above refer to their original binaries. The [review receipt index](open-liquidity-review.json) identifies the final executable and the signed regressions.

| Case | Verification |
| --- | --- |
| 921, discharged escrow | The last investor collected one atom. The current escrow sequence and an extra physical token could not authorize another withdrawal after the stored numerator reached zero. Closure refused a substituted destination, quarantined the surplus in the original treasury and closed the escrow. |
| 922, open profit | A one-lot short entered at 100 with 60 idle atoms and 50 of 100 shares queued. Supplying every escrow account at a mark of 99 refused redemption. At 100 the same funded checkpoint escrowed 50 atoms and the short stayed open. |
| 923, fractional loss | At a mark of 100.5 the same starting inventory left 99.5 atoms of face value. The whole-atom checkpoint refused. After the deadline, a keeper paused and unwound against another maker. At realized NAV of 98 the queue received 49 funded atoms. |
| 924, live capital | When a whole-atom checkpoint could be funded from the active lane, a forced unwind still failed. The eligible live release paid the 50-atom exit and preserved the open position. |
| 925, historical claims | Ordinary empty-escrow closure, lane rotation under fresh venue approval, and subsequent payment to the original cohort passed with the revised binary. |

To reproduce, follow the private-bank guide, deploy the liquidity example, and run the following commands sequentially on a fresh bank. The reviewed build rejects failed diagnostic scans. The bank runner supervises finalized capture and drains it before shutting down. If the final drain fails it reports the retained validator PID for recovery.

```sh
PL_REGISTRY_ID=921 PL_IDLE_ONLY=1 run liquidity
PL_REGISTRY_ID=922 OL_MARKED_EXIT=whole run liquidity
PL_REGISTRY_ID=923 OL_MARKED_EXIT=fractional run liquidity
PL_REGISTRY_ID=924 OL_LIVE_REDEEM=1 run liquidity
PL_REGISTRY_ID=925 PL_ROTATE_LANE=1 run liquidity
```

TypeScript and all 53 client tests passed, including the passive curve boundary at 500,000 lots. The host vault comparisons passed again. A shell control test exercised validator readiness timeout, unexpected capture exit, ordinary shutdown and failed final drain. An isolated build check verified that scanner status 1 permits copying, while status 0, 2 or 127 refuses to publish an artifact.
