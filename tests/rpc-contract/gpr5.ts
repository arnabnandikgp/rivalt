/** Two physical shards, a certified first cell per shard, and three explicit rows. */
import assert from "node:assert/strict";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import { riskPageAddress, type RiskPage } from "@rivalt/sdk/v03-preparation";
import * as v from "@rivalt/sdk/v03";
import { getV03IsolatedDecoder } from "./gpr3-layout.js";
import type { Inputs } from "./gpr4.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { MarketFixture } from "./v03-takeover-fixture.js";
import { getTransferSolInstruction } from "@solana-program/system";
import { getInitializeOrderPageInstruction } from "@rivalt/sdk/unified";
import {
  buildPackedPlacement,
  buildPackedCancellation,
  packedOrderId,
  packedOrderAddress,
  packedOrder,
  decodeOrderPage,
} from "@rivalt/sdk/packed-orders";
import { quoteUnits } from "./v03-profile.js";

const unit = quoteUnits.perAtom;
const write = (address: Address) => ({ address, role: AccountRole.WRITABLE });
type Actor = MarketFixture["A"];
const short = (market: number, shard: number): RiskPage => ({
  market,
  shard,
  index: 0n,
  side: "short",
});
const omit = (ix: Instruction, key: Address) => ({
  ...ix,
  accounts: ix.accounts!.filter((x) => x.address !== key),
});

function trade(
  c: SettlementHarness,
  f: MarketFixture,
  actor: Actor,
  amount: bigint,
  price: bigint,
  buy = false,
) {
  const { id, maker } = f;
  const pages = [...new Set([actor.shard, maker.shard])].map((s) =>
    short(id, s),
  );
  return c.order(
    buy,
    amount,
    amount * price + (buy ? 1n : -1n),
    [amount],
    false,
    pages,
    {
      nominees: [maker],
      traderSigner: actor.signer,
      marketId: id,
      isolatedMargin: actor.margin,
      isolatedPosition: actor.position,
      fee: 1n,
    },
  );
}

export async function openGroups(
  c: SettlementHarness,
  f: MarketFixture,
  users: Actor[],
  batch: Inputs["batch"],
) {
  for (const s of [0, 1]) {
    const page = short(f.id, s);
    if (!(await c.h.read(await riskPageAddress(page)))) await c.prepare(page);
  }
  for (const [index, price] of [118n, 122n].entries()) {
    const group = users.slice(
      (index * users.length) / 2,
      ((index + 1) * users.length) / 2,
    );
    const offers: Parameters<Inputs["batch"]>[1] = [];
    for (let i = 0; i < group.length; i += 24)
      offers.push(
        ...(await Promise.all(
          group.slice(i, i + 24).map(async (u, j) => ({
            payer: u.signer,
            signers: [],
            ixs: [await trade(c, f, u, 1n + BigInt(j % 2), price)],
          })),
        )),
      );
    await f.reprice(price);
    await batch("entry" + price, offers);
  }
  // Every remaining lot of the maker has entry 120, and its matched
  // closes at 86 and 154 exactly cancel the realized trading amounts.
  for (const [trader, p] of [
    [f.B, 86n],
    [f.C, 154n],
  ] as const) {
    await f.reprice(p);
    await f.send(
      "open exception " + p,
      [await trade(c, f, trader, 1n, p)],
      [trader.signer],
    );
  }
  await f.refresh(90n);
  // An order-bearing short leaves the collective cell. Its held capital
  // and exposure remain real and the exception must be accounted for.
  const u = users[0];
  const route = await c.order(true, 1n, 101n, undefined, false, [], {
    marketId: f.id,
    nominees: [f.maker],
    isolatedMargin: u.margin,
    isolatedPosition: u.position,
    traderSigner: u.signer,
  });
  const { intent } = v
    .getExecuteBestInstructionDataDecoder()
    .decode(route.data!);
  const id = packedOrderId(intent.expectedMarginSequence, 0);
  const page = await packedOrderAddress(u.margin, u.position, id);
  const place = await buildPackedPlacement(
    {
      ...f.input(u),
      id,
      route: intent,
      signing: await c.k("sign", c.e(c.domain)),
      signer: u.signer,
      revision: 0n,
      terms: {
        explicit: false,
        reduceOnly: true,
        partial: false,
        trigger: 1,
        triggerPrice: 100_000_000n,
        limitPrice: 100_000_000n,
      },
    },
    { traderPosition: u.position, pages: [short(f.id, u.shard)] },
  );
  await f.send(
    "fund order rent and reserve one short",
    [
      getTransferSolInstruction({
        source: c.payer,
        destination: u.signer.address,
        amount: 55_000_000n,
      }),
      getInitializeOrderPageInstruction({
        signer: u.signer,
        margin: u.margin,
        position: u.position,
        page,
        number: 0,
        readonlyWitnesses: [],
      }),
      place,
    ],
    [u.signer],
  );
  assert.equal(
    packedOrder(await decodeOrderPage(page, await c.read(page)), id).status,
    1,
  );
  return id;
}

