# Architecture

The [GPR13 baseline](../gpr13/README.md) prepared a second copy of every row before the market could commit. Its denominator and exposure priorities depended on all reviewed pages. Even a short-lived reservation erased a complete plan.

GPR14 stores only the information required to reconstruct the decision. A page is immutable with respect to new economic writes until it has applied every outstanding generation. Later reviews can compute its effective exposure without first calculating its monetary awards. This works because the experiment explicitly excludes previous rights from collateral and from new profit.

| Phase | Authoritative data | Cost driver |
|---|---|---|
| Register | Fixed directory and matched opening positions | Every source, in pages of up to 40 |
| Review | Current raw or virtually reconstructed positions and replaceable page totals | Dirty pages and unpaid history depth |
| Commit | Exact price, funding, eligible denominator, budget, exposure quotas and generation number | Every page summary, no owner traversal |
| Continue | Virtual reads for later valuation, mandatory catch-up for writes | History of the pages being accessed |
| Normalize | Owner floors, locks, actual balances and remaining budget | Every source, eventually |
| Retire | Final page checks totals and classifies rounding residue | The slowest outstanding page |

## Authorization and scope

The [standalone SBF program](bank/src/lib.rs) uses a disposable market authority for matched inputs, prices and financial writes. A second signer performs keeper work. A common synthetic payer pays fees. Every real transaction in this study ran on loopback Agave. No token custody, external balance, production program ID, release account layout or approved authority changed.

The population is fixed before the first quote. Each ordinal represents one synthetic financial scope in an age-ordered page, including flat claims. Multiple positive sources can share an owner in a four-row group. Current prices and a simplified peer input come from the test signer. The directory cannot establish real cross-market completeness. Unmodeled liabilities must keep a live market pending.

## What survives from GPR13

The experiment retains its paired opening generator, exact financial units, funded separation, conservative survivor screen, unique continuing age rank and candidate lock tags. The same ordinary edits are applied. The new result is observable equality at each completed projection on the common cases. Storage, instruction ordering and work placement differ. The research program does not migrate accounts.
