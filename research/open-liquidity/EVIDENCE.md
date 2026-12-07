# Evidence, controls and reproduction

The merged control is `ce64373a429fd00c7ea5b37281c0ed627d8f3900`, tree `f47d6e142511849cafa874b124882baa1cba4366`. The research branch begins at that commit. Final executable source, clients and receipt exports are pinned at `e1316bc2daf6213ab418215cb1b3116020f60d07`. Its clearing overlay adds the opt-in `research-owner-unwind` profile, which includes `local-unified`. The deployment of the LP controller used signed loader instructions and compared executable bytes read back from ProgramData. The native validator was Agave 4.2.2 c9c6f328. All recorded RPC transactions use v1. Venue executables were preloaded into private genesis. [Control manifest](../../docs/verification/unified/artifacts.sha256) · [Final LP deployment receipts](evidence/deployments.json)

| Evidence | Tested boundary and how to read it |
|---|---|
| [502 control](evidence/control-502.json) | Merged clearing. Funded sponsor lifecycle, authority, binding and producer approval rotation. Code and harness in 49df2b2c. |
| [504 unwind](evidence/unwind-504.json) | Actual owner-authorized source recovery with a different willing producer and real fees, including rollback. |
| [509 mixed](evidence/native-509.json), [510 thin](evidence/native-510.json), [signed drift](evidence/drift.json), [staleness](evidence/stale.json) | Sponsor-funded canonical strategy, measured competitive fills, loss of availability, repricing and extension of actual consumed depth. PL02 source checkpoint 10e42100. |
| [512 nonzero funding](evidence/claim-512.json) | Real signed funding, funded principal release and an outstanding fraction under its original maker identity. |
| [523 pooled lifecycle](evidence/pooled-523.json), [527 two pools](evidence/multipool-527.json) | First external LP programme on 8a39ec4c. 34 retained receipts for 523. A two-pool/professional Strict Best comparison and separate trading wallets in 527. |
| [531 timed recovery](evidence/recovered-531.json) | Historical weights survived full share burn and paid out later. 50 finalized receipts. Source a88032fb. |
| [538 approved replacement](evidence/successor-538.json) | Final PLP2 programme, 65 finalized receipts including 18 expected refusals. Same terms, fresh approval, active capital and separate cash/claim ownership. |
| [542 pool comparison](evidence/multipool-542.json), [543 default](evidence/default-543.json), [544 ETH](evidence/idle-544.json) | Same final binary across both pool instances. Ten, ten and sixteen finalized receipts respectively. Include actual account addresses, expected errors, custody, CU, wire bytes and CPI depth. Four prepared risk pages account for all common writes in the concurrent pair. |
| [Epoch differential](evidence/epoch-differential.json), [interleaved financial paths](evidence/interleaved.json), [takeover](evidence/liquidation-model.json), [passive stress](evidence/stress.json) | Host evidence. Independent clearing ledger and exact rational LP expectations. Rust differential covers batch arithmetic. The Kani harness in pool/proofs/residual.rs proves the assignment identity under its representability precondition. |
| Independently checked regressions | `pnpm test:financial` passed 68 tests, 13,540 Rust comparisons across 2,880 actions and 19,200 fee bundles. `pnpm test:makers` matched 3,172 quote vectors in each of Rust and the SDK, including 1,625 expected rejections per implementation. |

Final stripped SHA-256 values obtained with the pinned SBPFv3 toolchain are below. Earlier LP versions differ. Reproduce those observations by checking out their source pins in a separate clean checkout. Case 523 used `09248b18ca1c4658d3ec1e209289ba635b3e049c340620ec0b5709dfe9707c79` and case 531 used `6013f02509b56d36b1bfc4dbb64117d2ebb40cd818934fce3f8caf5db4642396`.

| Final executable | SHA-256 |
|---|---|
| Research clearing | 6fdd251e77486b8f755717cb17369955e6cb1baa36dc1e392de2298c36fa61cb |
| Sponsor controller | 323844eaea36395ac011399f2dd41bb1ab969dd14772a62d96a642f03198058f |
| Standalone publisher built at the final source pin | 13037ae09cb283941b90a1e12a4caf42d39d3384dab9187d68c28917ca6b8b59 |
| LP programme with its constrained publisher | fc557c4a5fc09b3368e277d51b9a7d48254ac326a0b05ed2f3bbac99c9131eae |

