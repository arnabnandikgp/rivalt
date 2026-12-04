/** Rebuild the bounded flat-generation reserve from finalized clearing events twice. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { getAddressDecoder } from "@solana/kit";
import pg from "pg";
import * as v from "@rivalt/sdk/v03";
import { programData } from "../src/v03-program-data.js";

const dir = process.env.RIVALT_RUN_DIR + "/fills";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const expected = read("gpr-result");
const disc = (s: string) =>
  createHash("sha256")
    .update("event:" + s)
    .digest()
    .subarray(0, 8);
const seal = disc("GprFlatSealed"),
  redeem = disc("GprFlatRedeemed");
const addr = (b: Buffer, i: number) =>
  getAddressDecoder().decode(b.subarray(i, i + 32));
type Posting = {
  signature: string;
  index: number;
  source: string;
  epoch: number;
  amount: number;
  kind: string;
};
const postings: Posting[] = [],
  rights = new Map<string, { owner: string; remaining: number }>(),
  reserves = new Map<number, number>();
const resources = [];
let remaining = 0,
  rolledBackSeals = 0,
  markCloses = 0,
  rolledBackPairs = 0,
  redeemed = 0,
  withdrawn = 0;
const indices = readdirSync(dir)
  .flatMap((s) => /^wire-(\d+)\.json$/.exec(s)?.slice(1).map(Number) ?? [])
  .sort((a, b) => a - b);
for (const i of indices) {
  const wire = read("wire-" + i),
    tx = read("transaction-" + i),
    ws = read("ws-" + i);
  if (!wire.label.startsWith("portfolio GPR ")) continue;
  const { meta } = tx;
  assert.equal(tx.transaction.signatures[0], wire.signature);
  assert.equal(ws.logs.params.result.value.signature, wire.signature);
  assert.deepEqual(ws.signature.params.result.value.err, meta.err);
  const msg = tx.transaction.message,
    look = meta.loadedAddresses ?? { writable: [], readonly: [] };
  resources.push({
    action: wire.label.slice(14),
    bytes: wire.wireBytes,
    cu: meta.computeUnitsConsumed,
    accounts:
      msg.accountKeys.length + look.writable.length + look.readonly.length,
    writable:
      msg.accountKeys.length -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts +
      look.writable.length,
    simulatedLoadedBytes: read("simulation-" + i).value.loadedAccountsDataSize,
    error: meta.err,
  });
  for (const { index, bytes: b } of programData(
    meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    if (meta.err) {
      if (b.subarray(0, 8).equals(seal)) rolledBackSeals++;
      if (b.subarray(0, 8).equals(disc("GprMarkPairClosed"))) rolledBackPairs++;
      continue;
    }
    if (b.subarray(0, 8).equals(disc("GprMarkPairClosed"))) {
      const p = expected.markPair;
      assert(p && ++markCloses === 1);
      assert.deepEqual(
        [addr(b, 8), addr(b, 40), addr(b, 72)],
        [p.evidence, expected.debtor, p.opposite],
      );
      assert.equal(b[104], p.ordinal);
      assert.equal(b.readBigUInt64LE(105), 1n);
      const integer = (at: number) =>
        (b.readBigInt64LE(at + 8) << 64n) + b.readBigUInt64LE(at);
      const mark = BigInt(p.mark) * BigInt(expected.units);
      assert.equal(b.length, 193);
      assert.deepEqual([113, 129, 145, 161, 177].map(integer), [
        mark,
        0n,
        mark,
        BigInt(p.realizedGain) * BigInt(expected.units),
        BigInt(expected.deficit) * BigInt(expected.units),
      ]);
      const signers = msg.accountKeys.slice(
        0,
        msg.header.numRequiredSignatures,
      );
      assert(!signers.includes(p.oppositeOwner));
    }
    if (b.subarray(0, 8).equals(seal)) {
      const epoch = Number(b.readBigUInt64LE(40));
      const terms = epoch === 1 ? expected : expected.second;
      assert(terms && epoch === reserves.size + 1);
      assert.equal(addr(b, 8), expected.market);
      assert.deepEqual(
        [48, 56, 64].map((i) => Number(b.readBigUInt64LE(i))),
        [terms.gross, terms.reserve, terms.deficit],
      );
      assert.equal(addr(b, 72), terms.debtor);
      const count = b.readUInt32LE(104);
      assert.equal(count, epoch === 1 && !expected.markPair ? 2 : 1);
      assert.equal(b.length, 108 + count * 81 + 48);
      for (let n = 0; n < count; n++) {
        const at = 108 + n * 81,
          owner = addr(b, at),
          source = addr(b, at + 32);
        const key = epoch + "/" + source,
          due = Number(b.readBigUInt64LE(at + 72));
        assert(!rights.has(key));
        assert.deepEqual(
          [Number(b.readBigUInt64LE(at + 64)), due, b[at + 80]],
          [terms.gross / count, terms.reserve / count, 0],
        );
        rights.set(key, { owner, remaining: due });
        postings.push({
          signature: wire.signature,
          index,
          source,
          epoch,
          amount: due,
          kind: "reserve",
        });
      }
      remaining += terms.reserve;
      reserves.set(epoch, terms.reserve);
    } else if (b.subarray(0, 8).equals(redeem)) {
      assert.equal(b.length, 160);
      assert.equal(addr(b, 8), expected.market);
      const epoch = Number(b.readBigUInt64LE(40)),
        owner = addr(b, 48),
        source = addr(b, 80),
        paid = Number(b.readBigUInt64LE(144));
      const right = rights.get(epoch + "/" + source);
      assert(
        right && right.owner === owner && right.remaining === paid && paid > 0,
      );
      right.remaining = 0;
      const current = reserves.get(epoch);
      assert(current !== undefined && current >= paid);
      reserves.set(epoch, current - paid);
      remaining -= paid;
      redeemed += paid;
      assert.equal(Number(b.readBigUInt64LE(152)), current - paid);
      postings.push({
        signature: wire.signature,
        index,
        source,
        epoch,
        amount: -paid,
        kind: "redeem",
      });
    } else if (
      wire.label === "portfolio GPR withdraw historical funds" &&
      b
        .subarray(0, 8)
        .equals(Buffer.from(v.CUSTODY_MOVEMENT_EVENT_DISCRIMINATOR))
    ) {
      const event = v.getCustodyMovementEventDecoder().decode(b);
      assert.equal(event.kind, 1);
      assert.equal(event.owner, expected.owner);
      assert.equal(event.source, expected.destination);
      withdrawn += Number(event.amount);
    }
  }
}
assert.equal(
  reserves.size,
  expected.unresolvedPair ? 0 : expected.second ? 2 : 1,
);
assert.equal(
  rolledBackSeals,
  expected.markPair || expected.unresolvedPair ? 0 : 1,
);
assert.equal(markCloses, expected.markPair ? 1 : 0);
assert.equal(rolledBackPairs, expected.markPair ? 1 : 0);
assert([...reserves.values()].every((n) => n === 0));
assert.deepEqual(
  [remaining, redeemed, withdrawn],
  [expected.remaining, expected.redeemed, expected.withdrawn],
);
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS gpr_flat_postings (signature text, log_index integer, source text, kind text, amount bigint, epoch bigint, PRIMARY KEY(signature,log_index,source))",
  );
  for (let pass = 0; pass < 2; pass++) {
    for (const p of postings)
      await db.query(
        "INSERT INTO gpr_flat_postings VALUES ($1,$2,$3,$4,$5,$6) ON CONFLICT DO NOTHING",
        [p.signature, p.index, p.source, p.kind, p.amount, p.epoch],
      );
    const result = await db.query(
      "SELECT epoch, source, count(*)::int AS entries,sum(amount)::int AS remaining FROM gpr_flat_postings GROUP BY epoch, source",
    );
    assert.equal(result.rows.length, rights.size);
    for (const row of result.rows)
      assert.deepEqual([row.entries, row.remaining], [2, 0]);
  }
} finally {
  await db.end();
}
writeFileSync(
  dir + "/gpr-replay.json",
  JSON.stringify(
    {
      finalized: resources.length,
      refused: resources.filter((x) => x.error).length,
      rolledBackSeals,
      ...(expected.markPair || expected.unresolvedPair
        ? { markCloses, rolledBackPairs }
        : {}),
      redeemed,
      withdrawn,
      remaining,
      postgresPostings: postings.length,
      resources,
    },
    null,
    2,
  ) + "\n",
);
console.log("GPR finalized replay", {
  redeemed,
  withdrawn,
  remaining,
  rolledBackSeals,
});
