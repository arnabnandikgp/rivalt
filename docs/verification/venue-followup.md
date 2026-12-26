# Venue qualification after VQ02

These local tests retain the financial code at `516bbd1f`. The [first 15 banks](venue-qualification.md) remain a separate, frozen baseline. All balances and demand are synthetic. For replay use the repository root, `source ops/env.sh` and the private inputs from the named run. Rebuilding a bank requires a fresh output directory.

## VQ03 · Concurrent BTC and ETH losses

**Passed for this portfolio on schema 7.** One new Surfpool bank finalized 483 numbered transactions including setup, with 415 commits and 68 expected refusals. Three cross sessions projected through PostgreSQL twice. This adds `record_cross_deficit` to the signed inventory.

Start with two one-lot longs at 100 and 26 cash before two fees. Both clearing marks change in one transaction after a separate paired oracle publication. At 90 the account has four atoms of equity. Liquidation can begin, but recording a deficit fails. At 30 the debts are 70 each against the same 24 cash. A premature collection fails. Recording the deficit once and repeating the stale step produces one transition.

| Checkpoint | Cash | BTC and ETH cross holds | Isolated BTC hold | Pool increase |
|---|---:|---|---|---:|
| Below maintenance | 24 | 0, 1 | No | 0 |
| Deficit recorded | 24 | 1, 2 | No | 0 |
| Isolated case joins BTC epoch 2 | 24 | 1, 2 | Yes | 0 |
| Deposit 116 | 140 | 1, 2 | Yes | 0 |
| Collect in one transaction | 0 | 0, 1 | Yes | 70 each |

The initial ETH hold belongs to a different cross margin. Both markets still refuse payment. A third market pays. Both positions remain open and this session is incomplete. The deposit supplies the exact shortfall externally. These results establish neither loss absorption without replenishment nor full cross resolution. The offline check compares five selected decoded snapshots against independent cash, pool, custody, epoch and hold deltas and joins both collection events to one signed original. It trusts the fixture's snapshot reads. It does not scan every account between steps.

Use the four unified ELF variables in the [initial reproduction instructions](venue-qualification.md#reproduction).

```sh
RIVALT_RUN_DIR=.local/vq-shock RIVALT_UNIFIED_SCENARIO=shock bash ops/qualify-unified-application.sh
python3 -B ops/venue-extended.py shock .local/vq-shock
```
## VQ04 · Funding interruption

**Passed on a signed schema-6 LiteSVM fork.** The private VQ01 funding snapshot, original binaries and synthetic keeper roles were reused. The fork clock advances by instruction. Nine tracked financial account images ended unchanged. The test checks the epoch, prior index, increment, reason and coverage in each reported event. On refused sends it also compares the risk, funding and accumulator bytes.

| Epoch | Covered seconds | Result |
|---|---:|---|
| 1 | 2,910 | Missing boundary, zero |
| 2 | 3,480 | +10¹² index units |
| 3 and 4 | 0 each | Two separate zero increments after silence |
| 5 | 3,480 | Fresh inputs resume, +10¹² |
| 6 | 2,879 | Insufficient coverage, zero |
| 7 | 2,880 | Exact threshold, +10¹² |

One second before the second lost epoch's grace deadline, the first can finalize. The SDK waits on the second. Clearing rejects both an early send and a subsequent duplicate. Total activity including setup and freshness controls was 2,101 accepts and seven expected refusals. A separate control reproduced the original 864 accepts and four refusals. Service tests cover alternating sample windows and disagreeing observations separately. This leaves real provider availability, market representativeness and concurrent operator recovery open. Silent hours do not create retroactive payments.

```sh
bash ops/venue-outage.sh .local/vq-local .local/vq-outage
pnpm test packages/services/src/funding-cohort.test.ts
```
