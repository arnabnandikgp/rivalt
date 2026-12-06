/** Research-only v1 instruction builders and state assertions against funded clearing accounts. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import {
  address,
  getAddressEncoder,
  getAddressDecoder,
  type Address,
  type Instruction,
} from "@solana/kit";
import {
  getCreateAccountInstruction,
  SYSTEM_PROGRAM_ADDRESS,
} from "@solana-program/system";
import * as v from "@rivalt/sdk/v03";
import * as maker from "@rivalt/sdk/v03-maker";
import {
  getV03MarginDecoder,
  getV03IsolatedDecoder,
  riskPageAddress,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { fixtureKey } from "./harness.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";

const key = (k: Address) => Buffer.from(getAddressEncoder().encode(k));
const tag = (name: string) =>
  createHash("sha256")
    .update("global:" + name)
    .digest()
    .subarray(0, 8);
const word = (z: bigint | number) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(BigInt(z));
  return b;
};
const count = (n: number) => {
  const b = Buffer.alloc(4);
  b.writeUInt32LE(n);
  return b;
};
export function menuInstruction(
  ix: Instruction,
  gross: bigint,
  generations: bigint[],
  vectors: number[][],
  extra: Address[] = [],
): Instruction {
  assert.deepEqual(Buffer.from(ix.data!.slice(0, 8)), tag("execute_best"));
  return {
    ...ix,
    accounts: [
      ...ix.accounts!,
      ...extra
        .filter((k, i) => extra.indexOf(k) === i)
        .map((address) => ({ address, role: 0 as const })),
    ],
    data: Buffer.concat([
      tag("research_execute_menu"),
      Buffer.from(ix.data!.slice(8)),
      word(gross),
      count(generations.length),
      ...generations.map(word),
      count(vectors.length),
      ...vectors.flatMap((row) => {
        assert.equal(row.length, 3);
        return row.map(word);
      }),
    ]),
  };
}
const zero = Buffer.alloc(32);
export async function directed(
  x: SettlementHarness,
  cross: Address,
  record: Address,
  fees: Address,
  pages: RiskPage[],
) {
  const {
    makers,
    h,
    read,
    order,
    k,
    e,
    governance,
    owner,
    ledger,
    vault,
    token,
  } = x;
  const producer = address(process.env.R02_LIVE_PROGRAM!);
  const code = getAddressDecoder().decode(
    (await read(producer)).subarray(4, 36),
  );
  const hash = createHash("sha256")
    .update(await read(code))
    .digest();
  const pub = await fixtureKey("r025/real-maker-publication");
  const lane = makers[1];
  const surface = await Promise.all(
    makers.map((m) => k("r025", e(m.position))),
  );
  const expiry =
    BigInt(await x.main.rpc.call("getSlot", [{ commitment: "confirmed" }])) +
    15000n;
  function terms(family: number, shape = 1, cap = 4000n, until = expiry) {
    const triples =
      family === 1
        ? [1, 96, 97, 2, 192, 194, 0, 0, 0, 0, 0, 0]
        : Array(12).fill(0);
    return Buffer.concat([
      Buffer.from([family]),
      word(until),
      word(cap),
      ...triples.map(word),
      ...(family >= 2
        ? [key(producer), key(code), hash, key(pub.address)]
        : [zero, zero, zero, zero]),
      word(shape),
    ]);
  }
  const config = (
    i: number,
    family: number,
    generation?: number,
    shape = 1,
    cap = 4000n,
    until = expiry,
  ): Instruction => {
    const m = makers[i],
      init = generation === undefined;
    return {
      programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      accounts: [
        { address: m.signer.address, role: init ? 3 : 2 },
        { address: governance.address, role: 2 },
        { address: x.protocol, role: 0 },
        { address: m.registration, role: 0 },
        { address: m.lane, role: 0 },
        { address: surface[i], role: 1 },
        ...(init
          ? [{ address: SYSTEM_PROGRAM_ADDRESS, role: 0 as const }]
          : []),
      ],
      data: Buffer.concat([
        tag(init ? "research_enroll_surface" : "research_update_surface"),
        ...(init ? [] : [word(generation!)]),
        terms(family, shape, cap, until),
      ]),
    };
  };
  const publish = (
    op: number,
    seq: number,
    behavior = 0,
    anchor = 103,
  ): Instruction => ({
    programAddress: producer,
    accounts: [
      { address: lane.signer.address, role: 2 },
      { address: lane.signer.address, role: 0 },
      { address: pub.address, role: op === 4 ? 3 : 1 },
    ],
    data: Buffer.concat([
      Buffer.from([op]),
      word(anchor),
      word(10000),
      word(seq),
      Buffer.from([behavior]),
      Buffer.alloc(16),
      key(lane.position),
    ]),
  });
  await h.send(
    "R025 live publication",
    [
      getCreateAccountInstruction({
        payer: x.payer,
        newAccount: pub,
        space: 161n,
        lamports: await h.rent(161),
        programAddress: producer,
      }),
      publish(4, 0),
    ],
    [lane.signer, pub],
  );
  await h.send(
    "R025 sparse and independent enrollment",
    [config(0, 1), config(1, 2)],
    [makers[0].signer, lane.signer, governance],
  );
  const mPages = pages.slice(1);
  const r03 = process.env.R03_LOCAL ? await import("./r03-accrual.js") : undefined;
  const keys = [
    ...(r03 ? await r03.shardKeys(x) : []),
    cross,
    record,
    fees,
    ledger,
    vault,
    ...makers.flatMap((m) => [m.lane, m.position, m.record]),
    ...(await Promise.all(mPages.map(riskPageAddress))),
  ];
  const snap = () => Promise.all(keys.map(read));
  const state = async () => ({
    trader: getV03MarginDecoder(clearingSchema).decode(await read(cross)),
    ledger: r03 ? await r03.effective(x) : v.getCashLedgerDecoder().decode(await read(ledger)),
    physical: await token(vault),
    positions: await Promise.all(
      makers.map(async (m) =>
        getV03IsolatedDecoder(clearingSchema).decode(await read(m.position)),
      ),
    ),
    lanes: await Promise.all(
      makers.map(async (m) =>
        v.getMakerLaneDecoder().decode(await read(m.lane)),
      ),
    ),
  });
  const rows: unknown[] = [];
  const all = [surface[0], surface[1], producer, code, pub.address];
  const build = async (
    buy: boolean,
    q: number,
    gens: bigint[],
    vectors: number[][],
    extra: Address[],
    bound = 10000n,
  ) =>
    menuInstruction(
      await order(buy, BigInt(q), buy ? 10000n : 1n, undefined, true, mPages),
      buy ? bound : 1n,
      gens,
      vectors,
      extra,
    );
  const reject = async (label: string, ix: Instruction[], reason: number) => {
    const before = await snap();
    await h.send("route R025 " + label, ix, [owner], reason);
    assert.deepEqual(await snap(), before, label);
    rows.push({
      label,
      reason,
      unchanged: keys.length,
      accounts: keys,
      sha256: before.map((bytes) =>
        createHash("sha256").update(bytes).digest("hex"),
      ),
    });
  };
  const commit = async (
    label: string,
    ix: Instruction,
    buy: boolean,
    lots: number[],
    prices: number[],
  ) => {
    const before = await state();
    await h.send("route R025 " + label, [ix], [owner]);
    const after = await state();
    const delta = (buy ? 1n : -1n) * BigInt(lots.reduce((a, b) => a + b));
    const gross = lots.reduce((s, q, i) => s + BigInt(q * prices[i]), 0n),
      fee = (gross + 4999n) / 5000n;
    const old = before.trader.slots.find((s) => s.market === 0),
      cur = after.trader.slots.find((s) => s.market === 0)!;
    assert.equal(cur.q - (old?.q ?? 0n), delta);
    const marked = (s: {
      q: bigint;
      basis: bigint;
      trading: bigint;
      funding: bigint;
      checkpoint: bigint;
    }) =>
      s.q * 100n * quoteUnits.perAtom -
      s.basis +
      s.trading +
      s.funding +
      s.checkpoint;
    const change = marked(cur) - (old ? marked(old) : 0n);
    assert.equal(
      change,
      delta * 100n * quoteUnits.perAtom -
        (buy ? 1n : -1n) * gross * quoteUnits.perAtom,
    );
    let claims = change;
    for (let i = 0; i < makers.length; i++) {
      const old = before.positions[i],
        cur = after.positions[i],
        side = buy ? "consumedAsk" : "consumedBid";
      assert.equal(cur.core.q - old.core.q, (buy ? -1n : 1n) * BigInt(lots[i]));
      assert.equal(cur.cash, old.cash);
      assert.equal(
        after.lanes[i][side] - before.lanes[i][side],
        BigInt(lots[i]),
      );
      claims += marked(cur.core) - marked(old.core);
    }
    assert.equal(claims, 0n);
    assert.equal(after.trader.cash, before.trader.cash - fee);
    assert.equal(after.ledger.activeAtoms, before.ledger.activeAtoms - fee);
    assert.equal(after.ledger.feeAtoms, before.ledger.feeAtoms + fee);
    assert.equal(after.physical, before.physical);
    assert.equal(after.ledger.settlementAtoms, before.ledger.settlementAtoms);
    rows.push({ label, before, after, gross, fee, lots, prices });
    writeFileSync(x.dir + "/research-states.json", x.serialized(rows));
  };
  // All three nominees are authenticated. This vector forces two actual counterparties.
  const open = await build(true, 2, [0n, 0n, 0n], [[1, 1, 0]], []);
  if (r03) {
    const shard = (await r03.shardKeys(x)).find(address=>address!==open.accounts![8].address)!;
    await reject("wrong funded accrual shard", [{...open, accounts:open.accounts!.map((meta,i)=>i===8?{...meta,address:shard}:meta)}],6013);
  }
  await reject(
    "rollback after first instruction committed",
    [open, open],
    6025,
  );
  await commit("binding two-leg cross", open, true, [1, 1, 0], [98, 99, 0]);
  if (process.env.R02_PAIRED)
    await (await import("./r02-stateful-fork.js")).capture(x, mPages, cross);
  await reject("replayed order", [open], 6025);
  await reject(
    "duplicate allocation vector",
    [
      await build(
        true,
        2,
        [0n, 0n, 0n],
        [
          [1, 1, 0],
          [1, 1, 0],
        ],
        [],
      ),
    ],
    6025,
  );
  await reject(
    "substituted surface identity",
    [await build(true, 1, [1n, 0n, 0n], [[1, 0, 0]], [surface[1]])],
    6014,
  );
  const isolatedPages = pages.filter((p) => p.side !== "long");
  const shortCoverage = menuInstruction(
    await order(true, 2n, 250n, undefined, false, isolatedPages),
    250n,
    [0n, 0n, 0n],
    [
      [1, 1, 0],
      [0, 1, 1],
    ],
  );
  await reject(
    "missing trader destination despite second feasible vector",
    [shortCoverage],
    6022,
  );
  await reject(
    "gross ceiling",
    [await build(true, 2, [1n, 1n, 0n], [[1, 1, 0]], all, 100n)],
    6026,
  );
  const ask = Number((await state()).lanes[1].consumedAsk) + 104;
  await commit(
    "sparse plus batched CPI",
    await build(true, 2, [1n, 1n, 0n], [[1, 1, 0]], all),
    true,
    [1, 1, 0],
    [97, ask, 0],
  );
  // Q=2 asks for one and two lots from the same live producer. Compare one batch
  // with two scalar invocations over repeated, state-changing round trips.
  async function repeatLive(generation: bigint, family: string) {
    for (let k = 0; k < 3; k++)
      for (const buy of [true, false]) {
        const l = (await state()).lanes[1],
          price = buy
            ? 104 + Number(l.consumedAsk)
            : 102 - Number(l.consumedBid);
        await commit(
          family + " two points " + k + " " + (buy ? "buy" : "sell"),
          await build(
            buy,
            2,
            [1n, generation, 0n],
            [
              [1, 1, 0],
              [0, 2, 0],
            ],
            all,
          ),
          buy,
          [1, 1, 0],
          [buy ? 97 : 96, price, 0],
        );
      }
  }
  if (process.env.R02_PAIRED) await repeatLive(1n, "batched");
  await h.send(
    "R025 switch to scalar",
    [config(1, 3, 1)],
    [governance, lane.signer],
  );
  await reject(
    "individual stale surface generation",
    [await build(true, 2, [1n, 1n, 0n], [[1, 1, 0]], all)],
    6014,
  );
  const bid = 102 - Number((await state()).lanes[1].consumedBid);
  await commit(
    "scalar and sparse reduction",
    await build(false, 2, [1n, 2n, 0n], [[1, 1, 0]], all),
    false,
    [1, 1, 0],
    [96, bid, 0],
  );
  if (process.env.R02_PAIRED) await repeatLive(2n, "scalar");
  // One unavailable vector does not defeat an available nominated alternative.
  await h.send(
    "R025 cap sparse depth",
    [config(0, 1, 1, 1, 2n)],
    [governance, makers[0].signer],
  );
  await commit(
    "capacity unavailable fallback",
    await build(
      true,
      1,
      [2n, 0n, 0n],
      [
        [1, 0, 0],
        [0, 0, 1],
      ],
      [surface[0]],
    ),
    true,
    [0, 0, 1],
    [0, 0, 104],
  );
  // Crossing through zero restores no extra cash. Each maker closes at its own price.
  await commit(
    "cross reversal",
    await build(false, 5, [0n, 0n, 0n], [[4, 0, 1]], []),
    false,
    [4, 0, 1],
    [98, 0, 104],
  );
  await (
    await import("./r02-stateful-reprice.js")
  ).race(x, cross, record, mPages);
  if (process.env.R02_PAIRED) {
    const used = Number((await state()).lanes[2].consumedAsk);
    const avg = 91 + (used - 3) * 2 + 1;
    await commit(
      "binding spline at consumed depth",
      await build(true, 2, [0n, 0n, 0n], [[0, 0, 2]], []),
      true,
      [0, 0, 2],
      [0, 0, avg],
    );
    // The scalar producer's 64-lot book cannot quote the entire order after prior consumption.
    // A fully funded counterparty can. The producer's Unavailable is a successful response.
    await h.send(
      "fund cross for sixty-four lot test",
      [x.moveDeposit(owner, x.wallet, cross, 2000n)],
      [owner],
    );
    const choose = async () =>
      menuInstruction(
        await order(true, 64n, 10000n, undefined, true, mPages, { fee: 2n }),
        10000n,
        [0n, 2n, 0n],
        [
          [0, 64, 0],
          [64, 0, 0],
        ],
        [surface[1], producer, code, pub.address],
      );
    await commit(
      "structured unavailable alternative",
      await choose(),
      true,
      [64, 0, 0],
      [98, 0, 0],
    );
  }
  for (const [behavior, generation, reason] of [
    [2, 3, 6014],
    [1, 4, 46],
  ]) {
    await h.send(
      "R025 publish response mode " + behavior,
      [
        publish(5, generation - 2, behavior),
        config(1, 2, generation - 1, generation - 1),
      ],
      [governance, lane.signer],
    );
    await reject(
      "producer mode " + behavior,
      [
        await build(
          true,
          2,
          [0n, BigInt(generation), 0n],
          [
            [1, 1, 0],
            [0, 0, 2],
          ],
          [surface[1], producer, code, pub.address],
        ),
      ],
      reason,
    );
  }
  if (process.env.R02_EXITS === "1") {
    await (await import("./r02-stateful-exits.js")).independentExits(x, producer);
  }
  await h.send(
    "R025 revoke sparse",
    [config(0, 0, 2)],
    [governance, makers[0].signer],
  );
  await reject(
    "revoked maker",
    [await build(true, 1, [3n, 0n, 0n], [[1, 0, 0]], [surface[0]])],
    6026,
  );
  if (process.env.R02_PAIRED) {
    await (
      await import("./r02-stateful-reprice.js")
    ).missingWinnerPage(x, pages);
    const now = Number(
      await x.main.rpc.call("getSlot", [{ commitment: "confirmed" }]),
    );
    await h.send(
      "R025 short publication window",
      [config(0, 1, 3, 1, 4000n, BigInt(now + 18))],
      [governance, makers[0].signer],
    );
    while (
      Number(await x.main.rpc.call("getSlot", [{ commitment: "confirmed" }])) <=
      now + 19
    )
      await new Promise((resolve) => setTimeout(resolve, 200));
    await reject(
      "expired sparse publication",
      [await build(true, 1, [4n, 0n, 0n], [[1, 0, 0]], [surface[0]])],
      6026,
    );
  }
  writeFileSync(x.dir + "/research-states.json", x.serialized(rows));
}
