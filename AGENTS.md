# Working on Rivalt v0.3

Rivalt is a Solana perpetuals venue with common clearing and competing
margined maker programs. This branch implements the v0.3 handoff.

## Where to start

Read the [v0.3 handoff](rivalt-handoff-v0.3/README.md) for the design
decisions and reading order. [Document 01](rivalt-handoff-v0.3/01-architecture-and-math.md)
defines the financial invariants. [Document 04](rivalt-handoff-v0.3/04-core-engines-and-implementation.md)
defines the phase sequence. [Document 06](rivalt-handoff-v0.3/06-test-harness-and-verification.md)
defines acceptance. Read the component documents relevant to the change. Begin with P00.

## Using the predecessor

[Document 07](rivalt-handoff-v0.3/07-existing-implementation.md) maps reusable
code and regression cases at revision `f424c9fc`. Consult those paths for a
specific reuse decision, behavioral comparison or test. Existing `docs/` pages
describe the predecessor until explicitly updated for v0.3.

Preserve off-chain maker shortlisting and on-chain execution-time allocation.
Derive expected financial outcomes independently from v0.3. Record any
discrepancy that changes payouts, liquidation eligibility or restrictions on
funds before implementing the affected behavior.

## Delivery and verification

Use cohesive, ready-for-review PRs and stack dependent work. Run checks relevant
to each change. Use signed Surfpool RPC/WS and PostgreSQL for integration gates.
Distinguish design proposals, reference-model results and signed program evidence.
Keep unfinished financial paths disabled and preserve unrelated local work.

Production deployment, paid services, outreach and external hedging require
separate authorization.
