import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import { clearingSchema } from "../../../tests/rpc-contract/v03-profile.js";
import { Rpc } from "../src/rpc.js";
import {
  readFinalizedBlock,
  type FinalizedBlock,
} from "../src/finalized-block.js";
import {
  type V03RiskDeployment,
  initializeV03RiskProjection,
  projectV03RiskBlock,
  v03RiskNamespace,
} from "../src/v03-risk-projection.js";
const root = process.env.RIVALT_RUN_DIR!,
  dir = root + "/emergency-pair";
const read = (file: string) => JSON.parse(readFileSync(file, "utf8"));
const { stats, outcomes } = read(dir + "/summary.json");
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
const deployment: V03RiskDeployment = {
  genesis: String(await rpc.call("getGenesisHash")),
  schema: clearingSchema,
  start: { slot: blocks[0].parentSlot, blockhash: blocks[0].previousBlockhash },
};
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL }),
  ns = v03RiskNamespace(deployment);
const metrics = [];
for (const row of outcomes.filter((o: { closed: boolean }) => o.closed)) {
  const tx = read(dir + "/transaction-" + row.index + ".json"),
    ws = read(dir + "/ws-" + row.index + ".json");
  const signed = stats[row.index],
    msg = tx.transaction.message,
    meta = tx.meta;
  assert.equal(meta.err, null);
  assert.equal(signed.signature, tx.transaction.signatures[0]);
  assert.equal(ws.logs.params.result.value.signature, signed.signature);
  assert.equal(ws.signature.params.result.value.err, null);
  const loaded = meta.loadedAddresses;
  metrics.push({
    market: row.id,
    cu: meta.computeUnitsConsumed,
    bytes: signed.bytes,
    accounts:
      msg.accountKeys.length + loaded.readonly.length + loaded.writable.length,
    writable:
      msg.accountKeys.length -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts +
      loaded.writable.length,
    loaded: read(dir + "/simulation-" + row.index + ".json").value
      .loadedAccountsDataSize,
  });
  if (row.cancelledPerMargin) {
    const sample = metrics[metrics.length - 1];
    assert(sample.bytes <= 4096 && sample.accounts <= 64 && sample.cu <= 1_400_000);
    assert.equal(row.cancelledPerMargin, clearingSchema === 7 ? 32 : 16);
    assert((clearingSchema === 7 ? sample.writable === 14 : sample.writable >= 32) && sample.loaded > 0);
  }
}
await db.connect();
try {
  await initializeV03RiskProjection(db);
  for (let pass = 0; pass < 2; pass++) {
    for (const block of blocks)
      await projectV03RiskBlock(db, deployment, block);
    for (const sample of outcomes) {
      for (const margin of sample.cancelledMargins ?? []) {
        const orders = await db.query(
          "SELECT order_id,status,revision,held FROM v03_resting_orders WHERE deployment=$1 AND margin_address=$2 ORDER BY order_id",
          [ns, margin]);
        assert.deepEqual(orders.rows.map(o => [String(o.order_id),Number(o.status),String(o.revision),String(o.held)]),
          Array.from({length: sample.cancelledPerMargin}, (_, i) => [String(sample.cancelledIds?.[margin]?.[i] ?? i+1),3,"2","0"]));
        const events = await db.query("SELECT 1 FROM v03_risk_events WHERE deployment=$1 AND kind='adl_orders' AND signature=$2", [ns, stats[sample.index].signature]);
        assert.equal(events.rowCount, 2);
      }
      const saved = await db.query(
        "SELECT evidence,close_signature,closed_lots,aggregate_notional FROM v03_adl_authorizations WHERE deployment=$1 AND permit_address=$2 AND market=$3",
        [ns, sample.authorization, sample.id],
      );
      assert.equal(saved.rowCount, 1);
      assert.deepEqual(saved.rows[0], {
        evidence: sample.evidence,
        close_signature: sample.closed ? stats[sample.index].signature : null,
        closed_lots: sample.closed ? sample.lots : null,
        aggregate_notional: sample.closed ? sample.gross : null,
      });
    }
    const recovery = await db.query(
      "SELECT payload FROM v03_risk_events WHERE deployment=$1 AND kind='default_recovery'",
      [ns],
    );
    assert.equal(recovery.rowCount, 1);
    assert.deepEqual(
      [recovery.rows[0].payload.market, recovery.rows[0].payload.deficit],
      [7, "1000000000000"],
    );
    const refused = stats
      .filter((r: { error: unknown }) => r.error !== null)
      .map((r: { signature: string }) => r.signature);
    const rows = await db.query(
      "SELECT count(*)::int AS n FROM v03_risk_events WHERE deployment=$1 AND signature=ANY($2::text[])",
      [ns, refused],
    );
    assert.equal(rows.rows[0].n, 0);
  }
  writeFileSync(
    dir + "/replay.json",
    JSON.stringify({ blocks: blocks.length, metrics }, null, 2),
  );
} finally {
  await db.end();
}
