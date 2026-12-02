/** Reconcile the signed E05 closure and its two authoritative membership changes from finality. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { unwrapOption } from "@solana/kit";
import pg from "pg";
import * as v from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";
import { clearingSchema } from "../../../tests/rpc-contract/v03-profile.js";

const dir = process.env.RIVALT_RUN_DIR! + "/individual";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const run = read("summary"),
  scale = BigInt(run.scale),
  lots = BigInt(run.lots),
  cash = BigInt(run.originalCash);
const stringify = (v: unknown) =>
  JSON.stringify(v, (_, n) => (typeof n === "bigint" ? String(n) : n));
const price = 89_979_000_006n * (scale / 1_000_000n),
  loss = lots * (100_000n * scale - price);
const carry = cash * scale - loss;
assert.equal(carry, (scale * 6n) / 10n);
const rows: { sig: string; idx: number; kind: string; payload: string }[] = [];
let revertedTicks = 0,
  revertedClosure = 0;
const metrics = [];
for (const [i, check] of run.stats.entries()) {
  if (
    !check.label.includes("late receiver release") &&
    !check.label.includes("E05 transfer")
  )
    continue;
  const tx = read("transaction-" + i),
    meta = tx.meta,
    msg = tx.transaction.message;
  assert(check.ws);
  const ws = read("ws-" + i);
  assert.equal(ws.logs.params.result.value.signature, check.signature);
  assert.deepEqual(ws.signature.params.result.value.err, meta.err);
  assert.deepEqual(check.signatureWsError, meta.err);
  assert.equal(tx.transaction.signatures[0], check.signature);
  assert.deepEqual(meta.err, check.error);
  const keys = [
    ...msg.accountKeys,
    ...(meta.loadedAddresses?.writable ?? []),
    ...(meta.loadedAddresses?.readonly ?? []),
  ];
  const vaultBalances = (
    entries: { accountIndex: number; uiTokenAmount: { amount: string } }[],
  ) => entries.map((e) => [keys[e.accountIndex], e.uiTokenAmount.amount]);
  assert.deepEqual(
    vaultBalances(meta.preTokenBalances),
    vaultBalances(meta.postTokenBalances),
  );
  for (const { bytes, index } of programData(
    meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    const disc = bytes.subarray(0, 8);
    if (
      disc.equals(Buffer.from(v.TICK_MEMBERSHIP_CHANGED_EVENT_DISCRIMINATOR))
    ) {
      if (meta.err) {
        revertedTicks++;
        continue;
      }
      const ev = v.parseTickMembershipChangedEvent(bytes),
        before = unwrapOption(ev.before),
        after = unwrapOption(ev.after);
      assert.deepEqual(
        [ev.schema, ev.market, ev.domain],
        [clearingSchema, run.market, run.domain],
      );
      if (ev.position === run.trader) {
        assert(before && !after);
        assert.deepEqual(
          [before.q, before.cash, before.w],
          [lots, cash, lots * 100_000n * scale - cash * scale],
        );
      } else {
        assert.equal(ev.position, run.receiver);
        assert(!before && after);
        const committed = 2_000_000_000n;
        assert.deepEqual(
          [after.q, after.cash, after.w],
          [lots, committed, lots * price - committed * scale],
        );
      }
      rows.push({
        sig: check.signature,
        idx: index,
        kind: ev.position === run.trader ? "remove" : "add",
        payload: stringify(ev),
      });
    } else if (
      disc.equals(Buffer.from(v.ISOLATED_TAKEN_OVER_EVENT_DISCRIMINATOR))
    ) {
      if (meta.err) {
        revertedClosure++;
        continue;
      }
      const ev = v.parseIsolatedTakenOverEvent(bytes);
      assert.deepEqual(
        [
          ev.schema,
          ev.domain,
          ev.market,
          ev.closure,
          ev.position,
          ev.receiverPosition,
          ev.quantity,
          ev.price,
          ev.fundingIndex,
        ],
        [
          clearingSchema,
          run.domain,
          run.market,
          run.closure,
          run.trader,
          run.receiver,
          lots,
          price,
          0n,
        ],
      );
      assert.deepEqual(
        [
          ev.equity,
          ev.surplusBps,
          ev.cashBefore,
          ev.rootCredit,
          ev.residualBefore,
          ev.residualAfter,
          ev.poolBefore,
          ev.poolAfter,
          unwrapOption(ev.frozenClaimEpoch),
          ev.trading,
          ev.funding,
        ],
        [
          carry,
          10_000n * carry - 500n * lots * price,
          cash,
          0n,
          0n,
          carry,
          0n,
          loss,
          null,
          0n,
          0n,
        ],
      );
      rows.push({
        sig: check.signature,
        idx: index,
        kind: "closure",
        payload: stringify(ev),
      });
    }
  }
  metrics.push({
    label: check.label,
    error: meta.err,
    cu: meta.computeUnitsConsumed,
    bytes: check.bytes,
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
  rows.map((r) => r.kind),
  ["remove", "add", "closure"],
);
assert.deepEqual([revertedTicks, revertedClosure], [2, 1]);
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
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
      [run.stats.map((c: { signature: string }) => c.signature)],
    );
    assert.equal(saved.rowCount, 3);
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
      revertedTicks,
      revertedClosure,
    }),
  );
} finally {
  await db.end();
}
