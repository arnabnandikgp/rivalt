// Private-Agave experiment. Setup adapted from tests/rpc-contract/v03-page-scheduler.ts.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { getAddressEncoder, type Instruction, getProgramDerivedAddress, type Address } from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { getCreateAccountInstruction, getTransferSolInstruction } from "@solana-program/system";
import { getInitializeMint2Instruction, TOKEN_PROGRAM_ADDRESS } from "@solana-program/token";

import * as v from "@rivalt/sdk/v03";
import { riskDirectoryPath, riskPageAddress } from "@rivalt/sdk/v03-preparation";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { payerKey } from "./harness.js";
import { eventually } from "./wire.js";

const directory = process.env.RIVALT_RUN_DIR!;
const url = process.env.RIVALT_RPC_URL!;
const setup = directory + "/setup";
mkdirSync(setup);
const { h, rpc, ws, flush, checks } = await openCanonicalRpcHarness(url, process.env.RIVALT_WS_URL!, setup, {
  payerFor: (label) => (label.startsWith("wave/") ? payers[Number(label.split("/")[2])] : undefined),
  deferFinality: true,
  finalityTimeoutMs: 60000,
});
const actor = (role: string) =>
  Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/" + role)
      .digest(),
  );
const governance = await actor("governance"),
  payer = await payerKey(),
  mint = await actor("scheduler-mint");
const payers = await Promise.all(Array.from({ length: 8 }, (_, i) => actor("page-scheduler/" + i)));
const pda = async (...seeds: (string | Uint8Array)[]) =>
  (
    await getProgramDerivedAddress({
      programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      seeds,
    })
  )[0];
const u32 = (n: number) => {
  const b = Buffer.alloc(4);
  b.writeUInt32LE(n);
  return b;
};
const zero = Buffer.alloc(2),
  protocol = await pda("cfg"),
  domain = await pda("domain", zero);
const vaultAuthority = await pda("vault_auth", zero, zero),
  ledger = await pda("cash", zero, zero);
const vault = await pda("vault", zero, zero, Uint8Array.from(getAddressEncoder().encode(mint.address)));

const write = (file: string, data: unknown) =>
  writeFileSync(
    directory + "/" + file,
    JSON.stringify(data, (_k, v) => (typeof v === "bigint" ? v.toString() : v), 2),
  );

