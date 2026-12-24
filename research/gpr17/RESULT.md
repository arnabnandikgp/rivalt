# GPR17 decision · RETAIN

**Keep the present waterfall. Do not commit Rivalt to either proportional design as specified.** Same-exposure backing repairs a real problem in GPR16. It also changes which positions can survive a loss elsewhere in a cross account. Applying the same payout sooner cannot fix that tradeoff.

[Reproduction and scope](EVIDENCE.md) · [Frozen witness](WITNESS.md) · [P certificate](evidence/P.json) · [G certificate](evidence/G.json) · [Selector and sensitivity](evidence/close.json)

## One ETH default costs a BTC hedge

The smallest signed reproducer here uses one lot per leg. A has ten atoms and loses 20 on ETH. There is no usable ETH insurance or receiver. The sole eligible counterparty B has 20 of open profit. X is long ETH from 60 and BTC from 100. X has 30 funded atoms after fees. C is the solvent opposite of X on ETH, with 60 funded atoms. Z is opposite X on BTC. A separate committed receiver may accept one BTC lot. ETH is at 80, BTC at 71 and funding is zero.

| Measure | Current ADL | P and G |
|---|---:|---:|
| ETH execution on A and B | 90 | 80 |
| B's loss on 20 profit | 10 | 5 |
| X's loss on 20 profit | 0 | 5 |
| Peak loss rate on this example | 50% | 25% |
| ETH value admitted into X's ordinary maintenance calculation | 20 | 4 |
| X's maintenance surplus before any BTC transfer | +13.45 | −2.55 |
| Involuntary reductions of lots healthy at the common input | B on ETH | B on ETH and X on BTC |

Control pairs A and B at bankruptcy, collects ten and leaves B a ten-atom claim. X remains healthy at ordinary maintenance. The signed attempt to begin liquidation of X is refused. ETH remains pending. This is a result about the first cut only. There is no observed control reopening, terminal loss or successful withdrawal to compare.

Both challengers collect A's ten and C's twenty against forty of face. B and X each receive fifteen. B is flat. X's award is funded and locked to the continuing ETH long, now rebased to 80. Before the cut X has equity 30 − 29 + 20 = 21 and maintenance 3.55 + 4 = 7.55. The haircut alone would leave **8.45** of surplus. Counting only four of the locked fifteen leaves **−2.55**. The other eleven remain X's property. Those eleven have lost their ability to support a peer leg.

The BTC-only receiver can take the lot. The journal records X's realized BTC obligation of 29, preserves the ETH right and moves BTC exposure to the receiver. X has one atom of surplus. This removes a position X would have kept in the control. The receiver consented. X did not.

## Could a better planner avoid the transfer?

On this exact tape, no. C has negative ETH trading gain. X has the same sign as A. Only B can offset A. No receiver can take ETH. X's ETH pledge can fund its own four of maintenance. Even assigning **every atom of shared cash to BTC**, that leg needs more than 29 + 3.55. It has 30. Giving X the full 20 as a restricted ETH award would produce the same BTC constraint. Neither payment order, lot priority nor additional generations change this bound.

The initial implementation held. The one development revision tried the worst-leg transfer jointly with the cut. Both journals recovered using the extra lot. Zero capacity led to a refused transition with unchanged data. A separate diagnostic with 33 cash kept both positions, with 0.45 surplus. That extra three was never available in the matched run. The first passing whole BTC price with 30 cash is 74. A policy giving the whole award portfolio value would also avoid this reduction, but requires a different rule about which liability may consume it. No such policy has been approved.

## What the stopping rule means

The [original gate](DECISION.md) permits zero extra healthy forced lots on an identical feasible matched cut. I measure health on the common input, before either policy changes collateral eligibility. This counts one extra involuntary lot for each challenger. The control's own hold is a material limitation. I count the completed pair as a feasible quantity cut, without crediting the control with a completed recovery. The [timing convention](WITNESS.md) was made explicit **after observing the development case and before repeating it**. It was not a blinded choice.

If health instead means eligibility immediately before each transfer under the arm's own revised accounting, X has already become liquidatable. The excess count is then zero. If matching requires full control reopening, this case cannot establish that comparison either. Under those interpretations the strong economic rejection becomes a warning about cross-margin behavior. The implementation answer still remains RETAIN for missing qualifying evidence. The two interpretations do not yield the same strength of conclusion.

The [selector](decision.py) reports INCOMPLETE before closure and RETAIN at closure, with 3,489 absent entries. The [reducer](close.py) emits separate failure reports, references to the failure for each of 1,835 blocked task reports per challenger, and the three replayed baseline reports. It leaves 1,830 other A reports and 1,654 F reports unscored. Partial development work receives no full battery credit. The complete confirmatory manifest freeze, independent package review and three common scores remain absent. No placeholder measurements. Each of the 27 combinations of half, nominal or double overhead tolerance, 10%, 25% or 40% benefit and 150, 300 or 600 slots leads to the same recommendation because those thresholds cannot waive the economic gate or fill missing evidence.

## What is worth keeping

* The GPR16 counterexample improves. On the original rebound, D has 10 cash, 18 locked and owes 12. In the host model D retains 16 of maintenance equity against 3.950575. The old rule valued D at −2 with the 18 segregated. In the signed independent second loss both journals use exactly two from that same right and leave 16. They fund 34 of 36. Each of three winners receives 11,333,333,333,333 internal units and dust is one trillionth of an atom. G can make this small decision with the first physical image unapplied. P preserves the same rights directly.
* In the [6,510-point synthetic grid](evidence/grid.json), 5,410 cases preserved both legs, 440 used a transfer and 660 stayed restricted in the revised planner. All 440 were positive after the haircut alone. In 20 of the 1,100 initially restricted cases the haircut alone could have caused a breach. These are chosen boundary cases, not a distribution of future risk. A hold alone was never counted as a failure.
* Of the original [70 weak books](evidence/census.json), two passed the revised screen with only current earnings attached. Each of the other 68 had a pre-existing weak survivor ineligible to offset. Attaching all historical live rights without proven vintage changed the number newly passing to one. Eleven other books still lacked opposite quantity. This is a diagnostic of the limits of payout reform. It cannot establish an induced failure in all those books.

## Scope and action

The supported subset is the tested finite economic examples, tiny signed GPR17 journals, real signed control and historical integrated GPR16 replay. No full GPR17 clearing integration, exhaustive writer audit, held-out 1,536-path comparison, integrated 500 or 10,000-position recovery, full ordinary-service matrix, maker hedge comparison or scalable generation retirement was run. There is no measured speed winner. The earlier grouped trials do not fill these gaps.

Keep the release unchanged and keep GPR out of the implementation plan. Focus engineering on executable funded transfers, insurance availability and a reconciled exit from scoped holds. Keep the same-exposure accounting examples as regression fixtures. Reconsider proportional recovery only if the product explicitly accepts induced peer reductions or supplies a funded way to preserve existing cross support. There is no automatic next cohort.
