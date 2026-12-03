import { clearingSchema } from "../../../tests/rpc-contract/v03-profile.js";
/** Reconcile the active lane's exact funded cash from finalized events through owner withdrawal. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { unwrapOption, type ReadonlyUint8Array } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import { programData } from "./v03-program-data.js";
import {
  replayIndividualRows,
  type IndividualEventRow,
} from "./v03-individual-event-store.js";
const dir = process.env.RIVALT_RUN_DIR! + "/committed-backstop";
const read = (name: string) =>
  JSON.parse(readFileSync(dir + "/" + name + ".json", "utf8"));
const stringify = (o: unknown) =>
  JSON.stringify(o, (_, v) => (typeof v === "bigint" ? String(v) : v));
const run = read("summary"),
  scale = BigInt(run.scale),
  t = scale / 10n;
const rows: IndividualEventRow[] = [],
  metrics = [];
const rejected = [
  "foreign victim capacity",
  "remains healthy",
  "notice protects",
  "requires the backed carry",
];
const failures: number[] = [];
for (const [i, check] of run.stats.entries()) {
  const label: string = check.label;
  const refused = rejected.some((x) => label.includes(x));
  if (
    !refused &&
    ![
      "backstop retains five",
      "accepts another position",
      "own trading loss",
      "second forced transfer",
      "retirement merges",
      "withdraw the one",
    ].some((x) => label.includes(x))
  )
    continue;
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
  const w = meta.loadedAddresses?.writable ?? [],
    keys = [
      ...msg.accountKeys,
      ...w,
      ...(meta.loadedAddresses?.readonly ?? []),
    ];
  metrics.push({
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
  if (label.includes("withdraw the one")) {
    const atom = (side: string, addr: string) =>
      BigInt(
        meta[side].find(
          (a: { accountIndex: number }) => keys[a.accountIndex] === addr,
        ).uiTokenAmount.amount,
      );
    assert.equal(
      atom("postTokenBalances", run.wallet) -
        atom("preTokenBalances", run.wallet),
      1n,
    );
    assert.equal(
      atom("preTokenBalances", run.vault) -
        atom("postTokenBalances", run.vault),
      1n,
    );
  }
  for (const { bytes, index } of programData(
    meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  )) {
    const matches = (discriminator: ReadonlyUint8Array) =>
      bytes.subarray(0, 8).equals(Buffer.from(discriminator));
    let ev, kind;
    if (matches(v.COMMITTED_LANE_RESIDUAL_EVENT_DISCRIMINATOR)) {
      ev = v.parseCommittedLaneResidualEvent(bytes);
      kind = "lane residual";
      assert.deepEqual(
        [ev.schema, ev.position, ev.market, ev.domain],
        [clearingSchema, run.lane, run.market, run.domain],
      );
      assert.deepEqual(
        [ev.cash, ev.fractionBefore, ev.fractionAfter],
        label.includes("retains five")
          ? [5n, 0n, 6n * t]
          : [0n, 2n * t, 6n * t],
      );
    } else if (matches(v.LANE_FRACTION_CHANGED_EVENT_DISCRIMINATOR)) {
      ev = v.parseLaneFractionChangedEvent(bytes);
      kind = "loss collected";
      assert.deepEqual(
        [ev.position, ev.beforeUnits, ev.afterUnits],
        [run.lane, 6n * t, 2n * t],
      );
    } else if (matches(v.TICK_MEMBERSHIP_CHANGED_EVENT_DISCRIMINATOR)) {
      ev = v.parseTickMembershipChangedEvent(bytes);
      if (ev.position !== run.lane) continue;
      const before = unwrapOption(ev.before),
        after = unwrapOption(ev.after);
      if (label.includes("accepts another position")) {
        kind = "funded arrival";
        assert(!before && after);
        assert.deepEqual(
          [after.q, after.w, after.cash],
          [1n, 444n * t, 56n * t],
        );
      } else if (label.includes("own trading loss")) {
        kind = "funded collection";
        assert(before && after);
        assert.deepEqual(
          [before.w, before.cash, after.w, after.cash],
          [444n * t, 56n * t, 444n * t, 52n * t],
        );
      } else {
        kind = "funded removal";
        assert(before && !after);
        assert.equal(
          before.cash,
          label.includes("retains five") ? 20n * scale : 52n * t,
        );
      }
    } else if (matches(v.LANE_RESIDUAL_RELEASED_EVENT_DISCRIMINATOR)) {
      ev = v.parseLaneResidualReleasedEvent(bytes);
      kind = "retirement";
      assert.deepEqual(
        [
          ev.position,
          ev.owner,
          ev.laneUnits,
          ev.ownerBefore,
          ev.ownerAfter,
          ev.credit,
        ],
        [run.lane, run.owner, 6n * t, 6n * t, 2n * t, 1n],
      );
    } else if (
      matches(v.CUSTODY_MOVEMENT_EVENT_DISCRIMINATOR) &&
      label.includes("withdraw the one")
    ) {
      ev = v.parseCustodyMovementEvent(bytes);
      kind = "withdrawal";
      assert.deepEqual([ev.destination, ev.amount], [run.wallet, 1n]);
    } else continue;
    rows.push({
      sig: check.signature,
      idx: index,
      kind,
      payload: stringify(ev),
    });
  }
}
assert.deepEqual(failures, [6014, 6039, 6038, 6002]);
assert.deepEqual(
  rows.map((r) => r.kind),
  [
    "funded removal",
    "lane residual",
    "funded arrival",
    "funded collection",
    "loss collected",
    "funded removal",
    "lane residual",
    "retirement",
    "withdrawal",
  ],
);
await replayIndividualRows(
  rows,
  run.stats.map((c: { signature: string }) => c.signature),
);
writeFileSync(
  dir + "/replay.json",
  stringify({ metrics, posted: rows.length, failures }),
);
