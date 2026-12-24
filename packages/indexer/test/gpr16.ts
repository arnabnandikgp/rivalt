/** Replay the entire captured Agave interval into a fresh PostgreSQL instance. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import {
  initializeV03RiskProjection,
  projectV03RiskBlock,
  v03RiskNamespace,
} from "../src/v03-risk-projection.js";
import {
  classifyV03PrimaryCell,
  discoverV03Isolated,
} from "../src/v03-risk-classification.js";
import {
  validateBlockChain,
  type FinalizedBlock,
} from "../src/finalized-block.js";

const dest = process.env.RIVALT_RUN_DIR! + "/fills";
const d = JSON.parse(readFileSync(dest + "/gpr16.json", "utf8"));
const blocks: FinalizedBlock[] = readFileSync(dest + "/blocks.jsonl", "utf8")
  .trim()
  .split("\n")
  .map((x) => JSON.parse(x));
assert.equal(blocks.length, d.chain.blocks);
validateBlockChain(blocks, d.chain.start, blocks.at(-1)!);
const ns = v03RiskNamespace(d.chain);
const names = new Map<string, string>(d.inputs.names);
const layout = {
  ...d.inputs.layout,
  tickWidth: BigInt(d.inputs.layout.tickWidth),
};
const bySignature = new Map<string, any>();
for (const row of d.history) {
  const sig = d.checks[row.tx].signature;
  assert(!bySignature.has(sig));
  bySignature.set(sig, row);
}
const connect = async () => {
  const host = process.env.GPR16_SOCKET!;
  assert(host.startsWith("/tmp/") || host.startsWith("/private/tmp/"));
  const client = new pg.Client({ host, port: 54416, database: "postgres" });
  await client.connect();
  return client;
};
let db = await connect();
const summary: unknown[] = [];
let stale = "",
  blocked = false;
try {
  await initializeV03RiskProjection(db);
  for (const [i, b] of blocks.entries()) {
    await projectV03RiskBlock(db, d.chain, b);
    for (const sig of b.signatures) {
      const x = bySignature.get(sig);
      if (!x) continue;
      const risk = {
        ...x.riskState,
        price: BigInt(x.price),
        fundingIndex: BigInt(x.index),
        configRevision: BigInt(x.riskState.configRevision),
        sequence: BigInt(x.sequence),
      };
      const revision = BigInt(x.revision);
      const actual = (
        await db.query(
          `SELECT p.side,t.cell,t.members,t.generation,t.q,t.w,t.cash
    FROM v03_risk_totals t JOIN v03_risk_pages p USING(deployment,address,incarnation)
    WHERE t.deployment=$1 AND p.market=14 AND t.members>0 ORDER BY p.side,t.cell`,
          [ns],
        )
      ).rows;
      assert.deepEqual(
        actual.map((a) => [
          a.side,
          a.cell,
          a.members,
          a.generation,
          a.q,
          a.w,
          a.cash,
        ]),
        x.tickPages.flatMap((page: any[], side: number) =>
          page.map((cell) => [side, ...cell.slice(0, 6)]),
        ),
        x.label,
      );
      const members = (
        await db.query(
          `SELECT position,sequence,cell,address FROM v03_risk_members WHERE deployment=$1 AND market=14 AND ref IS NOT NULL`,
          [ns],
        )
      ).rows;
      assert.deepEqual(
        members
          .map((m) => [
            names.get(m.position),
            m.sequence,
            m.cell,
            d.inputs.pages.indexOf(m.address),
          ])
          .sort(),
        x.positions
          .filter((p: any) => p.idx === 1)
          .map((p: any) => [p.name, p.seq, p.offset, p.side])
          .sort(),
        x.label,
      );
      const candidates = await discoverV03Isolated(
        db,
        d.chain,
        b,
        layout,
        risk,
        revision,
      );
      const rows = candidates
        .flatMap((c) =>
          c.kind === "full"
            ? members
                .filter((m) => m.address === c.page && m.cell === c.offset)
                .map((m) => names.get(m.position))
            : [names.get(c.position)],
        )
        .sort();
      const expected = x.positions
        .filter((p: any) => {
          if (p.idx !== 1) return false;
          if (x.hold) return true;
          const q = BigInt(p.q),
            mark = BigInt(x.price) * 1000000n;
          const eq =
            BigInt(p.cash) * 1000000000000n +
            q * (mark - risk.fundingIndex) -
            BigInt(p.basis) +
            BigInt(p.trading) +
            BigInt(p.funding) +
            BigInt(p.checkpoint);
          return eq * 20n <= (q < 0n ? -q : q) * mark;
        })
        .map((p: any) => p.name)
        .sort();
      assert.deepEqual(rows, expected, x.label);
      if (x.label === (d.mode === "control" ? "hold1" : "cut1")) {
        await db.end();
        db = await connect();
        assert(i + 1 < blocks.length);
        await assert.rejects(
          discoverV03Isolated(
            db,
            d.chain,
            blocks[i + 1],
            layout,
            risk,
            revision,
          ),
          /fence/,
        );
        blocked = true;
      }
      if (x.label === "rebound") {
        assert.deepEqual(rows, ["D"]);
        const old = d.history
          .find((h: any) => h.label === "hold1")
          .positions.find((p: any) => p.name === "D");
        stale = classifyV03PrimaryCell(
          layout,
          risk,
          revision,
          1,
          0n,
          old.offset,
        );
        assert.equal(stale, "safe");
      }
      summary.push({
        label: x.label,
        active: members.length,
        candidates: rows,
      });
    }
  }
  assert.equal(summary.length, d.history.length);

  const count = async (table: string) =>
    Number(
      (
        await db.query(
          "SELECT count(*) FROM " + table + " WHERE deployment=$1",
          [ns],
        )
      ).rows[0].count,
    );
  const counts = async () => ({
    blocks: await count("v03_risk_blocks"),
    events: await count("v03_risk_events"),
    journal: await count("unified_execution_journal"),
  });
  const once = await counts();
  assert.equal(once.blocks, blocks.length);
  for (const b of blocks) await projectV03RiskBlock(db, d.chain, b);
  assert.deepEqual(await counts(), once);
  const data = {
    ...once,
    blocked,
    stale,
    summary,
  };
  assert(blocked && (d.mode === "control" || stale === "safe"));
  writeFileSync(dest + "/risk16.json", JSON.stringify(data, null, 2) + "\n");
  console.log(
    d.mode,
    blocks.length,
    "blocks, matched",
    summary.length,
    "snapshots, stale fence refused",
  );
} finally {
  await db.end();
}
