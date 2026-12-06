# Unified execution integration

R01, R02 and R03 concluded with approval of the R03 checkpoint. The integration branch starts at `1c42cc8b1b5fc36efa8884b391a8dab21bd8779b` on main. This is its exact merge base with the research checkpoint. Research code is a source of reviewed components and independent fixtures. [Approved handoff](https://github.com/arnabnandikgp/rivalt/blob/9048e17b4f302c3894f9e20e98dfc196f65701bd/research/r03/03-unified-implementation.md) · [Execution specification](https://github.com/arnabnandikgp/rivalt/tree/3e06874c0e9c5234aa5d40897c6817bc25a90d99/research/r02/phase6)

## Account and signing boundary

The `local-unified` test build uses clearing account, cash and intent version 7. A new collateral realm starts empty, with zero outstanding fees and freshly derived accounts on its own genesis. The common SPL vault continues to hold each domain's collateral. The program address alone does not identify the realm. Clients must pin genesis, program and schema. Existing funded deployments keep their binary, vault, owner exits and version-6 clients. An in-place upgrade from a funded older realm is outside this cutover. The local loader upgrade test must upgrade version 7 to the same compatible version and preserve live accounts. A same-cluster parallel release would require a separately authorized program identity and maker controller binding. No balance import or automatic migration instruction is authorized.

For a future voluntary move, an owner cancels or completes orders, settles liabilities and follows the original verified retirement and withdrawal process. The owner may deposit **actually received tokens** in another approved realm. A claim, receipt, disputed default, committed lane or locked residual cannot be copied into a second realm. A future coordinated migration would need a separate reconciled snapshot, disabled source writers, an exactly-once consumption record per entitlement, explicit handling of all defaults/locks and physical relocation of backing before destination spending. There is no administrative copy path in this design.

The schema-7 domain ledger's base active field includes funded participant atoms plus unposted fees. For each market, four canonical fee counters hold unposted whole atoms. If `R` is their sum across the domain, effective participant cash is `base_active − R` and total earned fees are `posted_fee + R`. Physical backing is the sum of the base active, posted fee and physical settlement buckets plus independently identified surplus. Fractions already held in settlement remain with their original owners. Ordinary fills debit owner cash and credit one counter atomically. Actual fee spending validates and folds all four market counters in the same transaction as the transfer. Per-market insurance is immediately entitled to `posted_insurance + floor((carry + pending_market)/4)`. A derived global sum never authorizes spending.

## Financial writer audit

| Operation | Source of spend authority and accounting update |
|---|---|
| Fill and durable chunk | Authoritative plan and signed limits, whole fee once on aggregate gross, reservations enforced, owned cash debit plus deterministic fee counter, atomic exposures, claims, consumed depth and tick movement. |
| Deposit and withdrawal | Owner and complete margin admission, SPL vault deltas, `CashLedger::allocated`, actual owner balance, base active moves by the physical transfer. |
| Collection, payout and withdrawal settlement | Signed claims and exact funded debtor or pool capacity. Reclassify whole backed amounts between base active and settlement. Each may leave unrelated fee counters outstanding. |
| Isolated takeover, collective receipts and ADL | Independently verified transferred exposure, debtor cash, validated cohort cash or funded receipt. Receipt reserve and fractional allocation retain the existing settlement owner. Shared custody writes on these operations remain. |
| Insurance draw, refund and fee sweep | Actual insurance vault, journal, budget and default policy authorize a draw and refund. The insurance sweep alone spends earned fees. Every future fee spend must authenticate the same complete counter set. |
| Risk rows, keeper and cross sessions | Original membership, generation, risk/price, exact normal maintenance and complete cross portfolio checks continue to authorize exposure movement. Indexer values are informative only. |

## Review checkpoints

Track package outcomes and commands here. The scope covers finance/accounts, binding maker execution, application clients, and joint qualification. Sparse publications, arbitrary producer CPI, larger routes, funded migration and public activation retain their separate gates. The signed modes are exact allocation, strict best over nominated canonical makers, and separately named best over a finite signed menu.
