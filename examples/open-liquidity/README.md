# Two external vaults on one Rivalt market

Both examples have their own program ID, treasury, investor ledger and authority PDA. Clearing sees an ordinary funded maker or trader. These are private-bank reference applications for developers. Neither program registers deposits with a venue-level LP system.

## Liquidity vault

The 1,280-byte Borsh configuration binds the operator, collateral, treasury, single market and maker registration. Derive the capital authority from `["pl-owner", config]` and the price signer from `["pl-price", canonicalBook]` under the vault program. A separate 512-byte distribution record holds exact investor entitlements. Its treasury authority derives from `["pl-tail", distributionRecord]`. The initializer and configuration sign together. Every mutable operation uses the stored sequence. The read-only publication crank uses the clearing mark and the maker book’s sequence.

Two investors can fund one isolated lane. The ordinary venue approvals still apply. The configuration commits to the canonical book shape and expiry. The permissionless publisher verifies market identity, status, revision, confidence and freshness, then publishes the whole-atom anchor rounded down from the authenticated mark. The maker curve uses live signed inventory to skew prices and marginal depth impact to price larger orders. The example does not guarantee a fill at the anchor. The maker and trader must pass clearing admission. Publish and fill in separate signed transactions because the price account must be read-only in the fill.

Queued redemption can be satisfied from accounted idle funds and eligible live-lane capital. While inventory remains open the reference admits only a current, healthy, unreserved position with no positive open or unpaid profits, using conservative losses and an exactly representable checkpoint. For a larger shortfall, the disclosed queued-share threshold or oldest deadline permits a keeper to pause, let the quote expire, and execute a price- and fee-bounded ordinary maker unwind. Check the current budget and clearing release plan before forcing a full close. A fractional marked loss can prevent a whole-atom checkpoint even when idle cash covers the queue. An eligible keeper may unwind at the disclosed bounds and use the realized NAV. A maturity or queue deadline makes an unwind eligible; actual execution still needs funded, willing makers. Recommit remaining active capital only under the original mandate and fresh venue approval. The original cohort retains outstanding claims.

At a clean checkpoint let `V` be active capital, `S` the share supply and `rᵢ` the shares being redeemed. The vault escrows `ceil(V × Σrᵢ / S)` whole atoms. Every member retains the exact difference between their old entitlement and their post-batch active entitlement. Subscriptions then mint at the post-exit active value with downward rounding and an investor-supplied minimum. Pending deposits, external donations and earlier escrows cannot fund the checkpoint. Distinct escrows can survive retirement of the operating lane. Once all rights are discharged, a tail with unsolicited tokens takes two extra accounts on closure: the original configuration (read-only) and its recorded token treasury (writable). The surplus returns to that treasury as unallocated tokens. The original refund account receives the rent. Owners may voluntarily assign numerator units and withdraw backed whole atoms. Sub-atom clearing entitlements keep their beneficial owners until clearing makes them available. [Epoch arithmetic](vault-common/src/epoch.rs) · [Authenticated balance sheet](liquidity-vault/src/sheet.rs) · [Signed example](../../tests/rpc-contract/open-liquidity/liquidity.ts)

## Managed trading vault

The 768-byte Borsh configuration fixes one isolated position, a manager, entry cutoff, maturity slot, maximum lots, slippage in bps and maximum fee in quote atoms. Derive the capital PDA from `["trading-vault", config]`. Investors subscribe or cancel before the cutoff. During the term only the manager may initiate a bounded order. After maturity any signer can initiate a strictly reducing order that cannot reverse the position. Governance has no vault-specific right to spend investor collateral. Both examples support four member records, ordinary SPL collateral and zero management fees.

For each order, construct an ordinary signing-domain-7 instruction using the live nonce, position generation and margin sequence advanced by one. Call `managedOrderBundle` with the current *vault* sequence, then sign all three adjacent instructions in one V1 transaction. The vault reads the instructions sysvar, grants the signer trade-only authority, verifies the middle instruction’s account and price bounds, and checks the adjacent revoke. A clearing failure rolls the grant back. A bit-4 payment authorization can be used separately to collect an eligible profit into the same financial account.

At maturity a flat, debt-free and unreserved portfolio may distribute actual returned treasury cash. For original share holding `sᵢ`, fixed supply `S` and each newly returned whole amount `A`, increase investor `i`’s credit numerator by `A × sᵢ`. A withdrawal of `w` atoms consumes `w × S` units. The sum of outstanding numerators is `S × escrowAtoms`. A subsequent claim receipt uses the same ownership. Retiring the cohort checks cash, exposure, claims, reservations, owner residual and investor escrow before setting a permanent tombstone. [Order guard](trading-vault/src/operations.rs) · [Investor book](trading-vault/src/book.rs) · [Signed example](../../tests/rpc-contract/open-liquidity/trading.ts)

## Instruction ABI and account preparation

Both external programs use a little-endian `u64` expected sequence followed by a Borsh enum. The first three accounts are the actor (signer), external configuration and derived authority. Initialization also requires the new configuration signer. Liquidity publication reads the configuration without taking its write lock. Ordinary passive fills omit all three external accounts. A managed order writes its own configuration to bind the grant and revoke.

