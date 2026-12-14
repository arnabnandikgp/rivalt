// Rebuild the indexer's RPC input from each finalized native wire, with its recorded metadata.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { getBase58Decoder } from "@solana/kit";
import { VersionedTransaction } from "@solana/web3.js";
import { unifiedJournal } from "../../../packages/indexer/src/unified-replay.js";

const rows = readFileSync(process.argv[2], "utf8")
  .trim()
  .split("\n")
  .map((s) => JSON.parse(s));
const seen = new Set<string>();
let failed = 0,
  wrappedFills = 0,
  fills = 0;
const policies = new Set<number>();
for (const { row, wire, meta } of rows) {
  assert(!seen.has(row.sig));
  seen.add(row.sig);
  const tx = VersionedTransaction.deserialize(Buffer.from(wire, "base64"));
  const message = {
    accountKeys: tx.message.staticAccountKeys.map((k) => k.address),
    instructions: tx.message.compiledInstructions.map((i) => ({
      programIdIndex: i.programIdIndex,
      accounts: [...i.accountKeyIndexes],
      data: getBase58Decoder().decode(i.data),
    })),
  };
  const journal = await unifiedJournal({
    version: row.version,
    transaction: { message },
    meta,
  });
  if (meta.err !== null) {
    failed++;
    assert.equal(journal.length, 0);
    continue;
  }
  for (const e of journal) {
    if (e.kind !== "fill") continue;
    fills++;
    if (e.instruction === 1 && (row.label.includes("managed trader buys") || row.label.includes("keeper closes both vaults") || row.label.includes("bounded close against professional maker"))) {
      assert("policy" in e.body);
      policies.add(Number(e.body.policy));
      wrappedFills++;
    }
  }
}
assert(wrappedFills > 0 && fills > wrappedFills && failed > 0);
console.log(
  JSON.stringify(
    { finalized: seen.size, failed, fills, wrappedFills, managedPolicies: [...policies].sort() },
    null,
    2,
  ),
);
