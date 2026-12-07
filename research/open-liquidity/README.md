# Open Liquidity research

The control is the freshly fetched main commit `ce64373a429fd00c7ea5b37281c0ed627d8f3900`, tree `f47d6e142511849cafa874b124882baa1cba4366`. All research belongs to the single branch `research/open-liquidity`. Financial balances below are in indivisible test collateral atoms. The mint has six decimals.

**PL01–PL04 final research checkpoint.** Start with the [implementation handoff and decision](IMPLEMENTATION.md). The [evidence index](EVIDENCE.md) identifies the executable versions, signed transactions, model comparisons, limitations and commands.

## Control and method

Clearing and the maker crate are 0.3.0. The unified clearing account, cash and order-signature schema is 7. Canonical maker quotation uses ABI 1. The SDK and maker kit are 0.1.0. Use `local-unified` for clearing, `local-pricing` for the two registered maker deployments, and `local-marks` for the fixture oracle. The default build disables financial writes. The release ELF hashes are in `docs/verification/unified/artifacts.sha256`. Each run uses a private native Agave 4.2.2 bank (revision c9c6f328), version-1 transactions, a shared collateral vault and the four schema-7 fee counters. The four venue programs are preloaded. The sponsor controller in each run is deployed through signed loader instructions, then read back and compared with its local ELF.

## PL01 checkpoint

An external program can own an ordinary funded maker. A wallet creates a controller configuration and the controller signs as its unique maker PDA. Clearing and the venue governance enforce the same capital, registration and margin rules as for a wallet maker. An unrelated trader can fill it without supplying the controller program, its configuration, its collateral wallet or its authority. See [operations and limitations](PL01.md) and [the control receipts](evidence/control-502.json).

The hypothesis for recovery was that the capital owner could reduce inventory independently of its original producer. On the control, rotating only the original producer's upgrade authority prevented all three order policies from closing the open position even though the executable bytes were unchanged. The same rotation did permit flat and settled retirement. The research instruction uses an explicit order on the existing planner, directed at a separately authorized, willing maker. The owner granted a new, recovery-specific signing right through CPI. The approved research boundary also separates release of flat funded principal from final retirement of an unpaid claim. These are private research changes.

## Reproduce

Install the pinned repository tools as described in `docs/operations/local-development.md`, install workspace dependencies with `pnpm install --frozen-lockfile`, and link `research/open-liquidity/node_modules` to `../../tests/rpc-contract/node_modules` for the standalone scripts. Build the control from the pinned checkout with `ops/build-unified.sh`. Set `RIVALT_PLATFORM_TOOLS` to the extracted official v1.54 platform-tools directory. From the root use the following commands. Run the validator and client in separate shells on the same host.

```sh
source ops/env.sh
bash research/open-liquidity/build.sh
python3 research/open-liquidity/unwind_reference.py
python3 research/open-liquidity/fractional_exit.py
export PL_VALIDATOR=/absolute/path/to/instrumented/solana-test-validator
export PL_CONTROL_ELFS=/absolute/path/to/pinned/control/ELFs
export PL_RUN=.local/pl/fresh-control
bash research/open-liquidity/start-bank.sh
```

```sh
source ops/env.sh
export PL_RUN=.local/pl/fresh-control
node --import tsx research/open-liquidity/deploy.ts .local/pl/sbf-out/controller.so
PL_REGISTRY_ID=502 PL_ROTATION=1 node --import tsx research/open-liquidity/lifecycle.ts
python3 research/open-liquidity/capture.py "$PL_RUN"
```

For the unwind use a fresh run directory, set `PL_RESEARCH_CLEARING=.local/pl/sbf-out/clearing.so` on the bank and add `PL_UNWIND=1` on the client. The optional bank switch `PL_SHORT_ETH=1` uses the built-in 60-second funding profile on ETH and runs the demo publisher more frequently. The control and candidate remain separate banks. The bank accepts loopback traffic only. Raw transactions, native ledger data and generated private keys remain under ignored local paths.

## Evidence boundaries

A finalized receipt supplies compute units, wire bytes, static and writable key counts, invocation depth and success status. The RPC did not return loaded data bytes. One signed execution per named path establishes behavior and fixture cost. Throughput, production deployment, live maker profitability, public LP deposits and external hedging are outside this experiment.

[PL02 results](PL02.md) include passive-only, professional-only and split allocation, a financially inadmissible better-priced quote, and an order whose winning maker changed after the wallet signed. For cases 509 and 510 deploy `oracle-publisher.so` with `deploy.ts <ELF> oracle-publisher`, then run `lifecycle.ts` with `PL_PASSIVE=1` and a fresh `PL_REGISTRY_ID`. Add `PL_THIN=1` for case 510. Run `reliability.ts` after 509 and 510 on the same fresh private bank. Case 512 additionally uses `PL_SHORT_ETH=1` on the server and `PL_FUNDING=1 PL_CLAIM_EXIT=1` on the client. Run `funding-keeper.ts` during the position holding period to qualify the independent funding reporter. The fixture's coherent ETH maker anchors support an actual report. A stale report must be re-read before retry. Full native receipts should be captured incrementally on short-retention validators.

The LP balance sheet, common post-unwind NAV and approved threshold and maximum wait are recorded in [the PL03 working specification](pool/PL03.md).

The [signed LP checkpoint](pool/PL03.md) and [two-pool native experiment](PL04.md) now include custody, operator-independent unwind, the common post-cost share valuation, funded fractional escrow and writable intersections. The final version also qualifies partial redemption with continued operation, the actual market default gate and an unaffected ETH redemption.