| Operation | Trailing accounts or contract |
| --- | --- |
| Subscribe, cancel subscription, draw managed proceeds | Vault SPL treasury, investor-owned account of the same mint, SPL Token program |
| Managed owner CPI | Clearing executable, then generated inner metas. The vault accepts only creation, funding, release and withdrawal operations for its own financial accounts |
| Begin managed order | Margin root, isolated position, risk snapshot, market state, instructions sysvar, clearing executable |
| End managed order or authorize claim payment | Margin root, clearing executable |
| Managed distribution | Margin root, isolated position, vault treasury |
| Liquidity valuation | Root, isolated position, maker lane, owner residual, market risk snapshot, market state, in that order |
| Liquidity maker CPI | Six valuation accounts, target executable, generated instruction accounts and the operation's required risk or settlement witnesses |
| Liquidity publication | Risk, market state, maker book, price (writable), price signer, producer program |
| Receipt of realized profit | Use the venue payment instruction and relevant settlement shard. Then return the released cash to the application treasury and distribute under the recorded ownership |

The Rust `Action` enums define tag order and payloads. The signed examples construct each remaining account set, including fresh registration, investor assignment, tail closure, lane rotation and post-default recovery. Schema offsets and fixed CPI privileges are generated from version-controlled IDLs during build. An incompatible clearing schema needs a new adapter and qualification. [Liquidity ABI](liquidity-vault/src/lib.rs) · [Trading ABI](trading-vault/src/lib.rs) · [SDK builders](../../packages/sdk/src/reference-vaults.ts)

## Reproduce on a private bank

Use the pinned tools, Node 24 and pnpm workspace dependencies from the repository root. The bank requires a fresh directory under `.local/`, a native Agave 4.2.2 validator with V1 support, and the schema-7 `local-unified` clearing, `local-pricing` makers and `local-marks` oracle. The bank script validates the executable hashes. Supply the paths of your installed binaries. Compilation of the external programs uses Anza platform-tools v1.54.

```sh
source ops/env.sh
pnpm install --frozen-lockfile
export RIVALT_PLATFORM_TOOLS=/path/to/v1.54/platform-tools
bash ops/build-unified.sh
export RIVALT_BASE_ELFS="$PWD/target/unified-deploy"
export RIVALT_CLEARING_ELF="$RIVALT_BASE_ELFS/rivalt_v03_clearing.so"
export RIVALT_VALIDATOR=/path/to/solana-test-validator
export RIVALT_RUN_DIR=.local/ol/new-bank
bash examples/open-liquidity/build.sh
RIVALT_DEMO_SHORT_ETH=1 bash tests/rpc-contract/open-liquidity/start-bank.sh
```

In a second shell set the same `RIVALT_RUN_DIR`, source `ops/env.sh`, and wait for the local venue config on port 18124. Use fresh case IDs for each run. The funded fixture intentionally consumes quote depth.

```sh
suite=tests/rpc-contract/open-liquidity
run() { node --import tsx "$suite/$1.ts" "${@:2}"; }
run trader
run deploy liquidity-vault
run deploy trading-vault
PL_REGISTRY_ID=811 OL_LIVE_REDEEM=1 run liquidity
PL_REGISTRY_ID=817 PL_ROTATE_LANE=1 run liquidity
PL_REGISTRY_ID=812 PL_KEEP_ACTIVE=1 run liquidity
PL_REGISTRY_ID=813 PL_WIDE=1 PL_KEEP_ACTIVE=1 run liquidity
PL_POOL_IDS=812,813 run multipool
PL_REGISTRY_ID=814 PL_KEEP_ACTIVE=1 run liquidity
OL_POOL_ID=814 OL_CASE=844 run trading
PL_REGISTRY_ID=820 PL_KEEP_ACTIVE=1 run liquidity
OL_POOL_ID=820 OL_CASE=850 OL_TAKEOVER=1 run trading
OL_POOL_ID=820 run maker-takeover
PL_POOL_IDS=812,813 run pool-default
OL_MARKET_ID=1 OL_CASE=855 run cross-trader
```

For the compressed ETH epoch, start the reporter in an additional shell from the repository root. Use the same run directory as the private bank.

```sh
source ops/env.sh
export RIVALT_RUN_DIR=.local/ol/new-bank
OL_KEEP_REPORTING=1 node --import tsx tests/rpc-contract/open-liquidity/funding-keeper.ts
```

In the scenario shell, run the commands below. The reporter uses current canonical maker inputs. The two vaults stay open until a nonzero epoch finalizes.

```sh
OL_MARKET_ID=1 PL_REGISTRY_ID=824 PL_KEEP_ACTIVE=1 run liquidity
OL_MARKET_ID=1 OL_POOL_ID=824 OL_CASE=854 OL_FUNDING=1 OL_ROUTE_POLICIES=1 run trading
```

After the last signature finalizes, stop the bank. The background capture writes finalized V1 wires and metadata under the run directory. Replay them offline using `node --import tsx "$suite/replay.ts" "$RIVALT_RUN_DIR/finalized.jsonl"`. Reference checks, results, resource measurements and open activation requirements are in the [qualification checkpoint](../../docs/verification/open-liquidity.md).
