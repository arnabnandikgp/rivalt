/** E03: kill the sender after RPC acceptance and recover the same stored signed original. */
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import type { Address } from "@solana/kit";
import * as c from "@rivalt/sdk/v03";
import { readV03FundingReport } from "@rivalt/sdk/v03-funding";
import { Rpc } from "../../packages/indexer/src/rpc.js";
import { programData } from "../../packages/indexer/test/v03-program-data.js";
import {
  openFundingQueue, openV03Queue,
  stageFundingOriginal,
} from "../../packages/services/src/v03-funding-keeper.js";
import { readLiquidityInputs } from "../../packages/services/src/liquidity-inputs.js";
import { signedWire } from "../../packages/services/src/queue.js";
import { payerKey, fixtureKey } from "./harness.js";
import { eventually, WireSubscriptions } from "./wire.js";
const dir = process.env.RIVALT_RUN_DIR! + "/funding",
  bank = JSON.parse(readFileSync(dir + "/bank.json", "utf8"));
const mode = process.argv[2],
  runId = "successor-funding-restart";
const rpc = new Rpc(process.env.RIVALT_RPC_URL!);
const reporter = await fixtureKey("impact-attestor"),
  payer = await payerKey();
class InterruptedRpc extends Rpc {
  override async call(method: string, params: unknown[] = []): Promise<any> {
    const result = await super.call(method, params);
    if (method === "sendTransaction") process.exit(73);
    return result;
  }
}
const genesis = await rpc.call("getGenesisHash");
if (!mode) {
  const bootstrap = await openFundingQueue(process.env.RIVALT_DATABASE_URL!, rpc, runId + "-bootstrap", bank.domainId, genesis);
  try {
    // Seed an authentic legacy run before staging its first signed original.
    await bootstrap.store.pool.query(
      "INSERT INTO runs(run_id,binding,state) SELECT $1,binding-'worker','{}' FROM runs WHERE run_id=$2",
      [runId, runId + "-bootstrap"]);
  } finally {
    await bootstrap.store.pool.end();
  }
}
const queue = await openFundingQueue(
  process.env.RIVALT_DATABASE_URL!,
  mode === "interrupt" ? new InterruptedRpc(rpc.url) : rpc,
  runId,
  bank.domainId,
  genesis,
);
const { pool } = queue.store;
const read = async () => {
  const a = await rpc.call("getAccountInfo", [
    bank.accumulator,
    { encoding: "base64", commitment: "finalized" },
  ]);
  return c
    .getFundingAccumulatorDecoder()
    .decode(Buffer.from(a.value.data[0], "base64"));
};
try {
  if (mode) {
    const action = await stageFundingOriginal(
      queue,
      bank.domainId,
      bank.id,
      payer,
      reporter,
    );
    assert(action.kind === "original", action.kind);
    if (mode === "interrupt" || mode === "recover") {
      const ids = await queue.dispatchReady([{ id: action.id, deadline: 1, requires: [] }]);
      assert.deepEqual(ids, [action.id]);
    }
    else assert.equal(mode, "stage");
    console.log(JSON.stringify(await queue.get(action.id)));
  } else {
    const run = (phase: string, status = 0) => {
      const child = spawnSync(
        process.execPath,
        ["--import", "tsx", process.argv[1], phase],
        { encoding: "utf8", timeout: 30000 },
      );
      assert.equal(child.status, status, child.stderr + " " + child.stdout);
    };
    const before = await read();
    const tracked = async () =>
      (
        await rpc.call("getMultipleAccounts", [
          bank.financial,
          { encoding: "base64", commitment: "finalized" },
        ])
      ).value.map((a: { data: string[] }) => a.data[0]);
    const financial = await tracked();
    run("stage");
    const original = (
      await pool.query(
        "SELECT request_id,signature,wire,attempts,status FROM service_intents WHERE run_id=$1",
        [runId],
      )
    ).rows;
    assert.equal(original.length, 1);
    const row = original[0];
    assert.equal(row.status, "pending");
    assert.equal(row.attempts, 0);
    assert(row.request_id.includes(":sample:"));
    assert.equal(signedWire(row.wire).signature, row.signature);
    assert.equal((await pool.query("SELECT binding ? 'worker' AS tagged FROM runs WHERE run_id=$1", [runId])).rows[0].tagged, false);
    await assert.rejects(openV03Queue(process.env.RIVALT_DATABASE_URL!, rpc, runId, bank.domainId, genesis, "v03-orders"),
      /Funding run identity changed/);
    run("stage");
    assert.equal((await queue.get(row.request_id)).signature, row.signature);
    const ws = new WireSubscriptions(process.env.RIVALT_WS_URL!);
    await ws.ready();
    try {
      const subscription = await ws.call("signatureSubscribe", [
        row.signature,
        { commitment: "confirmed" },
      ]);
      run("interrupt", 73);
      assert.equal(
        (await ws.notification(subscription)).params.result.value.err,
        null,
      );
      await eventually(
        () =>
          rpc.call("getSignatureStatuses", [
            [row.signature],
            { searchTransactionHistory: true },
          ]),
        (r) => r.value[0]?.confirmationStatus === "finalized",
        "original finality",
      );
      run("recover");
      const result = await queue.get(row.request_id);
      assert.equal(result.status, "finalized");
      assert.equal(result.signature, row.signature);
      const final = await read();
      assert.equal(final.epoch, before.epoch);
      assert.equal(final.sequence, before.sequence + 1n);
      const receipt = await rpc.call("getTransaction", [
        row.signature,
        {
          encoding: "json",
          commitment: "finalized",
          maxSupportedTransactionVersion: 1,
        },
      ]);
      const events = programData(
        receipt.meta,
        c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      ).filter(({ bytes }) =>
        bytes
          .subarray(0, 8)
          .equals(Buffer.from(c.PREMIUM_SAMPLED_EVENT_DISCRIMINATOR)),
      );
      assert.equal(events.length, 1);
      const retained = await readLiquidityInputs(pool, runId, row.request_id);
      const replayRpc = {
        async call(method: string, params: unknown[] = []) {
          assert.equal(method, "getMultipleAccounts");
          return {
            context: { slot: Number(retained.contextSlot) },
            value: (params[0] as Address[]).map((k) => {
              assert(retained.accounts.has(k));
              return retained.accounts.get(k);
            }),
          };
        },
      };
      const replay = await readV03FundingReport(
        replayRpc,
        bank.domainId,
        bank.id,
      );
      assert(replay.kind === "ready");
      assert.equal(replay.manifest, retained.calculation.manifest);
      assert.deepEqual(
        Buffer.from(c.parsePremiumSampledEvent(events[0].bytes).digest),
        Buffer.from(replay.report.routeDigest),
      );
      assert.deepEqual(await tracked(), financial);
      assert.equal(
        (
          await pool.query(
            "SELECT count(*)::int AS n FROM service_intents WHERE run_id=$1",
            [runId],
          )
        ).rows[0].n,
        1,
      );
      writeFileSync(
        dir + "/keeper-restart.json",
        JSON.stringify(
          {
            signature: row.signature,
            requestId: row.request_id,
            epoch: String(final.epoch),
            from: String(before.sequence),
            to: String(final.sequence),
            originals: 1,
            events: events.length,
            unchanged: financial.length,
            blobs: retained.accounts.size,
            afterSendExit: 73,
            cu: receipt.meta.computeUnitsConsumed,
          },
          null,
          2,
        ),
      );
    } finally {
      ws.close();
    }
  }
} finally {
  await pool.end();
}
