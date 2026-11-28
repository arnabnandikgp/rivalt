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

### Sealed market opening

Build clearing `12aaba8d` with the funded profile above. On harness
`ded99cc3`, use `RIVALT_LISTED_DEFAULT_CASE=sealed-opening` and
`late-opening` on separate fresh venues with the same funded probe. The first
case inserts a transfer between activation and opening and checks rollback,
then signs the adjacent instructions and buys ten SOL lots. The second
opens one BTC lot before the listing attempt and compares the account bytes
and vault before and after refusal. Both cases refetch finalized transactions
and compare a second PostgreSQL replay against the on-chain accounts.

Use the same probe with `sealed-portfolio`, clearing `3a6533d4` and harness
`b82eb1ef` for trades placed after sealing. The signed sequence opened one BTC
long lot, ten ETH short lots and ten SOL long lots. Another BTC purchase
omitting the open SOL source rolled back. Supplying it let the purchase
land in 289,200 CU and 1,274 bytes. The test checked the second BTC fee,
unchanged SOL entry and lots, funding checkpoint, trader nonce and final
positions. Independent PostgreSQL replay matched 206 accounts and the
8,300,000-atom vault. A separate native boundary needs 55 atoms for the two
inline positions, 150 of SOL initial margin, 20 of SOL price loss and one of
SOL funding. With 225 funded atoms the check refused, and with 226 it passed.

For the four-market case run `RIVALT_LISTED_DEFAULT_CASE=four-market-set`
on clearing `78c93dae` with harness `9b23ec94`. Two independent sets of
three funded makers quote SOL (ID 2) and the synthetic ALT market (ID 258).
The launch rolled back when the listings were reversed. The ordered launch
cost 77,076 CU and 1,003 bytes. The owner opened BTC, ETH and SOL, bought
ALT while holding SOL, then bought SOL while holding ALT. The two orders
with another open listing used 550,496 and 566,178 CU. Omitting either
required source rolled the corresponding order back. Finalized PostgreSQL
replay matched all 222 accounts, 14 financial members and 8,600,000 vault atoms.

On the same clearing revision, run `RIVALT_LISTED_DEFAULT_CASE=four-market-recovery`
with harness `661ecb6c`. The owner withdrew collateral with four positions
open. After BTC fell, a keeper sold five SOL lots and the maintenance deficit
fell from 1,435 to 1,378 atoms after fees. The other positions retained their
lots. A subsequent fourth-market price change left an isolated maker with
100,000 cash atoms against a debt of 100,010. Terminal settlement charged
ten atoms in that market and spent zero insurance. The independent rational
reference matched each of the fourteen final member balances. The freeze used
150,287 CU and settlement used 463,787 CU. Thirteen margin accounts withdrew
7,610,999 atoms to owner wallets. Finalized PostgreSQL replay matched 223
accounts, 224 events and the remaining 24 vault atoms.

Run `large-cash-recovery` with clearing `b4f77895` and harness `810134ed`
to repeat the same loss with 5,000,000,000 atoms on a separate margin account.
The shortfall, selected ten-atom fourth-market charge and zero insurance spend
matched the smaller book. Settlement used 455,728 CU and 1,331 bytes. The
thirteen wallet exits paid 5,006,610,999 atoms. Replay matched all 223 accounts,
224 events and the remaining 24 vault atoms. A separate fractional test made
a holder of the same large balance pay three atoms in another market while
preserving the original rounding of a fractional receipt.

### Reflected default outcomes

With program `916ee6a2` and harness `15ae1fa5`, run the funded
`reflected-control` case. A permissionless settlement presented two unequal
markets as interchangeable. Clearing refused in 19,016 CU. The fourteen
member roots, both listed books, vault, safety and episode accounts matched
their prior bytes. Ordinary settlement charged ten fourth-market atoms in
456,309 CU. Thirteen owner withdrawals paid 7,610,999 atoms. PostgreSQL
replayed 224 finalized events, matching 223 accounts and the final 24 atoms.

