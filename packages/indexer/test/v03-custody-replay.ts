import { clearingSchema } from "../../../tests/rpc-contract/v03-profile.js";
/** Reconcile one fresh signed P02 run against finalized receipts and PostgreSQL. */
import { programData } from "./v03-program-data.js";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import { containsBytes } from "@solana/kit";
import {
  RIVALT_V03_CLEARING_PROGRAM_ADDRESS as program,
  getCustodyMovementEventDecoder,
  getMakerBudgetChangedEventDecoder,
  MAKER_BUDGET_CHANGED_EVENT_DISCRIMINATOR,
} from "@rivalt/sdk/v03";

const dir = process.env.RIVALT_RUN_DIR!;
const read = (file: string) =>
  JSON.parse(readFileSync(dir + "/" + file + ".json", "utf8"));
const run = read("custody");
assert.equal(run.backend, "rpc");
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
const decoder = getCustodyMovementEventDecoder();
const { wallet, vault, owner, domain, cross, isolated, position } =
  run.identities;
const internal = new Map<string, bigint>(
  (cross ? [cross, isolated, position] : [isolated, position]).map((key) => [
    key,
    0n,
  ]),
);
const physical = new Map<string, bigint>([
  [wallet, 0n],
  [vault, run.maker ? 7n : 0n],
]);
const encoded = (value: unknown) =>
  JSON.stringify(value, (_, v) => (typeof v === "bigint" ? v.toString() : v));
const movements: { signature: string; index: number; payload: string }[] = [];
const budgets: typeof movements = [];
let revertedBudgets = 0;
const resources: Record<string, unknown>[] = [];
const tokenProgram = "TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA";
let unsolicited = physical.get(vault)!;
let rejected = 0,
  revertedLogs = 0;
