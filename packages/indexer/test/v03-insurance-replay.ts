import { clearingSchema } from "../../../tests/rpc-contract/v03-profile.js";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import {
  parseInsuranceFundedEvent,
  RIVALT_V03_CLEARING_PROGRAM_ADDRESS as program,
} from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";
const dir = process.env.RIVALT_RUN_DIR! + "/reserves";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const run = read("summary"),
  funded = [0n, 0n],
  sequence = [1n, 1n],
  resources = [];
const events: { sig: string; index: number; data: string }[] = [];
let reverted = 0;
for (const [i, c] of run.stats.entries()) {
  const tx = read("transaction-" + i);
  assert.equal(tx.transaction.signatures[0], c.signature);
  assert.deepEqual(c.error, tx.meta.err);
  assert(c.ws);
  for (const { index, bytes } of programData(tx.meta, program)) {
    const e = parseInsuranceFundedEvent(bytes);
    if (tx.meta.err) {
      reverted++;
      continue;
    }
    assert.equal(e.slot, BigInt(tx.slot));
    assert.equal(e.schema, clearingSchema);
    assert.equal(e.funder, run.funder);
    assert.equal(e.vault, run.markets[e.market]);
    assert(e.amount > 0n);
    funded[e.market] += e.amount;
    sequence[e.market]++;
    assert.equal(e.funded, funded[e.market]);
    assert.equal(e.sequence, sequence[e.market]);
    events.push({
      sig: c.signature,
      index,
      data: JSON.stringify(e, (_, v) =>
        typeof v === "bigint" ? String(v) : v,
      ),
    });
  }
  const msg = tx.transaction.message,
    header = msg.header,
    count = msg.accountKeys.length;
  resources.push({
    label: c.label,
    cu: tx.meta.computeUnitsConsumed,
    bytes: c.bytes,
    accounts: count,
    writable:
      count -
      header.numReadonlySignedAccounts -
      header.numReadonlyUnsignedAccounts,
    loadedDataBytes:
      read("simulation-" + i).value.loadedAccountsDataSize ?? null,
  });
}
assert.equal(events.length, 3);
assert.equal(reverted, 1);
assert.deepEqual(funded.map(String), run.final);
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS insurance_funding(signature text,log_index int,payload jsonb NOT NULL,PRIMARY KEY(signature,log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const e of events) {
      const args = [e.sig, e.index, e.data];
      await db.query(
        "INSERT INTO insurance_funding VALUES($1,$2,$3) ON CONFLICT DO NOTHING",
        args,
      );
      assert.equal(
        (
          await db.query(
            "SELECT 1 FROM insurance_funding WHERE signature=$1 AND log_index=$2 AND payload=$3::jsonb",
            args,
          )
        ).rowCount,
        1,
      );
    }
    await db.query("COMMIT");
  }
  const res = await db.query(
    "SELECT payload->>'vault' AS vault, SUM((payload->>'amount')::numeric)::text AS total FROM insurance_funding WHERE payload->>'vault'=ANY($1) GROUP BY 1",
    [run.markets],
  );
  assert.deepEqual(
    run.markets.map(
      (vault: string) => res.rows.find((r) => r.vault === vault)?.total,
    ),
    run.final,
  );
  writeFileSync(
    dir + "/replay.json",
    JSON.stringify(
      {
        committed: events.length,
        reverted,
        funded: run.final,
        resources,
        successfulConfirmedPerSecond:
          (1000 *
            run.stats.filter((r: { error: unknown }) => r.error === null)
              .length) /
          run.confirmedElapsedMs,
      },
      null,
      2,
    ),
  );
} finally {
  await db.end();
}
