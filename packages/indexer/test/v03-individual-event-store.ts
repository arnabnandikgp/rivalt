import assert from "node:assert/strict";
import pg from "pg";
export type IndividualEventRow = {
  sig: string;
  idx: number;
  kind: string;
  payload: string;
};
export async function replayIndividualRows(
  rows: IndividualEventRow[],
  signatures: string[],
) {
  const db = new pg.Client({
    connectionString: process.env.RIVALT_DATABASE_URL,
  });
  await db.connect();
  try {
    await db.query(
      "CREATE TABLE IF NOT EXISTS v03_individual_events(signature text, log_index int, kind text NOT NULL, payload jsonb NOT NULL, PRIMARY KEY(signature, log_index))",
    );
    for (let pass = 0; pass < 2; pass++) {
      await db.query("BEGIN");
      for (const row of rows)
        await db.query(
          "INSERT INTO v03_individual_events VALUES ($1,$2,$3,$4) ON CONFLICT DO NOTHING",
          [row.sig, row.idx, row.kind, row.payload],
        );
      await db.query("COMMIT");
      const saved = await db.query(
        "SELECT signature, log_index, kind, payload FROM v03_individual_events WHERE signature=ANY($1::text[])",
        [signatures],
      );
      assert.equal(saved.rowCount, rows.length);
      for (const row of rows) {
        const got = saved.rows.find(
          (r) => r.signature === row.sig && r.log_index === row.idx,
        );
        assert.equal(got.kind, row.kind);
        assert.deepEqual(got.payload, JSON.parse(row.payload));
      }
    }
  } finally {
    await db.end();
  }
}
