# Verification and qualification

Use the smallest check that exercises the changed behavior. For a financial transition, derive expected values independently and verify the actual handler. Select the binary and helper expected by each harness. The fresh-demo installer and historical smoke wrappers have distinct artifact formats. For an integrated claim, submit the signed transaction, fetch its finalized RPC result, inspect the account and token changes, and replay the finalized history through PostgreSQL. A local calculation, simulation, submitted signature and wallet receipt establish different facts.

## Checks by change

| Change | Focused checks |
|---|---|
| Documentation | Check local links and heading anchors, referenced files and commands, `git diff --check` and `python3 ops/check-evidence-policy.py`. |
| Accounts, wire or SDK | `python3 ops/wire_contract.py`, `pnpm generate:check`, `pnpm typecheck`, affected instruction/IDL conformance and signed rollback cases. [Isolated legacy client](../../tests/anchor-conformance/) |
| Prices, margin, cash or default | [Independent financial models](../../tests/financial/) and the affected Rust crate. Exercise boundary, fee, funding, fractional ownership and conservation through the appropriate [RPC harness](../../tests/rpc-contract/). |
| Maker quote or router | `python3 tests/financial/test_maker_curve_contract.py`, `python3 tests/financial/check_liquidity_allocation.py`, affected SDK tests, and a signed fill/refusal using the intended deployment profile. |
| Funding or services | `bash ops/funding-publisher-smoke.sh` or `bash ops/liquidity-services-smoke.sh` with their pinned artifacts. Verify actual report expiry or restart/replay for the affected path. |
| User-facing trade and payout | Verify wallet review and guards, actual fills, fees, inventory, funded and unpaid balances, vault movement and fresh SQL replay. [Wallet workload](local-development.md#wallet-load-comparison) |
| CI scope | [Workflow](../../.github/workflows/pr-checks.yml) and [scope selector](../../ops/ci-scope.py). Broad regression belongs in the relevant CI jobs. |

### Local qualification and PR checks

Before opening a PR, exercise the changed behavior. Record the command, program
and harness revisions, deployment profile and result for a signed qualification.
Reuse that result across the stack while its source, inputs and dependencies are
unchanged. If a later layer changes them, rerun the affected scenario on the
combined revision. Program builds, IDL generation from Rust, Surfpool transactions
and PostgreSQL reconciliation run locally.

GitHub selects checks from the PR's delta against its parent. Documentation-only
PRs run repository guards. Trader changes run the trader and demo tests and build
the UI. Indexer changes run indexer and consumer tests. Shared SDK or event format
changes run the full client suite. CI owns the broad client regression so a local
pre-PR run can focus on the specific change.

Shared financial crates and Rust dependencies select the broader reference tests.
Indexed default changes select the settlement verifier, funded-book and Python
rounding and allocation regressions. Rust fixture changes select the corresponding
native crate. CI checks the generated SDK against the committed IDLs on shared
client changes. A clean CI run covers the selected host checks. Signed financial
acceptance uses the separately recorded deployment and wallet results.

## Funded venue default and creditor wallet exits

Use this check for a change to venue freeze, insurance, complete-book settlement
or owner exits. The reviewed comparison used two clean checkouts. Build the
`listed-venue-default` profile on clearing `69c2f5d559221309107055ace615d35cff7d115b`.
Use harness `49623912407acd0f124d6038ff230cdcf3e55dfd` to run two fresh
BTC/ETH/SOL venues. Follow the [artifact setup](local-development.md#reproducing-a-qualification)
in both checkouts.

In the program checkout, choose an unused build directory under `.local/`.
The build script records the source revision, selected profile and binary hashes.

```sh
source ops/env.sh
export RIVALT_SETTLEMENT_ARTIFACT_DIR="$PWD/.local/profit-attribution/listed-default-$(date -u +%Y%m%dT%H%M%SZ)"
RIVALT_ATTRIBUTION_DIR="$RIVALT_SETTLEMENT_ARTIFACT_DIR" \
  RIVALT_ATTRIBUTION_PROFILE=listed-venue-default bash ops/build-profit-attribution.sh
```

Switch to the harness checkout in the same shell to reuse the exported path.
If using a separate shell, set `RIVALT_SETTLEMENT_ARTIFACT_DIR` there to the
absolute directory printed by the build. Each wrapper invocation uses a fresh
run directory by default.

```sh
source ops/env.sh
export RIVALT_ROUTER_REVISION=69c2f5d559221309107055ace615d35cff7d115b
export RIVALT_SETTLEMENT_ARTIFACT_DIR="${RIVALT_SETTLEMENT_ARTIFACT_DIR:?set this to the absolute program build directory}"
export RIVALT_SETTLEMENT_PROBE=execution-router-funded-listed-default
RIVALT_LISTED_DEFAULT_CASE=insured bash ops/scalable-settlement-smoke.sh
RIVALT_LISTED_DEFAULT_CASE=residual bash ops/scalable-settlement-smoke.sh
```

Compare the proposed allocation with the independent whole-book reference.
For the insured case, verify that the frozen shortfall is covered, the charge
to winning positions is zero and creditors can withdraw in full. For the
residual case, check each market's insurance spend and each winner's charge.
In both cases reconcile all funded entitlements and retained fees to the vault,
each signed withdrawal to its SPL wallet, and the finalized events to a fresh
PostgreSQL replay. Check atomic refusal on omitted members, incorrect plans
and replay of a settled episode. [Measured outcomes](performance.md#default-and-wallet-exits) · [Funded harness](../../tests/rpc-contract/funded-listed-default.ts)

## Choosing a comparison workload

| Change under test | Acceptance |
|---|---|
| Margin width or cash access | Compare the maximum cash withdrawal against independently enumerated funding endpoints. Exercise one atom above the maximum, missing markets and live reservations. Check both sides of internal transfers and verify the wallet token delta on withdrawals. [Native and signed width recipes](https://github.com/arnabnandikgp/rivalt/blob/ef9ba31aac8fed71c917eafa50f3d29ae5762e77/docs/operations/validation.md#local-qualification-and-pr-checks) |
| Closed-profit eligibility or backing | Compare open, partially closed and flat claims. On an open book, shock an idle debtor, change membership and restart the worker. Check rejection while underfunded and the owner's withdrawal after recovery. Count individual debtor checks and competing fills. [Grouped workload recipe](local-development.md#reproducing-a-qualification) |
| Wallet flow, quoting or funding | Compare the same offered trace and funded books across arms. Count offered, eligible, signed, refused and finalized orders, with fees, filled notional, funding coverage and time to wallet. Verify the actual filled legs, source times, wallet balances and finalized journal. [Wallet controls](local-development.md#wallet-load-comparison) |
| Liquidation or default under load | Verify receiver consent and capital, deficit reduction after fees, preservation of foreign creditors, progress through restart and final owner exits. Vary debt concentration separately from participant count. Findings 5 and 8 track the deferred combined exercise. [Scorecard](qualification-scorecard.md#findings-to-revisit) |

Report program and harness commits, workload denominator, result and remaining
limits in the PR. Raw logs, transactions and evidence stay in their ignored
local paths. Historical devnet observations and earlier fixture acceptance are
available through the [history index](../HISTORY.md).

## Local Kani pilot

Use Kani 0.68.0 and its matching nightly. Install with
`cargo install --locked --version 0.68.0 kani-verifier` and `cargo kani setup`.
These harnesses call the same Rust functions as clearing.

```sh
cargo kani --lib -p financial-core --harness fee_batches_conserve_atoms
cargo kani --lib -p clearing --features grouped-credit \
  --harness covered_row_can_pay_both_debts --harness adding_a_row_preserves_each_members_bound
```

| Property | Symbolic domain and boundary |
|---|---|
| Fees, insurance and retained cash agree across batching and an unchanged checkpoint adds zero | Two unsigned 16-bit fees, two lanes, all four opening remainders, 16-bit starting balances and a 64-bit opening classified count. The caller authenticates the lane addresses. [Fee proof](../../crates/financial-core/src/fee_lanes/proofs.rs) |
| A rebuilt group can skip a debtor safely | One BTC/ETH row with 0 or 1 funded atom, −2 through +2 lots per market, signed 8-bit fixed offsets around minus half its scaled cash, and signed 8-bit funding-adjusted price coordinates. Any point inside an accepted rectangle covers both debts. A separately checked two-row rebuild can accept only where each row can accept individually. [Group proofs](../../programs/clearing/src/shadow_coverage/groups/proofs.rs) |

Proofs include reachable nontrivial success cases and unwinding checks. Registry
membership, refreshes after fills, realistic ranges and deployed execution still
use independent financial tests and signed qualification. Run these proofs locally
when their rules change. Hosted PR checks retain their existing scope.
