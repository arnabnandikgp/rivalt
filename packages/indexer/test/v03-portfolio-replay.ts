import {
  clearingSchema,
  quoteUnits,
} from "../../../tests/rpc-contract/v03-profile.js";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import type { ReadonlyUint8Array } from "@solana/kit";
import pg from "pg";
import * as v from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";

const dir = process.env.RIVALT_RUN_DIR! + "/fills";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const s = read("summary"),
  result = s.portfolio;
const rows: { sig: string; index: number; kind: string; payload: string }[] =
    [],
  resources = [];
let revertedCollections = 0,
  revertedMovements = 0;
for (const [i, check] of s.stats.entries()) {
  if (!check.label.startsWith("portfolio ")) continue;
  const tx = read("transaction-" + i),
    meta = tx.meta,
    msg = tx.transaction.message;
  assert(check.ws);
  assert.equal(tx.transaction.signatures[0], check.signature);
  assert.deepEqual(meta.err, check.error);
  for (const { index, bytes } of programData(
    meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    const is = (prefix: ReadonlyUint8Array) =>
      bytes.subarray(0, prefix.length).equals(Buffer.from(prefix));
    const [kind, payload] = is(v.WITHDRAWAL_COLLECTION_EVENT_DISCRIMINATOR)
      ? (["collect", v.parseWithdrawalCollectionEvent(bytes)] as const)
      : is(v.CUSTODY_MOVEMENT_EVENT_DISCRIMINATOR)
        ? (["cash", v.parseCustodyMovementEvent(bytes)] as const)
        : is(v.FILL_APPLIED_EVENT_DISCRIMINATOR)
          ? (["fill", v.parseFillAppliedEvent(bytes)] as const)
          : is(v.ROUTE_EXECUTED_EVENT_DISCRIMINATOR)
            ? (["route", v.parseRouteExecutedEvent(bytes)] as const)
            : ([undefined, undefined] as const);
    if (!kind) continue;
    if (meta.err) {
      revertedCollections += Number(kind === "collect");
      revertedMovements += Number(kind === "cash");
      continue;
    }
    assert.equal(payload.schema, clearingSchema);
    rows.push({
      sig: check.signature,
      index,
      kind,
      payload: JSON.stringify(payload, (_, n) =>
        typeof n === "bigint" ? String(n) : n,
      ),
    });
  }
  const loaded = meta.loadedAddresses,
    keys = msg.accountKeys.length;
  resources.push({
    label: check.label,
    bytes: check.bytes,
    cu: meta.computeUnitsConsumed,
    accounts: keys + loaded.writable.length + loaded.readonly.length,
    writable:
      keys -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts +
      loaded.writable.length,
    loadedDataBytes:
      read("simulation-" + i).value.loadedAccountsDataSize ?? null,
  });
}
assert.equal(revertedCollections, 1);
assert.equal(revertedMovements, 1);
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS portfolio_events(signature text,log_index int,kind text,payload jsonb,PRIMARY KEY(signature,log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const row of rows) {
      const values = [row.sig, row.index, row.kind, row.payload];
      await db.query(
        "INSERT INTO portfolio_events VALUES($1,$2,$3,$4) ON CONFLICT DO NOTHING",
        values,
      );
      assert.equal(
        (
          await db.query(
            "SELECT 1 FROM portfolio_events WHERE signature=$1 AND log_index=$2 AND kind=$3 AND payload=$4::jsonb",
            values,
          )
        ).rowCount,
        1,
      );
    }
    await db.query("COMMIT");
  }
  const collected = await db.query(
    "SELECT payload FROM portfolio_events WHERE kind='collect'",
  );
  assert.equal(collected.rowCount, 2);
  const event = collected.rows.find(
    (r) => r.payload.account === result.user,
  )!.payload;
  const tail = collected.rows.find(
    (r) => r.payload.account === result.fractional,
  )!.payload;
  assert.deepEqual(
    [
      tail.market,
      tail.atoms,
      tail.lots,
      tail.basis,
      tail.tradingBefore,
      tail.poolCredit,
      tail.dustCredit,
      tail.poolAfter,
      tail.dustAfter,
      tail.sequence,
    ],
    [
      1,
      "1",
      "1",
      String(100500000n * quoteUnits.perPriceSubatom),
      String(-500000n * quoteUnits.perPriceSubatom),
      String(500000n * quoteUnits.perPriceSubatom),
      String(500000n * quoteUnits.perPriceSubatom),
      String(9500000n * quoteUnits.perPriceSubatom),
      String(500000n * quoteUnits.perPriceSubatom),
      "2",
    ],
  );
  for (const { payload: p } of collected.rows) {
    assert.equal(
      -BigInt(p.tradingBefore) -
        BigInt(p.fundingBefore) -
        BigInt(p.checkpointBefore) +
        BigInt(p.checkpointAfter),
      BigInt(p.poolCredit),
    );
    assert.equal(
      BigInt(p.poolCredit) + BigInt(p.dustCredit),
      BigInt(p.atoms) * quoteUnits.perAtom,
    );
  }
  assert.equal(event.account, result.user);
  assert.deepEqual(
    [
      event.market,
      event.atoms,
      event.poolCredit,
      event.poolAfter,
      event.dustCredit,
      event.dustAfter,
      event.sequence,
    ],
    [1, "9", result.marketPool, result.marketPool, "0", "0", "1"],
  );
  const withdrawn = await db.query(
    "SELECT payload->>'source' AS source, SUM((payload->>'amount')::numeric)::text AS total FROM portfolio_events WHERE kind='cash' AND payload->>'kind'='1' GROUP BY 1",
  );
  const amounts = new Map(withdrawn.rows.map((r) => [r.source, r.total]));
  assert.equal(
    amounts.get(result.user),
    String(BigInt(result.walletAfter) - BigInt(result.walletBefore)),
  );
  assert.equal(amounts.get(result.isoRoot), "20");
  const routes = await db.query(
    "SELECT (payload->>'market')::int AS market, count(*)::int AS n FROM portfolio_events WHERE kind='route' GROUP BY 1 ORDER BY 1",
  );
  assert.deepEqual(routes.rows, [
    { market: 0, n: 2 },
    { market: 1, n: 5 },
    { market: 2, n: 3 },
  ]);
  writeFileSync(
    dir + "/portfolio-replay.json",
    JSON.stringify(
      {
        committed: rows.length,
        revertedCollections,
        revertedMovements,
        resources,
      },
      null,
      2,
    ),
  );
} finally {
  await db.end();
}
