import { clearingSchema } from "../../../tests/rpc-contract/v03-profile.js";
/** Reconstruct priced time intervals, the index and funded allocation from finalized program events. */
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import * as c from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";

const dir = process.env.RIVALT_RUN_DIR! + "/funding";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const run = read("summary");
const lots = BigInt(run.lots ?? 1);
const claims =
  lots > 1n
    ? JSON.parse(
        execFileSync("python3", ["-B", "tests/reference/funding.py", run.index], {
          encoding: "utf8",
        }),
      )
    : undefined;
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
const rows: { sig: string; index: number; kind: string; data: string }[] = [],
  resources: unknown[] = [];
const rateScale = 10n ** 21n,
  ticksPerAtom = 10n ** 12n;
let rate = 0n,
  last = 0n,
  covered = 0n,
  integral = 0n,
  seq = 0n,
  seenIndex = 0n,
  paid = 0,
  claimEvents = 0,
  finals = 0,
  revertedFinalizations = 0;
const min = (a: bigint, b: bigint) => (a < b ? a : b);
const weighted = (at: bigint) => {
  if (last) {
    assert(at >= last);
    const seconds = min(at - last, 10n);
    covered += seconds;
    integral += rate * seconds;
  }
};
const json = (v: unknown) =>
  JSON.stringify(v, (_, n) => (typeof n === "bigint" ? String(n) : n));
