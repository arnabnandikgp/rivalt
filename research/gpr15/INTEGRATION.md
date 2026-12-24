# How a market could continue operating

## First interaction

The [SBF adapter](bank/src/trading.rs) links the real unified [route planner](../../crates/financial-core/src/routing.rs). Two flat test rows use an explicit willing quote at 70 and funding index +1. With twelve other pages untouched, a buy on the stale group refused. Catch-up paired with an obsolete sequence rolled back both operations. A current request applied the group and opened the trade. The matched warm control applied the same group just before the transaction. The initial trader balance was identical.

| Positions applied with the buy | Signed CU | Extra over pre-applied control |
|---:|---:|---:|
| 0 | 31,438 | 0 |
| 4 | 46,564 | 15,126 |
| 8 | 62,234 | 30,796 |
| 16 | 93,747 | 62,309 |
| 20 | 109,259 | 77,821 |
| 40 | 184,634 | 153,196 |

The variation includes different neighboring positions. The four-row transaction beat both proposed targets of 100,000 total CU and 50,000 extra CU. The baseline GPR14 combined action cost 242,675 CU. Comparing the forty-row implementations shows that part of the improvement came from the rewritten application loop itself.

The trader moved through +1, +2, +1, −1, 0, +1 and 0 lots. The willing counterparty always held the opposite amount. The replay checks basis, checkpoint, cash and both computed tick coordinates after every fill. Seven funded fee atoms were charged. The route closed before the next decision, so the experiment gives no priority rule for mixed-age inventory.

A separate signed continuation applied the rest of page zero, placed and resized a reservation on a surviving one-lot long, refused a one-atom release while the reservation remained, cancelled, placed again and expired. It compared all account bytes across the refusal. Test deposits, release to free margin and a one-atom earlier credit followed. The new mark and the second commitment were combined after the final review. See [the financial replay](reconcile.py).

## Discovery before physical catch-up

At G1 commitment the market had already determined new cash and exposure. Stale physical records can point liquidation discovery in the wrong direction.

| After G1, 10,000 rows | Effective rows at or below maintenance | Missed by old physical state | Incorrect extra candidates |
|---|---:|---:|---:|
| Price 24, index −0.5 | 1,029 | 0 | 3,086 |
| Price 70, index +1 | 0 | 0 | 3,086 |
| Price 200, index +2 | 1,619 | 1,619 | 0 |

These comparisons use [the independent ledger](evidence/views.json). On signed Agave the price-200 scan ran before any page applied G1 and again after full application. Both scans matched all 250 expected bitmaps. The former cost 34,835,636 CU and the latter 7,891,987 CU. At 24, a mixture of completed, partial and inactive pages matched the fully applied result. A page sequence changed after catch-up and invalidated the earlier witness.

The [page bitmap](bank/src/slices.rs) is a discovery record for the current inputs. It has no liquidation authority. The signed reader scans every requested page. A missing page, expired quote or obsolete stamp means discovery is incomplete. No global proof of complete release coverage or economic permission to reopen comes from a keeper returning a list.

| Risk continuity approach | Evidence and tradeoff |
|---|---|
| Reconstruct after all pages catch up | Signed control. Simple but waits for the last page. |
| Treat all pending pages as candidates | Host model. At 200, checking two of every three pages conservatively as pending produced 7,185 candidates including the 1,619 true ones. |
| Conservative interval | Host union of endpoint breach sets over ±0.001 at a fixed index. Requires stable inputs and exact checks before action. |
| Versioned bitmap | Signed scan above. Reprices every touched page and records revision, generation, sequence and mark. |
| Normal ticks plus outstanding pages | Candidate integration. A release reader must cover the union, prevent double counting and verify current portfolios. |

## Dependency map for a future integration

| Release surface | Required current inputs and effects | Highest GPR15 evidence |
|---|---|---|
| [JIT and explicit execution](../../programs/clearing/src/execution/mod.rs) and [selection](../../programs/clearing/src/selection.rs) | Signed generation, both sides, all maker nominees, depth and quote epochs, accounts and reservations. Write charges, fills and tick membership atomically. | Signed explicit core adapter only. No real maker CPI, competition or second leg. |
| [Membership](../../programs/clearing/src/execution/membership.rs) and [ticks](../../programs/clearing/src/ticks.rs) | Remove prior effective contribution and insert the new one exactly once. Track affected portfolio peers. | Signed synthetic bitmap and local tick outputs. No release directory writes. |
| [Orders](../../programs/clearing/src/execution/resting.rs) | Authenticate order pages, live generation, quantities, revision, expiry and cancellation authority. Preserve sibling reservations. | Signed synthetic edits plus separate core order controls. |
| [Funding](../../programs/clearing/src/funding.rs) | Bind rate, funding epoch and complete position checkpoint. Prevent obsolete review after a change. | Signed index changes. Input supplied by the test authority. |
| [Cash and withdrawal](../../programs/clearing/src/execution/withdrawal.rs) | Authenticate ownership, available funded cash, all debts, reservations, locks, mint and vault. | Signed local reclassification and refusal. No withdrawal to a token account. |
| [Settlement](../../programs/clearing/src/execution/settlement.rs) | Complete owner set, current and historical categories, market hold, permitted destination and disjoint custody. | Earlier flat credit inside the test journal. No general payment instruction. |
| [Isolated](../../programs/clearing/src/execution/takeover.rs) and [cross liquidation](../../programs/clearing/src/execution/cross_session.rs) | Fresh normal maintenance, every occupied leg, authenticated receiver and current capacity. Recheck after changes. | Synthetic discovery and common-mark reductions. Full release takeover remains open. |
| [Insurance](../../programs/clearing/src/execution/insurance.rs), [backstop](../../programs/clearing/src/execution/backstop.rs) and [ADL](../../programs/clearing/src/execution/adl.rs) | Ordinary funded options first, actual capacity, allowance, eligibility and continuing age. Preserve unrelated funds. | Synthetic draw and host sensitivities. No new release authority. |
| [SDK and keepers](../../docs/application/durability.md) | Expose effective state and unfinished work. Reconcile the signed original on its genesis before retrying. | Fresh-process rediscovery and landed original only. |

Until a release path has exact coverage it must keep the relevant restriction. Neither a timeout nor a stale account balance can supply the missing authorization.
