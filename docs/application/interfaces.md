# Application interfaces

`@rivalt/sdk` exports complete schema-6 instruction builders, account codecs, transaction signing, quote and page preparation. Compatibility subpaths select the original v0.3 profile codecs. Match the schema and signature version to the verified deployment. Keep the trader’s candidate universe, gross/all-in limits, fee ceiling, nonce, revisions and expiry in the signed message. Clearing reprices and admits the final allocation at execution.

`@rivalt/maker-kit` exposes book creation, publications and the clearing registration and capital lifecycle. The owner manages capital and structural terms. An authorized updater can reprice its book. Clearing binds each book to its registered producer and separately funded lane.

The browser creates a test wallet for its tab and local genesis, submits signed messages directly to loopback RPC and reads clearing and token accounts after confirmation. The faucet and setup service own only local fixture keys. The demo provides isolated BTC/ETH trading. The SDK and signed integration suite also cover cross portfolios and durable orders.

`pnpm indexer` catches the PostgreSQL risk projection up to the current finalized bank. Supply `RIVALT_RPC_URL`, `RIVALT_DATABASE_URL`, `RIVALT_EXPECTED_GENESIS`, `RIVALT_START_SLOT` and its `RIVALT_START_BLOCKHASH`. Repeat with the same fence to resume. The funding keeper runs one iteration with `pnpm funding:once`. [Durability contract](durability.md)