for (const [i, check] of run.stats.entries()) {
  const tx = read("transaction-" + i),
    meta = tx.meta,
    msg = tx.transaction.message;
  assert.equal(tx.transaction.signatures[0], check.signature);
  assert(check.ws);
  assert.deepEqual(meta.err, check.error);
  const loaded = meta.loadedAddresses,
    keys = msg.accountKeys.length;
  if (
    check.label.includes("sample ") ||
    check.label.includes("finalization") ||
    check.label.includes("withdraw with") ||
    check.label.includes("funding net") ||
    check.label.includes("checkpoint funding")
  )
    resources.push({
      label: check.label,
      bytes: check.bytes,
      cu: meta.computeUnitsConsumed,
      keys: keys + loaded.writable.length + loaded.readonly.length,
      writable:
        keys -
        msg.header.numReadonlySignedAccounts -
        msg.header.numReadonlyUnsignedAccounts +
        loaded.writable.length,
      loadedBytes: read("simulation-" + i).value.loadedAccountsDataSize,
      confirmedMs: check.signedToConfirmedMs,
    });
  for (const { index, bytes } of programData(
    meta,
    c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    const starts = (tag: ArrayLike<number>) =>
      bytes.subarray(0, 8).equals(Buffer.from(tag));
    if (meta.err) {
      revertedFinalizations += Number(
        starts(c.FUNDING_FINALIZED_EVENT_DISCRIMINATOR),
      );
      continue;
    }
    const row = (kind: string, v: unknown) =>
      rows.push({ sig: check.signature, index, kind, data: json(v) });
    if (starts(c.PREMIUM_SAMPLED_EVENT_DISCRIMINATOR)) {
      const e = c.parsePremiumSampledEvent(bytes);
      assert.equal(e.market, run.id);
      assert.equal(e.schema, clearingSchema);
      assert.equal(e.reporter, run.reporter);
      assert.equal(e.epoch, 0n);
      assert.equal(e.sequence, ++seq);
      const audit = run.journal.find(
        (j: { sequence: string; epoch: string }) =>
          BigInt(j.sequence) === seq && j.epoch === String(e.epoch),
      );
      assert(audit);
      assert.deepEqual(
        createHash("sha256").update(audit.manifest).digest(),
        Buffer.from(e.digest),
      );
      assert.equal(e.lots, 2n);
      assert(e.denominator > 0n);
      assert(e.bidDepth >= e.lots && e.askDepth >= e.lots);
      assert.equal(e.impactAtoms, 150n);
      weighted(e.acceptedTime);
      assert.equal(e.covered, Number(covered));
      assert.equal(e.integral, integral);
      const oracleGross = e.oracle * e.lots,
        above = e.bidGross * 1_000_000n - oracleGross,
        below = oracleGross - e.askGross * 1_000_000n;
      const exact =
        ((above > 0n ? above : 0n) - (below > 0n ? below : 0n)) * rateScale;
      assert.equal(e.rate, exact / oracleGross);
      assert.equal(
        (e.rate * e.denominator + e.remainder) * oracleGross,
        exact * e.denominator,
      );
      last = e.acceptedTime;
      rate = e.rate;
      row("sample", e);
    } else if (starts(c.FUNDING_FINALIZED_EVENT_DISCRIMINATOR)) {
      const e = c.parseFundingFinalizedEvent(bytes);
      assert.equal(e.market, run.id);
      assert.equal(e.schema, clearingSchema);
      assert.equal(e.epoch, 0n);
      assert.equal(e.previous, 0n);
      assert.equal(e.reason, 0);
      assert.equal(e.observedPrice, 100_000_000n);
      assert(e.published <= e.accepted && e.accepted <= e.boundary);
      weighted(e.boundary);
      assert.equal(BigInt(e.coverage), covered);
      assert.equal(e.integral, integral);
      assert(e.denominator > 0n && BigInt(e.seconds) > 0n);
      assert(5n * covered >= 4n * BigInt(e.seconds));
      const den = 8n * covered * rateScale,
        cap = BigInt(e.capBps),
        mag = integral < 0n ? -integral : integral;
      const clipped = mag * 10_000n > cap * den;
      const numerator =
        e.observedPrice *
        1_000_000n *
        BigInt(e.seconds) *
        (clipped ? cap : mag) *
        (integral < 0n ? -1n : 1n);
      const divisor = 3600n * (clipped ? 10_000n : den);
      seenIndex = numerator / divisor;
      assert.equal(e.index, seenIndex);
      assert.equal(e.increment, seenIndex);
      assert.equal(
        (e.increment * e.denominator + e.remainder) * divisor,
        numerator * e.denominator,
      );
      assert.equal(String(e.index), run.index);
      finals++;
      row("finalize", e);
    } else if (starts(c.WITHDRAWAL_COLLECTION_EVENT_DISCRIMINATOR)) {
      const e = c.parseWithdrawalCollectionEvent(bytes);
      assert.equal(e.schema, clearingSchema);
      assert.equal(e.account, run.trader);
      const due = lots * seenIndex;
      const charge = (due + ticksPerAtom - 1n) / ticksPerAtom;
      assert.equal(e.lots, lots);
      assert.equal(e.atoms, charge);
      assert.equal(e.tradingBefore, 0n);
      assert.equal(e.fundingBefore, 0n);
      assert.equal(e.checkpointBefore, 0n);
      assert.equal(e.checkpointAfter, due);
      assert.equal(e.poolCredit, due);
      assert.equal(e.dustCredit, charge * ticksPerAtom - due);
      paid++;
      row("collection", e);
    } else if (starts(c.CLAIM_CHANGED_EVENT_DISCRIMINATOR)) {
      assert(claims && claimEvents < 2);
      const e = c.parseClaimChangedEvent(bytes);
      const want = claimEvents === 0 ? claims.checked : claims.paid;
      assert.equal(e.schema, clearingSchema);
      assert.equal(e.market, run.id);
      assert.equal(e.financial, run.position);
      assert.equal(e.fundingIndex, seenIndex);
      for (const field of [
        "q",
        "basis",
        "trading",
        "funding",
        "checkpoint",
        "cash",
      ] as const)
        assert.equal(String(e[field]), want[field], field);
      assert.equal(
        e.resourceDelta,
        claimEvents === 0 ? 0n : -BigInt(claims.atoms) * ticksPerAtom,
      );
      assert.equal(e.dustCredit, 0n);
      assert.equal(
        e.price,
        claimEvents === 0
          ? 109n * ticksPerAtom
          : 110_002n * (ticksPerAtom / 1000n),
      );
      claimEvents++;
      row("funding_claim", e);
    }
  }
}
assert(seq > 5n);
assert.equal(finals, 1);
assert.equal(paid, 1);
assert.equal(claimEvents, claims ? 2 : 0);
assert.equal(revertedFinalizations, 1);
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS v03_funding_event (signature text, log_index int, kind text, payload jsonb, PRIMARY KEY (signature,log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const r of rows) {
      const a = [r.sig, r.index, r.kind, r.data];
      await db.query(
        "INSERT INTO v03_funding_event VALUES($1,$2,$3,$4) ON CONFLICT DO NOTHING",
        a,
      );
      assert.equal(
        (
          await db.query(
            "SELECT 1 FROM v03_funding_event WHERE signature=$1 AND log_index=$2 AND kind=$3 AND payload=$4::jsonb",
            a,
          )
        ).rowCount,
        1,
      );
    }
    await db.query("COMMIT");
  }
  assert.equal(
    (await db.query("SELECT count(*)::int AS n FROM v03_funding_event")).rows[0]
      .n,
    rows.length,
  );
  writeFileSync(
    dir + "/replay.json",
    json({
      rows: rows.length,
      samples: seq,
      covered,
      integral,
      index: seenIndex,
      revertedFinalizations,
      claimEvents,
      ...(claims ? { model: claims } : {}),
      resources,
    }),
  );
} finally {
  await db.end();
}
