/** Identical long-side books on unmodified release, GPR5 and GPR6. */
import assert from "node:assert/strict";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import {
  riskPageAddress,
  type RiskPage,
  getV03MarketRiskEntryDecoder,
} from "@rivalt/sdk/v03-preparation";
import * as v from "@rivalt/sdk/v03";
import { getV03IsolatedDecoder } from "./gpr3-layout.js";
import type { Inputs } from "./gpr4.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { MarketFixture } from "./v03-takeover-fixture.js";
import { quoteUnits } from "./v03-profile.js";

type Actor = MarketFixture["A"];
const unit = quoteUnits.perAtom;
const write = (address: Address) => ({ address, role: AccountRole.WRITABLE });
const long = (market: number, shard: number): RiskPage => ({
  market,
  shard,
  index: 0n,
  side: "long",
});
function trade(
  c: SettlementHarness,
  f: MarketFixture,
  u: Actor,
  q: bigint,
  p: bigint,
  buy = true,
) {
  return c.order(
    buy,
    q,
    q * p + (buy ? 1n : -1n),
    [q],
    false,
    [long(f.id, u.shard), { ...long(f.id, f.maker.shard), side: "short" }],
    {
      nominees: [f.maker],
      marketId: f.id,
      traderSigner: u.signer,
      isolatedMargin: u.margin,
      isolatedPosition: u.position,
      fee: 1n,
    },
  );
}

export async function openLosses(
  c: SettlementHarness,
  f: MarketFixture,
  users: Actor[],
  batch: Inputs["batch"],
) {
  for (const shard of [0, 1]) {
    const page = long(f.id, shard);
    if (!(await c.h.read(await riskPageAddress(page)))) await c.prepare(page);
  }
  for (const [half, price] of [118n, 122n].entries()) {
    const group = users.slice(
      (half * users.length) / 2,
      ((half + 1) * users.length) / 2,
    );
    const offers: Parameters<Inputs["batch"]>[1] = [];
    for (let i = 0; i < group.length; i += 24) {
      offers.push(
        ...(await Promise.all(
          group.slice(i, i + 24).map(async (u, j) => ({
            payer: u.signer,
            signers: [],
            ixs: [await trade(c, f, u, 1n + BigInt(j % 2), price)],
          })),
        )),
      );
    }
    await f.reprice(price);
    await batch("long" + price, offers);
  }
  await f.refresh(90n);
}

