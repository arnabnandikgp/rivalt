import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import * as v from "@rivalt/sdk/v03";
import { Rpc } from "../src/rpc.js";
import {
  readFinalizedBlock,
  type FinalizedBlock,
} from "../src/finalized-block.js";
import {
  initializeV03RiskProjection,
  projectV03RiskBlock,
  v03RiskNamespace,
} from "../src/v03-risk-projection.js";
import { programData } from "./v03-program-data.js";

const root = process.env.RIVALT_RUN_DIR!,
  golden = process.env.RIVALT_P08_CASE === "golden",
  dir = root + (golden ? "/cohort-conservation" : "/cohort-receipt");
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const run = read("summary"),
  scale = BigInt(run.scale);
const rpc = new Rpc(process.env.RIVALT_RPC_URL!);
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
const metrics = [],
  failures: string[] = [];
const first = JSON.parse(
  readFileSync(root + "/fills/transaction-0.json", "utf8"),
).slot;
const last = read("transaction-" + (run.stats.length - 1)).slot;
const slots: number[] = await rpc.call("getBlocks", [
  first,
  last,
  { commitment: "finalized" },
]);
const blocks: FinalizedBlock[] = [];
for (let i = 0; i < slots.length; i += 12)
  blocks.push(
    ...(await Promise.all(
      slots.slice(i, i + 12).map((s) => readFinalizedBlock(rpc, s, 1)),
    )),
  );
const deployment = {
  genesis: String(await rpc.call("getGenesisHash")),
  schema:
    process.env.RIVALT_V03_DURABLE_INTENTS === "1"
      ? (6 as const)
      : (4 as const),
  start: { slot: blocks[0].parentSlot, blockhash: blocks[0].previousBlockhash },
};
const ns = v03RiskNamespace(deployment);
const tags = [
  "commit funded mixed",
  "settle frozen negative",
  "settle frozen positive",
  "refund excess",
];
const journal: bigint[][] = [];
const amounts = (
  meta: any,
  keys: string[],
  addr: string,
  which: string,
): bigint =>
  BigInt(
    meta[which].find(
      (a: { accountIndex: number }) => keys[a.accountIndex] === addr,
    ).uiTokenAmount.amount,
  );
for (const [i, check] of run.stats.entries()) {
  const ix = tags.findIndex((t) => check.label.includes(t));
  if (ix < 0 && !check.label.includes("reject ")) continue;
  const tx = read("transaction-" + i),
    meta = tx.meta,
    msg = tx.transaction.message,
    ws = read("ws-" + i);
  assert.equal(tx.transaction.signatures[0], check.signature);
  assert.equal(ws.logs.params.result.value.signature, check.signature);
  assert.deepEqual(ws.signature.params.result.value.err, meta.err);
  if (ix < 0) {
    assert(meta.err);
    failures.push(check.signature);
    continue;
  }
  assert.equal(meta.err, null);
  const w = meta.loadedAddresses?.writable ?? [],
    keys = [
      ...msg.accountKeys,
      ...w,
      ...(meta.loadedAddresses?.readonly ?? []),
    ];
  metrics.push({
    label: check.label,
    cu: meta.computeUnitsConsumed,
    bytes: check.bytes,
    accounts: keys.length,
    writable:
      msg.accountKeys.length -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts +
      w.length,
    loaded: read("simulation-" + i).value.loadedAccountsDataSize,
  });
  if (ix === 0 || ix === 3) {
    const change = (addr: string) =>
      amounts(meta, keys, addr, "postTokenBalances") -
      amounts(meta, keys, addr, "preTokenBalances");
    assert.deepEqual(
      [change(run.vault), change(run.insuranceVault)],
      ix === 0
        ? golden
          ? [125n, -125n]
          : [12n, -12n]
        : golden
          ? [-25n, 25n]
          : [-10n, 10n],
    );
  }
  const parsed = programData(
    meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  ).flatMap(({ bytes }) => {
    const prefix = bytes.subarray(0, 8);
    const ev = prefix.equals(
      Buffer.from(v.COHORT_TAKEN_OVER_EVENT_DISCRIMINATOR),
    )
      ? v.parseCohortTakenOverEvent(bytes)
      : prefix.equals(Buffer.from(v.RECEIPT_MEMBER_SETTLED_EVENT_DISCRIMINATOR))
        ? v.parseReceiptMemberSettledEvent(bytes)
        : prefix.equals(Buffer.from(v.RECEIPT_FINALIZED_EVENT_DISCRIMINATOR))
          ? v.parseReceiptFinalizedEvent(bytes)
          : null;
    return ev ? [[ev.journalT, ev.journalS, ev.journalX]] : [];
  });
  assert.equal(parsed.length, 1);
  journal.push(parsed[0]);
}
assert.deepEqual(
  journal,
  (golden
    ? [
        [200n, 325n, 125n],
        [100n, 0n, -100n],
        [-100n, -100n, 0n],
        [0n, -25n, -25n],
      ]
    : [
        [75n, 87n, 12n],
        [2n, 0n, -2n],
        [-1n, -1n, 0n],
        [0n, -10n, -10n],
      ]
  ).map((r) => r.map((n) => n * scale)),
);
await db.connect();
try {
  await initializeV03RiskProjection(db);
  for (let pass = 0; pass < 2; pass++) {
    for (const b of blocks) await projectV03RiskBlock(db, deployment, b);
    const saved = (
      await db.query(
        "SELECT * FROM v03_receipt_balances WHERE deployment=$1 AND receipt=$2",
        [ns, run.receipt],
      )
    ).rows[0];
    assert.deepEqual(
      [
        saved.members_remaining,
        saved.signed_remaining,
        saved.claim_reserved,
        saved.refund_reserved,
        saved.written_off,
        saved.finalized,
        saved.sequence,
      ],
      ["0", "0", "0", "0", String((golden ? 100n : 2n) * scale), true, "4"],
    );
    const refused = await db.query(
      "SELECT count(*)::int AS n FROM v03_risk_events WHERE deployment=$1 AND signature=ANY($2::text[])",
      [ns, failures],
    );
    assert.equal(refused.rows[0].n, 0);
    const live = await db.query(
      "SELECT members,q,cash,generation FROM v03_risk_totals WHERE deployment=$1 AND address=$2 AND cell=$3",
      [ns, run.sourcePage, run.origin.offset],
    );
    assert.deepEqual(live.rows[0], {
      members: 0,
      q: "0",
      cash: "0",
      generation: String(BigInt(run.origin.generation) + 1n),
    });
  }
  writeFileSync(
    dir + "/replay.json",
    JSON.stringify(
      {
        blocks: blocks.length,
        metrics,
        failures: failures.length,
        journals: journal.map((r) => r.map(String)),
      },
      null,
      2,
    ),
  );
} finally {
  await db.end();
}
