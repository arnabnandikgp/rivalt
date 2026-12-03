/** Replay finalized T06 route fees and collateral movements twice into PostgreSQL. */
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import * as v from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";
import {
  clearingSchema,
  quoteUnits,
} from "../../../tests/rpc-contract/v03-profile.js";

const limits = process.argv[2] === "limits";
const dir =
  process.env.RIVALT_RUN_DIR! + (limits ? "/payout-limits" : "/counterparty");
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const summary = read("summary"),
  resources = [];
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
const json = (x: unknown) =>
  JSON.stringify(x, (_, n) => (typeof n === "bigint" ? String(n) : n));
const rows: {
  tx: number;
  signature: string;
  index: number;
  kind: string;
  data: string;
}[] = [];
let rolledRoutes = 0,
  rolledFills = 0,
  rolledClaims = 0;
for (const [n, check] of summary.stats.entries()) {
  const tx = read("transaction-" + n),
    { meta } = tx,
    msg = tx.transaction.message,
    keys = msg.accountKeys.length;
  assert.equal(tx.transaction.signatures[0], check.signature);
  assert(check.ws);
  assert.deepEqual(meta.err, check.error);
  for (const { index, bytes } of programData(
    meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    let kind: string,
      data: v.RouteExecutedEvent | v.FillAppliedEvent | v.ClaimChangedEvent;
    const prefix = bytes.subarray(0, 8);
    if (prefix.equals(Buffer.from(v.ROUTE_EXECUTED_EVENT_DISCRIMINATOR))) {
      kind = "route";
      data = v.parseRouteExecutedEvent(bytes);
    } else if (prefix.equals(Buffer.from(v.FILL_APPLIED_EVENT_DISCRIMINATOR))) {
      kind = "fill";
      data = v.parseFillAppliedEvent(bytes);
    } else if (
      prefix.equals(Buffer.from(v.CLAIM_CHANGED_EVENT_DISCRIMINATOR))
    ) {
      kind = "claim";
      data = v.parseClaimChangedEvent(bytes);
    } else continue;
    assert.equal(data.schema, clearingSchema);
    assert.equal(data.market, summary.market);
    if (meta.err) {
      rolledFills += Number(kind === "fill");
      rolledRoutes += Number(kind === "route");
      rolledClaims += Number(kind === "claim");
      continue;
    }
    rows.push({
      tx: n,
      signature: check.signature,
      index,
      kind,
      data: json(data),
    });
  }
  const loaded = meta.loadedAddresses;
  resources.push({
    label: check.label,
    success: !meta.err,
    bytes: check.bytes,
    cu: meta.computeUnitsConsumed,
    accounts: keys + loaded.writable.length + loaded.readonly.length,
    writable:
      keys -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts +
      loaded.writable.length,
    loadedDataBytes:
      read("simulation-" + n).value.loadedAccountsDataSize ?? null,
  });
}
assert.deepEqual(
  [rolledRoutes, rolledFills, rolledClaims],
  limits ? [0, 0, 1] : [1, 2, 0],
);
const scenario = limits ? "payout-limits" : "T06";
const model = JSON.parse(
  execFileSync("python3", ["-B", "tests/reference/scenarios.py", scenario], {
    encoding: "utf8",
  }),
)[scenario];
const checkpoints = limits ? model : model.neutral_maker;
const signed = summary.traces.filter(
  (t: { label: string }) => t.label !== "second order refusal rolls back first",
);
assert.equal(signed.length, checkpoints.length);
for (const [i, m] of checkpoints.entries()) {
  const row = signed[i];
  assert.deepEqual(
    [row.label, row.fees, row.pool, row.cash, row.claims],
    [
      m.label,
      m.fees,
      m.pool,
      m.cash,
      m.claims.map((x: string) =>
        String(BigInt(x) * quoteUnits.perPriceSubatom),
      ),
    ],
  );
}
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS counterparty_events (signature text, log_index integer, tx_ordinal integer, kind text, data jsonb, PRIMARY KEY(signature,log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const r of rows) {
      const args = [r.signature, r.index, r.tx, r.kind, r.data];
      await db.query(
        "INSERT INTO counterparty_events VALUES($1,$2,$3,$4,$5) ON CONFLICT DO NOTHING",
        args,
      );
      assert.equal(
        (
          await db.query(
            "SELECT 1 FROM counterparty_events WHERE signature=$1 AND log_index=$2 AND tx_ordinal=$3 AND kind=$4 AND data=$5::jsonb",
            args,
          )
        ).rowCount,
        1,
      );
    }
    await db.query("COMMIT");
  }
  const { rows: routes } = await db.query(
    "SELECT signature,data FROM counterparty_events WHERE kind='route' AND (data->>'market')::integer=$1 ORDER BY tx_ordinal,log_index",
    [summary.market],
  );
  const { rows: fills } = await db.query(
    "SELECT signature,data FROM counterparty_events WHERE kind='fill' AND (data->>'market')::integer=$1 ORDER BY tx_ordinal,log_index",
    [summary.market],
  );
  assert.equal(routes.length, 6);
  assert.equal(fills.length, 12);
  assert.equal(new Set(routes.map((r) => r.signature)).size, 3);
  const [a, b, c] = summary.traders,
    parties = [[a, b], [c, a], limits ? [a, c] : [b, c]],
    fees = [2_000_000n, 2_100_000n, limits ? 880_000n : 1_980_000n];
  for (let i = 0; i < 3; i++) {
    const pair = routes.slice(2 * i, 2 * i + 2);
    assert.equal(pair[0].signature, pair[1].signature);
    const price = [100_000n, 105_000n, limits ? 110_000n : 99_000n][i],
      qty = limits && i === 2 ? 40_000n : 100_000n,
      gross = price * qty;
    for (const [j, { data: r }] of pair.entries()) {
      assert.deepEqual(
        [
          r.trader,
          r.buy,
          BigInt(r.gross),
          BigInt(r.fee),
          BigInt(r.net),
          BigInt(r.lots),
        ],
        [
          parties[i][j],
          j === 0,
          gross,
          fees[i],
          j === 0 ? gross + fees[i] : gross - fees[i],
          qty,
        ],
      );
      assert.equal(r.legs.length, 1);
      assert.deepEqual(
        [r.legs[0].position, BigInt(r.legs[0].lots)],
        [summary.maker, qty],
      );
    }
    const makerFills = fills.filter(
      (x) =>
        x.signature === pair[0].signature && x.data.position === summary.maker,
    );
    assert.deepEqual(
      makerFills.map((x) => [
        BigInt(x.data.q),
        BigInt(x.data.basis),
        BigInt(x.data.cash),
        BigInt(x.data.trading),
      ]),
      [
        [-qty, -gross * quoteUnits.perAtom, 2_000_000_000n, 0n],
        [0n, 0n, 2_000_000_000n, 0n],
      ],
    );
  }
  const { rows: claims } = await db.query(
    "SELECT data FROM counterparty_events WHERE kind='claim' AND (data->>'market')::integer=$1 ORDER BY tx_ordinal,log_index",
    [summary.market],
  );
  assert.equal(claims.length, limits ? 6 : 4);
  const dollars = 1_000_000n * quoteUnits.perAtom;
  assert.deepEqual(
    claims.map((x) => [
      x.data.financial,
      BigInt(x.data.resourceDelta),
      BigInt(x.data.dustCredit),
    ]),
    limits
      ? [
          [b, 350n * dollars, 0n],
          [a, -350n * dollars, 0n],
          [b, 150n * dollars, 0n],
          [a, -150n * dollars, 0n],
          [b, 500n * dollars, 0n],
          [c, -200n * dollars, 0n],
        ]
      : [
          [b, 500n * dollars, 0n],
          [a, -500n * dollars, 0n],
          [c, 600n * dollars, 0n],
          [b, -600n * dollars, 0n],
        ],
  );
  assert.equal(rows.length, limits ? 24 : 22);
  writeFileSync(
    dir + "/replay.json",
    json({
      committed: rows.length,
      rolledRoutes,
      rolledFills,
      rolledClaims,
      feesOnEachSide: fees,
      resources,
    }),
  );
} finally {
  await db.end();
}
