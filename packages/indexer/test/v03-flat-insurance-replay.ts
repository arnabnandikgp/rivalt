import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { getBase58Encoder } from "@solana/kit";

import pg from "pg";
import * as v from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";
import {
  clearingSchema,
  quoteUnits,
} from "../../../tests/rpc-contract/v03-profile.js";

const TOKEN_PROGRAM_ADDRESS = "TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA";
const dir = process.env.RIVALT_RUN_DIR! + "/flat-insurance";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const summary = read("summary");
const model = JSON.parse(
  execFileSync("python3", ["-B", "tests/reference/resolution.py"], {
    encoding: "utf8",
  }),
)[summary.rollover ? "funding_rollover" : "fractional_refunds"];
const scale = quoteUnits.perAtom;
const events: { signature: string; logIndex: number; payload: string }[] = [];
const closes = existsSync(dir + "/restricted-reductions.json")
  ? read("restricted-reductions")
  : undefined;
const reductionRows: {
  signature: string;
  logIndex: number;
  payload: string;
}[] = [];
const resources = [];
let rolledBack = 0;
let finalizedFundingEpoch = 0n;
const exhausted = new Map<string, bigint>();
let previousAvailable = BigInt(summary.start.pool.poolSubatoms),
  previousCarry = 0n;
const stringify = (x: unknown) =>
  JSON.stringify(x, (_, n) => (typeof n === "bigint" ? String(n) : n));
