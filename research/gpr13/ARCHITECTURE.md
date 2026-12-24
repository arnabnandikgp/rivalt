# What the experiment commits

## Recovery contract

A production design would first re-evaluate ordinary execution, genuinely funded receiving capacity and drawable insurance at current inputs. An empty settlement pool is insufficient evidence of default. An unavailable input keeps the affected scope pending. Unrelated funded collateral stays outside that restriction. At the remaining deficit, decide which exposure must move and separately determine the resources backing current positive claims. The two decisions must be mutually consistent at one commit.

[The signed journal](bank/src/lib.rs) implements a narrower exhausted-receiver case. A local authority registers matched pairs and supplies the test mark, funding index and a peer input. A different signer reviews, plans, seals and projects. The authority also simulates all financial edits. Neither real customer authority nor release emergency permits are exercised. Insurance is a disjoint synthetic allocation. No willing transfer capacity exists in the signed matrix. [Capital alternatives](EXPOSURE.md) have separate host evidence.

## State machine

| State | What may happen | What prevents an inconsistent transition |
|---|---|---|
| Populate | Create the fixed root and register pages in any arrival order | Once per ordinal, bound to the root and page signers. First quote needs every page. |
| Review | Revalue pending pages, update economic rows, refresh the market inputs | Any edit invalidates its page. A quote invalidates all pages. Outstanding reservations prevent planning. |
| Plan within review | Materialize proposed cash, lots, receipt and lock beside each row | Every required page must be current first. Changes invalidate all proposals. Proposed values have no effect yet. |
| Seal | Reconcile counts, both sides of exposure, cash, new awards, insurance and rounding. Change root phase atomically. | A separate signed seal is required. The root is writable for all prior work. A second seal in the same transaction rolls back both. |
| Project | Copy the committed proposal to each page exactly once | No economic edits or new event can start before all pages project. A projected page cannot project twice. |
| Ready again | Start a new quote and generation from the updated rows | Previous reserves and cash allocations carry forward. This state gives no production trading or withdrawal permission. |

At seal the root determines which version is authoritative. Unprojected pages still contain old and prepared bytes. A reader would need to choose the prepared version from the committed root phase and page flag. The journal blocks further economic activity during projection. It does not demonstrate the release application's ability to operate across partially projected pages.

## Why a separate bank

GPR12's fast path depends on its bounded position classes, witness accounts and fixed exceptional capacity. An exact reference needs to measure work when none of those classes applies. This bank uses a fixed directory and compact synthetic rows so that enumeration, invalidation, budget calculation and projection run as signed SBF transactions. It deliberately omits release account loading, CPI, token custody, maker quoting, fee settlement, risk ticks, full wallet traversal, real oracle validation and payment. Its 10,000 rows include both sides, flat finance records and maker or cross flags. They are not 10,000 independent user accounts.

The release comparison remains valuable precisely because those omissions matter. The [parent](../gpr12/EVIDENCE.md) exercises actual experimental clearing accounts, projection and owner payment. A future integration must establish that every release writer creates or invalidates the required records atomically. Nothing here supports replacing a release handler with the research program.