for (const [i, check] of run.stats.entries()) {
  const tx = read("transaction-" + i),
    meta = tx.meta,
    msg = tx.transaction.message;
  const keys: string[] = msg.accountKeys;
  assert.equal(tx.transaction.signatures[0], check.signature);
  assert.deepEqual(meta.err, check.error);
  assert.equal(check.ws, true);
  const header = msg.header;
  assert.equal(msg.addressTableLookups.length, 0);
  resources.push({
    label: check.label,
    cu: meta.computeUnitsConsumed,
    bytes: check.bytes,
    accounts: keys.length,
    writable:
      keys.length -
      header.numReadonlySignedAccounts -
      header.numReadonlyUnsignedAccounts,
    simulatedLoadedData: read("simulation-" + i).value.loadedAccountsDataSize,
    finalizedLoadedData: meta.loadedAccountsDataSize ?? null,
  });
  const scoped = programData(meta, program).flatMap(({ index, bytes }) => {
    if (containsBytes(bytes, MAKER_BUDGET_CHANGED_EVENT_DISCRIMINATOR, 0)) {
      const payload = getMakerBudgetChangedEventDecoder().decode(bytes);
      assert(run.maker);
      assert.equal(payload.lane, run.identities.lane);
      assert.equal(payload.position, position);
      assert.equal(payload.domain, domain);
      assert.equal(payload.slot, BigInt(tx.slot));
      if (meta.err) revertedBudgets++;
      else
        budgets.push({
          signature: check.signature,
          index,
          payload: encoded(payload),
        });
      return [];
    }
    assert.equal(bytes.length, decoder.fixedSize);
    return [{ index, payload: decoder.decode(bytes) }];
  });
  if (meta.err) {
    rejected++;
    revertedLogs += scoped.length;
    continue;
  }
  const token = (side: string) =>
    new Map<string, bigint>(
      meta[side].map((b: any) => [
        keys[b.accountIndex],
        BigInt(b.uiTokenAmount.amount),
      ]),
    );
  const pre = token("preTokenBalances"),
    post = token("postTokenBalances");
  for (const [address, value] of pre)
    if (physical.has(address)) assert.equal(physical.get(address), value);
  for (const [address, value] of post)
    if (physical.has(address)) physical.set(address, value);
  if (check.label === "unallocated token donation") {
    const transfer = msg.instructions.find(
      (ix: { programIdIndex: number }) =>
        keys[ix.programIdIndex] === tokenProgram,
    );
    assert(transfer);
    assert.equal(keys[transfer.accounts[0]], wallet);
    assert.equal(keys[transfer.accounts[2]], vault);
    assert.equal(pre.get(wallet)! - post.get(wallet)!, 7n);
    assert.equal(post.get(vault)! - pre.get(vault)!, 7n);
    assert.equal(scoped.length, 0);
    unsolicited += 7n;
  }
  for (const { index, payload: e } of scoped) {
    assert.equal(e.schema, clearingSchema);
    assert.equal(e.domain, domain);
    assert.equal(e.owner, owner);
    assert.equal(e.slot, BigInt(tx.slot));
    assert(e.sequence > 0n && e.amount > 0n && e.source !== e.destination);
    if (e.kind < 2) {
      const sign = e.kind === 0 ? 1n : -1n;
      assert.equal(post.get(vault)! - pre.get(vault)!, sign * e.amount);
      assert.equal(post.get(wallet)! - pre.get(wallet)!, -sign * e.amount);
      assert.equal(e.kind === 0 ? e.source : e.destination, wallet);
    } else {
      assert([2, 3].includes(e.kind));
      assert.equal(pre.size + post.size, 0);
      for (const group of meta.innerInstructions ?? []) {
        assert(
          group.instructions.every(
            (ix: { programIdIndex: number }) =>
              keys[ix.programIdIndex] !== tokenProgram,
          ),
        );
      }
      assert(internal.has(e.source) && internal.has(e.destination));
    }
    for (const [key, delta, after] of [
      [e.source, -e.amount, e.sourceAfter],
      [e.destination, e.amount, e.destinationAfter],
    ] as const) {
      if (internal.has(key)) {
        internal.set(key, internal.get(key)! + delta);
        assert.equal(internal.get(key), after);
        assert(after >= 0n);
      } else {
        assert.equal(key, wallet);
        assert.equal(post.get(wallet), after);
      }
    }
    movements.push({ signature: check.signature, index, payload: encoded(e) });
  }
  assert.equal(
    [...internal.values()].reduce((a, b) => a + b, 0n) + unsolicited,
    physical.get(vault),
  );
}
assert(revertedLogs > 0);
assert.equal(movements.length, run.maker ? 4 : 7);
const actual = [
  physical.get(wallet),
  physical.get(vault),
  [...internal.values()].reduce((a, b) => a + b, 0n),
  ...internal.values(),
];
assert.deepEqual(actual.map(String), run.balances);
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS custody_events(signature text, log_index int, payload jsonb NOT NULL, PRIMARY KEY(signature,log_index))",
  );
  await db.query(
    "CREATE TABLE IF NOT EXISTS maker_budget_events(signature text, log_index int, payload jsonb NOT NULL, PRIMARY KEY(signature,log_index))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const event of movements) {
      const args = [event.signature, event.index, event.payload];
      await db.query(
        "INSERT INTO custody_events VALUES($1,$2,$3) ON CONFLICT DO NOTHING",
        args,
      );
      const row = await db.query(
        "SELECT 1 FROM custody_events WHERE signature=$1 AND log_index=$2 AND payload=$3::jsonb",
        args,
      );
      assert.equal(row.rowCount, 1);
    }
    for (const e of budgets) {
      const args = [e.signature, e.index, e.payload];
      await db.query(
        "INSERT INTO maker_budget_events VALUES($1,$2,$3) ON CONFLICT DO NOTHING",
        args,
      );
      assert.equal(
        (
          await db.query(
            "SELECT 1 FROM maker_budget_events WHERE signature=$1 AND log_index=$2 AND payload=$3::jsonb",
            args,
          )
        ).rowCount,
        1,
      );
    }
    await db.query("COMMIT");
  }
  if (run.maker) {
    const { rows } = await db.query(
      "SELECT payload FROM maker_budget_events WHERE payload->>'lane'=$1 ORDER BY (payload->>'sequence')::numeric",
      [run.identities.lane],
    );
    assert.deepEqual(
      rows.map(({ payload: e }) => [
        e.sequence, e.active,
        e.baseLimit,
        e.marketAssigned,
        e.committedCash,
        e.riskRevision,
      ]),
      [
        ["1", 1, "8", "8", "600", "1"],
        ["3", 0, "8", "0", "0", "2"],
      ],
    );
    assert.equal(revertedBudgets, 1);
  }
  const signatures = movements.map(m => m.signature);
  const result = await db.query(`WITH flows AS (
    SELECT payload->>'source' AS account,-(payload->>'amount')::numeric AS delta FROM custody_events WHERE signature=ANY($1::text[])
    UNION ALL SELECT payload->>'destination',(payload->>'amount')::numeric FROM custody_events WHERE signature=ANY($1::text[])
  ) SELECT account,sum(delta)::text AS cash FROM flows GROUP BY account`, [signatures]);
  const cash = new Map(result.rows.map((r) => [r.account, r.cash]));
  for (const [key, value] of internal)
    assert.equal(cash.get(key), String(value));
  const count = Number(
    (
      await db.query(
        "SELECT count(*) FROM custody_events WHERE signature=ANY($1::text[])",
        [signatures],
      )
    ).rows[0].count,
  );
  assert.equal(count, movements.length);
  writeFileSync(
    dir + "/custody-replay.json",
    JSON.stringify(
      {
        transactions: resources.length,
        rejected,
        revertedLogs,
        movements: count,
        makerBudgetEvents: budgets.length,
        revertedMakerBudgetEvents: revertedBudgets,
        physicalBalances: run.balances,
        confirmedSuccessfulTransactionsPerSecond:
          ((resources.length - rejected) * 1000) / run.confirmedElapsedMs,
        schedulerContentionRate: null,
        schedulerRetryRate: null,
        confirmedCustodyActionsPerSecond:
          (count * 1000) / run.confirmedElapsedMs,
        interval:
          "whole scenario through confirmation, includes setup and rejection checks",
        resources,
      },
      null,
      2,
    ),
  );
} finally {
  await db.end();
}
