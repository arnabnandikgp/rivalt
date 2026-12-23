# Generational Profit Recovery, second investigation

**Decision for review. Keep the release waterfall. Advance a limited debt-based recovery design to integration review.** This directory is an isolated experiment against Rivalt main `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`. It adds no clearing instruction or production feature. The first investigation ended at [de122255](https://github.com/arnabnandikgp/rivalt/blob/de122255/research/gpr/selection.md).

## What changed the answer

The [old pilot](https://github.com/arnabnandikgp/rivalt/blob/de122255/research/gpr/README.md) needed every source writable at the instant it reserved cash. It had eight lifetime slots. Matching historical digests still allowed a late cash change. In the new experiment the takeover closes the borrower, places the shortfall on the books and fences the old state in one transaction. Recovery then proves **which liabilities remain**, using clearing's own accounting. No transaction needs to list every winner.

One long entered at 102, posted 1 and faces a mark of 100. A willing funded receiver takes the lot at 100. The borrower's 1 moves into settlement. Another 1 remains as an explicit debt. The receiver keeps its own cash and assumes future price risk. The short stays open. With 2 eligible historical profit and 1 available, the ratio is 1/2. If the profit is open, its award stays locked until the corresponding lot closes. A flat winner can request payment. The [release control](tests/compat.rs) also covers a zero-profit opposite with the 2 owed to a separate flat creditor. Existing ADL cannot take that hedge for the 1 loss. The new transfer can still work if a funded receiver is available.

### Check the resources before charging a loss

[Insurance, backstops, fees, ADL and earlier receipts](RESOURCES.md) belong in the decision. A separate signed extension refuses an impairment if a pending fee sweep can fund more insurance. In the 14-atom deficit example, a sweep supplies the last two atoms, avoiding the entire charge. In a capped case, four actually drawn atoms leave ten uncovered. The extension blocks the new path when an eligible full pair exists in its closed book. The large benchmark isolates the cost of recovery, independently of this choice.

[Mixed inventory](MIXED.md) now has a research rule. Add two lots to two with a locked award of ten. Closing one of four unlocks 2.5. The native example also handles another addition, another close, and a reversal. Exact fixed-size arithmetic has a real limit under repeated additions. A second interval experiment found a counterexample even with 28 extra digits of precision.

[Keeper restart and Sokoban](DIRECTORY.md) compares three ways of finding account identities. Direct slots were cheapest in the tested 64-entry page. This is a separate signed data-structure experiment. Enumeration helps keepers find work. It cannot by itself authorize a seal.

### Native results

Each row is one local Agave v1 run on a synthetic market. The full scan and individual checks use the same new program as their alternatives. They are feasible controls beyond the old eight-source limit. The 1,500 rows below are the **variable population**, in addition to the fixed test accounts.

| Variable population | Comparison | Successful transactions through reopening | CU through reopening | All successful fixture transactions | All successful fixture CU |
|---|---|---:|---:|---:|---:|
| 1,500 flat creditors | Full scan | 67 | 7,693,439 | 159 | 12,230,688 |
| Same | Debt checks, skip flat credits | 7 | 160,028 | 99 | 4,775,473 |
| 1,500 continuing profitable positions | Individual processing and risk refresh | 150 | 39,176,629 | 159 | 39,299,219 |
| Same | Add a conservative price and funding condition | 7 | 165,398 | 100 | 20,510,387 |

Reopening runs from the transfer through the last mandatory risk refresh. The financial seal alone used seven accounts including fee payer and program. The full fixture also includes two same-market matched trades, one voluntary matched close, two SPL withdrawals, and deferred processing. The 1,500 continuing positions still own locked awards at the end. The experiment does **not** withdraw all winners' funds or run 1,500 concurrent traders. The program uses the actual financial core and custom test accounts, with preloaded source balances, counts and oracle inputs. See [measurement definitions, counterexamples and limitations](EVIDENCE.md).

## Three answers

1. **Transfer without paying the historical loss immediately.** Feasible for the tested isolated bankruptcies. The receiver passes the current funded capacity and stress checks. This is a new adapter path that retains the residual debt. The release adapter [requires full coverage](../../programs/clearing/src/execution/takeover.rs). Absence of a funded receiver still requires a qualified fallback or continued containment.
2. **Finalize without a global reread.** Feasible under a closed set of writers. Signed changes to counts can share the selected fee stripe. Every potentially indebted source is processed at most once. The seal verifies every stripe and reserves real funds. Unchanged flat nonnegative sources can be skipped. In an adversarial book every row can still require work.
3. **Apply the haircut lazily.** Feasible for the tested rights. New trading starts before historical redemption. The ratio is frozen, debt disappears exactly once, the owner gets a cumulative entitlement, and old raw claims cannot be spent. Some open positions can remain untouched through reopening. Their risk must remain discoverable until materialization. A conservative bound and its tests are in [the design](DESIGN.md#risk-discovery-without-trusting-stale-ticks).

## What I would carry forward

- Keep the normal funded takeover, insurance priority and existing emergency ADL. Test the new receiver path when the actual remaining shortfall would block an otherwise admissible transfer. Never apply two remedies to the same loss.
- Implement the full scan as a diagnostic oracle. Prefer counted exceptions with flat-credit omission for a first clearing integration. It works without forecasting future prices or classifying professional maker behavior.
- Treat the open-position certificate as optional. The favorable sample gives a large latency benefit. In the deliberately missed price range, the additional bookkeeping increased CU. The true hit rate requires real position and funding histories.
- Reject an indexer-authorized seal, two-pass digest-only seal, routine market closure and any implicit haircut on future PnL. Avoid another permanent claim-page index pending evidence that it helps more than it costs.

## Next decision gate

The next useful test combines both pilots in a fresh, disabled-by-default clearing realm, with actual writer coverage, risk pages, participants created by deposits and real routing, a partial-insurance shortfall, an outstanding receipt, one cross account and two defaults. Exercise a stalled keeper and all late mutation paths while BTC remains active. Require identical effective financial balances under eager and lazy settlement. Test failure and safe continuation when new market moves cause additional breaches. A permanent loss on previously unpaid gains requires explicit venue policy approval before enabling it.

[Financial design and alternatives](DESIGN.md) · [Evidence and reproduction](EVIDENCE.md) · [SBF adapter](src/bank.rs) · [Full-book oracle](reference.py) · [Signed runner](bank.ts) · [Host comparisons](verify.py) · [Alternatives and integration gates](ALTERNATIVES.md)
