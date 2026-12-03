import { clearingSchema } from "./v03-profile.js";
/** Signed preparation of real risk pages, with membership still empty until an economic transition. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import {
  getAddressEncoder,
  getProgramDerivedAddress,
  address,
  type Address,
  type ReadonlyUint8Array,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import * as v from "@rivalt/sdk/v03";
import {
  riskDirectoryPath,
  riskPageAddress,
  isolatedPositionShard,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { payerKey } from "./harness.js";

const parent = process.env.RIVALT_RUN_DIR!,
  dir = parent + "/pages";
mkdirSync(dir);
const payer = await payerKey();
const governance = await Keypair.fromSeed(
  createHash("sha256").update("rivalt/v0.3/local-only/governance").digest(),
);
const { identities } = JSON.parse(
  readFileSync(parent + "/custody.json", "utf8"),
);
const domain = address(identities.domain),
  cross = address(identities.cross);
const enc = getAddressEncoder();
const u32 = (value: number) => {
  const b = new Uint8Array(4);
  new DataView(b.buffer).setUint32(0, value, true);
  return b;
};
const pda = async (...seeds: (string | ReadonlyUint8Array)[]) =>
  (
    await getProgramDerivedAddress({
      programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      seeds,
    })
  )[0];
const market = await pda("market", u32(0)),
  protocol = await pda("cfg"),
  layout = await pda("risk_layout", u32(0));
const margin = await pda("margin", enc.encode(payer.address), u32(730)),
  position = await pda("iso", enc.encode(margin), u32(0), new Uint8Array(2));
const record = await pda("exec", enc.encode(position)),
  crossRecord = await pda("exec", enc.encode(cross));
const { h, rpc, checks, flush, ws } = await openCanonicalRpcHarness(
  process.env.RIVALT_RPC_URL!,
  process.env.RIVALT_WS_URL!,
  dir,
  { instructionConformance: () => false, deferFinality: true },
);
const raw = async (key: Address) => {
  const data = await h.read(key);
  assert(data, key);
  return data;
};
try {
  const started = performance.now();
  const config = {
    governance,
    protocol,
    market,
    layout,
    tickWidth: 1_000_000n,
    shards: 16,
    cohortBaseCap: 50n,
  };
  await h.send(
    "refuse non-power-of-two risk shards",
    [v.getConfigureRiskLayoutInstruction({ ...config, shards: 3 })],
    [governance],
    6021,
  );
  assert.equal(await h.read(layout), null);
  await h.send(
    "configure immutable primary cohorts",
    [v.getConfigureRiskLayoutInstruction(config)],
    [governance],
  );
  await h.send(
    "prepare isolated and cross order identities",
    [
      v.getCreateMarginInstruction({
        domain,
        owner: payer,
        margin,
        id: 730,
        mode: 0,
      }),
      v.getCreateIsolatedPositionInstruction({
        owner: payer,
        margin,
        market,
        position,
        subId: 0,
      }),
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin,
        position,
        record,
      }),
      v.getPrepareCrossRecordInstruction({
        payer,
        margin: cross,
        record: crossRecord,
      }),
    ],
    [],
  );
  const isolated = v.getExecutionRecordDecoder().decode(await raw(record)),
    packed = v.getExecutionRecordDecoder().decode(await raw(crossRecord));
  assert.equal(
    isolated.shard,
    await isolatedPositionShard(position, 0, 16, clearingSchema),
  );
  assert.equal(isolated.financial, position);
  assert.equal(packed.financial, cross);
  assert.deepEqual(
    [
      isolated.sequence,
      isolated.orderNonce,
      isolated.indexed,
      packed.cross,
      packed.indexed,
    ],
    [1n, 0n, 0, 1, 0],
  );
  const prepared = new Set<Address>(),
    leaves: Address[] = [];
  async function prepare(target: RiskPage) {
    const path = await riskDirectoryPath(target),
      key = await riskPageAddress(target);
    if (!prepared.has(path[0].address)) {
      await h.send(
        "prepare radix root " + target.side,
        [
          v.getPrepareDirectoryRootInstruction({
            payer,
            layout,
            node: path[0].address,
            side: target.side === "long" ? 0 : 1,
            shard: target.shard,
          }),
        ],
        [],
      );
      prepared.add(path[0].address);
    }
    const children = path.slice(1).flatMap((node, i) =>
      prepared.has(node.address)
        ? []
        : [
            v.getPrepareDirectoryChildInstruction({
              payer,
              parent: path[i].address,
              node: node.address,
              level: node.level,
              prefix: node.prefix,
            }),
          ],
    );
    for (let i = 0; i < children.length; i += 4)
      await h.send(
        "prepare radix branch " + target.side + "/" + target.index + "/" + i,
        children.slice(i, i + 4),
        [],
      );
    for (const node of path) prepared.add(node.address);
    const leaf = path[10].address;
    const ix = v.getPrepareTickPageInstruction({
      payer,
      leaf,
      page: key,
      pageId: target.index,
    });
    if (target.index === -1n) {
      const bad = { ...target, index: 0n },
        badKey = await riskPageAddress(bad);
      const before = await raw(leaf);
      await h.send(
        "rollback entire page and directory bit on wrong signed prefix",
        [
          ix,
          v.getPrepareTickPageInstruction({
            payer,
            leaf,
            page: badKey,
            pageId: 0n,
          }),
        ],
        [],
        6021,
      );
      assert.deepEqual(await raw(leaf), before);
      assert.equal(await h.read(key), null);
      assert.equal(await h.read(badKey), null);
    }
    await h.send(
      "allocate exact tick page " + target.side + "/" + target.index,
      [ix],
      [],
    );
    const bytes = await raw(key),
      header = v.getRiskTickPageDecoder().decode(bytes);
    assert.deepEqual(
      [
        header.pageId,
        header.incarnation,
        header.occupied,
        header.market,
        header.shard,
      ],
      [target.index, 1n, 0n, 0, target.shard],
    );
    assert(bytes.subarray(-64 * 60).every((byte) => byte === 0));
    for (const n of path) {
      const node = v.getRiskDirectoryDecoder().decode(await raw(n.address));
      assert.equal(node.level, n.level);
      assert.equal(node.prefix, n.prefix);
      assert(node.allocated & (1n << BigInt(n.digit)));
    }
    leaves.push(key);
  }
  for (const index of [-1n, -2n, 0n, -(1n << 63n), (1n << 63n) - 1n])
    await prepare({ market: 0, shard: isolated.shard, side: "long", index });
  await prepare({ market: 0, shard: isolated.shard, side: "short", index: 0n });
  const confirmedElapsedMs = performance.now() - started;
  await flush();
  const storage = await Promise.all(
    [layout, record, crossRecord, ...prepared, ...leaves].map(async (key) => {
      const { value } = await rpc.call("getAccountInfo", [
        key,
        { encoding: "base64", commitment: "finalized" },
      ]);
      return {
        key,
        bytes: Buffer.from(value.data[0], "base64").length,
        lamports: String(value.lamports),
      };
    }),
  );
  writeFileSync(
    dir + "/summary.json",
    JSON.stringify(
      {
        confirmedElapsedMs,
        storage,
        stats: checks,
        pages: leaves.length,
        directories: prepared.size,
      },
      null,
      2,
    ),
  );
} finally {
  try {
    await flush();
  } finally {
    ws.close();
  }
}