export async function measure(
  c: SettlementHarness,
  f: MarketFixture,
  args: Inputs,
  mode: string,
  insured: Instruction,
) {
  const {
    users,
    n,
    principal,
    partial,
    fee,
    lane,
    evidence,
    seal,
    sweep,
    funds,
  } = args;
  const { id, A, B, maker, send, keys } = f;
  const ip = async (a: Address) =>
    getV03IsolatedDecoder(7).decode(await c.read(a));
  const pages = await Promise.all(
    [0, 1].map((i) => riskPageAddress(long(id, i))),
  );
  const risk = f.input(A).risk;
  const hold = async () =>
    getV03MarketRiskEntryDecoder(7).decode(await c.read(risk)).settlementStatus;
  const free = async () =>
    v.getSettlementShardDecoder().decode(await c.read(f.settlement))
      .poolSubatoms;
  const i128 = (b: Buffer, i: number, scale = unit) => {
    const x = (b.readBigInt64LE(i + 8) << 64n) + b.readBigUInt64LE(i);
    assert.equal(x % scale, 0n);
    return x / scale;
  };
  const cells = async () =>
    Promise.all(
      pages.map(async (page) => {
        const b = Buffer.from(await c.read(page));
        const off = 41 + 3 * 60;
        return [
          BigInt(b.readUInt32LE(off)),
          b.readBigUInt64LE(off + 4),
          i128(b, off + 12, 1n),
          i128(b, off + 28),
          i128(b, off + 44),
        ];
      }),
    );
  const rows = async (mark: bigint) => {
    for (let j = 0; j < users.length; j += 60) {
      const res = await c.main.rpc.call("getMultipleAccounts", [
        users.slice(j, j + 60).map((u) => u.position),
        { commitment: "confirmed", encoding: "base64" },
      ]);
      for (const [k, r] of res.value.entries()) {
        const x = getV03IsolatedDecoder(7).decode(
          Buffer.from(r.data[0], "base64"),
        );
        const q = 1n + BigInt((j + k) % 2),
          entry = j + k < users.length / 2 ? 118n : 122n;
        assert.deepEqual(
          [x.core.q, x.core.basis, x.core.trading, x.core.funding, x.cash],
          [q, q * mark * unit, 0n, 0n, q * (41n - entry + mark)],
        );
      }
    }
  };
  const touch = (u: Actor) => {
    const ix = v.getCollectLossInstruction({ ...f.input(u), signer: c.payer });
    return {
      ...ix,
      accounts: [
        ...ix.accounts,
        write(u.position),
        write(pages[u.shard]),
        mode === "lazy"
          ? { address: evidence, role: AccountRole.READONLY }
          : write(f.settlement),
      ],
    };
  };
  const batch = (name: string, list: Actor[]) =>
    args.batch(
      name,
      list.map((u) => ({ payer: c.payer, signers: [], ixs: [touch(u)] })),
    );
  const before = await cells();
  const add = (a: bigint[][], i: number) => a.reduce((s, r) => s + r[i], 0n);
  assert.deepEqual(
    [0, 2, 3, 4].map((i) => add(before, i)),
    [BigInt(users.length), n, 79n * n, 41n * n],
  );
  await send("sweep earned insurance", [sweep]);
  const pre = await f.cl(),
    vault = await c.token(c.vault),
    insurance = await c.token(funds.insuranceVault);
  const common = {
    mode,
    n,
    principal,
    partial,
    fee,
    before,
    shards: users.map((u) => u.shard).join(""),
    vault,
    insurance,
  };
  assert.equal(await hold(), 1);
  assert.equal(await free(), 0n);
  if (mode === "release") {
    await batch("collect90", users);
    await rows(90n);
    const interim = await cells();
    assert.equal(await free(), 30n * n * unit);
    await f.refresh(88n);
    await batch("collect88", users);
    await rows(88n);
    const after = await cells();
    const post = await f.cl();
    assert.equal(pre.activeAtoms - post.activeAtoms, 32n * n);
    assert.equal(post.settlementAtoms - pre.settlementAtoms, 32n * n);
    assert.equal(await free(), 32n * n * unit);
    await send("insurance still insufficient", [insured], [], 6037);
    assert.equal((await ip(A.position)).core.q, n);
    assert.equal(await c.token(c.vault), vault);
    assert.equal(await hold(), 1);
    return {
      ...common,
      interim,
      after,
      collected: 32n * n,
      held: await hold(),
    };
  }
  const needed = [
    ...new Set([...pages, keys[3], maker.record, maker.position, evidence]),
  ];
  const ix = {
    ...seal,
    accounts: [
      ...seal.accounts!.filter(
        (a) => a.address !== keys[1] && !needed.includes(a.address),
      ),
      ...needed.map(write),
    ],
  };
  const snapshots = () =>
    Promise.all(
      [
        ...pages,
        A.position,
        maker.position,
        lane.receiverPosition,
        evidence,
        c.vault,
        funds.insuranceVault,
        risk,
        f.settlement,
        f.input(A).ledger,
      ].map((k) => c.read(k)),
    );
  await f.refresh(88n);
  let raw = await snapshots();
  if (mode === "previous") {
    await send("GPR5 declines uncovered open rows", [ix], [], 6012);
    assert.deepEqual(await snapshots(), raw);
    return { ...common, after: await cells(), held: await hold() };
  }
  assert.equal(mode, "lazy");
  const u = users[0];
  const cold = await c.read(u.position);
  if (users.length >= 4096) {
    const missing = {
      ...ix,
      accounts: ix.accounts.filter((a) => a.address !== pages[1]),
    };
    await send("refuse incomplete debit cells", [missing], [], 6022);
    assert.deepEqual(await snapshots(), raw);
    await f.refresh(87n);
    const outside = await snapshots();
    await send("refuse mark outside certified band", [ix], [], 6012);
    assert.deepEqual(await snapshots(), outside);
    await f.refresh(88n);
    raw = await snapshots();
  }
  await send("rollback entire loss seal", [ix, sweep], [], 6009);
  assert.deepEqual(await snapshots(), raw);
  await send("collect two loss cells and transfer", [ix]);
  const after = await cells();
  const post = await f.cl();
  assert.equal(await hold(), 0);
  assert.equal(await free(), 0n);
  assert.equal((await ip(A.position)).core.q, 0n);
  assert.equal((await ip(lane.receiverPosition)).core.q, n);
  assert.equal((await ip(maker.position)).core.trading, 48n * n * unit);
  const debit = principal + 32n * n;
  assert.equal(pre.activeAtoms - post.activeAtoms, debit);
  assert.equal(post.settlementAtoms - pre.settlementAtoms, 48n * n);
  assert.equal(await c.token(c.vault), vault + partial);
  assert.equal(await c.token(funds.insuranceVault), insurance - partial);
  assert.deepEqual(await c.read(u.position), cold);
  const terms = async () => {
    const t = Buffer.from(await c.read(evidence));
    return Array.from({ length: 6 }, (_, i) => i128(t, t.length - 96 + 16 * i));
  };
  const book = await terms();
  assert.deepEqual(book, [88n, 0n, 64n * n, 48n * n, 0n, 0n]);
  for (const [s, row] of before.entries()) {
    assert.deepEqual(after[s], [
      row[0],
      2n,
      row[2],
      row[3],
      row[2] * 88n - row[3],
    ]);
  }
  await f.reprice(88n);
  await send(
    "old member must normalize before fill",
    [await trade(c, f, u, 1n, 88n, false)],
    [u.signer],
    6023,
  );
  const size = 2n * n,
    charge = (88n * size + 4999n) / 5000n;
  await send(
    "maker closes while old rows untouched",
    [await f.makeOrder(B, false, 88n, 88n * size - charge, size)],
    [B.signer],
  );
  const owner = { ...B, ...maker };
  const pay = await f.pay(owner, 48n * n);
  await send(
    "pay exclusive reserve before normalization",
    [{ ...pay, accounts: [...pay.accounts!, write(evidence)] }],
    [maker.signer],
  );
  assert.equal((await ip(maker.position)).cash, 108n * n);
  assert.equal((await f.cl()).settlementAtoms, pre.settlementAtoms);
  assert.deepEqual(await c.read(u.position), cold);
  await f.refresh(96n);
  const checkpoint = await f.cl();
  const oldRecord = await c.read(u.record);
  await send(
    "rollback duplicate projection pair",
    [touch(u), touch(u)],
    [],
    6023,
  );
  assert.deepEqual(await c.read(u.position), cold);
  assert.deepEqual(await c.read(u.record), oldRecord);
  assert.deepEqual(await cells(), after);
  await send("project first loss at frozen basis", [touch(u)]);
  await send("refuse duplicate projection", [touch(u)], [], 6023);
  await c.main.flush();
  await batch("project", users.slice(1).reverse());
  await rows(88n);
  assert.deepEqual(await cells(), after);
  assert.deepEqual(await f.cl(), checkpoint);
  assert.deepEqual(await terms(), book);
  assert.equal(await free(), 0n);
  assert.equal(await c.token(c.vault), vault + partial);
  return {
    ...common,
    after,
    debit,
    book,
    held: await hold(),
    paid: 48n * n,
    mark: 96n,
  };
}
