/** Replay captured finalized Agave blocks with the production projection, close/reopen PG and repeat. */
import assert from "node:assert/strict";
import fs from "node:fs";
import pg from "pg";
import {
  initializeV03RiskProjection,
  projectV03RiskBlock,
  v03RiskNamespace,
} from "../src/v03-risk-projection.js";
import type { FinalizedBlock } from "../src/finalized-block.js";
const dir = process.env.RIVALT_RUN_DIR!,
  report = JSON.parse(
    fs.readFileSync(dir + "/finalized-evidence.json", "utf8"),
  );
const chain = fs
  .readFileSync(dir + "/finalized-blocks.jsonl", "utf8")
  .trim()
  .split("\n")
  .map((l) => JSON.parse(l) as FinalizedBlock);
const binding = {
    schema: 7 as const,
    genesis: report.genesis,
    start: report.start,
  },
  ns = v03RiskNamespace(binding);
assert.equal(chain.length, report.blocks);
const connect = async () => {
  const db = new pg.Client({
    connectionString: process.env.RIVALT_DATABASE_URL,
  });
  await db.connect();
  return db;
};
let result = [];
for (let pass = 0; pass < 2; pass++) {
  const db = await connect();
  try {
    await initializeV03RiskProjection(db);
    for (const block of chain) await projectV03RiskBlock(db, binding, block);
    const rows = (
      await db.query(
        "SELECT kind,payload->>'policy' AS policy,count(*)::int AS count FROM unified_execution_journal WHERE deployment=$1 GROUP BY 1,2 ORDER BY 1,2",
        [ns],
      )
    ).rows;
    assert.equal(
      rows
        .filter((r) => r.kind === "fill")
        .reduce((sum, r) => sum + r.count, 0),
      report.fills,
    );
    assert.equal(rows.find((r) => r.policy === "2")?.count, report.menus);
    assert.equal(rows.find((r) => r.kind === "fold")?.count, report.folds);
    result = rows;
  } finally {
    await db.end();
  }
}
fs.writeFileSync(
  dir + "/postgres-recovery.json",
  JSON.stringify(
    { passes: 2, blocks: chain.length, journal: result },
    null,
    2,
  ) + "\n",
);
