# Venue qualification

**VQ01 is limited.** On the financial code at `516bbd1f`, eight fresh banks produced 2,322 finalized signed transactions, including 406 expected refusals. 70 of 88 clearing entry points committed at least once. The [machine-readable report](venue-qualification.json) identifies every remaining entry point, each loaded clearing hash, per-run receipt digest and the much smaller set observed with a financial model. All funds were synthetic. No permission or production profile changed.

## How to read the evidence

1. **Signed inventory.** Join the handlers in `lib.rs`, the [writer inventory](../design/recovery.md#writer-inventory) and both schema-7 IDLs. Check numbered originals against fetched transactions, including v1 account keys, instruction data, signatures, message blockhash and outcomes. The four columns count successful top-level instructions, prior instructions rolled back by a later failure, the failing instruction, and instructions skipped after that failure. Counts include repeated setup and the separate signed price publication. The funding keeper restart has its own check outside the numbered corpus.
2. **Financial reconciliation.** In the native cases, capture one prestate and every sequential send from the named fixture boundary. Require the blocks observed at confirmation to finalize with the same hashes. Join clearing images and SPL changes to the receipts. Match the complete clearing images at named checkpoints with the independent Rust register scan. The Python [scenario book](../../tests/reference/venue.py) computes expected cash, fees, open lots, basis, claims, reserves, pool, physical flows and journal changes from specified actions using the reference leg. Fees remain inside active capital until folded. All seven unallocated vault atoms stay unallocated. Frozen lots and historical cash stop counting when transferred. Verify net lots and `T - S + X = 0` at each observation, including unchanged refusals.
3. **Projection.** Compare observed final fill states and fee accruals, collection and payment events or receipt journals with bank state. Replay recovery events twice. The application cases use their own signed RPC, WebSocket and PostgreSQL checks. The capital case uses direct position assertions and the common custody and risk projections. Replay files record an earlier successful live check. Offline replay does not rebuild PostgreSQL.

Each native transaction has one poststate, including a bundle with several instructions. `measured` counts successful instructions inside those transactions. This does not prove every field of every such instruction independently. The tests trust a private sequential bank, fixed participants, zero funding in the modeled legs and the harness's finalized capture. They do not establish complete discovery on an external RPC, solvency at arbitrary scale or the performance of real liquidity.

## VQ01 · Financial conservation and coverage

| Case | Profile and runtime | Committed | Refused | Evidence |
|---|---|---:|---:|---|
| orders | Private recovery, Agave | 136 | 29 | 31 sends, 12 register checkpoints, two cash cycles and two packed orders |
| receipt | Private recovery, Agave | 116 | 29 | 8 sends, 5 checkpoints, four lots transferred once |
| local | Schema 6, Surfpool | 373 | 71 | Durable orders, funding and one keeper original reconciled to one event |
| lanes | Schema 6, Surfpool | 58 | 32 | Maker pricing, lane retirement and owner withdrawal |
| settlement | Schema 6, Surfpool | 350 | 73 | Collection, holds and fee sweeps |
| cross | Unified, Surfpool | 402 | 63 | One 60-atom balance applied to two 50-atom debts |
| packed | Unified, Surfpool | 381 | 71 | Packed order lifecycle and replay |
| capital | Unified, Surfpool | 100 | 38 | Live release, unwind, claim-only retirement and late payment |

All 39 measured sends matched, including five refusals with unchanged clearing and tracked SPL images. A 10-atom debt collected during release appears in `WithdrawalCollection`. A replay using only `ClaimChanged` would miss it. In the receipt case 12 insurance atoms entered custody, 2 covered written-off debt and 10 returned. The independent short and receiver retained four opposing lots. In the cross case a single collection credited BTC 50 then ETH 10. The unresolved ETH debt remained 40. The cross check compares the signed allocation to an independent calculation and the application projection. Full per-send cross portfolio reconciliation remains open.

The host suite passed 83 reference tests, 13,540 Rust comparisons across 2,880 actions, 19,200 fee bundles and 3,172 maker vectors in both implementations. Separately, the in-process funding fixture reported 84 checks and the hourly forks recorded 864 accepts and four refusals. No new Kani result, scheduling measurement, long soak or independent participation result is claimed.

## Reproduction

Use the [local setup](../operations/local-development.md), a fresh checkout with the R05 fixture commit available, and an empty run directory per case. The archived bootstrap is pinned by `ops/recovery-bank.py`. Agave 4.2.2 verifies dumped program bytes against the supplied binaries. The application checks used Surfpool 1.7.0 and local PostgreSQL 14.25 on a private Unix socket. The container service was offline. The optional socket path leaves the standard container check unchanged. Run SDK regeneration before starting banks. Run these commands sequentially from the repository root.

```sh
source ops/env.sh
pnpm build:programs
# Set RIVALT_PLATFORM_TOOLS (v1.54), RIVALT_AGAVE_VALIDATOR and
# RIVALT_UNIFIED_OUT as in the implementation stack report.
bash ops/build-recovery-shadow.sh --payments
bash ops/build-recovery-shadow.sh --unified
python3 -B ops/qualify-venue.py capture orders
python3 -B ops/qualify-venue.py capture receipt

export RIVALT_VENUE_SOCKET=1
RIVALT_RUN_DIR=.local/vq-local RIVALT_V03_FUNDING=1 pnpm qualify:local
RIVALT_RUN_DIR=.local/vq-settlement RIVALT_V03_SETTLEMENT=1 pnpm qualify:local
RIVALT_RUN_DIR=.local/vq-lanes RIVALT_V03_MAKERS=1 RIVALT_V03_LANES=1 \
  RIVALT_V03_FINE=1 RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1 \
  RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1 \
  RIVALT_V03_ELF=.local/v03/orders/rivalt_v03_clearing.so \
  RIVALT_MAKER_A_ELF=.local/v03/maker-a/rivalt_v03_maker.so \
  RIVALT_MAKER_B_ELF=.local/v03/maker-b/rivalt_v03_maker.so \
  bash ops/v03-custody-smoke.sh

export RIVALT_V03_ELF="$PWD/.local/unified.so"
export RIVALT_MAKER_A_ELF="$RIVALT_UNIFIED_OUT/maker-a.so"
export RIVALT_MAKER_B_ELF="$RIVALT_UNIFIED_OUT/maker-b.so"
export RIVALT_V03_ORACLE_ELF="$RIVALT_UNIFIED_OUT/rivalt_v03_test_oracle.so"
for scenario in cross orders capital; do
  RIVALT_RUN_DIR=".local/vq-$scenario" RIVALT_UNIFIED_SCENARIO="$scenario" \
    bash ops/qualify-unified-application.sh || exit 1
done
# Set ORDERS and RECEIPT to the two printed native fills paths.
python3 -B ops/qualify-venue.py replay --orders "$ORDERS" --receipt "$RECEIPT" \
  --local .local/vq-local --settlement .local/vq-settlement --lanes .local/vq-lanes \
  --cross .local/vq-cross --packed .local/vq-orders --capital .local/vq-capital \
  --out .local/venue.json
```

Preserve the generated report and the private replay inputs separately. Use the hashes of the dumped binaries when comparing runs. A new compile, changed writer or different profile needs its own evidence. [Prior implementation qualification](implementation-stack.md)
