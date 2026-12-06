import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import { discoverRestingOrders } from "../../services/src/v03-order-keeper.js";
import { Rpc } from "../src/rpc.js";
import {
  readFinalizedBlock,
  type FinalizedBlock,
} from "../src/finalized-block.js";
import {
  initializeV03RiskProjection,
  projectV03RiskBlock,
  v03RiskNamespace,
} from "../src/v03-risk-projection.js";
const root = process.env.RIVALT_RUN_DIR!,
  dir = root + "/durable-orders";
const read = (f: string) => JSON.parse(readFileSync(f, "utf8"));
const { stats, margin, isolated, keeperSignature } = read(
  dir + "/summary.json",
);
const first = read(root + "/fills/transaction-0.json").slot,
  last = read(dir + "/transaction-" + (stats.length - 1) + ".json").slot;
const rpc = new Rpc(process.env.RIVALT_RPC_URL!);
const slots: number[] = await rpc.call("getBlocks", [
  first,
  last,
  { commitment: "finalized" },
]);
const blocks: FinalizedBlock[] = [];
for (let i = 0; i < slots.length; i += 12)
  blocks.push(
    ...(await Promise.all(
      slots.slice(i, i + 12).map((s) => readFinalizedBlock(rpc, s, 1)),
    )),
  );
const binding = {
  genesis: String(await rpc.call("getGenesisHash")),
  schema: process.env.RIVALT_UNIFIED === "1" ? 7 as const : 6 as const,
  start: { slot: blocks[0].parentSlot, blockhash: blocks[0].previousBlockhash },
};
const ns = v03RiskNamespace(binding);
const connect = async () => {
  const db = new pg.Client({
    connectionString: process.env.RIVALT_DATABASE_URL,
  });
  await db.connect();
  return db;
};
let db = await connect();
try {
  await initializeV03RiskProjection(db);
  const checkpoint = stats.findIndex((row: { label: string }) =>
    row.label.endsWith("keeper executes first chunk"),
  );
  assert(checkpoint >= 0);
  const cut = read(dir + "/transaction-" + checkpoint + ".json").slot;
  for (const block of blocks.filter((b) => b.slot <= cut))
    await projectV03RiskBlock(db, binding, block);
  assert.deepEqual(
    (
      await db.query(
        "SELECT order_id,revision,held FROM v03_resting_orders WHERE deployment=$1 AND margin_address=$2 AND status=1 ORDER BY order_id",
        [ns, margin],
      )
    ).rows,
    [
      { order_id: "1", revision: "2", held: "11" },
      { order_id: "2", revision: "1", held: "12" },
    ],
  );
  const firstPage = await discoverRestingOrders(
    db,
    ns,
    10,
    80_000_000n,
    null,
    1,
  );
  assert.deepEqual(
    firstPage.map((r) => [r.margin_address, r.order_id]),
    [[margin, "1"]],
  );
  const secondPage = await discoverRestingOrders(
    db,
    ns,
    10,
    80_000_000n,
    { margin, id: 1n },
    1,
  );
  assert.deepEqual(
    secondPage.map((r) => [r.margin_address, r.order_id]),
    [[margin, "2"]],
  );
  assert.equal(
    (
      await discoverRestingOrders(
        db,
        ns,
        10,
        80_000_000n,
        { margin, id: 2n },
        1,
      )
    ).length,
    0,
  );
  await db.end();
  db = await connect();
  const tail = blocks.filter((b) => b.slot > cut);
  if (tail.length > 1)
    await assert.rejects(projectV03RiskBlock(db, binding, tail[1]));
  const metrics = [];
  for (let pass = 0; pass < 2; pass++) {
    for (const block of pass === 0 ? tail : blocks)
      await projectV03RiskBlock(db, binding, block);
    assert.deepEqual(
      (
        await db.query(
          "SELECT order_id,status,revision,held FROM v03_resting_orders WHERE deployment=$1 AND margin_address=$2 ORDER BY order_id",
          [ns, margin],
        )
      ).rows,
      [
        { order_id: "1", status: 2, revision: "3", held: "0" },
        { order_id: "2", status: 3, revision: "3", held: "0" },
      ],
    );
    assert.equal(
      (
        await db.query(
          "SELECT 1 FROM v03_order_balances WHERE deployment=$1 AND reserved<>0",
          [ns],
        )
      ).rowCount,
      0,
    );
    assert.equal(
      (
        await db.query(
          "SELECT 1 FROM v03_risk_members WHERE deployment=$1 AND position=$2 AND ref IS NULL",
          [ns, isolated],
        )
      ).rowCount,
      1,
    );
    const refusals = stats
      .filter((r: { error: unknown }) => r.error !== null)
      .map((r: { signature: string }) => r.signature);
    assert(refusals.length >= 3);
    assert.equal(
      (
        await db.query(
          "SELECT 1 FROM v03_risk_events WHERE deployment=$1 AND signature=ANY($2::text[])",
          [ns, refusals],
        )
      ).rowCount,
      0,
    );
  }
  for (const { signature } of (
    await db.query(
      "SELECT DISTINCT signature FROM v03_risk_events WHERE deployment=$1 AND kind='resting_order'",
      [ns],
    )
  ).rows) {
    if (signature === keeperSignature) {
      const tx = await rpc.call("getTransaction", [
        signature,
        {
          commitment: "finalized",
          encoding: "json",
          maxSupportedTransactionVersion: 1,
        },
      ]);
      assert.equal(tx.meta.err, null);
      metrics.push({
        label: "restarted keeper",
        signature,
        cu: tx.meta.computeUnitsConsumed,
      });
      continue;
    }
    const i = stats.findIndex(
      (r: { signature: string }) => r.signature === signature,
    );
    const tx = read(dir + "/transaction-" + i + ".json"),
      ws = read(dir + "/ws-" + i + ".json"),
      msg = tx.transaction.message,
      loaded = tx.meta.loadedAddresses;
    assert.equal(tx.meta.err, null);
    assert.equal(ws.logs.params.result.value.signature, signature);
    metrics.push({
      label: stats[i].label,
      signature,
      cu: tx.meta.computeUnitsConsumed,
      bytes: stats[i].bytes,
      accounts:
        msg.accountKeys.length +
        loaded.readonly.length +
        loaded.writable.length,
      writable:
        msg.accountKeys.length -
        msg.header.numReadonlySignedAccounts -
        msg.header.numReadonlyUnsignedAccounts +
        loaded.writable.length,
      loaded: read(dir + "/simulation-" + i + ".json").value
        .loadedAccountsDataSize,
    });
  }
  assert(metrics.some((m) => m.signature === keeperSignature));
  writeFileSync(
    dir + "/replay.json",
    JSON.stringify({ blocks: blocks.length, metrics }, null, 2),
  );
} finally {
  await db.end();
}

// Resume the public indexer entry point from the populated finalized projection.
execFileSync(process.execPath, ["--import", "tsx", "packages/indexer/src/main.ts"], {
  stdio: "inherit",
  env: {...process.env, RIVALT_EXPECTED_GENESIS: binding.genesis,
    RIVALT_START_SLOT: String(binding.start.slot), RIVALT_START_BLOCKHASH: binding.start.blockhash},
});
