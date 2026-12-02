import { v03RiskPageSize } from "@rivalt/sdk/v03-preparation";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import * as v from "@rivalt/sdk/v03";
import { clearingSchema } from "../../../tests/rpc-contract/v03-profile.js";
import { discoverV03Isolated } from "../src/v03-risk-classification.js";
import { Rpc } from "../src/rpc.js";
import {
  readFinalizedBlock,
  type FinalizedBlock,
} from "../src/finalized-block.js";
import {
  initializeV03RiskProjection,
  projectV03RiskBlock,
  v03RiskNamespace,
  type V03RiskDeployment,
} from "../src/v03-risk-projection.js";
import { programData } from "../src/v03-program-data.js";

const dir = process.env.RIVALT_RUN_DIR! + "/fills";
const read = (base: string) =>
  JSON.parse(readFileSync(dir + "/" + base + ".json", "utf8"));
type Capture = {
  context: { slot: number };
  value: {
    pubkey: string;
    account: { owner: string; data: [string, string] };
  }[];
};
const captures: Capture[] = [read("risk-pages-open"), read("risk-pages-end")];
const summary = read("summary");
const rpc = new Rpc(process.env.RIVALT_RPC_URL!);
const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
const program = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const i128 = (b: Buffer, at: number, signed: boolean) =>
  b.readBigUInt64LE(at) +
  ((signed ? b.readBigInt64LE(at + 8) : b.readBigUInt64LE(at + 8)) << 64n);

async function compare(ns: string, capture: Capture) {
  const pages = await db.query(
    "SELECT address FROM v03_risk_pages WHERE deployment=$1",
    [ns],
  );
  assert.deepEqual(
    pages.rows.map((r) => r.address).sort(),
    capture.value.map((r) => r.pubkey).sort(),
  );
  const totals = await db.query(
    "SELECT * FROM v03_risk_totals WHERE deployment=$1",
    [ns],
  );
  const wholeAtoms = new Map<string, bigint>();
  if (clearingSchema === 4) {
    const rows = await db.query(
      "SELECT address,cell,sum(trunc((ref->>'cash')::numeric / 1000000000000)) AS whole FROM v03_risk_members JOIN v03_risk_cells USING(deployment,address,incarnation,cell) WHERE deployment=$1 AND (ref->>'generation')::numeric=generation GROUP BY address,cell",
      [ns],
    );
    for (const row of rows.rows)
      wholeAtoms.set(row.address + "/" + row.cell, BigInt(row.whole));
  }
  const cells = new Map(
    totals.rows.map((row) => [row.address + "/" + row.cell, row]),
  );
  let live = 0,
    retired = 0;
  for (const { pubkey, account } of capture.value) {
    assert.equal(account.owner, program);
    const buf = Buffer.from(account.data[0], "base64");
    assert.equal(buf.length, v03RiskPageSize(clearingSchema));
    assert(
      buf.subarray(0, 8).equals(Buffer.from(v.RISK_TICK_PAGE_DISCRIMINATOR)),
    );
    const header = v.getRiskTickPageDecoder().decode(buf);
    let mask = 0n;
    for (let i = 0; i < 64; i++) {
      const row = cells.get(pubkey + "/" + i);
      const at = 41 + i * 60;
      const generation = buf.readBigUInt64LE(at + 4);
      const members = buf.readUInt32LE(at);
      assert.deepEqual(
        [
          row?.members ?? 0,
          BigInt(row?.generation ?? 0),
          BigInt(row?.q ?? 0),
          BigInt(row?.w ?? 0),
          BigInt(row?.cash ?? 0),
        ],
        [
          members,
          generation,
          i128(buf, at + 12, true),
          i128(buf, at + 28, true),
          i128(buf, at + 44, false),
        ],
        pubkey + "/" + i,
      );
      if (clearingSchema === 4)
        assert.equal(
          buf.readBigUInt64LE(41 + 64 * 60 + i * 8),
          wholeAtoms.get(pubkey + "/" + i) ?? 0n,
        );
      if (members) {
        live += members;
        mask |= 1n << BigInt(i);
      } else if (generation) retired++;
    }
    assert.equal(header.occupied, mask);
  }
  return {
    pages: pages.rowCount,
    checkedCells: capture.value.length * 64,
    live,
    retired,
  };
}