try {
  // The RPC health endpoint becomes live before the first rooted bank on a fresh Agave ledger.
  await eventually(
    () => rpc.call("getSlot", [{ commitment: "finalized" }]),
    (slot) => slot > 1,
    "first finalized native bank",
    60000,
  );
  await h.send("fund local governance", [
    getTransferSolInstruction({
      source: payer,
      destination: governance.address,
      amount: 1_000_000_000n,
    }),
  ]);
  for (let i = 0; i < payers.length; i += 8)
    await h.send(
      "fund independent payers " + i,
      payers.slice(i, i + 8).map((k) =>
        getTransferSolInstruction({
          source: payer,
          destination: k.address,
          amount: 1_000_000_000n,
        }),
      ),
    );
  await h.send(
    "initialize test mint and fresh domain",
    [
      getCreateAccountInstruction({
        payer,
        newAccount: mint,
        lamports: await h.rent(82),
        space: 82n,
        programAddress: TOKEN_PROGRAM_ADDRESS,
      }),
      getInitializeMint2Instruction({
        mint: mint.address,
        decimals: 6,
        mintAuthority: payer.address,
      }),
      v.getInitializeProtocolInstruction({ governance, protocol }),
      v.getInitializeDomainInstruction({
        governance,
        protocol,
        mint: mint.address,
        domain,
        vaultAuthority,
        vault,
        ledger,
        id: 0,
      }),
    ],
    [mint, governance],
  );
  const id = 0,
    shards = 8;
  const market = await pda("market", u32(id)),
    marketState = await pda("mstate", u32(id)),
    layout = await pda("risk_layout", u32(id));
  await h.send(
    "list market and create immutable layout " + shards,
    [
      v.getListMarketInstruction({
        governance,
        protocol,
        domain,
        market,
        marketState,
        id,
        crossEligible: 0,
      }),
      v.getConfigureRiskLayoutInstruction({
        governance,
        protocol,
        market,
        layout,
        shards,
        tickWidth: 1000000n,
        cohortBaseCap: 1000n,
      }),
    ],
    [governance],
  );
  const mode = process.env.DIR_MODE!;
  assert(["sdk", "radix", "sorted", "tree"].includes(mode));
  const packed = mode === "sorted" || mode === "tree";
  const batch = mode === "sdk" ? 4 : 12;
  const seen = new Map<Address, { shard: number; side: string; level: number; prefix: bigint }>();
  const allocations: {
    tag: string;
    side: string;
    shard: number;
    index: bigint;
    page: Address;
    leaf: Address;
    dirs: number;
  }[] = [];
  const snapshots: object[] = [];
  const raw = async (key: Address) => {
    const bytes = await h.read(key);
    assert(bytes);
    return bytes;
  };
  async function plan(index: bigint, shard = 0, side: "long" | "short" = "long", owner = payer) {
    const target = { market: 0, index, shard, side },
      page = await riskPageAddress(target);
    const path = (await riskDirectoryPath(target)).slice(0, packed ? 1 : 11);
    const leaf = path[path.length - 1].address;
    const nodes = path.filter((n) => !seen.has(n.address));
    const instructions: Instruction[] = nodes.map((n) =>
      n.level === 10
        ? v.getPrepareDirectoryRootInstruction({
            payer: owner,
            layout,
            node: n.address,
            shard,
            side: Number(side === "short"),
          })
        : v.getPrepareDirectoryChildInstruction({
            payer: owner,
            parent: path[9 - n.level].address,
            node: n.address,
            level: n.level,
            prefix: n.prefix,
          }),
    );
    const pageIx = v.getPrepareTickPageInstruction({ payer: owner, leaf, page, pageId: index });
    const commit = async (tag: string) => {
      const b = await raw(page);
      const h = v.getRiskTickPageDecoder().decode(b);
      assert.deepEqual(
        [h.market, h.side, h.shard, h.pageId, h.occupied, h.incarnation],
        [0, Number(side === "short"), shard, index, 0n, 1n],
      );
      assert(b.subarray(41).every((x) => x === 0));
      for (const n of nodes) seen.set(n.address, { shard, side, level: n.level, prefix: n.prefix });
      allocations.push({ tag, side, shard, index, page, leaf, dirs: nodes.length });
    };
    return { page, leaf, instructions, pageIx, commit };
  }
  async function allocate(tag: string, index: bigint, shard = 0, side: "long" | "short" = "long") {
    const t = await plan(index, shard, side);
    const ix = [...t.instructions, t.pageIx];
    for (let i = 0; i < ix.length; i += batch)
      await h.send("prepare/" + tag + "/" + i, ix.slice(i, i + batch));
    await t.commit(tag);
  }
  async function snapshot(tag: string) {
    const keys = [...seen.keys()].filter((k) => seen.get(k)!.side === "long" && seen.get(k)!.shard === 0);
    const entries = [];
    for (let i = 0; i < keys.length; i += 100) {
      const resp = await rpc.call("getMultipleAccounts", [
        keys.slice(i, i + 100),
        { commitment: "confirmed", encoding: "base64" },
      ]);
      for (const [j, account] of resp.value.entries()) {
        assert.equal(account.owner, v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS);
        const address = keys[i + j],
          buf = Buffer.from(account.data[0], "base64");
        const node = v.getRiskDirectoryDecoder().decode(buf);
        const expected = seen.get(address)!;
        assert.deepEqual(
          [node.version, node.market, node.shard, node.side, node.level, node.prefix],
          [7, 0, 0, 0, expected.level, expected.prefix],
        );
        entries.push({
          address,
          level: node.level,
          prefix: node.prefix,
          data: account.data[0],
          lamports: account.lamports,
        });
      }
    }
    snapshots.push({
      tag,
      entries,
      indices: allocations.filter((t) => t.side === "long" && t.shard === 0).map((t) => t.index),
    });
  }
  await allocate("cold", 0n);
  await snapshot("cold");
  const late = await plan(1n),
    before = await raw(late.leaf);
  await h.send(
    "late rollback",
    [
      late.pageIx,
      getTransferSolInstruction({ source: payer, destination: governance.address, amount: 1n << 62n }),
    ],
    [],
    1,
  );
  assert.deepEqual(await raw(late.leaf), before);
  assert.equal(await h.read(late.page), null);
  await allocate("near", 1n);
  await allocate("same-word-end", 63n);
  await allocate("next-word", 64n);
  await snapshot("cluster");
  await allocate("cross-sign", -1n);
  await allocate("negative-near", -64n);
  await allocate("negative-far", -65n);
  await snapshot("signed");
  await allocate("minimum", -(1n << 63n));
  await allocate("maximum", (1n << 63n) - 1n);
  // Six distinct leaf words so far. Mix insertions at both ends and in the middle.
  for (let i = 0; i < 58; i++) {
    const k = (i * 19) % 58;
    const word = (k % 2 === 0 ? 1n : -1n) * BigInt(4 + Math.floor(k / 2) * 67);
    await allocate("sparse-" + i, word * 64n + 7n);
    if (i === 9) await snapshot("words16");
  }
  await snapshot("words64");
  const more = await plan(128n);
  if (packed) {
    const old = await raw(more.leaf);
    await h.send("word 65 refused", [more.pageIx], [], 6011);
    assert.deepEqual(await raw(more.leaf), old);
    assert.equal(await h.read(more.page), null);
  } else {
    await allocate("word65", 128n);
  }
  await allocate("existing-word-at-cap", 2n);
  await snapshot("after-cap");
  // Prepare identical leaf groups before the races. One distinct fee payer per offer.
  for (let i = 0; i < 8; i++) await allocate("stripe-" + i, 0n, i, "short");
  for (let i = 1; i < 8; i++) await allocate("leaf-" + i, BigInt(i * 64), 0, "short");
  for (const wave of ["shared", "different", "striped"]) {
    await Promise.all(
      payers.map(async (signer, i) => {
        const shard = wave === "striped" ? i : 0;
        const index = BigInt(wave === "shared" ? i + 1 : wave === "different" ? 64 * i + 9 : 10);
        const t = await plan(index, shard, "short", signer);
        assert.equal(t.instructions.length, 0);
        const label = "wave/" + wave + "/" + i;
        await h.send(label, [t.pageIx]);
        await t.commit(label);
      }),
    );
  }
  await flush();
  const all = [];
  for (const [address, scope] of seen) {
    all.push({ ...scope, address, data: (await raw(address)).toString("base64") });
  }
  write("result.json", { mode, allocations, snapshots, all, checks });
} finally {
  try {
    await flush();
  } finally {
    ws.close();
  }
}
