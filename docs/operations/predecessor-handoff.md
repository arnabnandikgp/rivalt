# What to keep from the pre-v0.3 PRs

The 19 predecessor PRs contain two pieces of work worth adapting after v0.3 lands and several useful test inputs. The three branch tips below preserve the original code, including cases that depend on the retired clearing rules. The successor comparison uses [v0.3 revision `c5b59f50`](https://github.com/arnabnandikgp/rivalt/tree/c5b59f5046886e2894f18f0292c111c4307138ef).

## Two follow-ups

### Measure what a returning trader can actually execute

PRs #253 and #255 answer a question the v0.3 throughput and route-search tests leave open. If traders submit the same orders against the same market price path, how do independently timed maker updates affect their fills and each participant’s costs?

Reuse the seeded sequence of wallets opening, reducing and reversing BTC and ETH positions while a resting order reserves collateral. Replay it twice against the same v0.3 build, starting balances, books and price path. In one run the makers reprice together. In the other each maker updates on its own clock. Keep every offered order on the schedule even if a previous request fails. [Original wallet trace](https://github.com/arnabnandikgp/rivalt/blob/0a41d4fc527dc5a703814c04edbb2e0a866403c8/tests/rpc-contract/mixed-wallet-trace.ts) · [Maker and oracle clocks](https://github.com/arnabnandikgp/rivalt/blob/0a41d4fc527dc5a703814c04edbb2e0a866403c8/tests/rpc-contract/mixed-wallet-clocks.ts)

Report orders offered, filled and refused by reason, filled volume, execution price against the index, and fees paid. Derive network costs by actual fee payer and role from finalized transactions. Reconcile maker inventory, funding, funded cash and unpaid P&L against v0.3 accounts. Label any assumed hedge cost separately. Identical input traces make differences between the two runs interpretable. [Original comparison](https://github.com/arnabnandikgp/rivalt/blob/0a41d4fc527dc5a703814c04edbb2e0a866403c8/tests/performance/mixed-wallet-comparison.py) · [Existing v0.3 benchmarks](https://github.com/arnabnandikgp/rivalt/blob/c5b59f5046886e2894f18f0292c111c4307138ef/docs/v03/scaling.md)

### Prove the insurance share is independent of fee batching

PR #254 contains a Kani property that applies to the successor’s fee classifier. For two already-collected fee amounts and any valid starting remainder (0–3), classifying the amounts separately must give the same insurance total, retained fees and final remainder as classifying their sum. Use inputs whose sum fits the classifier’s accepted range. For example, with a starting remainder of two, two 13-atom charges allocate seven atoms to insurance, retain 19 and leave zero remainder. The taker fee on each order has already been calculated at this point.

v0.3 has concrete fee-carry tests. Its proof inventory covers the order fee ceiling and aggregate route fee. Add the batching property against the actual v0.3 classifier, including a reachable case where the second charge crosses the four-atom boundary. The old grouped-debtor proof applies only to the predecessor’s payout design. [Original proof](https://github.com/arnabnandikgp/rivalt/blob/c276f74881aa8f52ad4e2937d203cccdb854c87a/crates/financial-core/src/fee_lanes/proofs.rs) · [v0.3 classifier](https://github.com/arnabnandikgp/rivalt/blob/c5b59f5046886e2894f18f0292c111c4307138ef/v03/core/src/settlement.rs) · [v0.3 proof inventory](https://github.com/arnabnandikgp/rivalt/blob/c5b59f5046886e2894f18f0292c111c4307138ef/docs/v03/proof-inventory.csv)

## Scenarios to revisit when their feature changes

| Source PRs | Starting condition | What a successor test should establish |
|---|---|---|
| #263, #264, #273 | A BTC maker defaults against several profitable traders. One creditor also owes ETH. In a second case the insolvent trader holds fewer opposing lots than the winner. | For any future partial or cross-account ADL policy, derive who may be reduced, how many lots can actually transfer and which market funds each payment. The current v0.3 profile permits only eligible full isolated pairs. The old payout numbers belong to the old policy. [Linked funded book](https://github.com/arnabnandikgp/rivalt/blob/f424c9fc5ca9e4a49f4a66e855c746ad8548865f/tests/rpc-contract/funded-inventory-default.ts) · [v0.3 ADL boundaries](https://github.com/arnabnandikgp/rivalt/blob/c5b59f5046886e2894f18f0292c111c4307138ef/docs/v03/verification.md) |
| #269, #270 | A funded cross trader has positions in four markets and submits a fill omitting a required funding input for another occupied market. | Check atomic refusal, retry the same economic order with complete inputs, then reconcile the fill and all four positions. [Funded four-market case](https://github.com/arnabnandikgp/rivalt/blob/f424c9fc5ca9e4a49f4a66e855c746ad8548865f/tests/rpc-contract/funded-four-market-set.ts) |
| #271 | Repeat one small market default after adding five billion collateral atoms to an unrelated account. | The extra balance must stay withdrawable by its owner. The shortfall and insurance draw must agree across the two runs. [Large-cash control and wallet exits](https://github.com/arnabnandikgp/rivalt/blob/f424c9fc5ca9e4a49f4a66e855c746ad8548865f/docs/operations/validation.md#sealed-market-opening) |

## Archive

PRs #257, #258 and #260 concern the predecessor’s fractional payment grid. PRs #261, #262, #267, #268 and #272 concern its roster, sealed listings, allocation search and terminal settlement. PRs #265 and #266 exercise backed payments beside healthy positions and small maintenance liquidations. Their account layouts, settlement verifier, event encodings and measured limits apply to the original programs. Successor tests should take their financial expectations from v0.3.

| Branch tip | Work preserved |
|---|---|
| [#255 at `0a41d4fc`](https://github.com/arnabnandikgp/rivalt/tree/0a41d4fc527dc5a703814c04edbb2e0a866403c8) | Repeat-wallet workload from #253 and the price-clock and cost comparison from #255 |
| [#254 at `c276f748`](https://github.com/arnabnandikgp/rivalt/tree/c276f74881aa8f52ad4e2937d203cccdb854c87a) | Fee batching and predecessor debtor-group proofs |
| [#273 at `f424c9fc`](https://github.com/arnabnandikgp/rivalt/tree/f424c9fc5ca9e4a49f4a66e855c746ad8548865f) | The funded-clearing series from #257 through #273, including its signed scenarios and independent reference cases |
