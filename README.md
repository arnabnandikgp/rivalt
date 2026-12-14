# Rivalt

Rivalt is a perpetual futures venue on Solana where independently funded market makers compete to take the other side of a trade. Makers publish the prices and sizes they will trade. A trader can authorize several makers in one order and let the on-chain clearing program choose the split when the transaction lands. The local venue has BTC and ETH markets backed by one test collateral mint.

## How an order fills

The SDK previews liquidity and shortlists up to three makers. At most two can fill the order. The trader signs the market, side, quantity, permitted makers, expiry and economic limits. The all-in limit caps total cost on a buy or sets minimum proceeds on a sell, including the fee in both cases. The trader also sets a separate fee ceiling.

| Execution policy | What the trader authorizes |
| --- | --- |
| Explicit | An exact split across named makers using Rivalt’s standard pricing curve (the canonical curve). Each must fill its signed quantity. |
| Strict Best | Clearing searches the nominated canonical makers at their current quotes and chooses the best admissible split it finds. The bounded search can miss a feasible split. |
| BestOfMenu | In the unified profile, the trader signs a list of acceptable splits. Clearing chooses the best executable entry at current prices. An entry can combine canonical makers with makers publishing binding ladders or splines. |

For example, a two-lot BTC buy can land as two lots from one maker or one lot each from two makers, if the signed policy permits both splits. A maker can reprice after the preview. Clearing checks live depth, both sides’ margin and the signed limits again. The whole market order fills in one transaction, with one fee on the combined trade, or every leg rolls back. [Execution and signing contracts](docs/unified-execution.md)

Separate maker inventories also give trades room to execute in parallel. In a local eight-trader test, 18 of 28 transaction pairs had no conflicting account locks when explicit orders used three funded lanes. When all eight orders nominated the same three makers under Strict Best, every pair shared a lock. Solana must lock each possible winner before clearing picks the split. [Native execution measurements](docs/verification/unified/README.md#observed-account-contention)

## Capital, margin and settlement

- **Making a market.** A maker funds an isolated account called a *lane*. It carries the maker’s position, exposure limit and available depth. A firm can fund separate registrations to manage inventories independently. In the unified profile, a firm can keep its pricing strategy private and publish its output as a binding ladder (a price for each band of lots) or spline (a price that changes per lot within a band). Clearing tracks how much liquidity each fill consumes. [Maker kit](packages/maker-kit)
- **Holding a position.** Traders can isolate collateral for one position or share it across a cross-margin portfolio. Clearing values risk at an independent oracle mark and uses a common market index to account for funding between longs and shorts. Increasing exposure requires funded initial margin. For a cross-margin account, clearing checks equity against the exact maintenance requirement across the whole portfolio before liquidation. [Financial design](docs/design/01-architecture-and-math.md)
- **Getting paid.** Closing a profitable trade creates a claim on that market’s settlement pool. Once an eligible claim is paid, the proceeds become funded cash. An unpaid gain cannot finance a new position or a withdrawal. A verified unresolved default restricts ordinary claim payments in affected markets. An independently healthy BTC-only trader can still trade and withdraw during an ETH-only default. [Settlement and default rules](docs/DECISIONS.md)

## Try a BTC trade locally

Install the pinned tools, then run these commands from the repository root. [Local development guide](docs/operations/local-development.md)

```sh
source ops/env.sh
pnpm install --frozen-lockfile
pnpm build:programs
pnpm demo
```

Open the [local trader](http://127.0.0.1:18083). It creates a wallet for the browser tab. This BTC round trip uses the same test prices and quantities as the [browser test](tests/browser/demo-lifecycle.ts).

1. Select **BTC**, choose **Get test funds**, then **Deposit** 1,000 collateral atoms. Check that **Isolated cash** reads 1,000.
2. Set **Base lots** to 1, **All-in limit** to 103 and **Maximum fee** to 1. Choose **Buy**. After confirmation, **Position** reads 1 lot.
3. Change the all-in limit to 99 and choose **Close position**. Once the position reads zero, enter 900 collateral atoms and choose **Withdraw**. The wallet balance reflects the transfer.

The standard demo runs schema 6. To try all three execution policies, stop it with Ctrl-C. With Anza platform-tools v1.54 installed, run `bash ops/build-unified.sh`, then `RIVALT_UNIFIED=1 pnpm demo` to start a fresh schema-7 venue. Each demo uses a new local ledger and test funds. Financial writes are enabled in the local profiles. The default release build keeps them disabled. [Unified build and qualification](docs/verification/unified/README.md)

## Repository

| To follow | Start here |
| --- | --- |
| A signed order from wallet to fill | [Trader UI](apps/trader/src) → [TypeScript SDK](packages/sdk/src) → [clearing program](programs/clearing/src) |
| Maker pricing and financial checks | [Maker program](programs/maker/src), [quote arithmetic](crates/maker-interface/src), [financial core](crates/financial-core/src) |
| Building a liquidity or managed trading vault | [Program-controlled accounts](docs/application/open-liquidity.md) and [two external example programs](examples/open-liquidity/README.md) |
| What happens after confirmation | [Finalized indexer](packages/indexer/src) and [keeper services](packages/services/src) |
| How the venue is verified | [Independent reference ledger](tests/reference/ledger.py), [signed RPC scenarios](tests/rpc-contract) and [native execution measurements](docs/verification/unified/README.md) |

For supported features and open gates, see [project status](docs/STATUS.md). The [documentation map](docs/README.md) links to the account layouts, operational guides and design decisions.
