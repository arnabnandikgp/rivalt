# Six open questions for Rivalt

These questions are the agenda after the v0.3 cutover at `dd00b536`. Each starts with an observed behavior or an explicit limit of the local implementation. The proposed checks describe evidence we still want. The [predecessor handoff](operations/predecessor-handoff.md) preserves the earlier workloads, proofs and source revisions.

## 1. Insolvency containment. What happens when an account’s collateral can no longer cover its loss?

A winner can be waiting for payment while the losing account still has enough collateral. That is a collection problem. Insolvency begins when the loss exceeds what the account can pay. Rivalt can hold ordinary payouts in affected markets while an unrelated, healthy account keeps operating. A funded backstop can take exposure, and market insurance can cover eligible losses. Emergency auto-deleveraging (ADL) currently requires an eligible pair of opposite isolated positions of equal size.

The unresolved case is easy to picture. One insolvent short owes two smaller longs, and neither long can form a full pair with it. Trace who still owns each lot, what creditors can collect, which actions remain available, and what would let the affected market resume if backstop capital or insurance runs out. Include a creditor who also owes money in another market. [Default boundaries and competing-creditor case](verification/verification.md)

## 2. When Rivalt shows a trader a price, how executable is it?

The SDK previews a route and the trader signs the eligible makers and price limits. At execution, clearing reads current quotes and can select a different winner. In the recorded search sweep, every committed fill matched the independently calculated best allocation among the supplied candidates, yet the bounded search also refused 232 orders for which a valid allocation existed.

Replay the same orders and price path with synchronized and independently timed maker updates. For every offered order, record the preview, the best feasible price at execution, and the actual price after fees or the reason for refusal. Report separately when a better maker was outside the signed shortlist. This tells a trader how often the displayed trade lands and what it costs when it does. [Scaling measurements](verification/scaling.md) · [Repeat-wallet benchmark](operations/predecessor-handoff.md)

## 3. What does it mean for an independent maker to integrate with Rivalt?

The maker kit exposes registration, capital allocation and quote publication. The owner controls capital and structural terms. An authorized updater can reprice. Clearing binds the registered pricing program and book to a separately funded maker lane.

Can a new team work from the public interfaces, identify which pricing decisions it controls, register with the required authority, fund a lane and become discoverable? After its first fill, can the team reconcile inventory and fees from finalized data, stop quoting and withdraw eligible capital? Record every step that needs venue-operator help. The independent-maker gate remains open. [Application interfaces](application/interfaces.md) · [Operator and validation gates](STATUS.md)

## 4. Why must financially independent trades wait for each other?

Two traders can use different margin accounts and different makers in the same market, yet both transactions still write the custody ledger and fee lane. In the measured eight-trader bursts, all 28 pairs shared writable accounts. Splitting risk-page preparation across shards improved that separate operation. The ordinary fills still shared writes.

Compare otherwise identical traffic through shared and disjoint maker lanes. Record the accounts each fill writes, retries, confirmation latency and confirmed fills per second. For each shared account, identify the exact financial guarantee its update enforces before proposing to split it. Any alternative must still reconcile custody and the market’s insurance share. [Native scheduling and fill measurements](verification/scaling.md)

## 5. Which actions should remain available when a price or funding input goes stale?

An expired maker quote affects where a trade can execute. An old risk price affects whether clearing can value collateral and positions. A missing funding report or an overdue funding boundary can affect which obligations clearing can settle exactly. A cross account can depend on the stale market even when the requested action is in a fresh one.

For each missing input, document and exercise opening, reducing, cancelling an order, adding collateral, withdrawing, paying a claim and liquidating. Compare an exposed cross account with an unrelated healthy one. Specify the evidence each action needs, the refusal the user sees, and how it resumes after fresh data arrives. This is a question about action-specific safety and availability. Any change to the existing risk or funding rules needs its own decision. [Financial invariants and funding policy](design/01-architecture-and-math.md) · [Verification cases](design/06-test-harness-and-verification.md)

## 6. Will independent firms supply competitive liquidity when it costs them money to do so?

An internal maker can complete the registration and trading lifecycle even if the strategy would lose money in operation. A firm deciding whether to quote needs to know what it earns from fills, how its inventory moves after those fills, how much capital it commits, and what it spends to update or hedge.

Measure execution revenue, inventory gains and losses, funding, funded versus unpaid P&L, and actual transaction costs by payer. Show the time and capital committed alongside quote uptime and executable depth. Keep assumed hedge costs separate from observed expenses. A local simulation can estimate the break-even spread. Whether a firm will actually quote at that spread requires independent participation. [Participant-cost workload](operations/predecessor-handoff.md) · [Independent qualification gates](STATUS.md)
