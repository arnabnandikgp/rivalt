/** Decode finalized execution receipts with the current indexer's frame parser and SDK codecs. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { existsSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { join, relative } from "node:path";
import * as v from "@rivalt/sdk/v03";
import { getProgramDerivedAddress, getAddressEncoder } from "@solana/kit";
import {
  isolatedPositionShard,
  riskPageAddress,
} from "@rivalt/sdk/v03-preparation";
import { programData } from "../../packages/indexer/src/v03-program-data.js";

const root = process.argv[2],
  records = [];
const json = (p: string) => JSON.parse(readFileSync(p, "utf8"));
const name = (s: string) =>
  createHash("sha256")
    .update("event:" + s)
    .digest()
    .subarray(0, 8);
for (const sub of [
  "fills",
  "fills/native",
  "fills/research-drift",
  "fills/research-drift/writer",
  "fills/risk-drift",
]) {
  const dir = join(root, sub);
  if (!existsSync(dir)) continue;
  for (const file of readdirSync(dir).filter((s) =>
    /^wire-\d+\.json$/.test(s),
  )) {
    const { signature, label, version, wireBytes } = json(join(dir, file)),
      tx = json(join(dir, file.replace("wire", "transaction")));
    if (
      !/^(route (paired|R025)|explicit-(one|three)-lane|jit-three-candidates|signed before live|concurrent price|winner moved|prepared winner|maker reprice)/.test(
        label,
      )
    )
      continue;
    assert.equal(version, 1);
    assert.equal(tx.transaction.signatures[0], signature);
    const sim = json(join(dir, file.replace("wire", "simulation"))).value;
    const decode = (meta: typeof tx.meta) => {
      const fills = [],
        routes = [],
        menus = [],
        sources = [];
      const indexes: Record<string, number[]> = {
        fills: [],
        routes: [],
        menus: [],
        sources: [],
      };
      for (const { index, bytes } of programData(
        meta,
        v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      )) {
        const id = bytes.subarray(0, 8);
        for (const [kind, tag] of [
          ["fills", v.FILL_APPLIED_EVENT_DISCRIMINATOR],
          ["routes", v.ROUTE_EXECUTED_EVENT_DISCRIMINATOR],
          ["menus", name("MenuCommitted")],
          ["sources", name("SurfaceRead")],
        ] as const) {
          if (id.equals(Buffer.from(tag))) indexes[kind].push(index);
        }
        if (id.equals(Buffer.from(v.FILL_APPLIED_EVENT_DISCRIMINATOR)))
          fills.push(v.parseFillAppliedEvent(bytes));
        if (id.equals(Buffer.from(v.ROUTE_EXECUTED_EVENT_DISCRIMINATOR)))
          routes.push(v.parseRouteExecutedEvent(bytes));
        if (id.equals(name("MenuCommitted")))
          menus.push({
            nonce: bytes.readBigUInt64LE(40),
            lots: [0, 1, 2].map((i) => bytes.readBigUInt64LE(48 + 8 * i)),
            gross: [0, 1, 2].map((i) => bytes.readBigUInt64LE(72 + 8 * i)),
          });
        if (id.equals(name("SurfaceRead")))
          sources.push({
            nonce: bytes.readBigUInt64LE(40),
            maker: bytes.readUInt32LE(48),
            family: bytes[52],
            generation: bytes.readBigUInt64LE(53),
            sequence: bytes.readBigUInt64LE(93),
            shape: bytes.readBigUInt64LE(101),
          });
      }
      return { fills, routes, menus, sources, indexes };
    };
    const events = decode(tx.meta),
      preview = decode({ err: sim.err, logMessages: sim.logs });
    if (tx.meta.err === null && !label.startsWith("maker reprice")) {
      assert.equal(events.routes.length, 1);
      const r = events.routes[0],
        legs = r.legs.filter((l) => l.lots > 0n);
      assert.equal(
        r.lots,
        legs.reduce((s, l) => s + l.lots, 0n),
      );
      assert.equal(
        r.gross,
        legs.reduce((s, l) => s + l.gross, 0n),
      );
      assert.equal(r.fee, (r.gross + 4999n) / 5000n);
      assert.equal(r.net, r.buy ? r.gross + r.fee : r.gross - r.fee);
      assert.equal(events.fills.length, 1 + legs.length);
      for (const m of events.menus) {
        assert.equal(m.nonce, r.nonce);
        for (const [i, l] of r.legs.entries()) {
          assert.equal(m.lots[i], l.lots);
          assert.equal(m.gross[i], l.gross);
        }
      }
      for (const source of events.sources) {
        const l = r.legs.find((l) => l.maker === source.maker)!;
        assert(l);
        assert.equal(source.nonce, r.nonce);
        assert.equal(source.sequence, l.priceSequence);
        assert.equal(source.shape, l.structuralEpoch);
      }
      if (label === "signed before live repricing")
        assert.notDeepEqual(
          r.legs.map((l) => l.lots),
          preview.routes[0].legs.map((l) => l.lots),
        );
    }
    const { accountKeys: keys, header } = tx.transaction.message;
    const writable = keys.filter(
      (_: string, i: number) =>
        i < header.numRequiredSignatures - header.numReadonlySignedAccounts ||
        (i >= header.numRequiredSignatures &&
          i < keys.length - header.numReadonlyUnsignedAccounts),
    );
    const meters: Record<string, number> = {};
    let meter = "";
    for (const l of tx.meta.logMessages) {
      if (l.startsWith("Program log: R025 ")) meter = l.slice(18);
      else if (meter) {
        const hit = /^Program consumption: (\d+) units remaining/.exec(l);
        if (hit) meters[meter] = Number(hit[1]);
        meter = "";
      }
    }
    const names: Record<string, string> = {};
    if (sub === "fills/native") {
      const ix = tx.transaction.message.instructions[0],
        r = events.routes[0];
      for (const [i, role] of [
        [8, "market fee lane"],
        [9, "domain cash ledger"],
        [10, "trader margin"],
        [11, "trader record"],
        [12, "isolated trader position"],
      ] as const)
        names[keys[ix.accounts[i]]] = role;
      for (const l of r.legs) {
        const id = Buffer.alloc(4);
        id.writeUInt32LE(l.maker);
        const market = Buffer.alloc(4);
        market.writeUInt32LE(r.market);
        const pda = async (seeds: Uint8Array[]) =>
          (
            await getProgramDerivedAddress({
              programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
              seeds,
            })
          )[0];
        const position = Buffer.from(getAddressEncoder().encode(l.position));
        names[l.position] = "maker " + l.maker + " position";
        names[
          await pda([Buffer.from("maker_cap"), id, market, Buffer.alloc(2)])
        ] = "maker " + l.maker + " lane";
        names[await pda([Buffer.from("exec"), position])] =
          "maker " + l.maker + " record";
        const shard = await isolatedPositionShard(
          l.position,
          r.market,
          32,
          r.schema,
        );
        names[
          await riskPageAddress({
            market: r.market,
            shard,
            side: "short",
            index: 0n,
          })
        ] = "short page shard " + shard;
      }
      const shard = await isolatedPositionShard(
        r.trader,
        r.market,
        32,
        r.schema,
      );
      names[
        await riskPageAddress({
          market: r.market,
          shard,
          side: "long",
          index: -1n,
        })
      ] = "long page shard " + shard;
      names[keys[0]] = "trader payer";
      assert(writable.every((k: string) => names[k]));
    }
    records.push({
      source: relative(root, join(dir, file)),
      label,
      signature,
      version,
      slot: tx.slot,
      err: tx.meta.err,
      simulationError: sim.err,
      fee: tx.meta.fee,
      cu: tx.meta.computeUnitsConsumed,
      bytes: wireBytes,
      total: keys.length,
      writable,
      writableRoles: names,
      readonly: keys.filter((k: string) => !writable.includes(k)),
      loaded: sim.loadedAccountsDataSize,
      meters,
      events: tx.meta.err ? null : events,
      revertedEvents: tx.meta.err ? events : null,
      preview: preview.routes.map((r) => ({
        gross: r.gross,
        legs: r.legs.map((l) => l.lots),
      })),
      producerCu: tx.meta.logMessages.filter((s: string) =>
        /^Program .* consumed \d+ of .* compute units$/.test(s),
      ),
    });
  }
}
assert(records.length >= 24);
writeFileSync(
  join(root, "research-audit.json"),
  JSON.stringify(records, (_, x) => (typeof x === "bigint" ? x.toString() : x)),
);
console.log(root, records.length, "finalized observations");
