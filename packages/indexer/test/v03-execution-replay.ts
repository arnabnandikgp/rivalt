import {
  clearingSchema,
  quoteUnits,
} from "../../../tests/rpc-contract/v03-profile.js";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import type { ReadonlyUint8Array } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";

const dir = process.env.RIVALT_RUN_DIR! + "/fills";
const read = (name: string) =>
    JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8")),
  s = read("summary");
const json = (v: unknown) =>
  JSON.stringify(v, (_, n) => (typeof n === "bigint" ? String(n) : n));
const prefix = (bytes: Buffer, p: ReadonlyUint8Array) =>
  bytes.subarray(0, p.length).equals(Buffer.from(p));
function events(meta: { err: unknown; logMessages: string[] }) {
  const frames = programData(meta, v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS);
  return frames.flatMap(({ index, bytes }) =>
    prefix(bytes, v.ROUTE_EXECUTED_EVENT_DISCRIMINATOR)
      ? [
          {
            index,
            kind: "route",
            payload: json(v.parseRouteExecutedEvent(bytes)),
          },
        ]
      : prefix(bytes, v.FILL_APPLIED_EVENT_DISCRIMINATOR)
        ? [
            {
              index,
              kind: "fill",
              payload: json(v.parseFillAppliedEvent(bytes)),
            },
          ]
        : [],
  );
}
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
const committed: {
    sig: string;
    index: number;
    kind: string;
    payload: string;
  }[] = [],
  resources = [];
let revertedFills = 0,
  revertedRoutes = 0,
  routes = 0,
  successfulMs = 0;
const marks = new Map<string, { q: bigint; t: bigint }>();
for (const [i, check] of s.stats.entries()) {
  const tx = read("transaction-" + i),
    sim = read("simulation-" + i).value;
  assert.equal(check.signature, tx.transaction.signatures[0]);
  assert(check.ws);
  assert.deepEqual(check.error, tx.meta.err);
  if (!check.label.startsWith("route ")) continue;
  const parsed = events(tx.meta);
  if (check.label === "route JIT with live reprice") {
    const simulation = events({ err: sim.err, logMessages: sim.logs }).find(
      (e) => e.kind === "route",
    );
    const actual = parsed.find((e) => e.kind === "route");
    assert(simulation && actual);
    const ids = (payload: string) =>
      JSON.parse(payload)
        .legs.filter((leg: { lots: string }) => BigInt(leg.lots) > 0n)
        .map((leg: { maker: number }) => leg.maker);
    assert.deepEqual(ids(simulation.payload), s.makers.slice(0, 2));
    assert.deepEqual(ids(actual.payload), [s.makers[0], s.makers[2]]);
  }
  if (tx.meta.err) {
    revertedFills += parsed.filter((e) => e.kind === "fill").length;
    revertedRoutes += parsed.filter((e) => e.kind === "route").length;
  } else {
    const r = parsed.filter((e) => e.kind === "route");
    assert.equal(r.length, 1);
    const route = JSON.parse(r[0].payload),
      legs = route.legs.filter((l: { lots: string }) => BigInt(l.lots) > 0n);
    assert.equal(Number(route.slot), tx.slot);
    assert.equal(route.schema, clearingSchema);
    assert(legs.length >= 1 && legs.length <= 2);
    const sum = (f: string) =>
      legs.reduce(
        (a: bigint, l: Record<string, string>) => a + BigInt(l[f]),
        0n,
      );
    assert.equal(sum("lots"), BigInt(route.lots));
    assert.equal(sum("gross"), BigInt(route.gross));
    assert.equal(BigInt(route.fee), (sum("gross") * 2n + 9999n) / 10000n);
    const keys = [
      ...tx.transaction.message.accountKeys,
      ...tx.meta.loadedAddresses.writable,
      ...tx.meta.loadedAddresses.readonly,
    ];
    const inner = tx.meta.innerInstructions.flatMap(
      (g: { instructions: { programIdIndex: number }[] }) =>
        g.instructions.map((x) => keys[x.programIdIndex]),
    );
    const producers = [
      "HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU",
      "HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe",
    ];
    assert.equal(inner.length, legs.length);
    assert(inner.every((p: string) => producers.includes(p)));
    assert.equal(parsed.length, legs.length + 2);
    for (const e of parsed) {
      committed.push({ sig: check.signature, ...e });
      if (e.kind === "fill") {
        const p = JSON.parse(e.payload),
          q = BigInt(p.q);
        marks.set(p.position, {
          q,
          t:
            q * 98n * quoteUnits.perAtom -
            BigInt(p.basis) +
            BigInt(p.trading) +
            BigInt(p.funding) +
            BigInt(p.checkpoint),
        });
      }
    }
    assert.equal(
      [...marks.values()].reduce((n, p) => n + p.q, 0n),
      0n,
    );
    assert.equal(
      [...marks.values()].reduce((n, p) => n + p.t, 0n),
      0n,
    );
    routes++;
    successfulMs += check.signedToConfirmedMs;
  }
  const msg = tx.transaction.message,
    head = msg.header,
    loaded = tx.meta.loadedAddresses;
  resources.push({
    label: check.label,
    bytes: check.bytes,
    cu: tx.meta.computeUnitsConsumed,
    accounts:
      msg.accountKeys.length + loaded.readonly.length + loaded.writable.length,
    writable:
      msg.accountKeys.length -
      head.numReadonlySignedAccounts -
      head.numReadonlyUnsignedAccounts +
      loaded.writable.length,
    loadedDataBytes: sim.loadedAccountsDataSize ?? null,
    lookupTables: msg.addressTableLookups?.length ?? 0,
  });
}
assert(routes >= 4);
assert.equal(revertedRoutes, 1);
assert.equal(revertedFills, 3);
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS market_execution(signature text,log_index int,kind text,payload jsonb,PRIMARY KEY(signature,log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const e of committed) {
      const args = [e.sig, e.index, e.kind, e.payload];
      await db.query(
        "INSERT INTO market_execution VALUES($1,$2,$3,$4) ON CONFLICT DO NOTHING",
        args,
      );
      assert.equal(
        (
          await db.query(
            "SELECT 1 FROM market_execution WHERE signature=$1 AND log_index=$2 AND kind=$3 AND payload=$4::jsonb",
            args,
          )
        ).rowCount,
        1,
      );
    }
    await db.query("COMMIT");
  }
  const count = await db.query(
    "SELECT count(*)::int AS n, sum((payload->>'fee')::numeric)::text AS fees FROM market_execution WHERE kind='route'",
  );
  assert.equal(count.rows[0].n, routes);
  assert.equal(count.rows[0].fees, (s.final ?? s.closed ?? s.end).fees);
  const states = await db.query(
    "SELECT DISTINCT ON (payload->>'position') payload FROM market_execution WHERE kind='fill' ORDER BY payload->>'position',(payload->>'sequence')::numeric DESC",
  );
  for (const { payload } of states.rows) {
    assert.equal(BigInt(payload.q), marks.get(payload.position)!.q);
  }
  writeFileSync(
    dir + "/replay.json",
    JSON.stringify(
      {
        routes,
        committed: committed.length,
        revertedRoutes,
        revertedFills,
        resources,
        sequentialSuccessfulPerSecond: (1000 * routes) / successfulMs,
      },
      null,
      2,
    ),
  );
} finally {
  await db.end();
}
