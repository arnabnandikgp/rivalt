/** L08 scheduling experiment. A local non-executable loader buffer stores exact copies
 * of authenticated clearing risk entries. Clearing continues to read its dedicated PDAs. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import {
  AccountRole,
  getAddressEncoder,
  type Address,
  type Instruction,
} from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import { getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { fixtureKey } from "./harness.js";
const widths = [1, 8, 16, 32],
  stride = 243;
const loader = "BPFLoaderUpgradeab1e11111111111111111111111" as Address;
export async function packingBuffers(authority: Keypair) {
  const buffers = [];
  for (const width of widths)
    for (let group = 0; group < 32 / width; group++) {
      const key = await fixtureKey("packing-" + width + "-" + group);
      const data = Buffer.alloc(37 + stride * width);
      data.writeUInt32LE(1);
      data[4] = 1;
      Buffer.from(getAddressEncoder().encode(authority.address)).copy(data, 5);
      buffers.push({ width, group, address: key.address, data, owner: loader });
    }
  return buffers;
}
type Row = {
  sig: string;
  kind: string;
  bytes: number;
  accounts: number;
  writable: number;
  broadcastMs: number;
  confirmedMs: number;
};
type Context = {
  root: string;
  markets: { id: number; risk: Address }[];
  reporter: Keypair;
  marks: (round: number) => Promise<void>;
  call: (method: string, params: unknown[]) => Promise<any>;
  send: (
    kind: string,
    id: number,
    round: number,
    ix: Instruction[],
    signers: Keypair[],
    deadline: number,
    barrier: () => Promise<void>,
  ) => Promise<void>;
  rows: Row[];
  status: (sigs: string[], final: boolean) => Promise<any>;
};
export async function measurePacking(c: Context) {
  const buffers = await packingBuffers(c.reporter),
    result = [];
  const read = async (keys: Address[]) => {
    const r = await c.call("getMultipleAccounts", [
      keys,
      { encoding: "base64", commitment: "confirmed" },
    ]);
    return r.value.map((a: any) =>
      Buffer.from(a.data[0], "base64"),
    ) as Buffer[];
  };
  const rows: Row[] = [];
  for (let round = 0; round < 4; round++) {
    await c.marks(round);
    const source = await read(c.markets.map((m) => m.risk));
    const published = source.map((b, i) => {
      const row = getV03MarketRiskEntryDecoder(6).decode(b);
      assert.equal(row.marketId, i);
      assert.equal(row.sourceSequence, BigInt(round + 1));
      assert.equal(b.length, stride);
      return Number(row.publishTime);
    });
    for (let k = 0; k < widths.length; k++) {
      const width = widths[(k + round) % widths.length],
        groups = buffers.filter((b) => b.width === width);
      let waiting = 0,
        release!: () => void;
      const ready = new Promise<void>((r) => {
        release = r;
      });
      const start = c.rows.length;
      try {
        await Promise.all(
          c.markets.map(async (m, i) => {
            const bytes = source[i],
              header = Buffer.alloc(16);
            header.writeUInt32LE(1);
            header.writeUInt32LE((i % width) * stride, 4);
            header.writeBigUInt64LE(BigInt(bytes.length), 8);
            const ix = {
              programAddress: loader,
              accounts: [
                {
                  address: groups[Math.floor(i / width)].address,
                  role: AccountRole.WRITABLE,
                },
                {
                  address: c.reporter.address,
                  role: AccountRole.READONLY_SIGNER,
                },
              ],
              data: Buffer.concat([header, bytes]),
            };
            await c.send(
              "snapshot-copy-" + width,
              m.id,
              round,
              [ix],
              [c.reporter],
              0,
              async () => {
                if (++waiting === 32) release();
                await ready;
              },
            );
          }),
        );
      } finally {
        release();
      }
      const wave = c.rows.slice(start);
      assert.equal(wave.length, 32);
      rows.push(...wave);
      const packed = await read(groups.map((b) => b.address));
      for (const [i, expected] of source.entries())
        assert.deepEqual(
          packed[Math.floor(i / width)].subarray(
            37 + (i % width) * stride,
            37 + ((i % width) + 1) * stride,
          ),
          expected,
        );
      const latency = wave
        .map((r) => r.confirmedMs - r.broadcastMs)
        .sort((a, b) => a - b);
      const sigs = new Set(wave.map((r) => r.sig));
      const workers = new Set<string>();
      let assignments = 0;
      for (const line of readFileSync(
        process.env.RIVALT_AGAVE_QUEUE_TRACE!,
        "utf8",
      ).split("\n")) {
        const [, stage, , sig, worker] = line.trim().split(/\s+/);
        if (stage === "assigned" && sigs.has(sig)) {
          workers.add(worker);
          assignments++;
        }
      }
      assert(assignments >= 32);
      result.push({
        width,
        round,
        accountDataBytes: 37 + width * stride,
        signed: 32,
        intersectingWritablePairs: (32 * (width - 1)) / 2,
        assignedWorkers: workers.size,
        reassignments: assignments - 32,
        p95Ms: latency[30],
        elapsedMs:
          Math.max(...wave.map((r) => r.confirmedMs)) -
          Math.min(...wave.map((r) => r.broadcastMs)),
        signedBytes: wave[0].bytes,
        accounts: wave[0].accounts,
        writable: wave[0].writable,
        sourcePublishSkewSeconds:
          Math.max(...published) - Math.min(...published),
      });
    }
  }
  for (let i = 0; i < c.rows.length; i += 50)
    await c.status(
      c.rows.slice(i, i + 50).map((r) => r.sig),
      true,
    );
  for (let i = 0; i < rows.length; i += 32)
    await Promise.all(
      rows.slice(i, i + 32).map(async (r) => {
        const tx = await c.call("getTransaction", [
          r.sig,
          {
            encoding: "json",
            commitment: "finalized",
            maxSupportedTransactionVersion: 1,
          },
        ]);
        assert.equal(tx.meta.err, null);
        assert.equal(tx.transaction.signatures[0], r.sig);
        writeFileSync(
          c.root + "/funding-transactions/" + r.sig + ".json",
          JSON.stringify(tx),
        );
      }),
    );
  writeFileSync(c.root + "/packing.json", JSON.stringify(result, null, 2));
  console.log(JSON.stringify(result));
}
