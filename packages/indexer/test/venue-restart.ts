/** Start from a committed prefix. Resume after both Node and PostgreSQL exit. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import { validateBlockChain, type FinalizedBlock } from "../src/finalized-block.js";
import { unifiedJournal } from "../src/unified-replay.js";
import {
  initializeV03RiskProjection, projectV03RiskBlock, v03RiskNamespace,
} from "../src/v03-risk-projection.js";

const root = process.env.RIVALT_RUN_DIR!;
const read = (file: string) => readFileSync(root + "/" + file, "utf8");
const report = JSON.parse(read("finalized-evidence.json"));
const blocks: FinalizedBlock[] = read("finalized-blocks.jsonl").trim().split("\n").map(x => JSON.parse(x));
assert.equal(blocks.length, report.blocks);
validateBlockChain(blocks, report.start, blocks.at(-1)!);
const binding = { schema: 7 as const, genesis: report.genesis, start: report.start };
const ns = v03RiskNamespace(binding);
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
const mode = process.argv[2];
assert(mode === "prefix" || mode === "resume");
const expected = new Map<string, object>();
const prefix = JSON.parse(read("fills/native/jit-three-candidates.json")).rows;
const stop = Math.max(...prefix.map((r: { slot: number }) => r.slot));
const split = blocks.findIndex(b => b.slot === stop) + 1;
assert(split > 0 && split < blocks.length);
async function verify(length: number) {
  expected.clear();
  for (const block of blocks.slice(0, length)) {
    for (const { signature, tx } of block.transactions) for (const row of await unifiedJournal(tx)) {
      assert(!expected.has(signature));
      expected.set(signature, {
        signature, slot: String(block.slot), instruction_index: row.instruction,
        log_index: row.log, kind: row.kind,
        payload: JSON.parse(JSON.stringify(row.body, (_, v) => typeof v === "bigint" ? String(v) : v)),
      });
    }
  }
  const history = await db.query("SELECT slot, blockhash, manifest FROM v03_risk_blocks WHERE deployment=$1 ORDER BY slot", [ns]);
  assert.deepEqual(history.rows, blocks.slice(0, length).map(b => ({
    slot: String(b.slot), blockhash: b.blockhash, manifest: b.signatureDigest,
  })));
  const rows = await db.query("SELECT signature, slot, instruction_index, log_index, kind, payload FROM unified_execution_journal WHERE deployment=$1 ORDER BY slot, signature", [ns]);
  assert.equal(rows.rowCount, expected.size);
  for (const row of rows.rows) {
    const signature = row.signature;
    assert.deepEqual(row, expected.get(signature));
    expected.delete(signature);
  }
  assert.equal(expected.size, 0);
  return { blocks: length, entries: rows.rows.length,
    digest: createHash("sha256").update(JSON.stringify(rows.rows)).digest("hex") };
}

await db.connect();
try {
  await initializeV03RiskProjection(db);
  if (mode === "prefix") {
    for (const b of blocks.slice(0, split)) await projectV03RiskBlock(db, binding, b);
    const first = await verify(split);
    assert.equal(first.entries, 24);
    writeFileSync(root + "/restart-prefix.json", JSON.stringify(first), { flag: "wx" });
  } else {
    const first = await verify(split);
    assert.deepEqual(first, JSON.parse(read("restart-prefix.json")));
    // Replay the boundary block in case the last acknowledgment was lost.
    for (const b of blocks.slice(split - 1)) await projectV03RiskBlock(db, binding, b);
    const complete = await verify(blocks.length);
    assert.equal(complete.entries, report.fills + report.folds);
    for (const b of blocks) await projectV03RiskBlock(db, binding, b);
    assert.deepEqual(await verify(blocks.length), complete);
    writeFileSync(root + "/restart-result.json", JSON.stringify({ first, complete }), { flag: "wx" });
  }
} finally {
  await db.end();
}
