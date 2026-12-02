/** Reconcile one fresh signed P02 run against finalized receipts and PostgreSQL. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import {
  RIVALT_V03_CLEARING_PROGRAM_ADDRESS as program,
  getCustodyMovementEventDecoder,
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
const internal = new Map<string, bigint>([
  [cross, 0n],
  [isolated, 0n],
  [position, 0n],
]);
const physical = new Map<string, bigint>([
  [wallet, 0n],
  [vault, 0n],
]);
const encoded = (value: unknown) =>
  JSON.stringify(value, (_, v) => (typeof v === "bigint" ? v.toString() : v));
const movements: { signature: string; index: number; payload: string }[] = [];
const resources: Record<string, unknown>[] = [];
const tokenProgram = "TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA";
let unsolicited = 0n;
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
  const stack: string[] = [];
  const scoped: {
    index: number;
    payload: ReturnType<typeof decoder.decode>;
  }[] = [];
  for (const [index, line] of (meta.logMessages as string[]).entries()) {
    const invoked = /^Program (\w+) invoke \[(\d+)\]$/.exec(line);
    if (invoked) {
      assert.equal(Number(invoked[2]), stack.length + 1);
      stack.push(invoked[1]);
      continue;
    }
    if (line.startsWith("Program data: ") && stack.at(-1) === program) {
      const bytes = Buffer.from(line.slice(14), "base64");
      assert.equal(bytes.length, decoder.fixedSize);
      scoped.push({ index, payload: decoder.decode(bytes) });
    }
    const ended = /^Program (\w+) (success|failed:.*)$/.exec(line);
    if (ended) assert.equal(stack.pop(), ended[1]);
  }
  if (meta.err) {
    rejected++;
    revertedLogs += scoped.length;
    continue;
  }
  assert.equal(stack.length, 0);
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
    assert.equal(e.schema, 1);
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
assert.equal(movements.length, 7);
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
    await db.query("COMMIT");
  }
  const result = await db.query(`WITH flows AS (
    SELECT payload->>'source' AS account,-(payload->>'amount')::numeric AS delta FROM custody_events
    UNION ALL SELECT payload->>'destination',(payload->>'amount')::numeric FROM custody_events
  ) SELECT account,sum(delta)::text AS cash FROM flows GROUP BY account`);
  const cash = new Map(result.rows.map((r) => [r.account, r.cash]));
  for (const [key, value] of internal)
    assert.equal(cash.get(key), String(value));
  const count = Number(
    (await db.query("SELECT count(*) FROM custody_events")).rows[0].count,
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
        physicalBalances: run.balances,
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