export async function combine(
  c: SettlementHarness,
  f: MarketFixture,
  params: Inputs,
) {
  const { orderId } = params;
  assert(orderId !== undefined);
  const { id, maker, A, B, C, send } = f;
  const { evidence, users, principal, partial, fee, n, sweep, lane } = params;
  const pages = await Promise.all(
    [0, 1].map((shard) => riskPageAddress(short(id, shard))),
  );
  const ip = async (a: Address) =>
    getV03IsolatedDecoder(7).decode(await c.read(a));
  const rec = async (a: Address) =>
    v.getExecutionRecordDecoder().decode(await c.read(a));
  const raw = (b: Buffer, i: number) =>
    (b.readBigInt64LE(i + 8) << 64n) + b.readBigUInt64LE(i);
  const signed = (b: Buffer, i: number) => {
    const amount = raw(b, i);
    assert.equal(amount % unit, 0n);
    return amount / unit;
  };
  const terms = async () => {
    const data = Buffer.from(await c.read(evidence));
    return Array.from({ length: 6 }, (_, i) =>
      signed(data, data.length - 96 + i * 16),
    );
  };
  const cells = async () =>
    Promise.all(
      pages.map(async (key) => {
        const b = Buffer.from(await c.read(key));
        return [
          BigInt(b.readUInt32LE(41)),
          b.readBigUInt64LE(45),
          raw(b, 53),
          signed(b, 69),
          signed(b, 85),
        ];
      }),
    );
  const ordered = users[0];
  assert.equal((await rec(ordered.record)).indexed, 2);
  const add = [
    maker.position,
    maker.record,
    B.position,
    B.record,
    C.position,
    C.record,
    evidence,
    ...pages,
  ];
  const seal = {
    ...params.seal,
    accounts: [
      ...params.seal.accounts!.filter((x) => !add.includes(x.address)),
      ...add.map(write),
    ],
  };
  await send("sweep available insurance", [sweep]);
  const pre = await f.cl(),
    vault = await c.token(c.vault);
  await f.refresh(88n);
  const unchanged = await c.read(ordered.position);
  await send("reserved member cannot be skipped", [seal], [], 6012);
  assert.deepEqual(await c.read(ordered.position), unchanged);
  const cancel = await buildPackedCancellation(
    { ...f.input(ordered), signer: ordered.signer, id: orderId, revision: 1n },
    { traderPosition: ordered.position, pages: [short(id, ordered.shard)] },
  );
  await send("owner removes reservation", [cancel], [ordered.signer]);
  assert.equal((await rec(ordered.record)).indexed, 1);
  const before = await cells();
  assert.equal(before[0][2] + before[1][2], (-3n * n) / 4n);
  const cold = await c.read(ordered.position);
  await send("require both short shards", [omit(seal, pages[1])], [], 6022);
  await send(
    "reject incomplete residual set",
    [omit(seal, maker.record)],
    [],
    6012,
  );
  await send(
    "cannot double count grouped member",
    [
      {
        ...seal,
        accounts: [
          ...seal.accounts,
          write(users[0].record),
          write(users[0].position),
        ],
      },
    ],
    [],
    6012,
  );
  await send("rollback group and exact rows", [seal, sweep], [], 6009);
  assert.deepEqual(await cells(), before);
  await send("hybrid transfer and seal", [seal]);
  const after = await cells();
  assert.equal(after[0][2] + after[1][2], (-3n * n) / 4n - 1n);
  const post = await f.cl();
  assert.deepEqual(await c.read(users[0].position), cold);
  assert.equal((await ip(A.position)).core.q, 0n);
  assert.equal((await ip(lane.receiverPosition)).core.q, n);
  assert.equal(pre.activeAtoms - post.activeAtoms, principal + 2n);
  assert.equal(post.settlementAtoms - pre.settlementAtoms, 16n * n + 1n);
  assert.equal(await c.token(c.vault), vault + partial);
  const holder = await ip(maker.position);
  const losing = await ip(B.position),
    winning = await ip(C.position);
  assert.deepEqual(
    [losing.cash, losing.core.trading, losing.core.basis],
    [143n, 0n, -88n * unit],
  );
  assert.deepEqual(
    [winning.cash, winning.core.trading, winning.core.basis],
    [56n, 33n * unit, -88n * unit],
  );
  assert.deepEqual(
    [holder.core.q, holder.core.trading],
    [2n - n / 4n, (n / 4n - 2n) * 16n * unit],
  );
  assert.equal((await rec(C.record)).offset, 0);
  const book = await terms();
  assert.deepEqual(book, [
    88n,
    0n,
    32n * n + 2n,
    16n * n + 1n,
    24n * n,
    12n * n,
  ]);
  const touch = (u: Actor) => {
    const ix = v.getCollectLossInstruction({ ...f.input(u), signer: c.payer });
    return {
      ...ix,
      accounts: [
        ...ix.accounts,
        write(u.position),
        write(pages[u.shard]),
        write(evidence),
      ],
    };
  };
  const u = users[0];
  await f.reprice(88n);
  const close = () => trade(c, f, u, 1n, 88n, true);
  await send(
    "require projection before trade",
    [await close()],
    [u.signer],
    6023,
  );
  await send("project first member", [touch(u)]);
  await send("no repeated assignment", [touch(u)], [], 6023);
  await params.batch(
    "assign",
    users
      .slice(1)
      .map((x) => ({ payer: c.payer, signers: [], ixs: [touch(x)] })),
  );
  assert.deepEqual(await cells(), after);
  for (let j = 0; j < users.length; j += 64) {
    const rows = await c.main.rpc.call("getMultipleAccounts", [
      users.slice(j, j + 64).map((x) => x.position),
      { commitment: "confirmed", encoding: "base64" },
    ]);
    for (const [k, r] of rows.value.entries()) {
      const x = getV03IsolatedDecoder(7).decode(
        Buffer.from(r.data[0], "base64"),
      );
      const q = 1n + BigInt((j + k) % 2);
      assert.deepEqual(
        [x.core.q, x.core.basis, x.core.trading, x.cash],
        [
          -q,
          -88n * q * unit,
          q * (j + k < users.length / 2 ? 15n : 17n) * unit,
          41n,
        ],
      );
    }
  }
  assert.deepEqual(await terms(), [...book.slice(0, 4), 0n, 0n]);
  await f.reprice(88n);
  await send("close one of the projected shorts", [await close()], [u.signer]);
  const pay = await f.pay(u, 15n);
  const award = { ...pay, accounts: [...pay.accounts!, write(evidence)] };
  await send("pay assigned claim", [award], [u.signer]);
  assert.equal((await ip(u.position)).cash, 55n);
  assert.equal(
    (await f.cl()).settlementAtoms - pre.settlementAtoms,
    16n * n - 14n,
  );
  assert.equal((await ip(maker.position)).core.q, 1n - n / 4n);
  return {
    kind: "hybrid",
    principal,
    partial,
    fee,
    n,
    cutoff: 88n,
    book,
    before,
    after,
    pre,
    post,
    end: await terms(),
    held: (await f.cl()).settlementAtoms - pre.settlementAtoms,
    makerLots: (await ip(maker.position)).core.q,
    shards: users.map((x) => x.shard).join(""),
  };
}
