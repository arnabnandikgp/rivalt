# A signed route before full projection

The primary program models economic records in test accounts. To test one real continuation path we [assembled](bridge.py) a second standalone image in the ignored target directory. It links [Rivalt's financial core](../../crates/financial-core/src/routing.rs) with the unified feature. The [test adapter](bridge.rs) invokes the unmodified plan_route, fee and funded contribution logic. It uses one synthetic explicit quote, one trader and one willing counterparty. The two flat rows were designated for this control only.

After G1 committed, an unnormalized route refused with 14016. Combining normalization and a route with an obsolete sequence failed with 14007 and rolled back the entire transaction. With the current sequence the bank normalized the first page and accepted a one-lot trade at 70. Twelve other pages remained untouched. Two buys and two sells left both accounts flat and allocated four atoms to funded fees.

| Signed action | CU |
|---|---:|
| First page normalization and buy together | 242,675 |
| Buy on already normalized state | 31,418 |
| Each sell | 31,481 |

The additional 211,257 CU is an observed difference between transactions on the same fixture. The first buy had two more funded atoms of trader cash than the second. This is not a general marginal cost estimate. The trader finished at 23.552 atoms and the synthetic maker at 120.976. On the first buy the core calculated tick 42 for the long and 189 for the short. The later buy yielded 44 and 189. The program recorded the tick values in spare test bytes. [The independent check](route_check.py) verified the signed tick and cash sequence and compared the completed pages to G1 with only four atoms of fee debits.

## Remaining release work

| Surface | What remains |
|---|---|
| Clearing and maker routing | Authenticate the actual margin accounts, positions, makers, authorities, epochs and trade constraints. Exercise real quote CPI and selection. |
| Risk index and liquidation | Materialize or prove the effective position before classifying risk. Update the actual old and new risk pages atomically, including cross-market effects. |
| Resting orders and funding | Require complete packed reservation coverage and current funding dependencies. Existing host order controls are separate. |
| Settlement and withdrawals | Resolve actual owner identity and payment authority, use the release journal and token accounts, preserve unrelated access and distinguish fractional entitlements. |
| Activity between events | Assign a fresh age to reopened exposure. The probe closed its trades before any later event. No general mixed-age order is implemented. |
| Client and keeper | Expose effective state to account readers, indexers and collateral admission. Reconcile interrupted submissions and forks. |

No release clearing program or account migration was built. A retained page cursor and a successful route on this adapter cannot authorize general reopening.
