import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import pg from "pg";
import * as v from "@rivalt/sdk/v03";
import { programData } from "../src/v03-program-data.js";
import type { Address } from "@solana/kit";
const load = (path: string) => JSON.parse(readFileSync(path, "utf8"));

export async function projectRound(tick: number, batch: string, checks: Record<string,unknown>[],
    amount: bigint, lastSlot: number, account: { owner: Address; domain: Address; margin: Address; wallet: Address }) {
    const { domain, wallet, margin } = account;
    const programAddress = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
    const db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL, connectionTimeoutMillis: 5000,
      statement_timeout: 5000 });
    await db.connect();
    try {
      if (tick === 0) await db.query("CREATE TABLE endurance_receipts (signature text PRIMARY KEY, minute integer, direction integer, delta bigint, UNIQUE(minute,direction))");
      for (let i=0; i<2; i++) {
        const index = i + Number(tick === 0);
        const receipt = load(batch + "/transaction-" + index + ".json");
        assert.equal(receipt.meta.err, null);
        assert.equal(receipt.transaction.signatures[0], checks[index].signature);
        assert(receipt.slot >= lastSlot);
        lastSlot = receipt.slot;
        const events = programData(receipt.meta, programAddress).map(row =>
          v.getCustodyMovementEventDecoder().decode(row.bytes));
        assert.equal(events.length, 1);
        const e = events[0];
        assert.deepEqual([e.kind, e.amount, e.owner, e.domain, e.schema, e.source, e.destination],
          [i, amount, account.owner, domain, 6, i ? margin : wallet, i ? wallet : margin]);
        const values = [receipt.transaction.signatures[0], tick, i, i ? -amount : amount];
        for (let pass=0; pass<2; pass++) {
          const insert = await db.query("INSERT INTO endurance_receipts VALUES ($1,$2,$3,$4) ON CONFLICT DO NOTHING", values);
          assert.equal(insert.rowCount, 1-pass);
        }
      }
      const result = (await db.query("SELECT count(*)::integer AS n,sum(delta)::text AS delta FROM endurance_receipts")).rows[0];
      assert.deepEqual(result, { n: 2*(tick+1), delta:"0" });
    } finally { await db.end(); }
    return lastSlot;
}