The earlier standalone publisher artifact used for the sponsor experiments had SHA-256 `3535e07f404762699afc536d5823b19db3e81a1737c3ad2d8d344e08e862c95e`. The final source exposes its calculation as a library as well as a standalone program. Cases 538 and 542–544 used the library embedded in the loader-deployed PLP2 binary. The rebuilt standalone binary above has build evidence only.

## Host and formal checks

From the research repository root, install the pinned tools and dependencies using the [research setup](README.md). The LP programme is outside the production workspace.

```sh
source ops/env.sh
bash research/open-liquidity/build.sh
CARGO_TARGET_DIR=.local/pl/host-target cargo build --offline --locked --manifest-path research/open-liquidity/lp-program/Cargo.toml --example compare
python3 research/open-liquidity/pool/compare.py .local/pl/host-target/debug/examples/compare
python3 research/open-liquidity/pool/interleaved.py .local/pl/host-target/debug/examples/compare
python3 research/open-liquidity/pool/liquidation.py
python3 research/open-liquidity/pool/valuation.py
python3 research/open-liquidity/pool/exit_cost.py
python3 research/open-liquidity/passive_stress.py
.tools/kani/bin/kani research/open-liquidity/pool/proofs/residual.rs --harness authorized_assignment_preserves_every_unit --output-format terse
pnpm test:financial
pnpm test:makers
./node_modules/.bin/tsc --noEmit -p research/open-liquidity/tsconfig.json
```

Kani 0.68.0 reported zero failures across 21 checks and reached all three covers. This harness exercises full-width transfer arithmetic separately from authorizations and the native executable. The independent financial ledger uses its own unit scale. Native whole-atom values and independently derived fractional rights are compared after unit conversion.

## Native campaigns

Use the private validator and release ELF paths described in the [research setup](README.md). Start each campaign on a fresh bank. Wait for “Local venue ready” in the venue log. Specify the same PL_RUN directory in the validator and client shells. The following commands assume the working directory is the repository root and the pinned environment is active.

```sh
# First bank, validator shell
export PL_RUN=.local/pl/reproduce-successor
PL_RESEARCH_CLEARING=.local/pl/sbf-out/clearing.so bash research/open-liquidity/start-bank.sh

# First bank, client shell
export PL_RUN=.local/pl/reproduce-successor
node --import tsx research/open-liquidity/deploy.ts .local/pl/sbf-out/lp-program.so lp-program
PL_REGISTRY_ID=538 PL_ROTATE_LANE=1 node --import tsx research/open-liquidity/pooled.ts
```

```sh
# Second bank, validator shell
export PL_RUN=.local/pl/reproduce-two-pools
PL_STRESS_MARK=1 PL_RESEARCH_CLEARING=.local/pl/sbf-out/clearing.so bash research/open-liquidity/start-bank.sh

# Second bank, client shell
export PL_RUN=.local/pl/reproduce-two-pools
node --import tsx research/open-liquidity/deploy.ts .local/pl/sbf-out/lp-program.so lp-program
PL_REGISTRY_ID=540 PL_KEEP_ACTIVE=1 node --import tsx research/open-liquidity/pooled.ts
PL_REGISTRY_ID=541 PL_KEEP_ACTIVE=1 PL_WIDE=1 node --import tsx research/open-liquidity/pooled.ts
PL_POOL_IDS=540,541 PL_REGISTRY_ID=542 node --import tsx research/open-liquidity/multipool.ts
PL_POOL_IDS=540,541 PL_REGISTRY_ID=543 node --import tsx research/open-liquidity/pool-default.ts
PL_REGISTRY_ID=544 PL_IDLE_ONLY=1 node --import tsx research/open-liquidity/pooled.ts
```

Allow the last transaction to finalize and archive the RPC receipts before stopping each bank. For example, use `python3 research/open-liquidity/capture.py "$PL_RUN"` and `python3 research/open-liquidity/pool/export_native.py "$PL_RUN" 543 "$PL_RUN/pool-default.json" "$PL_RUN/default-export.json"`. The exporter matches version, errors and compute against finalized metadata and requires all observations for that case. Raw transactions, private local keys and validator ledger files remain in ignored storage. The option PL_STRESS_MARK changes the private fixture's signed BTC oracle input. It preserves the normal publish and clearing-refresh instructions.

The complete-fill fixture has a small number of observations per route, and quote CU is not separately attributed. Loaded-account bytes and worker assignment were unavailable. Same-slot submissions measure landing and actual writable intersections. No sustained throughput, public user capacity, mainnet loader qualification, real order-flow performance or expected LP yield can be inferred.
