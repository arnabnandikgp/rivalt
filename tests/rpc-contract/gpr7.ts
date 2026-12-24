/** Mixed funded book on local release, GPR6 and disposable GPR7 images. */
import assert from "node:assert/strict";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import {
  riskPageAddress,
  type RiskPage,
  getV03MarketRiskEntryDecoder,
  getV03MarginDecoder,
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
const read = (address: Address) => ({ address, role: AccountRole.READONLY });
const page = (
  market: number,
  shard: number,
  side: RiskPage["side"],
): RiskPage => ({ market, shard, side, index: 0n });

function order(
  c: SettlementHarness,
  f: MarketFixture,
  u: Actor,
  buy: boolean,
  p: bigint,
  side: RiskPage["side"],
) {
  const coverage = [page(f.id, u.shard, side)];
  if (side === "long" || u.shard !== f.maker.shard)
    coverage.push(page(f.id, f.maker.shard, "short"));
  return c.order(buy, 1n, p + (buy ? 1n : -1n), [1n], false, coverage, {
    nominees: [f.maker],
    traderSigner: u.signer,
    marketId: f.id,
    isolatedMargin: u.margin,
    isolatedPosition: u.position,
    fee: 1n,
  });
}

export async function openMixed(
  c: SettlementHarness,
  f: MarketFixture,
  users: Actor[],
  batch: Inputs["batch"],
  cross: Address,
) {
  const { maker, id, C, send } = f;
  for (const side of ["long", "short"] as const)
    for (const s of [0, 1]) {
      const dest = page(id, s, side);
      if (!(await c.h.read(await riskPageAddress(dest)))) await c.prepare(dest);
    }
  // Root 22 already has actual collateral. Put a real BTC leg on it.
  const btc = page(0, c.makers[0].shard, "short");
  if (!(await c.h.read(await riskPageAddress(btc)))) await c.prepare(btc);
  if (process.env.RIVALT_GPR12 && users.length >= 10_000) {
    // Funding ten thousand accounts can outlive the 120-second BTC quote.
    // Publish the same anchor under the next sequence, leaving TTL unchanged.
    const producer = c.makers[0];
    await send(
      "renew BTC before cross fill",
      [c.publish(producer, 1n, 98n)],
      [producer.signer],
    );
  }
  await send(
    "cross buys BTC",
    [
      await c.order(true, 1n, 99n, [1n], true, [btc], {
        nominees: [c.makers[0]],
        crossMargin: cross,
        otherMarkets: [
          {
            state: await c.k("mstate", c.num(id)),
            risk: await c.k("risk_snap", c.zero, c.num(id)),
          },
        ],
      }),
    ],
    [c.owner],
  );
  const split = (users.length * 3) / 4;
  for (const [name, group, buy] of [
    ["long", users.slice(0, split), true],
    ["short", users.slice(split), false],
  ] as const) {
    const offers: Parameters<Inputs["batch"]>[1] = [];
    for (let i = 0; i < group.length; i += 24)
      offers.push(
        ...(await Promise.all(
          group.slice(i, i + 24).map(async (u) => ({
            payer: u.signer,
            signers: [],
            ixs: [await order(c, f, u, buy, 120n, buy ? "long" : "short")],
          })),
        )),
      );
    await f.reprice(120n);
    // Match the largest GPR10 opening burst for the larger GPR11 book.
    // Each fragment gets its own fresh blockhash. No change to the positions.
    if (process.env.RIVALT_GPR11 && offers.length > 3750) {
      for (let i = 0; i < offers.length; i += 3750)
        await batch(name, offers.slice(i, i + 3750));
    } else await batch(name, offers);
  }
  await send(
    "shared wallet buys target",
    [
      await c.order(
        true,
        1n,
        121n,
        [1n],
        true,
        [page(id, maker.shard, "short")],
        {
          marketId: id,
          nominees: [maker],
          crossMargin: cross,
          otherMarkets: [{ state: c.marketState, risk: c.risk }],
        },
      ),
    ],
    [c.owner],
  );
  await send(
    "C opens short",
    [await order(c, f, C, false, 120n, "short")],
    [C.signer],
  );
  await f.reprice(116n);
  await send(
    "C locks four ordinary atoms",
    [await order(c, f, C, true, 116n, "short")],
    [C.signer],
  );
  await f.refresh(90n);
}

export async function run(
  c: SettlementHarness,
  f: MarketFixture,
  params: Inputs,
  mode: string,
  insured: Instruction,
  cross: Address,
) {
  const {
    lane,
    evidence,
    funds,
    sweep,
    principal,
    fee,
    partial,
    n,
    users,
    seal,
  } = params;
  const { id, A, B, C, maker, send } = f;
  const ip = async (k: Address) =>
    getV03IsolatedDecoder(7).decode(await c.read(k));
  const root = async () => getV03MarginDecoder(7).decode(await c.read(cross));
  const risk = f.input(A).risk;
  const state = async () =>
    getV03MarketRiskEntryDecoder(7).decode(await c.read(risk));
  const pages = await Promise.all(
    [0, 1, 2, 3].map((i) =>
      riskPageAddress(page(id, i % 2, i < 2 ? "long" : "short")),
    ),
  );
  const cells = () =>
    Promise.all(
      pages.map(async (k, i) => {
        const b = Buffer.from(await c.read(k)),
          cell = i < 2 ? 3 : 6,
          off = 41 + cell * 60;
        const value = (start: number, scale: bigint) => {
          const v =
            (b.readBigInt64LE(start + 8) << 64n) + b.readBigUInt64LE(start);
          assert.equal(v % scale, 0n);
          return v / scale;
        };
        const exact = value(off + 44, unit),
          whole = b.readBigUInt64LE(41 + 64 * 60 + cell * 8);
        assert.equal(exact, whole);
        return [
          BigInt(b.readUInt32LE(off)),
          b.readBigUInt64LE(off + 4),
          value(off + 12, 1n),
          value(off + 28, unit),
          exact,
          whole,
        ];
      }),
    );
  const m = (5n * n) / 3n + 1n,
    face = (2n * n + 1n) * 32n,
    award = (face * 3n) / 4n,
    owed = 24n * m - 3n;
  await send("sweep earned insurance", [sweep]);
  const before = await cells(),
    vault = await c.token(c.vault),
    insurance = await c.token(funds.insuranceVault);
  const pre = await f.cl();
  const common = {
    mode,
    n,
    m,
    fee,
    principal,
    partial,
    vault,
    insurance,
    before,
    shards: users.map((u) => u.shard).join(""),
  };
  const original = await root();
  assert.equal(original.cash, 298n);
  assert.deepEqual(
    original.slots.map((s) => s.market),
    [0, id],
  );
  assert.equal((await ip(C.position)).core.trading, 4n * unit);
  assert.equal((await state()).settlementStatus, 1);
  const cr = await c.rec(cross);
  const snapshot = () =>
    Promise.all(
      [
        ...pages,
        A.position,
        A.record,
        maker.position,
        maker.record,
        C.position,
        lane.receiverPosition,
        lane.receiverRecord,
        cross,
        cr,
        c.vault,
        evidence,
        funds.insuranceVault,
        risk,
        f.settlement,
        c.ledger,
      ].map((k) => c.read(k)),
    );
  await f.refresh(88n);
  const raw = await snapshot();
  if (mode === "release") {
    await send("insurance insufficient", [insured], [], 6037);
    assert.deepEqual(await snapshot(), raw);
    return common;
  }
  const needed = new Set([
    ...pages,
    cross,
    cr,
    maker.record,
    maker.position,
    evidence,
  ]);
  const ix = {
    ...seal,
    accounts: [
      ...seal.accounts!.filter((r) => !needed.has(r.address)),
      ...[...needed].map(write),
      read(c.marketState),
      read(c.risk),
    ],
  };
  if (mode === "previous") {
    await send("GPR6 refuses mixed review", [ix], [], 6013);
    assert.deepEqual(await snapshot(), raw);
    return common;
  }
  assert.equal(mode, "mixed");
  const omit = (key: Address) => ({
    ...ix,
    accounts: ix.accounts.filter((a) => a.address !== key),
  });
  await send("wallet needs current BTC", [omit(c.risk)], [], 6027);
  await send("one missing gain cell", [omit(pages[3])], [], 6022);
  await send("rollback mixed seal", [ix, sweep], [], 6009);
  assert.deepEqual(await snapshot(), raw);
  const cold = await c.read(users[0].position);
  await send("seal both sides and wallet", [ix]);
  const after = await cells(),
    post = await f.cl(),
    current = await root();
  const target = current.slots.find((s) => s.market === id)!;
  assert.deepEqual(
    [current.cash, target.q, target.basis, target.trading, target.funding],
    [266n, 1n, 88n * unit, 0n, 0n],
  );
  assert.deepEqual(current.slots[0], original.slots[0]);
  assert.equal(current.sequence, original.sequence + 1n);
  assert.equal((await state()).settlementStatus, 0);
  assert.equal((await ip(A.position)).core.q, 0n);
  assert.equal((await ip(lane.receiverPosition)).core.q, n);
  assert.equal((await ip(maker.position)).core.trading, owed * unit);
  assert.equal(pre.activeAtoms - post.activeAtoms, principal + 32n * (n + 1n));
  assert.equal(post.settlementAtoms - pre.settlementAtoms, award);
  assert.equal(await c.token(c.vault), vault + partial);
  assert.equal(await c.token(funds.insuranceVault), insurance - partial);
  assert.deepEqual(await c.read(users[0].position), cold);
  const terms = async () => {
    const b = Buffer.from(await c.read(evidence));
    return Array.from({ length: 6 }, (_, i) => {
      const off = b.length - 96 + i * 16;
      const z = (b.readBigInt64LE(off + 8) << 64n) + b.readBigUInt64LE(off);
      assert.equal(z % unit, 0n);
      return z / unit;
    });
  };
  const first = await terms();
  assert.deepEqual(first, [
    88n,
    0n,
    face,
    award,
    face - (32n * m - 4n),
    award - owed,
  ]);
  const touch = (u: Actor, short: boolean) => {
    const ix = v.getCollectLossInstruction({ ...f.input(u), signer: c.payer });
    return {
      ...ix,
      accounts: [
        ...ix.accounts,
        write(u.position),
        write(pages[(short ? 2 : 0) + u.shard]),
        write(evidence),
      ],
    };
  };
  const u = users[0],
    long = touch(u, false),
    last = users[users.length - 1],
    win = touch(last, true);
  await f.reprice(88n);
  const add = await order(c, f, u, true, 88n, "long");
  await send("stale debit refuses trading", [add], [u.signer], 6023);
  await send("mixed projection rollback", [long, win, win], [], 6023);
  assert.deepEqual(await terms(), first);
  assert.deepEqual(await c.read(u.position), cold);
  await send("one debit projection", [long]);
  await send(
    "fresh trade after projection",
    [await order(c, f, u, true, 88n, "long")],
    [u.signer],
  );
  const moved = await cells();
  const closeFee = ((m + 1n) * 88n + 4999n) / 5000n;
  await send(
    "maker closes at cutoff",
    [await f.makeOrder(B, false, 88n, 88n * (m + 1n) - closeFee, m + 1n)],
    [B.signer],
  );
  const holder = { ...B, ...maker };
  const pay = async (owner: Actor, value: bigint) => {
    const ix = await f.pay(owner, value);
    return { ...ix, accounts: [...ix.accounts!, write(evidence)] };
  };
  await send("release maker award", [await pay(holder, owed)], [maker.signer]);
  assert.equal((await ip(maker.position)).cash, 60n * n + owed);
  if (process.env.RIVALT_GPR8 === "funded") {
    const { funded } = await import("./gpr8.js");
    return {
      ...common,
      after,
      moved,
      first,
      owed,
      wave: await funded(c, f, params, pages, moved, touch, await pay(C, 3n)),
    };
  }
  await f.refresh(55n);
  const data = Buffer.alloc(8);
  data.writeBigUInt64LE(2n);
  const g2 = await c.k("default_case", c.e(c.domain), c.num(id), data);
  const observe = v.getRecordDefaultPendingInstruction({
    payer: c.payer,
    ...f.input(A),
    margin: lane.receiver,
    record: lane.receiverRecord,
    position: lane.receiverPosition,
    evidence: g2,
    epoch: 2n,
  });
  const witness = process.env.RIVALT_GPR8 === "scarce";
  const recorded = {
    ...observe,
    accounts: [...observe.accounts, read(lane.destKey)],
  };
  if (witness) {
    const previous = await state();
    await send("missing long shard", [recorded], [], 6022);
    assert.deepEqual(await state(), previous);
    for (const k of pages.slice(0, 2))
      if (k !== lane.destKey) recorded.accounts.push(read(k));
  }
  await send("receiver deficit G2", [recorded]);
  let group;
  if (witness) {
    const b = Buffer.from(await c.read(g2)),
      off = b.length - 132;
    const field = (i: number) =>
      (b.readBigInt64LE(i + 8) << 64n) + b.readBigUInt64LE(i);
    group = [BigInt(b.readUInt32LE(off)), field(off + 4), field(off + 20)];
    const trial = process.env.RIVALT_GPR12 ?? "";
    const added =
      trial === "many"
        ? 6n
        : ["cash", "mixed", "pair"].includes(trial)
          ? 1n
          : 0n;
    assert.deepEqual(group, [n, n + 1n, (10n * n + 34n - added) * unit]);
  }
  const hold = await state();
  assert.equal(hold.settlementStatus, 1);
  const loss = v.getDefaultCaseDecoder().decode(await c.read(g2)).deficit;
  assert.equal(loss, 3n * n * unit);
  await send("pay old flat award through G2", [await pay(C, 3n)], [C.signer]);
  assert.equal((await ip(C.position)).cash, 43n);
  const second = await terms();
  assert.equal(second[5], award - owed - 3n);
  if (process.env.RIVALT_GPR10) {
    const { offset } = await import("./gpr10.js");
    return {
      ...common,
      after,
      moved,
      first,
      second,
      group,
      loss: loss / unit,
      owed,
      offset: await offset(c, f, params, pages, { g2, cross, record: cr }),
    };
  }
  if (process.env.RIVALT_GPR9) {
    const { funded } = await import("./gpr8.js");
    return {
      ...common,
      after,
      moved,
      first,
      second,
      group,
      loss: loss / unit,
      owed,
      wave: await funded(c, f, params, pages, moved, touch, await pay(C, 3n), {
        g2,
        cross,
      }),
    };
  }
  await f.refresh(96n);
  const oldLedger = await f.cl();
  const oldG2 = await c.read(g2);
  const active = await cells();
  await send("project winner through G2", [win]);
  await send("refuse duplicate winner", [win], [], 6023);
  await c.main.flush();
  await params.batch(
    "convert",
    users
      .slice(1, -1)
      .map((u, i) => ({
        payer: c.payer,
        signers: [],
        ixs: [touch(u, i + 1 >= Number(n))],
      }))
      .reverse(),
  );
  for (let i = 0; i < users.length; i += 60) {
    const r = await c.main.rpc.call("getMultipleAccounts", [
      users.slice(i, i + 60).map((u) => u.position),
      { encoding: "base64", commitment: "confirmed" },
    ]);
    for (const [k, a] of r.value.entries()) {
      const j = i + k,
        q = j === 0 ? 2n : j < Number(n) ? 1n : -1n;
      const b = Buffer.from(a.data[0], "base64");
      const x = getV03IsolatedDecoder(7).decode(b);
      const award = q < 0n ? 24n * unit : 0n;
      assert.deepEqual(
        [x.core.q, x.core.basis, x.core.trading, x.core.funding, x.cash],
        [q, q * 88n * unit, award, 0n, j === 0 ? 22n : 23n],
      );
      assert.equal(
        b.readBigUInt64LE(b.length - 16) +
          (b.readBigInt64LE(b.length - 8) << 64n),
        award,
      );
    }
  }
  const final = await terms();
  assert.deepEqual(final, [88n, 0n, face, award, 0n, 0n]);
  assert.deepEqual(await cells(), active);
  assert.deepEqual(await f.cl(), oldLedger);
  assert.deepEqual(await c.read(g2), oldG2);
  assert.equal((await state()).settlementStatus, 1);
  assert.equal(oldLedger.settlementAtoms - pre.settlementAtoms, (24n * n) / 3n);
  return {
    ...common,
    after,
    moved,
    first,
    second,
    final,
    owed,
    cross: current.cash,
    group,
    loss: loss / unit,
    remaining: oldLedger.settlementAtoms - pre.settlementAtoms,
  };
}