Two separate signed fixtures exercise the positive decision without custody.
Run `ops/default-proof-smoke.sh` with `RIVALT_PROOF_SCOPE=mirror` for the
two-market comparison, including unequal retained fees. Run it with
`RIVALT_PROOF_SCOPE=reflected-indexed-default` at `66135547` to verify the
complete allocation on synthetic frozen terms. The independent rational
reference counts 100 feasible and 70 protected plans. The losing finalist
refused in 354,982 CU. The winning instruction used 391,788 CU and 848 bytes;
its finalized return data matched all eight reference balances including
the two creditors paid seven and eight. These fixtures exercise no wallet exits.

### Reserve use in a default tie

On `857cd569`, run `RIVALT_PROOF_SCOPE=reserve-indexed-default bash ops/default-proof-smoke.sh`.
The independent model ranks 100 physically feasible plans, of which 70 protect
the creditors. The two finalists each recover three BTC and three ETH atoms.
One spends a SOL insurance atom and yields nine whole atoms to the SOL creditor.
The other preserves that reserve and pays the creditor its protected seven.
The signed read-only fixture rejected the extra draw at 443,948 CU and verified
the winning plan at 471,261 CU. Both transactions used 1,209 bytes and had
matching finalized RPC and WS outcomes. Returned cash for all nine members
matched the independent model. This fixture exercises synthetic frozen claims
with no custody or wallet transfers.

### Three funded makers in one loss market

Run the funded probe with clearing `fd1dad86`, harness `fc09dd9a` and
`RIVALT_LISTED_DEFAULT_CASE=inventory-recovery`. A trader with 30,030 atoms
bought one BTC lot at 60,002 from each of three funded makers. At the frozen
index of 50,000 each maker was owed 10,002. Trading fees had left the trader
29,991 atoms. BTC insurance contributed nine. Of the remaining six atoms of loss,
each equally exposed maker bore two. The independent check verified all eleven
balances and the decoded event. Clearing refused an understated payout in
127,799 CU with balances unchanged. Settlement used 196,639 CU and 1,048
bytes. Ten owner withdrawals paid 7,330,000 atoms; PostgreSQL replay
matched 207 accounts, 131 events and the remaining 30 venue fee atoms.

Two scoped native cases check unequal gains of 2, 4 and 6 with charges of
1, 2 and 3, and three debtors matched to three makers without reusing lots.
The signed case exercised an independently funded BTC loss.

On clearing `0dbe42e5` and harness `b7d7fb4c`, run `linked-inventory` to
reverse the counterparties. Three traders bought from one BTC maker. One
trader also sold two ETH lots to a separate ETH maker. At the freeze, the BTC
maker owed 1,000,017 atoms. Its 1,000,002 cash and nine BTC insurance atoms
paid each trader 333,337 of the 333,339 owed. The cross trader used 30,005
cash and 29,999 of these receipts to pay all 60,004 owed on ETH. ETH insurance
spent zero. The understated payout refused and the frozen state matched its
prior bytes. Settlement used 221,813 CU and 1,081 bytes. Eleven accounts
withdrew 8,330,000 atoms. PostgreSQL replay matched 209 accounts, 142 events
and the remaining 42 atoms, including three of unspent ETH insurance.
A native control refuses a full charge that would reduce a foreign creditor's
receipt. Another reaches the complete recovery bound in two markets at once.

### Signed fractional claim regression

For the original solvent snapshot, use harness `122029a5`, clearing
`69c2f5d5` and the `claim-precision` case. Two signed funding reports
establish and close a nonzero SOL premium window. The harness saves the
finalized margin bytes and compares both integral and fractional claims
with the independent rational model.

For signed fractional default, build `listed-venue-default` from the
program revision below using the preceding build procedure. Run these cases
from harness `264a1198` with the absolute artifact directory exported.

