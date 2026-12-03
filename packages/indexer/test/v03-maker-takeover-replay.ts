import { clearingSchema } from "../../../tests/rpc-contract/v03-profile.js";
/** Replay signed maker closures and distinguish the originating lane's funds from insurance refunds. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { unwrapOption, type ReadonlyUint8Array } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";
import {
  replayIndividualRows,
  type IndividualEventRow,
} from "./v03-individual-event-store.js";

const dir = process.env.RIVALT_RUN_DIR! + "/committed-maker";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const stringify = (x: unknown) =>
  JSON.stringify(x, (_, v) => (typeof v === "bigint" ? String(v) : v));
const run = read("summary"),
  scale = BigInt(run.scale),
  t = scale / 10n;
const rows: IndividualEventRow[] = [],
  metrics = [],
  failures: number[] = [];
let marketIndex = 0;
for (const [i, check] of run.stats.entries()) {
  const label: string = check.label;
  const refused =
    label.includes("cannot release") || label.includes("needs actual coverage");
  const first = label.includes("solvent maker retains"),
    retire = label.includes("flat ordinary maker retires"),
    covered = label.includes("before insured gap"),
    reopen = label.includes("maker buys at 50");
  if (!refused && !first && !retire && !covered && !reopen) continue;
  const tx = read("transaction-" + i),
    meta = tx.meta,
    msg = tx.transaction.message,
    ws = read("ws-" + i);
  assert.equal(tx.transaction.signatures[0], check.signature);
  assert.equal(ws.logs.params.result.value.signature, check.signature);
  assert.deepEqual(ws.signature.params.result.value.err, meta.err);
  assert.deepEqual(meta.err, check.error);
  if (refused) {
    failures.push(meta.err.InstructionError[1].Custom);
    continue;
  }
  assert.equal(meta.err, null);
  const market = run.cases[marketIndex];
  const w = meta.loadedAddresses?.writable ?? [],
    keys = [
      ...msg.accountKeys,
      ...w,
      ...(meta.loadedAddresses?.readonly ?? []),
    ];
  metrics.push({
    market: market.id,
    label,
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
  if (covered) {
    const amount = (side: string, address: string) =>
      BigInt(
        meta[side].find(
          (row: { accountIndex: number }) => keys[row.accountIndex] === address,
        ).uiTokenAmount.amount,
      );
    assert.equal(
      amount("preTokenBalances", market.insuranceVault) -
        amount("postTokenBalances", market.insuranceVault),
      1n,
    );
    assert.equal(
      amount("postTokenBalances", run.vault) -
        amount("preTokenBalances", run.vault),
      1n,
    );
  }
  const kinds = [];
  for (const { bytes, index } of programData(
    meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    const matches = (d: ReadonlyUint8Array) =>
      bytes.subarray(0, 8).equals(Buffer.from(d));
    let ev, kind;
    if (matches(v.COMMITTED_LANE_RESIDUAL_EVENT_DISCRIMINATOR)) {
      ev = v.parseCommittedLaneResidualEvent(bytes);
      kind = "committed residual";
      assert.deepEqual(
        [ev.position, ev.cash, ev.fractionBefore, ev.fractionAfter],
        [market.position, ...(first ? [5n, 0n, 6n * t] : [0n, 6n * t, 0n])],
      );
    } else if (matches(v.LANE_RESIDUAL_RELEASED_EVENT_DISCRIMINATOR)) {
      ev = v.parseLaneResidualReleasedEvent(bytes);
      kind = "maker retirement";
      assert.deepEqual(
        [
          ev.position,
          ev.owner,
          ev.laneUnits,
          ev.ownerBefore,
          ev.ownerAfter,
          ev.credit,
        ],
        [market.position, market.owner, 6n * t, 0n, 6n * t, 0n],
      );
    } else if (matches(v.TAKEOVER_INSURED_EVENT_DISCRIMINATOR)) {
      ev = v.parseTakeoverInsuredEvent(bytes);
      kind = "insured";
      assert.deepEqual(
        [
          ev.source,
          ev.custody,
          ev.draw,
          ev.refund,
          ev.faceUnits,
          ev.sourceRefundUnits,
          ev.grossDrawn,
        ],
        [market.insuranceVault, run.vault, 1n, 0n, 4n * t, 6n * t, 1n],
      );
    } else if (matches(v.TICK_MEMBERSHIP_CHANGED_EVENT_DISCRIMINATOR)) {
      ev = v.parseTickMembershipChangedEvent(bytes);
      if (ev.position !== market.position) continue;
      const before = unwrapOption(ev.before),
        after = unwrapOption(ev.after);
      if (reopen) {
        kind = "maker reopened";
        assert(!before && after);
        assert.deepEqual(
          [after.q, after.w, after.cash],
          [1n, 444n * t, 56n * t],
        );
      } else {
        kind = "maker removed";
        assert(before && !after);
        assert.equal(before.cash, first ? 20n * scale : 56n * t);
      }
    } else continue;
    assert.deepEqual([ev.schema, ev.domain], [clearingSchema, run.domain]);
    if ("market" in ev) assert.equal(ev.market, market.id);
    rows.push({
      sig: check.signature,
      idx: index,
      kind,
      payload: stringify(ev),
    });
    kinds.push(kind);
  }
  if (first) assert.deepEqual(kinds, ["maker removed", "committed residual"]);
  if (retire) {
    assert.deepEqual(kinds, ["maker retirement"]);
    marketIndex++;
  }
  if (reopen) assert.deepEqual(kinds, ["maker reopened"]);
  if (covered)
    assert.deepEqual(kinds, ["insured", "maker removed", "committed residual"]);
}
assert.deepEqual(failures, [6012, 6012, 6037]);
assert.equal(metrics.length, 5);
assert.equal(rows.length, 9);
await replayIndividualRows(
  rows,
  run.stats.map((c: { signature: string }) => c.signature),
);
writeFileSync(
  dir + "/replay.json",
  stringify({ metrics, posted: rows.length, failures }),
);
