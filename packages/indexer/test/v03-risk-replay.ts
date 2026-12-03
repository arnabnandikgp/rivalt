import { clearingSchema } from "../../../tests/rpc-contract/v03-profile.js";
/** Rebuild authoritative mark history from successful finalized clearing frames. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import {
  RIVALT_V03_CLEARING_PROGRAM_ADDRESS as program,
  parseRiskSnapshotUpdatedEvent,
} from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";
const dir = process.env.RIVALT_RUN_DIR! + "/risk-inputs";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const run = read("summary"),
  events: { sig: string; index: number; data: string }[] = [];
let reverted = 0;
const resources = [];
for (const [i, c] of run.stats.entries()) {
  const tx = read("transaction-" + i),
    meta = tx.meta;
  assert.equal(tx.transaction.signatures[0], c.signature);
  assert.deepEqual(meta.err, c.error);
  assert(c.ws);
  for (const { index, bytes } of programData(meta, program)) {
    const event = parseRiskSnapshotUpdatedEvent(bytes);
    if (meta.err) {
      reverted++;
      continue;
    }
    assert.equal(event.schema, clearingSchema);
    assert.equal(event.domain, run.domain);
    assert.equal(event.market, 0);
    assert.equal(event.source, run.feed);
    assert.equal(event.slot, BigInt(tx.slot));
    assert(event.slot >= event.publishSlot);
    assert.equal(event.sequence, BigInt(events.length + 1));
    assert.equal(event.riskPolicyVersion, 1n);
    events.push({
      sig: c.signature,
      index,
      data: JSON.stringify(event, (_, v) =>
        typeof v === "bigint" ? v.toString() : v,
      ),
    });
  }
  const message = tx.transaction.message,
    header = message.header,
    n = message.accountKeys.length;
  resources.push({
    label: c.label,
    cu: meta.computeUnitsConsumed,
    bytes: c.bytes,
    accounts: n,
    writable:
      n - header.numReadonlySignedAccounts - header.numReadonlyUnsignedAccounts,
    simulatedLoadedData: read("simulation-" + i).value.loadedAccountsDataSize,
    finalizedLoadedData: meta.loadedAccountsDataSize ?? null,
  });
}
assert.equal(events.length, 2);
assert.equal(reverted, 1);
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS risk_updates(signature text,log_index int,payload jsonb NOT NULL,PRIMARY KEY(signature,log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const e of events) {
      const args = [e.sig, e.index, e.data];
      await db.query(
        "INSERT INTO risk_updates VALUES($1,$2,$3) ON CONFLICT DO NOTHING",
        args,
      );
      assert.equal(
        (
          await db.query(
            "SELECT 1 FROM risk_updates WHERE signature=$1 AND log_index=$2 AND payload=$3::jsonb",
            args,
          )
        ).rowCount,
        1,
      );
    }
    await db.query("COMMIT");
  }
  const { rows } = await db.query(
    "SELECT payload FROM risk_updates WHERE payload->>'source'=$1 ORDER BY (payload->>'sequence')::numeric",
    [run.feed],
  );
  assert.deepEqual(
    rows.map((r) => [r.payload.sourceSequence, r.payload.price]),
    [
      ["1", "100000000"],
      ["4", "98000000"],
    ],
  );
  for (const [key, value] of Object.entries(run.final))
    assert.equal(rows.at(-1).payload[key], value);
  writeFileSync(
    dir + "/replay.json",
    JSON.stringify(
      {
        events: rows.length,
        reverted,
        resources,
        storage: run.storage,
        confirmedSuccessfulTransactionsPerSecond:
          (run.stats.filter((c: { error: unknown }) => !c.error).length *
            1000) /
          run.confirmedElapsedMs,
        schedulerContentionRate: null,
        schedulerRetryRate: null,
      },
      null,
      2,
    ),
  );
} finally {
  await db.end();
}