```sh
source ops/env.sh
export RIVALT_ROUTER_REVISION=6c030afbc9ed66ae100bbc9bff7de0e15f44412f
export RIVALT_SETTLEMENT_PROBE=execution-router-funded-listed-default
RIVALT_LISTED_DEFAULT_CASE=fractional-clipping bash ops/scalable-settlement-smoke.sh
RIVALT_LISTED_DEFAULT_CASE=fractional-reduction bash ops/scalable-settlement-smoke.sh
RIVALT_LISTED_DEFAULT_CASE=residual bash ops/scalable-settlement-smoke.sh
```

Start with the funded BTC/ETH/SOL positions and measure the actual SOL funding
index. Reconstruct frozen claims from the signed fills and funding window.
Independently enumerate the recovery plans and compare each terminal balance
with the expected whole-atom allocation. Decode the finalized settlement event and compare the selected
plan, charges, per-market insurance draw and every account balance. Check the
vault and SPL wallet delta on every withdrawal and reconcile the finalized journal in PostgreSQL.
The integral residual case checks compatibility with previously accepted books.
[Settlement arithmetic](../clearing/default-plan-verification.md#precision-of-listed-market-claims)

### Wider payment grids

Build clearing `24dea6dde3e61d8930dda1b3dac989638eddc293` using the
listed-default build procedure above. From harness `b8720019`, select that
build and run the following cases in fresh local venues.

```sh
export RIVALT_ROUTER_REVISION=24dea6dde3e61d8930dda1b3dac989638eddc293
export RIVALT_SETTLEMENT_PROBE=execution-router-funded-listed-default
RIVALT_LISTED_DEFAULT_CASE=wide-grid bash ops/scalable-settlement-smoke.sh
RIVALT_LISTED_DEFAULT_CASE=residual bash ops/scalable-settlement-smoke.sh
RIVALT_LISTED_DEFAULT_CASE=fractional-reduction bash ops/scalable-settlement-smoke.sh
```

The wide case collects against BTC and ETH in a 701:3500 ratio. A four- or
five-second signed SOL funding window adds a separate fractional claim. The
harness checks the denominator against both source fractions before sending
the settlement transaction. Each case checks finalized insurance and charges,
every member balance, each wallet delta and PostgreSQL replay. The separate
three-member native regression directly inspects both exact creditor receipts
before whole-atom wallet rounding.

### Funded listed venue membership

Build clearing `f83f4bea35dc299df1c458e6cdb8506346ba6efd` using the listed-default
procedure above. Select that revision and its build directory, then run the
cohort case from harness `c1063d65`.

```sh
export RIVALT_ROUTER_REVISION=f83f4bea35dc299df1c458e6cdb8506346ba6efd
export RIVALT_SETTLEMENT_PROBE=execution-router-funded-listed-default
RIVALT_LISTED_DEFAULT_CASE=cohort-admission bash ops/scalable-settlement-smoke.sh
```

Provision BTC/ETH recovery space for 13 financial accounts and activate the
13th. Verify that the funded listed opening refuses this roster. After the
owner deactivates its empty account, open with 13 registered and 12 financial.
Check the sealed roster with fresh signed membership requests, then run the
insured BTC/ETH/SOL default and reconcile each withdrawal and the registered
account through PostgreSQL replay.

With program `fb7d1bfd` and harness `f39a14ea`, use
`RIVALT_LISTED_DEFAULT_CASE=terminal-roster` to test the 32-revision
boundary. Ten additional roots deposit 1 through 10 atoms. The 23rd financial
root prevents opening. Its owner deactivates it, and 22 roots participate in
the signed insured default. Twenty owner withdrawals must include all ten
additional deposits. Replay checks 23 registered, 22 financial, 227
reconciled accounts and 68 atoms in the vault.

### Funded search above sixteen plans

Use clearing `f83f4bea` and the same build setup as the membership case.
From harness `4e010fe6`, run the following checks.

```sh
python3 -m unittest discover -s tests/financial -p test_indexed_default_wire.py
RIVALT_LISTED_DEFAULT_CASE=full-charge bash ops/scalable-settlement-smoke.sh
```

The signed case holds one BTC lot, ten short ETH lots and ten long SOL lots
on a single funded account. The independent model enumerates all BTC charges
from zero to three atoms and all ETH charges from zero to fifteen. Compare
the best of those 64 allocations with the finalized event’s charges, insurance
and member balances. Reconcile ten owner withdrawals and the retained vault
balance to a fresh PostgreSQL replay. The Python suite also tests the 16/17
wire boundary and a separate partial optimum with a protected ETH creditor.

### Protected partial recovery

Build the listed default profile on `c3e287ab` using the funded venue recipe.
On harness `232b4f9d`, select the signed round trip and default below.

```sh
export RIVALT_ROUTER_REVISION=c3e287ab6eb607f3c74438fe021a94d58b9f5654
export RIVALT_SETTLEMENT_PROBE=execution-router-funded-listed-default
RIVALT_LISTED_DEFAULT_CASE=protected-partial bash ops/scalable-settlement-smoke.sh
```

A second trader closes a BTC round trip for 1,996 atoms of profit. Another
trader holds BTC, ETH and SOL and needs the BTC proceeds to pay an ETH creditor.
Exhaustively rank all 21 choices. Compare the selected charge, insurance and
wallet balances with the signed settlement event, nine withdrawals and a fresh
PostgreSQL replay. The native four-member regression separately rejects a safe
but inferior charge, a charge that harms ETH and incorrect terminal rates.

### Matching a debtor’s available lots

Build clearing `4c5611cd` with the listed-default recipe. From harness
`22947754`, run the funded probe with `RIVALT_LISTED_DEFAULT_CASE=matched-lots`.
Two funded traders buy a BTC lot from the same maker. One also owns positions
in ETH and SOL and defaults. Compare the 246 exhaustive choices with the
signed event, each owner’s token delta and the finalized PostgreSQL replay.
The companion native case has a binding physical limit. A four-lot winner
can give up eight atoms in total. Its insolvent opponent holds one lot worth
two atoms. Three further lots face a solvent trader and cannot be seized.

### Backed closed claims beside open positions

Use clearing `9803e494` with the listed-default build recipe, harness `250a2d73` and
`RIVALT_LISTED_DEFAULT_CASE=backed-closed` with the funded probe. The trader
buys and closes one BTC and one ETH lot. It owes 20,004 BTC-market atoms,
is owed 24,996 ETH-market atoms and has 15,961 funded atoms. A different
trader then buys ten SOL lots from a funded maker. Check the 20,004-atom
BTC creditor withdrawal against the SPL vault and wallet. Compare both SOL
roots, the listed book and venue safety byte for byte through payment. Reject
an incomplete roster and a second payment. For the paired freeze, fetch the failed finalized transaction and decode the rejected instruction. It must be the terminal settlement. Replay the finalized transactions
into fresh PostgreSQL and reconcile all Financial members and accounts.

### Maintenance liquidation on the funded listed venue

Build the funded listed-default profile and use the funded probe with
`RIVALT_LISTED_DEFAULT_CASE=maintenance-liquidation`. A trader owns one BTC
lot, is short ten ETH lots and owns ten SOL lots. After an ETH price rise,
a separate signer reduces the SOL position against a funded maker. Compute
maintenance and adverse claims independently from the three market bounds,
then compare the fee, each side's lots, the vault and the finalized journal.
Include a healthy target, a growing position and a stale generation as
signed refusal cases. On clearing `7e201fd1` and harness `6cd32b95`, move
ETH to 31,729 after the seven-lot reduction and verify the eight-atom deficit.
Check the ordinary one-lot sale refuses. Three equal bids exhaust the
bounded search for an excessive two-lot close. Give just one maker a bid
that meets the keeper’s 303-atom minimum proceeds for two lots and verify
that excess close refuses on financial admission. The one-lot sale at 152
restores maintenance after its fee. A further forced sale must refuse.
The finalized run reconciled 264 events and 209 accounts. [Maker liquidation](../clearing/risk-and-resolution.md#maker-liquidation)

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