for (const [i, check] of summary.stats.entries()) {
  const tx = read("transaction-" + i),
    meta = tx.meta,
    msg = tx.transaction.message;
  assert(check.ws);
  assert.equal(tx.transaction.signatures[0], check.signature);
  assert.deepEqual(meta.err, check.error);
  const keys = [
    ...msg.accountKeys,
    ...meta.loadedAddresses.writable,
    ...meta.loadedAddresses.readonly,
  ];
  for (const { index, bytes } of programData(
    meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    if (
      !meta.err &&
      bytes
        .subarray(0, 8)
        .equals(Buffer.from(v.FUNDING_FINALIZED_EVENT_DISCRIMINATOR))
    ) {
      const e = v.parseFundingFinalizedEvent(bytes);
      assert.equal(e.market, summary.market);
      assert.equal(e.epoch, finalizedFundingEpoch);
      assert.equal(e.increment, 0n);
      finalizedFundingEpoch++;
    }
    if (
      closes &&
      !meta.err &&
      bytes
        .subarray(0, 8)
        .equals(Buffer.from(v.FILL_APPLIED_EVENT_DISCRIMINATOR)) &&
      (check.label.endsWith("fully funded restricted close at 94") ||
        check.label.endsWith(
          "accept below-IM reduction improving both valuations",
        ))
    ) {
      const fill = v.parseFillAppliedEvent(bytes);
      if (fill.position === closes.full || fill.position === closes.thin) {
        const funded = fill.position === closes.full;
        const expected = funded
          ? [0n, 0n, -6n * scale, 99n]
          : [1n, scale, 29n * scale, 0n];
        assert.deepEqual(
          [fill.q, fill.basis, fill.trading, fill.cash],
          expected,
        );
        const raw = funded ? closes.closed : closes.remaining;
        assert.equal(fill.q, BigInt(raw.q));
        assert.equal(fill.trading, BigInt(raw.trading));
      } else assert.equal(fill.position, closes.maker);
      reductionRows.push({
        signature: check.signature,
        logIndex: index,
        payload: stringify(fill),
      });
    }
    if (
      !meta.err &&
      bytes
        .subarray(0, 8)
        .equals(Buffer.from(v.CLAIM_CHANGED_EVENT_DISCRIMINATOR))
    ) {
      const leg = v.parseClaimChangedEvent(bytes);
      if (
        leg.q === 0n &&
        leg.cash === 0n &&
        summary.positions.includes(leg.financial)
      )
        exhausted.set(leg.financial, leg.trading + leg.funding);
    }
    if (
      !bytes
        .subarray(0, 8)
        .equals(Buffer.from(v.FLAT_DEFAULT_INSURED_EVENT_DISCRIMINATOR))
    )
      continue;
    const e = v.parseFlatDefaultInsuredEvent(bytes);
    const balance = (
      rows: { accountIndex: number; uiTokenAmount: { amount: string } }[],
      pk: string,
    ) => {
      const value = rows.find((b) => keys[b.accountIndex] === pk);
      assert(value, "Missing finalized SPL balance");
      return BigInt(value.uiTokenAmount.amount);
    };
    const preSource = balance(meta.preTokenBalances, e.source),
      preVault = balance(meta.preTokenBalances, e.destination);
    const postSource = balance(meta.postTokenBalances, e.source),
      postVault = balance(meta.postTokenBalances, e.destination);
    if (meta.err) {
      rolledBack++;
      assert.deepEqual([postSource, postVault], [preSource, preVault]);
      continue;
    }
    const n = events.length,
      state = summary.states[n],
      expected = model[n];
    assert.equal(e.schema, clearingSchema);
    assert.equal(e.market, summary.market);
    assert.equal(e.position, summary.positions[n]);
    assert.equal(e.epoch, 1n);
    assert.equal(e.journalSequence, BigInt(n + 1));
    assert.equal(e.recordSequence, BigInt(state.sequence));
    assert.equal(e.fundingEpoch, finalizedFundingEpoch);
    assert.equal(e.grossDrawn, n === 2 ? 1n : BigInt(n + 1));
    assert.equal(e.faceUnits, (scale * 4n) / 10n);
    assert.equal(e.refundUnits, BigInt(expected.refund) * (scale / 1000000n));
    assert.equal(
      e.fundedAtoms,
      BigInt(summary.start.fund.funded) +
        BigInt(expected.insurance_funded) -
        250n,
    );
    assert.deepEqual([e.sourceAtoms, e.custodyAtoms], [postSource, postVault]);
    assert.deepEqual(
      [postSource - preSource, postVault - preVault],
      [e.refund - e.draw, e.draw - e.refund],
    );
    assert.equal(
      e.availableUnits - BigInt(summary.start.pool.poolSubatoms),
      (BigInt(n + 1) * scale * 4n) / 10n,
    );
    const transfers = [];
    for (const group of meta.innerInstructions)
      for (const ix of group.instructions) {
        if (keys[ix.programIdIndex] !== TOKEN_PROGRAM_ADDRESS) continue;
        const data = Buffer.from(getBase58Encoder().encode(ix.data));
        assert.deepEqual([data.length, data[0], data[9]], [10, 12, 6]);
        transfers.push([
          keys[ix.accounts[0]],
          keys[ix.accounts[2]],
          data.readBigUInt64LE(1),
        ]);
      }
    const wanted = [[e.source, e.destination, 1n]];
    if (n === 1) wanted.push([e.destination, e.source, 1n]);
    assert.deepEqual(transfers, wanted);
    assert.deepEqual([e.draw, e.refund], [1n, n === 1 ? 1n : 0n]);
    const oldClaim = exhausted.get(e.position);
    assert(oldClaim !== undefined && oldClaim < 0n);
    assert.equal(e.faceUnits, -oldClaim);
    const resourceChange =
      e.availableUnits + e.refundUnits - previousAvailable - previousCarry;
    const externalAdjustment = (e.draw - e.refund) * scale - e.faceUnits;
    assert.equal(-oldClaim + externalAdjustment, resourceChange);
    exhausted.delete(e.position);
    previousAvailable = e.availableUnits;
    previousCarry = e.refundUnits;
    events.push({
      signature: check.signature,
      logIndex: index,
      payload: stringify(e),
    });
    resources.push({
      label: check.label,
      cu: meta.computeUnitsConsumed,
      bytes: check.bytes,
      accounts: keys.length,
      writable:
        msg.accountKeys.length -
        msg.header.numReadonlySignedAccounts -
        msg.header.numReadonlyUnsignedAccounts +
        meta.loadedAddresses.writable.length,
      loadedDataBytes: read("simulation-" + i).value.loadedAccountsDataSize,
    });
  }
}
assert.deepEqual(
  [events.length, rolledBack, finalizedFundingEpoch],
  [model.length, 1, summary.rollover ? 1n : 0n],
);
if (summary.rollover) assert.equal(exhausted.size, 0);
else assert.equal(exhausted.get(summary.positions[2]), (-4n * scale) / 10n);
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS v03_flat_insurance(signature text, log_index int, payload jsonb NOT NULL, PRIMARY KEY(signature,log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const e of events) {
      const args = [e.signature, e.logIndex, e.payload];
      await db.query(
        "INSERT INTO v03_flat_insurance VALUES($1,$2,$3) ON CONFLICT DO NOTHING",
        args,
      );
      assert.equal(
        (
          await db.query(
            "SELECT 1 FROM v03_flat_insurance WHERE signature=$1 AND log_index=$2 AND payload=$3::jsonb",
            args,
          )
        ).rowCount,
        1,
      );
    }
    await db.query("COMMIT");
  }
  if (closes) {
    await db.query("CREATE TABLE IF NOT EXISTS market_execution(signature text,log_index int,kind text,payload jsonb,PRIMARY KEY(signature,log_index))");
    assert.equal(reductionRows.length, 4);
    for (let pass = 0; pass < 2; pass++) {
      for (const row of reductionRows) {
        await db.query(
          "INSERT INTO market_execution VALUES($1,$2,'fill',$3) ON CONFLICT DO NOTHING",
          [row.signature, row.logIndex, row.payload],
        );
      }
    }
    const matched = await db.query(
      "SELECT signature,log_index,payload FROM market_execution WHERE signature=ANY($1::text[]) AND kind='fill'",
      [
        summary.stats
          .filter(
            (s: { label: string }) =>
              s.label.includes("during default") ||
              s.label.includes("below-IM reduction") ||
              s.label.endsWith("fully funded restricted close at 94"),
          )
          .map((s: { signature: string }) => s.signature),
      ],
    );
    assert.equal(matched.rowCount, reductionRows.length);
    for (const row of reductionRows) {
      const saved = matched.rows.find(
        (r) => r.signature === row.signature && r.log_index === row.logIndex,
      );
      assert.deepEqual(saved?.payload, JSON.parse(row.payload));
    }
  }
  const sums = await db.query(
    "SELECT count(*)::int AS n, SUM((payload->>'draw')::numeric)::text AS draw, SUM((payload->>'refund')::numeric)::text AS refund FROM v03_flat_insurance WHERE signature=ANY($1::text[])",
    [summary.stats.map((s: { signature: string }) => s.signature)],
  );
  assert.deepEqual(sums.rows[0], {
    n: model.length,
    draw: String(model.length),
    refund: "1",
  });
  writeFileSync(
    dir + "/replay.json",
    stringify({
      events: events.length,
      rolledBack,
      ...(closes ? { reductionRows: reductionRows.length } : {}),
      resources,
    }),
  );
} finally {
  await db.end();
}
