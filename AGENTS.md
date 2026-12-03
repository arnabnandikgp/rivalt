# Working on Rivalt

Read [README](README.md), the [documentation map](docs/README.md) and [status](docs/STATUS.md). Inspect Git and preserve unrelated work, keys, evidence and research. The [numbered design](docs/design/README.md) governs v0.3. Document 01 owns financial invariants, 02–05 own implementation contracts, and 06 defines acceptance. Read [decisions](docs/DECISIONS.md) for approved economic choices and [history](docs/HISTORY.md) for pinned predecessor code.

Clearing, financial core, SDK and worker changes that touch funds or authority require the financial, account and instruction contracts. For client and keeper changes read [application interfaces](docs/application/interfaces.md) and [durability](docs/application/durability.md). For build and runtime changes read [local development](docs/operations/local-development.md) and [validation](docs/operations/validation.md). Resolve material contradictions explicitly.

## Protected boundaries

- The local BTC/ETH venue has one collateral mint, separately funded maker capital and no implicit sibling backing. Keep funded custody, unpaid claims and reserved cash distinct. Check all three conservation laws.
- Traders sign up to three candidates and economic limits. Clearing selects at most two maker legs, verifies current quotes, admission and authority, and commits atomically. Keep the explicit-leg fallback. A maker CPI receives only approved accounts.
- Use the independent oracle mark for risk and the trusted local keeper model for funding. Preserve numeric schemas, program IDs, PDA seeds, signed domains, replay and generation checks.
- Default holds affect the verified debtor markets. Protect unrelated funded capital and enforce eligibility before a forced transfer. Keep gated paths and local freshness settings explicit. Deployment or migration of financial balances requires separate authorization.

## Delivery and verification

Use cohesive, ready-for-review PRs and stack dependent work. Run checks relevant
to each change. Use signed Surfpool RPC/WS and PostgreSQL for integration gates.
Distinguish design proposals, reference-model results and signed program evidence.
Keep unfinished financial paths disabled and preserve unrelated local work.

Production deployment, paid services, outreach and external hedging require
separate authorization.

Use one ready PR per approved deliverable. Keep dependent work open for review. Preserve numeric wire contracts and regenerate SDK artifacts from the IDL. Document any change in who receives funds, whose collateral is consumed or who can be liquidated, and obtain an explicit economic decision before changing those rules.

Update STATUS with tested revisions, results, omissions and the next action. Keep raw signed transactions, databases and private keys in ignored local paths. P15B/P16B and the 24-hour endurance run have their own acceptance gates.
