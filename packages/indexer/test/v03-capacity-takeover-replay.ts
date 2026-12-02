/** Independently project both funded transfers and exclude the over-capacity signature. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { unwrapOption } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";
import {
  replayIndividualRows,
  type IndividualEventRow,
} from "./v03-individual-event-store.js";
import { clearingSchema } from "../../../tests/rpc-contract/v03-profile.js";

const dir = process.env.RIVALT_RUN_DIR! + "/individual-capacity";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const stringify = (v: unknown) =>
  JSON.stringify(v, (_, n) => (typeof n === "bigint" ? String(n) : n));
const run = read("summary"),
  scale = BigInt(run.scale);
const rows: IndividualEventRow[] = [];
const metrics = [];
const assignments = [run.first, run.second];
const quantities = [30_000_000n, 25_000_000n];
const capital = [650_000_000_000n, 300_000_000_000n];
let completed = 0,
  refusals = 0,
  pool = 0n;
for (const [index, check] of run.stats.entries()) {
  if (!check.label.includes("A02 ")) continue;
  const tx = read("transaction-" + index),
    meta = tx.meta,
    msg = tx.transaction.message,
    ws = read("ws-" + index);
  assert.equal(tx.transaction.signatures[0], check.signature);
  assert.equal(ws.logs.params.result.value.signature, check.signature);
  assert.deepEqual(ws.signature.params.result.value.err, meta.err);
  assert.deepEqual(meta.err, check.error);
  const w = meta.loadedAddresses?.writable?.length ?? 0;
  metrics.push({
    label: check.label,
    cu: meta.computeUnitsConsumed,
    bytes: check.bytes,
    accounts:
      msg.accountKeys.length +
      w +
      (meta.loadedAddresses?.readonly?.length ?? 0),
    writable:
      msg.accountKeys.length -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts +
      w,
    loaded: read("simulation-" + index).value.loadedAccountsDataSize,
  });
  if (check.label.includes("exceeds")) {
    assert.equal(completed, 1);
    assert.equal(meta.err.InstructionError[1].Custom, 6011);
    refusals++;
    continue;
  }
  assert.equal(meta.err, null);
  const { from, to, closure } = assignments[completed],
    qty = quantities[completed];
  const loss = qty * 8_000n * scale;
  const changes = [];
  for (const { bytes, index: idx } of programData(
    meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    const disc = bytes.subarray(0, 8);
    let event, kind;
    if (disc.equals(Buffer.from(v.ISOLATED_TAKEN_OVER_EVENT_DISCRIMINATOR))) {
      kind = "closure";
      const e = (event = v.parseIsolatedTakenOverEvent(bytes));
      assert.deepEqual(
        [
          e.schema,
          e.domain,
          e.market,
          e.position,
          e.receiverPosition,
          e.closure,
          e.quantity,
          e.price,
          e.poolBefore,
          e.poolAfter,
          e.rootCredit,
          e.residualAfter,
        ],
        [
          clearingSchema,
          run.domain,
          run.market,
          from,
          to,
          closure,
          qty,
          92_000n * scale,
          pool,
          pool + loss,
          qty * 2_500n,
          0n,
        ],
      );
    } else if (
      disc.equals(Buffer.from(v.TICK_MEMBERSHIP_CHANGED_EVENT_DISCRIMINATOR))
    ) {
      const e = (event = v.parseTickMembershipChangedEvent(bytes));
      assert.deepEqual(
        [e.schema, e.domain, e.market],
        [clearingSchema, run.domain, run.market],
      );
      const before = unwrapOption(e.before),
        after = unwrapOption(e.after);
      if (e.position === from) {
        kind = "remove";
        assert(before && !after);
        assert.deepEqual(
          [before.q, before.cash, before.w],
          [
            qty,
            qty * 10_500n * (clearingSchema === 3 ? scale : 1n),
            qty * 89_500n * scale,
          ],
        );
      } else {
        kind = "add";
        assert.equal(e.position, to);
        assert(after && !before);
        assert.deepEqual(
          [after.q, after.cash, after.w],
          [
            qty,
            capital[completed] * (clearingSchema === 3 ? scale : 1n),
            (qty * 92_000n - capital[completed]) * scale,
          ],
        );
      }
    } else continue;
    changes.push(kind);
    rows.push({ sig: check.signature, idx, kind, payload: stringify(event) });
  }
  assert.deepEqual(changes, ["remove", "add", "closure"]);
  completed++;
  pool += loss;
}
assert.deepEqual([completed, refusals, pool], [2, 1, 440_000_000_000n * scale]);
await replayIndividualRows(
  rows,
  run.stats.map((c: { signature: string }) => c.signature),
);
writeFileSync(
  dir + "/replay.json",
  stringify({ metrics, posted: rows.length, refusals }),
);
