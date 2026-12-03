/** Attribute a flat gain to the verified epoch and pay only the separately funded cash. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { unwrapOption } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import pg from "pg";
import { programData } from "./v03-program-data.js";
const dir = process.env.RIVALT_RUN_DIR! + "/individual-pending";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const stringify = (v: unknown) =>
  JSON.stringify(v, (_, n) => (typeof n === "bigint" ? String(n) : n));
const run = read("summary"),
  scale = BigInt(run.scale),
  lots = 100_000n,
  mark = 89_940n * scale,
  base = 89_900n * scale;
const pool = lots * (100_000n * scale - base),
  cash = 1_054_080_000n - 2_000_000n - pool / scale,
  flat = lots * (mark - base);
const rows: { sig: string; idx: number; kind: string; payload: string }[] = [];
const metrics = [];
let refusedPayments = 0;
for (const [i, check] of run.stats.entries()) {
  if (
    ![
      "verify separate debtor",
      "transfer lot during default",
      "owner cannot pay the flat",
      "owner withdraws the funded",
    ].some((label) => check.label.includes(label))
  )
    continue;
  const tx = read("transaction-" + i),
    m = tx.meta,
    msg = tx.transaction.message,
    ws = read("ws-" + i);
  assert(check.ws);
  assert.equal(ws.logs.params.result.value.signature, check.signature);
  assert.deepEqual(ws.signature.params.result.value.err, m.err);
  assert.deepEqual(m.err, check.error);
  assert.equal(tx.transaction.signatures[0], check.signature);
  const keys = [
    ...msg.accountKeys,
    ...(m.loadedAddresses?.writable ?? []),
    ...(m.loadedAddresses?.readonly ?? []),
  ];
  if (check.label.includes("owner cannot pay")) {
    assert.equal(m.err.InstructionError[1].Custom, 6020);
    refusedPayments++;
    continue;
  }
  assert.equal(m.err, null);
  if (check.label.includes("owner withdraws")) {
    const bal = (side: "preTokenBalances" | "postTokenBalances", key: string) =>
      BigInt(
        m[side].find(
          (b: { accountIndex: number }) => keys[b.accountIndex] === key,
        ).uiTokenAmount.amount,
      );
    assert.equal(
      bal("preTokenBalances", run.vault) - bal("postTokenBalances", run.vault),
      cash,
    );
    assert.equal(
      bal("postTokenBalances", run.wallet) -
        bal("preTokenBalances", run.wallet),
      cash,
    );
  }
  for (const { bytes, index } of programData(
    m,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    const disc = bytes.subarray(0, 8);
    let kind: string, event;
    if (disc.equals(Buffer.from(v.DEFAULT_RECORDED_EVENT_DISCRIMINATOR))) {
      kind = "default";
      const ev = (event = v.parseDefaultRecordedEvent(bytes));
      assert.deepEqual(
        [ev.epoch, ev.market, ev.domain, ev.deficit],
        [1n, run.market, run.domain, 7_900_000n * scale],
      );
      assert.notEqual(ev.position, run.trader);
    } else if (
      disc.equals(Buffer.from(v.ISOLATED_TAKEN_OVER_EVENT_DISCRIMINATOR))
    ) {
      kind = "closure";
      const ev = (event = v.parseIsolatedTakenOverEvent(bytes));
      assert.deepEqual(
        [
          ev.market,
          ev.closure,
          ev.position,
          ev.receiverPosition,
          ev.price,
          ev.quantity,
          ev.equity,
          ev.trading,
          ev.funding,
          unwrapOption(ev.frozenClaimEpoch),
          ev.poolBefore,
          ev.poolAfter,
          ev.rootCredit,
          ev.residualAfter,
        ],
        [
          run.market,
          run.closure,
          run.trader,
          run.receiver,
          mark,
          lots,
          cash * scale + flat,
          flat,
          0n,
          1n,
          pool,
          pool,
          cash,
          0n,
        ],
      );
    } else if (
      disc.equals(Buffer.from(v.TICK_MEMBERSHIP_CHANGED_EVENT_DISCRIMINATOR))
    ) {
      const ev = (event = v.parseTickMembershipChangedEvent(bytes));
      assert([run.trader, run.receiver].includes(ev.position));
      kind = ev.position === run.trader ? "remove" : "add";
    } else if (
      disc.equals(Buffer.from(v.CUSTODY_MOVEMENT_EVENT_DISCRIMINATOR))
    ) {
      kind = "withdraw";
      const ev = (event = v.parseCustodyMovementEvent(bytes));
      assert.deepEqual(
        [ev.destination, ev.amount, ev.domain],
        [run.wallet, cash, run.domain],
      );
    } else continue;
    rows.push({
      sig: check.signature,
      idx: index,
      kind,
      payload: stringify(event),
    });
  }
  metrics.push({
    label: check.label,
    cu: m.computeUnitsConsumed,
    bytes: check.bytes,
    accounts: keys.length,
    writable:
      msg.accountKeys.length -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts +
      (m.loadedAddresses?.writable.length ?? 0),
    loaded: read("simulation-" + i).value.loadedAccountsDataSize,
  });
}
assert.deepEqual(
  rows.map((r) => r.kind),
  ["default", "remove", "add", "closure", "withdraw"],
);
assert.equal(refusedPayments, 1);
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS v03_pending_takeover_events(signature text, log_index int, kind text NOT NULL, payload jsonb NOT NULL, PRIMARY KEY(signature, log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const row of rows)
      await db.query(
        "INSERT INTO v03_pending_takeover_events VALUES ($1,$2,$3,$4) ON CONFLICT DO NOTHING",
        [row.sig, row.idx, row.kind, row.payload],
      );
    await db.query("COMMIT");
    const saved = await db.query(
      "SELECT signature, log_index, kind, payload FROM v03_pending_takeover_events WHERE signature=ANY($1::text[])",
      [run.stats.map((c: { signature: string }) => c.signature)],
    );
    assert.equal(saved.rowCount, 5);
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
      refusedPayments,
    }),
  );
} finally {
  await db.end();
}
