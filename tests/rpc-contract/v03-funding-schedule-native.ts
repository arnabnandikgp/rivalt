/** L13. Genesis contains empty configured markets. Only signed instructions advance observations. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { setTimeout as delay } from "node:timers/promises";
import { getBase58Decoder, type Address, type Instruction } from "@solana/kit";
import { type Keypair } from "@solana/web3.js";
import { signCanonicalInstructions } from "@rivalt/sdk";
import * as v from "@rivalt/sdk/v03";
import * as o from "@rivalt/sdk/v03-test-oracle";
import { fixtureKey } from "./harness.js";
import { WireRpc, eventually } from "./wire.js";
import { packingBuffers, measurePacking } from "./v03-packed-scheduler.js";
import { scheduleFixture } from "./v03-funding-schedule-fixture.js";

const root = process.env.RIVALT_RUN_DIR!,
  genesis = process.argv[2] === "genesis",
  folder = root + "/funding-genesis";
if (genesis) mkdirSync(folder);
const start = genesis
  ? Math.floor(Date.now() / 1000) - 60
  : Number(readFileSync(root + "/epoch-start.txt", "utf8"));
function put(
  key: Address,
  data: Uint8Array | Readonly<Uint8Array>,
  owner: Address = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  lamports = 20_000_000,
) {
  if (genesis)
    writeFileSync(
      folder + "/" + key + ".json",
      JSON.stringify({
        pubkey: key,
        account: {
          lamports,
          owner,
          executable: false,
          rentEpoch: 0,
          data: [Buffer.from(data).toString("base64"), "base64"],
          space: data.length,
        },
      }),
    );
}
const { markets, reporter, oracle } = await scheduleFixture(
  BigInt(start),
  (k, b, o) => put(k, Uint8Array.from(b), o),
);
const clients = await Promise.all(
  markets.map((m) => fixtureKey("funding-benchmark-fee-" + m.id)),
);
const packing = process.env.RIVALT_V03_NATIVE_PACKING === "1";
if (genesis) {
  if (packing)
    for (const b of await packingBuffers(reporter))
      put(b.address, b.data, b.owner, 100_000_000);
  for (const c of clients)
    put(
      c.address,
      new Uint8Array(),
      "11111111111111111111111111111111" as Address,
    );
  writeFileSync(root + "/epoch-start.txt", String(start));
} else {
  const rpc = new WireRpc(process.env.RIVALT_RPC_URL!),
    counts: Record<string, number> = {};
  async function call(method: string, params: unknown[] = []) {
    counts[method] = (counts[method] ?? 0) + 1;
    return rpc.call(method, params);
  }
  const clock = async () => {
    const result = await call("getAccountInfo", [
      "SysvarC1ock11111111111111111111111111111111",
      { encoding: "base64", commitment: "confirmed" },
    ]);
    const b = Buffer.from(result.value.data[0], "base64");
    return { slot: b.readBigUInt64LE(0), time: b.readBigInt64LE(32) };
  };
  const receiptDir = root + "/funding-transactions";
  mkdirSync(receiptDir);
  type Result = {
    kind: string;
    id: number;
    round: number;
    sig: string;
    bytes: number;
    accounts: number;
    writable: number;
    broadcastMs: number;
    confirmedMs: number;
    deadlineMs: number;
  };
  const rows: Result[] = [];
  const status = async (sigs: string[], final = false) =>
    eventually(
      () =>
        call("getSignatureStatuses", [
          sigs,
          { searchTransactionHistory: true },
        ]),
      (r) =>
        r.value.every(
          (s: any) =>
            s &&
            (s.confirmationStatus === "finalized" ||
              (!final && s.confirmationStatus === "confirmed")),
        ),
      "funding schedule confirmation",
      60000,
    );
  async function send(
    kind: string,
    id: number,
    round: number,
    ix: Instruction[],
    signers: Keypair[],
    deadlineMs: number,
    barrier?: () => Promise<void>,
  ) {
    const api = {
      getLatestBlockhash: async () =>
        (await call("getLatestBlockhash", [{ commitment: "confirmed" }])).value,
    };
    const signed = await signCanonicalInstructions(
      api,
      clients[id],
      ix,
      {
        computeUnitLimit: 120000,
        loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
      },
      signers,
    );
    const msg = signed.transaction.message;
    assert(msg.version === 1);
    const sig = getBase58Decoder().decode(signed.transaction.signatures[0]),
      wire = Buffer.from(signed.transaction.serialize()).toString("base64");
    writeFileSync(receiptDir + "/" + sig + ".wire", wire);
    await barrier?.();
    const broadcastMs = performance.now();
    assert.equal(
      await call("sendTransaction", [
        wire,
        {
          encoding: "base64",
          skipPreflight: false,
          preflightCommitment: "confirmed",
          maxRetries: 5,
        },
      ]),
      sig,
    );
    const confirmed = await status([sig]);
    assert.equal(confirmed.value[0].err, null);
    rows.push({
      kind,
      id,
      round,
      sig,
      bytes: signed.wireBytes,
      accounts: msg.staticAccountKeys.length,
      writable: msg.staticAccountKeys.filter((_, i) => msg.isAccountWritable(i))
        .length,
      broadcastMs,
      confirmedMs: performance.now(),
      deadlineMs,
    });
  }
  // Every market has an independent fee payer. Report and oracle authorities sign read-only.
  async function marks(expected: number) {
    for (let off = 0; off < (packing ? 32 : markets.length); off += 20) {
      await Promise.all(
        markets
          .slice(off, Math.min(off + 20, packing ? 32 : markets.length))
          .map(async (m) => {
            await send(
              "publish",
              m.id,
              expected,
              [
                o.getPublishInstruction({
                  authority: oracle,
                  feed: m.feed,
                  expected: BigInt(expected),
                  price: 100_000_000n,
                  confidence: 0n,
                }),
              ],
              [oracle],
              0,
            );
            await send(
              "refresh",
              m.id,
              expected,
              [v.getRefreshFundingMarkInstruction(m)],
              [],
              0,
            );
          }),
      );
    }
  }
  for (const client of clients) {
    const balance = await call("getBalance", [
      client.address,
      { commitment: "confirmed" },
    ]);
    assert.equal(
      balance.value,
      20_000_000,
      "genesis fee payer " + client.address,
    );
  }
  if (packing) {
    await measurePacking({
      root,
      markets: markets.slice(0, 32),
      reporter,
      marks,
      call,
      send,
      rows,
      status,
    });
  } else {
    await marks(0);
    const cpu = process.cpuUsage(),
      begin = performance.now();
    for (let round = 0; round < 4; round++) {
      if (round === 2) await marks(1);
      const jobs: Promise<void>[] = [];
      for (let group = 0; group < 10; group++) {
        const planned = begin + round * 30000 + group * 3000;
        await delay(Math.max(0, planned - performance.now()));
        const now = await clock(),
          seq = round < 2 ? 1n : 2n;
        jobs.push(
          ...markets.slice(group * 10, group * 10 + 10).map((m) =>
            send(
              "sample",
              m.id,
              round,
              [
                v.getSamplePremiumInstruction({
                  ...m,
                  reporter,
                  epoch: 0n,
                  sequence: BigInt(round),
                  observedSlot: now.slot,
                  observedTime: now.time,
                  oracleSequence: seq,
                  oracleSource: m.feed,
                  universeRevision: 1n,
                  impactAtoms: 150n,
                  lots: 2n,
                  bidDepth: 2n,
                  askDepth: 2n,
                  bidGross: m.id % 2 ? 194n : 204n,
                  askGross: m.id % 2 ? 196n : 206n,
                  routeDigest: createHash("sha256")
                    .update(m.market + "/" + round)
                    .digest(),
                }),
              ],
              [reporter],
              planned + 30000,
            ),
          ),
        );
        // Observe an early rejected submission while the remaining groups are being paced.
        for (const job of jobs) void job.catch(() => {});
      }
      await Promise.all(jobs);
    }
    const end = performance.now(),
      cpuMicros = process.cpuUsage(cpu),
      timedRpc = { ...counts };
    const cu: number[] = [],
      coverage: number[] = [];
    for (let i = 0; i < rows.length; i += 50)
      await status(
        rows.slice(i, i + 50).map((r) => r.sig),
        true,
      );
    for (let i = 0; i < rows.length; i += 20)
      await Promise.all(
        rows.slice(i, i + 20).map(async (r) => {
          const receipt = await call("getTransaction", [
            r.sig,
            {
              encoding: "json",
              commitment: "finalized",
              maxSupportedTransactionVersion: 1,
            },
          ]);
          assert.equal(receipt.transaction.signatures[0], r.sig);
          assert.equal(receipt.meta.err, null);
          writeFileSync(
            receiptDir + "/" + r.sig + ".json",
            JSON.stringify(receipt),
          );
          if (r.kind === "sample") cu.push(receipt.meta.computeUnitsConsumed);
        }),
      );
    for (const m of markets) {
      const info = await call("getAccountInfo", [
        m.accumulator,
        { encoding: "base64", commitment: "finalized" },
      ]);
      const acc = v
        .getFundingAccumulatorDecoder()
        .decode(Buffer.from(info.value.data[0], "base64"));
      assert.equal(acc.sequence, 4n);
      assert.equal(acc.epoch, 0n);
      coverage.push(Number(acc.coverage));
    }
    const measured = rows.filter((r) => r.kind === "sample" && r.round > 0),
      latency = measured
        .map((r) => r.confirmedMs - r.broadcastMs)
        .sort((a, b) => a - b);
    assert.equal(measured.length, 300);
    const report = {
      runtime: "native Agave",
      markets: 100,
      rounds: 4,
      warmupRounds: 1,
      intervalSeconds: 30,
      offeredPerSecond: 100 / 30,
      samples: measured.length,
      confirmedPerSecond:
        (measured.length * 1000) /
        (Math.max(end, begin + 120000) - (begin + 30000)),
      deadlineMisses: measured.filter((r) => r.confirmedMs > r.deadlineMs)
        .length,
      elapsedMs: end - begin,
      confirmationP50Ms: latency[149],
      confirmationP95Ms: latency[284],
      sampleCu: [Math.min(...cu), Math.max(...cu)],
      sampleBytes: [
        Math.min(...measured.map((r) => r.bytes)),
        Math.max(...measured.map((r) => r.bytes)),
      ],
      sampleAccounts: measured[0].accounts,
      sampleWritable: measured[0].writable,
      lastCoverageRange: [Math.min(...coverage), Math.max(...coverage)],
      cpuMicros,
      timedRpc,
      clientRetries: 0,
      maxRpcRebroadcasts: 5,
    };
    writeFileSync(
      root + "/funding-native.json",
      JSON.stringify({ report, rows }, null, 2),
    );
    console.log(JSON.stringify(report));
  }
}
