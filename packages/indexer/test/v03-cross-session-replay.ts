import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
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
  dir = root + "/cross-session";
const read = (file: string) => JSON.parse(readFileSync(file, "utf8"));
const { stats, unresolved, recovered, eth, shock } = read(dir + "/summary.json");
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
const deployment = {
  genesis: String(await rpc.call("getGenesisHash")),
  schema: process.env.RIVALT_UNIFIED === "1" ? 7 as const : process.env.RIVALT_V03_DURABLE_INTENTS === "1" ? 6 as const : 5 as const,
  start: { slot: blocks[0].parentSlot, blockhash: blocks[0].previousBlockhash },
};
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL }),
  ns = v03RiskNamespace(deployment);
const metrics = [];
await db.connect();
try {
  await initializeV03RiskProjection(db);
  for (let pass = 0; pass < 2; pass++) {
    for (const block of blocks)
      await projectV03RiskBlock(db, deployment, block);
    const sessions = await db.query(
      "SELECT margin_address,step,completed FROM v03_cross_sessions WHERE deployment=$1 ORDER BY margin_address",
      [ns],
    );
    assert.equal(sessions.rowCount, shock ? 3 : 2);
    if (shock) {
      assert.deepEqual(sessions.rows.find(row => row.margin_address === shock.margin),
        { margin_address: shock.margin, step: "2", completed: false });
    }
    assert.deepEqual(
      sessions.rows.find((row) => row.margin_address === recovered.margin),
      { margin_address: recovered.margin, step: "2", completed: true },
    );
    assert.deepEqual(
      sessions.rows.find((row) => row.margin_address === unresolved.margin),
      { margin_address: unresolved.margin, step: "1", completed: false },
    );
    const holds = await db.query(
      "SELECT margin_address, market FROM v03_cross_holds WHERE deployment=$1",
      [ns],
    );
    assert.deepEqual(holds.rows, [
      { margin_address: unresolved.margin, market: String(eth) },
    ]);
    const posts = await db.query(
      "SELECT signature,payload FROM v03_risk_events WHERE deployment=$1 AND kind='cross_collect' ORDER BY slot,log_index",
      [ns],
    );
    assert.deepEqual(
      posts.rows.map((r) => [r.payload.atoms, r.payload.remainingDebt]),
      [
        ["50", "0"],
        ["10", "40000000000000"],
        ...(shock ? [["70", "0"], ["70", "0"]] : []),
      ],
    );
    if (shock) {
      assert.equal(posts.rows[2].signature, posts.rows[3].signature);
      assert.equal(posts.rows[2].payload.step, posts.rows[3].payload.step);
      assert.notEqual(posts.rows[0].signature, posts.rows[2].signature);
    }
    assert.equal(posts.rows[0].signature, posts.rows[1].signature);
    assert.equal(posts.rows[0].payload.step, posts.rows[1].payload.step);
    const refused = stats
      .filter((s: { error: unknown }) => s.error !== null)
      .map((s: { signature: string }) => s.signature);
    assert.equal(
      (
        await db.query(
          "SELECT 1 FROM v03_risk_events WHERE deployment=$1 AND signature=ANY($2::text[])",
          [ns, refused],
        )
      ).rowCount,
      0,
    );
  }
  const operations = await db.query(
    "SELECT DISTINCT signature FROM v03_risk_events WHERE deployment=$1 AND kind='cross_session'",
    [ns],
  );
  for (const { signature } of operations.rows) {
    const i = stats.findIndex(
      (s: { signature: string }) => s.signature === signature,
    );
    assert(i >= 0);
    const tx = read(dir + "/transaction-" + i + ".json"),
      ws = read(dir + "/ws-" + i + ".json");
    assert.equal(tx.meta.err, null);
    assert.equal(ws.logs.params.result.value.signature, signature);
    assert.equal(ws.signature.params.result.value.err, null);
    const msg = tx.transaction.message,
      loaded = tx.meta.loadedAddresses;
    metrics.push({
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
  writeFileSync(
    dir + "/replay.json",
    JSON.stringify({ blocks: blocks.length, metrics }, null, 2),
  );
} finally {
  await db.end();
}