await db.connect();
try {
  await initializeV03RiskProjection(db);
  const first = read("transaction-0").slot;
  const slots: number[] = await rpc.call("getBlocks", [
    first,
    captures[1].context.slot,
    { commitment: "finalized" },
  ]);
  assert(slots.length > 1);
  const blocks: FinalizedBlock[] = [];
  for (let i = 0; i < slots.length; i += 12)
    blocks.push(
      ...(await Promise.all(
        slots.slice(i, i + 12).map((slot) => readFinalizedBlock(rpc, slot, 1)),
      )),
    );
  const deployment: V03RiskDeployment = {
    genesis: await rpc.call("getGenesisHash"),
    schema: clearingSchema,
    start: {
      slot: blocks[0].parentSlot,
      blockhash: blocks[0].previousBlockhash,
    },
  };
  const ns = v03RiskNamespace(deployment);
  await assert.rejects(
    projectV03RiskBlock(db, deployment, blocks[1]),
    /parent block/,
  );
  const outcomes = [];
  const observedCandidates: unknown[] = [];
  const points: (
    | { slot: number; capture: Capture }
    | {
        slot: number;
        label: string;
        data: { owner: string; data: [string, string] }[];
      }
  )[] = captures.map((c) => ({ slot: c.context.slot, capture: c }));
  if (process.env.RIVALT_V03_CHECK_MAINTENANCE === "1") {
    for (const label of ["safe", "full", "boundary"]) {
      const sample = read("maintenance-" + label);
      points.push({ slot: sample.context.slot, label, data: sample.value });
    }
  }
  let i = 0;
  for (const point of points.sort((a, b) => a.slot - b.slot)) {
    while (i < blocks.length && blocks[i].slot <= point.slot)
      await projectV03RiskBlock(db, deployment, blocks[i++]);
    if ("capture" in point) {
      outcomes.push(await compare(ns, point.capture));
      continue;
    }
    assert(point.data.every((a) => a.owner === program));
    const [l, r, m] = point.data.map((a) => Buffer.from(a.data[0], "base64"));
    const layout = v.getRiskLayoutDecoder().decode(l),
      risk = v.getMarketRiskEntryDecoder().decode(r),
      market = v.getMarketStateDecoder().decode(m);
    const fence = { slot: point.slot, blockhash: blocks[i - 1].blockhash };
    const candidates = await discoverV03Isolated(
      db,
      deployment,
      fence,
      layout,
      risk,
      market.revision,
    );
    if (point.label === "safe") assert.deepEqual(candidates, []);
    else if (point.label === "full") {
      assert.equal(candidates.length, 1);
      assert(candidates[0].kind === "full" && candidates[0].members === 2);
    } else {
      assert.equal(candidates.length, 1);
      assert(
        candidates[0].kind === "boundary" &&
          candidates[0].position ===
            read("active-maintenance").boundaryCandidate,
      );
    }
    await assert.rejects(
      discoverV03Isolated(
        db,
        deployment,
        { ...fence, slot: fence.slot - 1 },
        layout,
        risk,
        market.revision,
      ),
      /fence/,
    );
    observedCandidates.push({ label: point.label, candidates });
  }
  assert(outcomes[0].live >= 3);
  assert(outcomes[1].retired > 0);
  const counts = async () =>
    (
      await db.query(
        "SELECT kind,count(*)::integer AS n FROM v03_risk_events WHERE deployment=$1 GROUP BY kind ORDER BY kind",
        [ns],
      )
    ).rows;
  const once = await counts();
  for (const b of blocks) await projectV03RiskBlock(db, deployment, b);
  assert.deepEqual(await counts(), once);
  assert.deepEqual(await compare(ns, captures[1]), outcomes[1]);
  await assert.rejects(
    projectV03RiskBlock(db, deployment, {
      ...blocks[0],
      blockhash: "conflict",
    }),
    /Conflicting finalized risk block/,
  );
  const present = new Set(blocks.flatMap((b) => b.signatures));
  let revertedMembers = 0;
  for (const [index, s] of summary.stats.entries()) {
    assert(present.has(s.signature));
    if (!s.error) continue;
    const tx = read("transaction-" + index);
    revertedMembers += programData(tx.meta, program).filter(({ bytes }) =>
      bytes
        .subarray(0, 8)
        .equals(Buffer.from(v.TICK_MEMBERSHIP_CHANGED_EVENT_DISCRIMINATOR)),
    ).length;
    assert.equal(
      (
        await db.query(
          "SELECT 1 FROM v03_risk_events WHERE deployment=$1 AND signature=$2",
          [ns, s.signature],
        )
      ).rowCount,
      0,
    );
  }
  assert(revertedMembers >= 2);
  const evidence = {
    blocks: blocks.length,
    observedCandidates,
    events: once,
    checkpoints: outcomes,
    revertedMembers,
  };
  writeFileSync(dir + "/tick-replay.json", JSON.stringify(evidence, null, 2));
  console.log(JSON.stringify(evidence));
} finally {
  await db.end();
}
