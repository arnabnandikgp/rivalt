# Project status

The fresh local demo trades BTC and ETH with one test collateral mint. It uses
synthetic prices and three internally operated maker instances per market.
Default and devnet builds keep these trading paths disabled. The following
qualifications used separate program and harness revisions.

| Deployment or workload | Integrated result | Boundary |
|---|---|---|
| Fresh demo, `bounded-entry` | Isolated and cross accounts share clearing. Each immediate trade can fill against one or two makers. Reducing a position makes the closed quantity's gain eligible for backed payment. | Two inline market slots per margin account. Maker capital stays isolated by market. [Accounts](clearing/accounts.md) · [Settlement](clearing/accounting.md#ordinary-payouts-on-closed-quantity) |
| Wider local routing | The wallet discovered up to 32 maker registrations. One signed order filled atomically across eight funded makers. | Clearing chooses among the signed candidates. An omitted maker or a binding admission check can change the attainable price. [Routing](liquidity/routing.md#wider-atomic-fills) |
| Grouped BTC/ETH payout | On a 1,000-member book the worker paid closed profit and the owner withdrew during competing fills. Clearing also refused payment while an idle debtor lacked backing. | Group bounds depend on current prices. A stressed book can require individual row checks. [Measured costs](operations/performance.md#payout-with-incremental-debtor-groups) |
| Funded BTC/ETH/SOL venue, `listed-venue-default` | A single funded cross account held positions in all three markets. Fully insured and residual-loss episodes settled and owners withdrew. Finding 11 closed for this profile in [PR #250](https://github.com/arnabnandikgp/rivalt/pull/250). | The funded three-market build qualified 22 financial members. The verifier supports eight market columns with bounded claims and plan search. An unsupported frozen book can remain frozen. General wider admission is open under Finding 10. [Verifier contract](clearing/default-plan-verification.md#default-on-a-funded-venue-with-a-listed-market) |

### Finding 10 · Wider market admission

Clearing `24dea6dd` and harness `b8720019` settled a funded BTC/ETH/SOL
default needing a denominator of 420,100,000,000. Ten owners withdrew
7,340,190 atoms. PostgreSQL replay agreed with all 210 finalized accounts
and the vault retained 58 atoms. The separate three-member native regression
verified the exact shares of one recovered atom and the final debit and credits.
The 14-plan integral and 16-plan fractional controls retained their payouts
and used 457,043 and 484,773 CU respectively.
[Settlement precision](clearing/default-plan-verification.md#precision-of-listed-market-claims) · [Measured outcomes](operations/performance.md#default-and-wallet-exits)

On clearing `f83f4bea` and harness `c1063d65`, a funded BTC/ETH venue
activated its 13th financial margin account. Clearing refused the switch to
listed trading until its owner deactivated the empty account. The venue opened
with 13 registered and 12 financial accounts. Subsequent joins and departures
were refused. The insured BTC/ETH/SOL default settled those 12 accounts, ten
wallet withdrawals paid 7,340,180 atoms, and the vault retained 68. Finalized
PostgreSQL replay matched all 211 accounts. General admission remains open.
[Signed membership case](operations/validation.md#funded-listed-venue-membership)

On the same clearing revision, harness `4e010fe6` independently ranked all
64 recovery allocations on a funded BTC/ETH/SOL book. Charging three BTC-market
atoms and fifteen ETH-market atoms attained both bounds. Clearing checked two
outcomes in one 213,720 CU settlement. Ten withdrawals paid 7,340,192 atoms,
leaving 56 in the vault. Replay matched all 210 accounts. A separate reference
book admitted only seven of 21 allocations under ETH creditor protection.
Its best BTC charge was six atoms out of twenty. The full-charge proof cannot
certify that partial result. [Search qualification](operations/validation.md#funded-search-above-sixteen-plans)

On clearing `c3e287ab` and harness `232b4f9d`, a funded 12-member book
had 21 possible BTC charges. Eight preserved the ETH creditor’s payout.
Clearing verified seven atoms as the greatest protected charge. Nine owner
withdrawals paid 6,352,630 atoms. Replay matched all 210 accounts and the
vault’s 89 atoms. [Signed partial recovery](operations/validation.md#protected-partial-recovery)

On clearing `4c5611cd` and harness `22947754`, two BTC traders faced the
same maker. Only one trader defaulted. The independent search ranked 246
plans. Clearing verified the optimum in 216,269 CU. Ten withdrawals paid
7,340,182 atoms. PostgreSQL replay matched all 210 accounts and the 66 atoms
in the vault. [Matched inventory](operations/validation.md#matching-a-debtors-available-lots)

On clearing `9803e494` and harness `250a2d73`, signed BTC and ETH closes
left a flat trader owing 20,004 atoms and holding a 24,996-atom funded
receivable. Clearing paid the connected claims in 115,726 CU. The BTC creditor
withdrew 20,004 atoms. The two sides of the unrelated ten-lot SOL position
stayed open. A paired freeze rolled back at the terminal settlement instruction. Replay matched 209 accounts, 12 Financial members and the
vault's 7,295,996 atoms.
[Funded payment](operations/validation.md#backed-closed-claims-beside-open-positions)

On clearing `7e201fd1` and harness `6cd32b95`, a keeper reduced a trader’s
SOL long from ten lots to three while BTC and ETH exposure remained open.
After a second ETH price observation, selling one of the remaining lots for
152 atoms and paying one atom in fees restored maintenance. Two healthy SOL
lots stayed open. The ordinary 152-atom sale refused. Finalized PostgreSQL
replay matched 209 accounts, all 12 financial members and the 7,340,248-atom vault.
[Liquidation checks](operations/validation.md#maintenance-liquidation-on-the-funded-listed-venue)

## Next action and open gates

On clearing `fb7d1bfd` and harness `f39a14ea`, opening refused 23 financial
accounts and accepted 22 after one empty account deactivated. The insured
three-market default settled all 22 accounts in one transaction. Twenty
withdrawals paid 7,340,235 atoms. Finalized PostgreSQL replay matched 227
accounts and the vault’s 68 atoms. [Roster qualification](operations/validation.md#funded-listed-venue-membership)

On clearing `12aaba8d` and harness `ded99cc3`, one signed transaction
activated and sealed BTC/ETH/SOL before trading (52,226 CU, 852 bytes).
A trader then bought ten SOL lots. A separate BTC/ETH venue refused late SOL
activation with a one-lot BTC position still open. Finalized PostgreSQL
replay matched 206 and 204 accounts respectively, including all 8,300,000
collateral atoms in each vault. [Opening checks](operations/validation.md#sealed-market-opening)

On clearing `3a6533d4` and harness `b82eb1ef`, a fresh venue sealed first.
One cross account bought BTC, sold ETH, bought SOL and bought BTC again.
Omitting SOL funding rolled back the last trade. Including it cost 289,200 CU.
The final positions were +2 BTC lots, −10 ETH lots and +10 SOL lots. Replay
matched 206 accounts, 139 events and 8,300,000 vault atoms.
[Sealed portfolio](operations/validation.md#sealed-market-opening)

On clearing `78c93dae`, harness `9b23ec94` sealed and traded four funded
markets. The same cross trader bought the fourth market while holding SOL,
then bought SOL while holding the fourth. Both omitted-source orders refused.
Replay matched 222 accounts, 14 financial members and the 8,600,000-atom vault.
Harness `661ecb6c` exercised the same four markets through withdrawal and a
five-lot SOL liquidation. Its fourth-market default settled in 463,787 CU.
The thirteen margin accounts with cash withdrew 7,610,999 atoms. Replay matched
223 accounts and the remaining 24 vault atoms.
[Terminal application](clearing/default-plan-verification.md#default-on-a-funded-venue-with-a-listed-market)
Clearing `b4f77895` and harness `810134ed` settled that loss with a separate
account holding 5,000,000,000 atoms. All thirteen withdrawals paid 5,006,610,999
atoms. Replay matched 223 accounts and 24 retained atoms. [Cash bound](operations/validation.md#sealed-market-opening)
Clearing `916ee6a2` and harness `15ae1fa5` refused a false market reflection
with all fourteen balances unchanged. Ordinary settlement and wallet exits then
reconciled 223 accounts, 224 events and the remaining 24 atoms. On separate
synthetic frozen terms, the full allocation check at `66135547` used 391,788 CU
and returned the independently ranked 7/8 creditor payments. A funded positive
tie with wallet exits remains unverified.
[Checks and scope](operations/validation.md#reflected-default-outcomes)
On clearing `fd1dad86` and harness `fc09dd9a`, a trader bought BTC from three
different funded makers. After default, its 29,991 cash atoms and nine BTC
insurance atoms paid the makers 10,000 each. Each bore two atoms of the six-atom
residual loss. Settlement used 196,639 CU. Ten accounts withdrew and finalized
PostgreSQL replay reconciled 207 accounts, 131 events and the last 30 fee atoms.
[Inventory qualification](operations/validation.md#three-funded-makers-in-one-loss-market)
On clearing `0dbe42e5` and harness `b7d7fb4c`, one BTC maker defaulted
against three traders. One trader used 29,999 atoms of its BTC recovery to
finish paying its 60,004-atom ETH debt. All eleven accounts with cash withdrew
8,330,000 atoms. Replay matched 209 accounts and the remaining 42 atoms.
[Linked signed case](operations/validation.md#three-funded-makers-in-one-loss-market)

**Finding 10 has two milestones.** Four-market trading, withdrawal and ordinary
liquidation have signed evidence on the sealed local venue. General admission
remains open because an admitted state can still freeze without a settlement
the program can verify. Two gaps concern terminal default: selecting a proven
allocation on linked books and representing its exact fractional payments.
Closure requires an enforceable admission bound or a recovery path covering
every state within the supported domain. Individual passing scenarios do not
establish that guarantee.

When two protected finalists recover the same amount, the approved rule prefers
one that spends less insurance in a market and no more elsewhere. In the
nine-member reference case this preserves one SOL insurance atom and the
creditor's protected seven-atom payout. Signed verification at `857cd569`
accepted that allocation and refused the extra insurance draw. The fixture
used synthetic frozen claims. [Reserve comparison](operations/validation.md#reserve-use-in-a-default-tie)

The first arithmetic gap has a concrete independent model. In three markets,
a debtor in each can pay just one atom. The three payouts are representable
separately; the current proof format requires a common denominator larger than
its wire limit. The next engineering action is to verify market-specific
fractions against the existing whole-book rounding rule on this case.
[Precision boundary](clearing/default-plan-verification.md#precision-of-listed-market-claims)
The active closed-claim path currently requires an entirely flat,
whole-atom connected set and a funded first payment.
[Funded verifier](clearing/default-plan-verification.md#default-on-a-funded-venue-with-a-listed-market)

The mixed-wallet trace, independent update clocks and role costs are in separate
review. Findings 5 and 8 remain deferred to the combined shock and recovery
exercise. [Wallet trace](https://github.com/arnabnandikgp/rivalt/pull/253) ·
[Update clocks and costs](https://github.com/arnabnandikgp/rivalt/pull/255)

P15B requires an independently operated maker to reconcile and exit. P16B
requires independent review, risk calibration and authorization for a funded
pilot. The continuous 24-hour endurance run remains deferred.

**Verification baseline.** The funded default results use clearing `69c2f5d5`
and harness `49623912`. Scoped PR checks merged in [PR #251](https://github.com/arnabnandikgp/rivalt/pull/251)
at `ef9ba31a`. Use the [validation guide](operations/validation.md) to choose
between host checks and signed qualification.
