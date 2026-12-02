/** Independently reconcile A01/A04, including both actual token accounts and rolled-back CPI. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { getBase58Encoder } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
const TOKEN_PROGRAM_ADDRESS = "TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA";
import pg from "pg";
import { programData } from "./v03-program-data.js";
const dir = process.env.RIVALT_RUN_DIR! + "/individual-insurance";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const stringify = (v: unknown) =>
  JSON.stringify(v, (_, n) => (typeof n === "bigint" ? String(n) : n));
const run = read("summary"),
  scale = BigInt(run.scale),
  quantity = 100_000n,
  cash = 1_000_000_000n;
const loss = quantity * (100_000n - 88_000n),
  face = loss - cash;
const rows: { sig: string; idx: number; kind: string; payload: string }[] = [];
const metrics = [];
let reverted = 0,
  physical = 0n;
for (const [i, check] of run.stats.entries()) {
  if (
    !check.label.includes("A04 late release") &&
    !check.label.includes("physically cover")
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
  const balance = (
    bs: { accountIndex: number; uiTokenAmount: { amount: string } }[],
    which: string,
  ) => {
    const entry = bs.find((e) => keys[e.accountIndex] === which);
    assert(entry);
    return BigInt(entry.uiTokenAmount.amount);
  };
  const expected = m.err ? 0n : face;
  assert.equal(
    balance(m.postTokenBalances, run.vault) -
      balance(m.preTokenBalances, run.vault),
    expected,
  );
  assert.equal(
    balance(m.preTokenBalances, run.insuranceVault) -
      balance(m.postTokenBalances, run.insuranceVault),
    expected,
  );
  let cpi = 0n;
  for (const group of m.innerInstructions)
    for (const ix of group.instructions) {
      if (keys[ix.programIdIndex] !== TOKEN_PROGRAM_ADDRESS) continue;
      const data = Buffer.from(getBase58Encoder().encode(ix.data));
      assert.deepEqual(
        [
          keys[ix.accounts[0]],
          keys[ix.accounts[2]],
          data.length,
          data[0],
          data[9],
        ],
        [run.insuranceVault, run.vault, 10, 12, 6],
      );
      cpi += data.readBigUInt64LE(1);
    }
  assert.equal(cpi, face);
  if (!m.err) physical += cpi;
  for (const { bytes, index } of programData(
    m,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    const disc = bytes.subarray(0, 8);
    let kind: string, event;
    if (disc.equals(Buffer.from(v.TAKEOVER_INSURED_EVENT_DISCRIMINATOR))) {
      kind = "insurance";
      const ev = (event = v.parseTakeoverInsuredEvent(bytes));
      assert.deepEqual(
        [
          ev.domain,
          ev.market,
          ev.closure,
          ev.source,
          ev.custody,
          ev.draw,
          ev.refund,
          ev.faceUnits,
          ev.sourceRefundUnits,
          ev.grossDrawn,
        ],
        [
          run.domain,
          run.market,
          run.closure,
          run.insuranceVault,
          run.vault,
          face,
          0n,
          face * scale,
          0n,
          face,
        ],
      );
    } else if (
      disc.equals(Buffer.from(v.ISOLATED_TAKEN_OVER_EVENT_DISCRIMINATOR))
    ) {
      kind = "closure";
      const ev = (event = v.parseIsolatedTakenOverEvent(bytes));
      assert.deepEqual(
        [
          ev.closure,
          ev.position,
          ev.receiverPosition,
          ev.quantity,
          ev.price,
          ev.equity,
          ev.cashBefore,
          ev.trading,
          ev.funding,
          ev.poolAfter - ev.poolBefore,
          ev.rootCredit,
          ev.residualAfter,
        ],
        [
          run.closure,
          run.trader,
          run.receiver,
          quantity,
          88_000n * scale,
          -face * scale,
          cash,
          0n,
          0n,
          loss * scale,
          0n,
          0n,
        ],
      );
    } else if (
      disc.equals(Buffer.from(v.TICK_MEMBERSHIP_CHANGED_EVENT_DISCRIMINATOR))
    ) {
      const ev = (event = v.parseTickMembershipChangedEvent(bytes));
      assert([run.trader, run.receiver].includes(ev.position));
      kind = ev.position === run.trader ? "remove" : "add";
    } else continue;
    if (m.err) reverted++;
    else
      rows.push({
        sig: check.signature,
        idx: index,
        kind,
        payload: stringify(event),
      });
  }
  metrics.push({
    label: check.label,
    error: m.err,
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
  ["insurance", "remove", "add", "closure"],
);
assert.equal(reverted, 4);
assert.equal(physical, face);
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS v03_insured_takeover_events(signature text, log_index int, kind text NOT NULL, payload jsonb NOT NULL, PRIMARY KEY(signature, log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const row of rows)
      await db.query(
        "INSERT INTO v03_insured_takeover_events VALUES ($1,$2,$3,$4) ON CONFLICT DO NOTHING",
        [row.sig, row.idx, row.kind, row.payload],
      );
    await db.query("COMMIT");
    const saved = await db.query(
      "SELECT signature, log_index, kind, payload FROM v03_insured_takeover_events WHERE signature=ANY($1::text[])",
      [run.stats.map((c: { signature: string }) => c.signature)],
    );
    assert.equal(saved.rowCount, 4);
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
      reverted,
    }),
  );
} finally {
  await db.end();
}
