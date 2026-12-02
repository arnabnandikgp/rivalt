/** Reconstruct the actual backstop cash and notice history from finalized RPC transactions. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { getBase58Encoder } from "@solana/kit";
import pg from "pg";
import * as v from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";
import { clearingSchema } from "../../../tests/rpc-contract/v03-profile.js";

const dir = process.env.RIVALT_RUN_DIR! + "/backstop";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const run = read("summary"),
  { source, primary, vault, wallet, owner, domain } = run;
const stringify = (v: unknown) =>
  JSON.stringify(v, (_, n) => (typeof n === "bigint" ? String(n) : n));
const tokenProgram = "TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA";
const expected = [
  [wallet, source, 100n],
  [source, primary.position, 60n],
  [primary.position, primary.margin, 60n],
  [primary.margin, wallet, 60n],
  [source, wallet, 40n],
];
let nextMove = 0,
  nextCap = 0,
  revertedCap = 0,
  revertedCash = 0;
let deposited = 0n,
  withdrawn = 0n;
const buckets = new Map<string, bigint>(
  [source, primary.position, primary.margin].map((k) => [k, 0n]),
);
const rows: { sig: string; idx: number; kind: string; payload: string }[] = [];
const metrics = [];
for (const [i, c] of run.stats.entries()) {
  const tx = read("transaction-" + i),
    meta = tx.meta,
    msg = tx.transaction.message;
  assert(c.ws);
  assert.deepEqual(meta.err, c.error);
  assert.equal(tx.transaction.signatures[0], c.signature);
  const keys = [
    ...msg.accountKeys,
    ...(meta.loadedAddresses?.writable ?? []),
    ...(meta.loadedAddresses?.readonly ?? []),
  ];
  let net = 0n;
  for (const { bytes, index } of programData(
    meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    if (
      bytes
        .subarray(0, 8)
        .equals(Buffer.from(v.BACKSTOP_CHANGED_EVENT_DISCRIMINATOR))
    ) {
      if (meta.err) {
        revertedCap++;
        continue;
      }
      const ev = v.parseBackstopChangedEvent(bytes);
      assert.deepEqual(
        [
          ev.schema,
          ev.market,
          ev.owner,
          ev.domain,
          ev.capacity,
          ev.margin,
          ev.position,
          ev.sequence,
          ev.active,
          ev.maxAbsBase,
          ev.reservedBase,
          ev.stressAtoms,
          ev.cooldownSeconds,
          ev.exitAfter,
        ],
        [
          clearingSchema,
          0,
          owner,
          domain,
          primary.capacity,
          primary.margin,
          primary.position,
          BigInt(nextCap + 1),
          nextCap < 2 ? 1 : 0,
          45n,
          0n,
          2n,
          30n,
          nextCap === 0 ? 0n : BigInt(run.exitAfter),
        ],
      );
      nextCap++;
      rows.push({
        sig: c.signature,
        idx: index,
        kind: "capacity",
        payload: stringify(ev),
      });
    } else if (
      bytes
        .subarray(0, 8)
        .equals(Buffer.from(v.CUSTODY_MOVEMENT_EVENT_DISCRIMINATOR))
    ) {
      if (meta.err) {
        revertedCash++;
        continue;
      }
      const ev = v.parseCustodyMovementEvent(bytes);
      assert.deepEqual(
        [ev.source, ev.destination, ev.amount],
        expected[nextMove++],
      );
      assert.equal(ev.owner, owner);
      assert.equal(ev.domain, domain);
      if (buckets.has(ev.source)) {
        const left = buckets.get(ev.source)! - ev.amount;
        assert(left >= 0n);
        assert.equal(ev.sourceAfter, left);
        buckets.set(ev.source, left);
      }
      if (buckets.has(ev.destination)) {
        const right = buckets.get(ev.destination)! + ev.amount;
        assert.equal(ev.destinationAfter, right);
        buckets.set(ev.destination, right);
      }
      if (ev.source === wallet) {
        net += ev.amount;
        deposited += ev.amount;
      }
      if (ev.destination === wallet) {
        net -= ev.amount;
        withdrawn += ev.amount;
      }
      rows.push({
        sig: c.signature,
        idx: index,
        kind: "movement",
        payload: stringify(ev),
      });
    }
  }
  if (net !== 0n) {
    const balance = (
      side: "preTokenBalances" | "postTokenBalances",
      k: string,
    ) => {
      const item = meta[side].find(
        (b: { accountIndex: number }) => keys[b.accountIndex] === k,
      );
      assert(item);
      return BigInt(item.uiTokenAmount.amount);
    };
    assert.equal(
      balance("postTokenBalances", vault) - balance("preTokenBalances", vault),
      net,
    );
    assert.equal(
      balance("postTokenBalances", wallet) -
        balance("preTokenBalances", wallet),
      -net,
    );
    let physical = 0n;
    for (const group of meta.innerInstructions)
      for (const ix of group.instructions) {
        if (keys[ix.programIdIndex] !== tokenProgram) continue;
        const b = Buffer.from(getBase58Encoder().encode(ix.data));
        assert.deepEqual([b.length, b[0], b[9]], [10, 12, 6]);
        const amount = b.readBigUInt64LE(1),
          from = keys[ix.accounts[0]],
          to = keys[ix.accounts[2]];
        assert(
          (from === wallet && to === vault) ||
            (from === vault && to === wallet),
        );
        physical += from === wallet ? amount : -amount;
      }
    assert.equal(physical, net);
  }
  metrics.push({
    label: c.label,
    error: meta.err,
    cu: meta.computeUnitsConsumed,
    bytes: c.bytes,
    accounts: keys.length,
    writable:
      msg.accountKeys.length -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts +
      (meta.loadedAddresses?.writable.length ?? 0),
    loaded: read("simulation-" + i).value.loadedAccountsDataSize,
  });
}
assert.deepEqual(
  [nextMove, nextCap, revertedCash, revertedCap, deposited, withdrawn],
  [5, 3, 1, 2, 100n, 100n],
);
assert([...buckets.values()].every((n) => n === 0n));
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS v03_backstop_events(signature text, log_index int, kind text NOT NULL, payload jsonb NOT NULL, PRIMARY KEY(signature, log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const row of rows)
      await db.query(
        "INSERT INTO v03_backstop_events VALUES ($1,$2,$3,$4) ON CONFLICT DO NOTHING",
        [row.sig, row.idx, row.kind, row.payload],
      );
    await db.query("COMMIT");
    const saved = await db.query(
      "SELECT signature, log_index, kind, payload FROM v03_backstop_events WHERE signature=ANY($1::text[])",
      [run.stats.map((c: { signature: string }) => c.signature)],
    );
    assert.equal(saved.rowCount, 8);
    for (const row of rows) {
      const got = saved.rows.find(
        (r) => r.signature === row.sig && r.log_index === row.idx,
      );
      assert.equal(got.kind, row.kind);
      assert.deepEqual(got.payload, JSON.parse(row.payload));
    }
  }
  writeFileSync(
    dir + "/replay.json",
    stringify({
      metrics,
      posted: rows.length,
      revertedCap,
      revertedCash,
      deposited,
      withdrawn,
    }),
  );
} finally {
  await db.end();
}
