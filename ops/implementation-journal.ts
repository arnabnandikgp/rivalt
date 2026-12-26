/** Decode the retained native chain with the indexer's actual schema-7 decoder.
 * Only the offline verifier consumes this output. No RPC or database is used. */
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { validateBlockChain, type FinalizedBlock } from "../packages/indexer/src/finalized-block.js";
import { unifiedJournal } from "../packages/indexer/src/unified-replay.js";

const read = (file: string) => readFileSync(join(process.argv[2], file), "utf8");
const capture = JSON.parse(read("finalized-evidence.json"));
const blocks: FinalizedBlock[] = read("finalized-blocks.jsonl").trim().split("\n").map(line => JSON.parse(line));
assert(blocks.length > 0 && blocks.length === capture.blocks);
assert(capture.start);
validateBlockChain(blocks, capture.start, blocks.at(-1)!);

const fills = new Map<string, number>();
let folds = 0;
for (const block of blocks) {
  for (const { signature, tx } of block.transactions) {
    assert(signature === tx.transaction.signatures[0], "finalized transaction signature mismatch");
    for (const row of await unifiedJournal(tx)) {
      if (row.kind === "fold") {
        folds++;
      } else {
        assert("policy" in row.body && typeof row.body.policy === "number");
        assert(!fills.has(signature), "expected one native fill per original");
        fills.set(signature, row.body.policy);
      }
    }
  }
}
assert.equal(fills.size, capture.fills);
assert.equal(folds, capture.folds);
assert.equal([...fills.values()].filter(policy => policy === 2).length, capture.menus);
process.stdout.write(JSON.stringify(Object.fromEntries(fills)));
