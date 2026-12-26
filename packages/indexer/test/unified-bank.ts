/** Capture a complete finalized chain across the integrated native burst and fee fold. */
import assert from "node:assert/strict";
import fs from "node:fs";
import { Rpc } from "../src/rpc.js";
import {
  readFinalizedBlock,
  type FinalizedBlock,
} from "../src/finalized-block.js";
import { unifiedJournal } from "../src/unified-replay.js";
import { readUnifiedCustody } from "@rivalt/sdk";
const dir = process.env.RIVALT_RUN_DIR!,
  url = process.env.RIVALT_RPC_URL!;
assert.equal(new URL(url).hostname, "127.0.0.1");
const rpc = new Rpc(url),
  firstFile = dir + "/transaction-0.json";
const wait = () => new Promise<void>((r) => setTimeout(r, 175));
const deadline = Date.now() + 300_000;
while (!fs.existsSync(firstFile)) {
  assert(Date.now() < deadline);
  await wait();
}
let cursor = JSON.parse(fs.readFileSync(firstFile, "utf8")).slot as number;
const output = dir + "/finalized-blocks.jsonl";
const genesis = await rpc.call("getGenesisHash");
let fills = 0,
  folds = 0,
  menus = 0,
  failed = 0,
  blocks = 0;
let start: FinalizedBlock | undefined;
while (!folds || menus < 2) {
  assert(Date.now() < deadline, "finalized fold missing");
  const head = Number(await rpc.call("getSlot", [{ commitment: "finalized" }]));
  if (head < cursor) {
    await wait();
    continue;
  }
  const slots: number[] = await rpc.call("getBlocks", [
    cursor,
    head,
    { commitment: "finalized" },
  ]);
  for (let i = 0; i < slots.length; i += 12) {
    for (const block of await Promise.all(
      slots.slice(i, i + 12).map((s) => readFinalizedBlock(rpc, s, 1)),
    )) {
      start ??= block;
      for (const { tx } of block.transactions) {
        if (tx.meta.err) failed++;
        for (const row of await unifiedJournal(tx)) {
          if (row.kind === "fold") folds++;
          else {
            fills++;
            if ("policy" in row.body && row.body.policy === 2) menus++;
          }
        }
      }
      fs.appendFileSync(output, JSON.stringify(block) + "\n");
      blocks++;
    }
  }
  cursor = head + 1;
}
const extra = process.env.RIVALT_MATCHED_MENUS === "1" ? 16 : 0;
assert(start && fills >= 26 + extra && menus === 2 + extra && folds === 1);
const custody = await readUnifiedCustody(rpc, 0, BigInt(cursor - 1));
fs.writeFileSync(
  dir + "/finalized-evidence.json",
  JSON.stringify(
    {
      genesis,
      blocks,
      fills,
      folds,
      menus,
      failed,
      start: { slot: start.parentSlot, blockhash: start.previousBlockhash },
      custody,
    },
    (_, v) => (typeof v === "bigint" ? v.toString() : v),
    2,
  ) + "\n",
);
