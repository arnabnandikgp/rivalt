# Rivalt venue roadmap

**Proposed order of work after GPR17 · [main at 64f0fd00](https://github.com/arnabnandikgp/rivalt/tree/64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a)**

Start with BTC and ETH. Give traders a price they can act on, an explanation when an order misses, and a clear path from closing a position to withdrawing cash. Give competing makers a way to earn a return after costs and leave with their eligible capital. Measure those outcomes again when the market moves quickly.

**First deliverable** — [Replay identical trader demand under two maker update schedules](operations/venue-qualification.md#first-deliverable). In parallel, specify [how an affected market gets back to normal](operations/venue-qualification.md#default-and-reopening). I would block a funded launch on the second question even if execution looks excellent.

[Status](STATUS.md) records qualified behavior. [Decisions](DECISIONS.md) governs economics. This is a proposed work list. **Existing** identifies a documented objective or outstanding gate. **New** identifies an additional recommendation. The order, test designs and success criteria below are proposals. The open participant gates P15B and P16B use the [original acceptance criteria](https://github.com/arnabnandikgp/rivalt/blob/36d3524b028df19ca73c49cbf0e5b5c808522571/docs/STATUS.md#next-action-and-open-gates).

## Where to concentrate

- **Missed trades.** In the [P12 synthetic sweep](verification/scaling.md), 440 fills matched exhaustive allocation among the supplied candidates, 232 feasible orders were refused and 96 were infeasible. That is 232 of 672 feasible test cases (34.5%). The mix was synthetic and the result predates the current integrated profile. Measure the cost of misses under representative flow before spending more compute on search.
- **Competition versus speed.** In [one eight-trader burst per configuration](verification/unified/README.md), 18 of 28 transaction pairs could run independently with explicit routing across three funded lanes. With Strict Best and the same three nominees, zero pairs were independent. Price improvement has to earn its cost in landing delay and lost fills.
- **Getting paid.** [A12](verification/verification.md) preserved two claims of 50 against 80 funded atoms and blocked payouts after default detection. The [GPR17 decision](https://github.com/arnabnandikgp/rivalt/blob/46bb75df86b7e8aa6fe32f38b1c7c08062d640a6/research/gpr17/RESULT.md) retains the current approach. A hold can prevent a bad payout while leaving creditors waiting. Measure the wait and prove what ends it.

## Work in priority order

### 1. Decide what is safe to offer

| Priority | Deliverable | Finish line |
|---|---|---|
| 1 · Existing | **Execution quality and maker economics** | For every intended trade, explain the price after fees or why it missed. Reconcile participant costs, inventory and unpaid claims. Identify the biggest recoverable loss and decide whether any routing change is justified. |
| 2 · Existing | **Default containment, recovery and cash access** | Trace each lot, debt and claim through funded takeover, insurance and eligible full-pair ADL. Show a signed return to ordinary operations and withdrawal where supported. List every state that can strand users and take it to a decision before offering that exposure. |
| 3 · Existing | **Oracle and funding availability** | Publish a tested action matrix for stale quotes, stale marks, funding gaps and missing cross inputs. Reconcile resumed actions. Quantify sensitivity to the trusted reporter and specify the target feed, freshness and operating rules. |
| 4 · New | **Keeper coverage from detection to settlement** | Start with the [existing workers](../packages/services/src). Map every obligation to an operator, deadline and restart procedure. Demonstrate autonomous discovery, submission, reconciliation and catch-up for liquidation, collection, payout and receipts alongside funding and orders. Surface blocked work with an owner and a reason. |

### 2. Find the limits of the venue

| Priority | Deliverable | Finish line |
|---|---|---|
| 5 · Existing | **Native load, liquidation and settlement stress** | Run the [stress matrix](operations/venue-qualification.md#stress-matrix) on signed traffic. Publish the highest sustainable load by action, the first bottleneck, time to drain and time to the last eligible withdrawal. Reproduce the limiting case after each fix. |
| 6 · New | **A market risk and capital budget** | For BTC and ETH, connect proposed open interest, concentration, leverage, liquidation depth, receiver cash and insurance to measured shortfall under two shocks. Include the largest maker and receiver leaving. Flag any proposed exposure whose exit depends on uncommitted capital. |
| 7 · New | **A trader can finish the whole journey** | In the wallet and SDK, show executable size, quote age, signed limits, locked rent, fees, risk, order state, claim status and withdrawable cash. Demonstrate a first trade, a protective exit during volatility, reconnect and final withdrawal from both isolated and cross accounts. |
| 8 · Existing | **Independent maker qualification (P15B)** | An independent operator uses published interfaces to register, fund, quote, reprice, get discovered, trade, reconcile, stop, reduce inventory and withdraw. Record time, assistance, profitability assumptions and blocked exits. Test willing receiver participation separately. |

### 3. Prove the product and its operations

| Priority | Deliverable | Finish line |
|---|---|---|
| 9 · New | **A transparent market data and account API** | A separate client rebuilds quotes, consumed depth, funding, fills, positions and cash from a snapshot and ordered updates. Demonstrate gap detection, reconnect, historical export and exact reconciliation to finalized accounts. Publish observed availability, delay and data age. |
| 10 · Existing | **Continuous 24-hour qualification** | Run mixed signed traffic through real funding boundaries, restarts and recovery. Every intended action has a terminal outcome or a justified outstanding obligation. All eligible queues drain and the final bank, independent ledger and replay agree. |
| 11 · New | **A repeatable comparison with other Solana venues** | Publish size-by-size results for opening, holding and getting out, including misses and costs. Identify where Rivalt wins, loses or lacks comparable evidence. Use the results to choose the next product change. |
| 12 · Existing | **Independent review and funded pilot approval (P16B)** | Independently review the exact candidate, economic limits, operating responsibilities and incident procedures. Exercise the [release checklist](operations/venue-qualification.md#release-checklist). A funded pilot still requires explicit authorization. |

**Dependencies.** Start the maker kit walkthrough, wallet compatibility checks and comparator design during the first replay. Use the recovery and stale-input cases to drive keeper work. Set proposed risk limits from the stress results, then repeat the limiting cases with those limits. Run endurance on the exact candidate. Independent participation and review can take longer than code changes.

## What would make Rivalt stand out

1. **A useful quote at the chosen size.** Show the signed scope, age, cost, recent fill rate and distribution of price changes for similar orders. Give each order a receipt that explains a changed winner, refusal, expiry or retry. Show the upfront rent for a first resting order. One [native fixture](verification/packed-orders.md) charged 45,079,920 lamports for a 16-row page even when only one row was needed. Query the current bank and explain how to reclaim it. Require fresh authorization whenever economic terms change.
2. **An honest exit screen.** Show how much can be reduced at current executable depth. Separate realized profit, funded cash, reservations and cash available now. For an unpaid claim, show the market, reason, last progress and next eligible step. Avoid an ETA when fresh capital or a willing counterparty is missing.
3. **A maker can check the business case.** Provide a local replay kit and a statement showing quote uptime, depth actually available, inventory, post-fill price moves, capital time, costs and cash recovered. Include the effect on traders when that maker leaves.
4. **Evidence traders can compare.** Use [Drift’s auction design](https://www.drift.trade/updates/hybrid-liquidity-mechanism) to frame the cost of waiting for competing quotes, [Phoenix’s market data interfaces](https://www.phoenix.trade/learn/trade-perps-with-api) for book depth and fill history, and [Jupiter’s JLP market model](https://docs.jup.ag/user-docs/earn/jlp) for price impact and holding costs. Compare the same side, notional, time, deadline and holding period, with fees, carry and exit costs itemized. Separate visible quotes, simulated fills and actual executions. Report missing coverage. Private runs cannot establish a live venue ranking.

## Keep the scope finite

- Use a fresh, opt-in [schema 7](unified-execution.md) bank for proposed work. Keep schema 6 as a reference where the actions match. The default artifact continues to refuse financial writes. No migration project is needed for this undeployed venue.
- Keep the existing recovery rules. No further GPR round. Partial or cross-account ADL, claim impairment, a change in creditor priority or cross-market loss sharing would need a separate economic decision.
- Hold off on more markets, more legs, wider portfolios, sparse menus, arbitrary live maker CPI, durable binding orders and new vault products until a measured gap justifies each one and its [activation requirements](unified-execution.md#activation-and-outstanding-gates) are met. Revisit neutral funding before adding heterogeneous sources to the funding universe.
- Start with the [six venue questions](venue-design-questions.md) and [carried-forward cases](operations/predecessor-handoff.md). The [qualification plan](operations/venue-qualification.md) maps these to specific measurements, existing evidence and stop conditions. Close a question with a decision, a reproducible result and an explicit limit on what the result supports.
