# Finalized projections and durable originals

## Successor funding keeper

The local schema-2 keeper uses the existing PostgreSQL signed-original queue. It binds a run to the expected RPC genesis, clearing program and immutable signing domain. For a sample it retains the bank slot, content-addressed input accounts and exact route manifest in the transaction that persists the signed wire. The original signs the digest of that manifest. The worker checks the confirmed reporter grant before signing. Clearing validates it again when the instruction executes.

Each invocation resumes the oldest unresolved original for its market before preparing another. The sender checks the original signature against finalized history and can rebroadcast the same bytes. An observed finalized-valid blockhash, subsequent expiry and an unchanged canonical funding cursor can establish that a successful action never landed. An unavailable signature alone leaves the result unresolved. The cursor combines epoch and sample sequence so sequence reset on finalization cannot masquerade as an unchanged sample. The signed transaction must bind the witness to the same market and accumulator.

Run one iteration with `node --import tsx packages/services/src/v03-funding-main.ts`. Supply `RIVALT_RPC_URL`, `RIVALT_DATABASE_URL`, `RIVALT_RUN_ID`, `RIVALT_EXPECTED_GENESIS`, `RIVALT_DOMAIN_ID`, `RIVALT_MARKET_INDEX`, and private local `RIVALT_PAYER_PATH` and `RIVALT_SIGNER_PATH` keypair paths. Reuse the run ID to recover the original. A permissionless finalization uses only the fee payer's signature.

## Successor sparse risk pages

On a fresh successor deployment, start `projectV03RiskBlock` at the finalized parent of the ingestion range and feed it full blocks from `readFinalizedBlock` on the same genesis. Initialize its PostgreSQL tables with `initializeV03RiskProjection`. The program emits `RiskPagePrepared` and `TickMembershipChanged` with canonical page identity, isolated position sequence, prior/new generation and signed member contributions. Scope replay to the current deployment and starting fence. A missing parent, incomplete invocation or discontinuity in a position's history aborts the block. Ingestion resumes from the last committed block. The `v03_risk_totals` view retains touched cell generations and sums current members. Check finalized page bytes to reconcile the index. Cross-margin discovery and later collective closures have separate phase gates.

## V1 transport cutover

New wallet and keeper originals use transaction v1 with inline accounts. A keeper restart checks the saved signature on the bound genesis and can resend only the exact saved v1 bytes. An older original remains eligible for finalized receipt and fee reconciliation. Existing finalized blockhash and authority witnesses govern proof of expiry. An absent signature alone leaves the outcome unresolved. On an older dispatch schema, startup observes pending originals before enabling new dispatch. Restart the worker to continue reconciliation if history is temporarily unavailable.

The browser checks the signature against its saved wire. It polls historical signatures without resubmission and retains a pending original across reloads when the RPC cannot establish its outcome.

## Isolated order originals on the unified profile

Use [packed durable orders](../verification/packed-orders.md) for new schema-7 isolated placements. Keep finalized discovery keyed by deployment, margin and full order ID. Pass the isolated position to `stageOrderOriginal` for a packed row. Its signed wire binds the packed execution discriminator, margin, execution record, writable position and page, ID and revision. For individual accounts omit the position argument. Do not infer the format from low ID bits. Historical individual orders could have any ID.

Before retrying, reconcile the persisted original on the recorded genesis. Only an unchanged full ID and revision in the authenticated finalized row can witness non-execution after the existing blockhash expiry checks. A missing page, empty slot, different ID or later revision leaves the result unresolved. A previous keeper cannot use a successor at revision one as evidence about an earlier order. Recover historical status from the original signature and finalized events. A page only stores the most recent occupant of each slot.
