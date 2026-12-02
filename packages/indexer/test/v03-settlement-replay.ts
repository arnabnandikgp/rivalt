import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import * as v from "@rivalt/sdk/v03";
import {
  quoteUnits,
  clearingSchema,
} from "../../../tests/rpc-contract/v03-profile.js";
import { programData } from "./v03-program-data.js";
const dir = process.env.RIVALT_RUN_DIR! + "/settlement";
const read = (key: string) =>
  JSON.parse(readFileSync(dir + "/" + key + ".json", "utf8"));
const s = read("summary"),
  scale = quoteUnits.perAtom;
const json = (v: unknown) =>
  JSON.stringify(v, (_, n) => (typeof n === "bigint" ? String(n) : n));
const events: {
    signature: string;
    index: number;
    kind: string;
    payload: string;
  }[] = [],
  resources = [];
let rolledBack = 0,
  revertedSweeps = 0;
for (const [i, check] of s.stats.entries()) {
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
    let kind: string,
      payload: v.DefaultRecordedEvent | v.ClaimChangedEvent | v.FeesSweptEvent;
    if (
      bytes
        .subarray(0, 8)
        .equals(Buffer.from(v.DEFAULT_RECORDED_EVENT_DISCRIMINATOR))
    ) {
      kind = "gate";
      payload = v.parseDefaultRecordedEvent(bytes);
    } else if (
      bytes
        .subarray(0, 8)
        .equals(Buffer.from(v.CLAIM_CHANGED_EVENT_DISCRIMINATOR))
    ) {
      kind = "claim";
      payload = v.parseClaimChangedEvent(bytes);
    } else if (
      bytes.subarray(0, 8).equals(Buffer.from(v.FEES_SWEPT_EVENT_DISCRIMINATOR))
    ) {
      kind = "sweep";
      payload = v.parseFeesSweptEvent(bytes);
    } else continue;
    if (meta.err) {
      if (kind === "sweep") revertedSweeps++;
      else rolledBack++;
      continue;
    }
    assert.equal(payload.schema, clearingSchema);
    events.push({
      signature: check.signature,
      index,
      kind,
      payload: json(payload),
    });
  }
  const keys = msg.accountKeys.length,
    loaded = meta.loadedAddresses;
  resources.push({
    label: check.label,
    success: !meta.err,
    cu: meta.computeUnitsConsumed,
    bytes: check.bytes,
    accounts: keys + loaded.readonly.length + loaded.writable.length,
    writable:
      keys -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts +
      loaded.writable.length,
    loadedDataBytes:
      read("simulation-" + i).value.loadedAccountsDataSize ?? null,
  });
}
assert.equal(rolledBack, 2); // a late withdrawal reverted a payment, and a later payout reverted the gate
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS v03_settlement_events(signature text, log_index integer, kind text, payload jsonb, PRIMARY KEY(signature,log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const x of events) {
      const values = [x.signature, x.index, x.kind, x.payload];
      await db.query(
        "INSERT INTO v03_settlement_events VALUES($1,$2,$3,$4) ON CONFLICT DO NOTHING",
        values,
      );
      assert.equal(
        (
          await db.query(
            "SELECT 1 FROM v03_settlement_events WHERE signature=$1 AND log_index=$2 AND kind=$3 AND payload=$4::jsonb",
            values,
          )
        ).rowCount,
        1,
      );
    }
    await db.query("COMMIT");
  }
  const { rows } = await db.query(
    "SELECT kind,payload FROM v03_settlement_events",
  );
  assert.equal(rows.length, 6);
  assert.equal(revertedSweeps, 1);
  const routeFees = new Map<number, bigint>();
  // Derive fees separately from the finalized filled-route history in both signed workloads.
  for (const name of ["fills", "settlement"]) {
    const path = process.env.RIVALT_RUN_DIR! + "/" + name;
    const trace = JSON.parse(readFileSync(path + "/summary.json", "utf8"));
    for (const [i, check] of trace.stats.entries()) {
      if (check.error) continue;
      const tx = JSON.parse(
        readFileSync(path + "/transaction-" + i + ".json", "utf8"),
      );
      for (const { bytes } of programData(
        tx.meta,
        v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      )) {
        if (
          !bytes
            .subarray(0, 8)
            .equals(Buffer.from(v.ROUTE_EXECUTED_EVENT_DISCRIMINATOR))
        )
          continue;
        const route = v.parseRouteExecutedEvent(bytes);
        routeFees.set(
          route.market,
          (routeFees.get(route.market) ?? 0n) + route.fee,
        );
      }
    }
  }
  for (const snapshot of s.sweeps) {
    const x = rows.find(
      (row) => row.kind === "sweep" && row.payload.market === snapshot.market,
    )!.payload;
    const total = routeFees.get(snapshot.market)!;
    assert.equal(total, BigInt(snapshot.totalFees));
    const allocated = total / 4n;
    assert.deepEqual(
      [BigInt(x.amount), BigInt(x.protocolAtoms), BigInt(x.carry)],
      [allocated, total - allocated, total % 4n],
    );
    assert.equal(
      BigInt(snapshot.sourceBefore) - BigInt(x.sourceBalance),
      allocated,
    );
    assert.equal(
      BigInt(x.destinationBalance) - BigInt(snapshot.insuranceBefore),
      allocated,
    );
    assert.equal(BigInt(x.funded) - BigInt(snapshot.fundedBefore), allocated);
  }
  const gate = rows.find((x) => x.kind === "gate")!.payload;
  assert.deepEqual(
    [gate.market, gate.position, gate.evidence, gate.deficit, gate.epoch],
    [1, s.position, s.evidence, String(30n * scale), "1"],
  );
  const pay = rows
    .filter((x) => x.kind === "claim" && x.payload.financial === s.claimant)
    .map((x) => x.payload)
    .sort((a, b) => Number(a.sequence) - Number(b.sequence));
  assert.equal(pay.length, 2);
  let trading = 50n * scale,
    cash = 98n;
  for (const [i, x] of pay.entries()) {
    const amount = BigInt(i === 0 ? 3 : 6);
    assert.equal(BigInt(x.resourceDelta), -amount * scale);
    assert.deepEqual(
      [
        BigInt(x.trading) - trading,
        BigInt(x.cash) - cash,
        BigInt(x.q),
        BigInt(x.dustCredit),
      ],
      [-amount * scale, amount, 0n, 0n],
    );
    trading = BigInt(x.trading);
    cash = BigInt(x.cash);
  }
  const collection = rows.find(
    (x) => x.kind === "claim" && x.payload.financial === s.position,
  )!.payload;
  // Independent marked claims of the short at 130 before and after collecting cash.
  const preClaim = -130n * scale + 100n * scale;
  const postClaim =
    BigInt(collection.q) * BigInt(collection.price) -
    BigInt(collection.basis) +
    BigInt(collection.trading) +
    BigInt(collection.funding) +
    BigInt(collection.checkpoint) -
    BigInt(collection.q) * BigInt(collection.fundingIndex);
  assert.equal(postClaim - preClaim, 30n * scale);
  assert.equal(BigInt(collection.resourceDelta), postClaim - preClaim);
  assert.deepEqual([collection.cash, collection.dustCredit], ["0", "0"]);
  const delta = rows
    .filter((x) => x.kind === "claim")
    .reduce((sum, x) => sum + BigInt(x.payload.resourceDelta), 0n);
  assert.equal(9n * scale + scale / 2n + delta, BigInt(s.finalPool));
  assert.equal(BigInt(s.finalDust), scale / 2n);
  writeFileSync(
    dir + "/replay.json",
    json({ events: rows.length, rolledBack, revertedSweeps, resources }),
  );
} finally {
  await db.end();
}
