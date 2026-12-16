// Staged next to the pinned RPC fixtures by prepare.sh. Fresh private banks only.
import * as unified from "@rivalt/sdk/unified";
import { buildUnifiedRestingExecution } from "@rivalt/sdk/unified-execution";

import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import { getTransferSolInstruction } from "@solana-program/system";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import * as orders from "@rivalt/sdk/v03-orders";
import { buildV03RestingPlacement, buildV03RestingCancellation } from "@rivalt/sdk/v03-execution";
import { getV03IsolatedDecoder, getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { programData } from "../../packages/indexer/src/v03-program-data.js";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import { fundReceiver, individualClosure, traderEntitlement, takeoverPages } from "./v03-takeover-fixture.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

const scale = quoteUnits.perAtom;
const nonce = (i: bigint) => {
  const bytes = Buffer.alloc(8);
  bytes.writeBigUInt64LE(i);
  return bytes;
};
const withPages = (ix: Instruction, keys: Address[], role: AccountRole) => ({
  ...ix,
  accounts: [...ix.accounts!, ...Array.from(new Set(keys), (address) => ({ address, role }))],
});

type Actor = Awaited<ReturnType<typeof createCounterpartyFixture>>["A"];
const mode = process.env.ORDER_LAYOUT!;
assert(["control", "array", "sokoban"].includes(mode));
const packed = mode !== "control";
const widths = packed ? [16, 1, 4, 8, 32, 64] : [16, 1, 4, 8];
const pageNo = (id: bigint) => ((id - 1n) / 16n) % 4n;
const orderKey = (c: SettlementHarness, actor: Actor, id: bigint) =>
  packed
    ? c.k("bench-orders", c.e(actor.margin), c.e(actor.position), nonce(pageNo(id)))
    : c.k("resting", c.e(actor.margin), nonce(id));

function append(ix: Instruction, b: Uint8Array): Instruction {
  return { ...ix, data: Buffer.concat([Buffer.from(ix.data!), b]) };
}
const logical = (ix: Instruction, n: bigint) => (packed ? append(ix, nonce(n)) : ix);

async function initialize(c: SettlementHarness, actor: Actor, n: bigint) {
  const order = await orderKey(c, actor, n);
  if (await c.h.read(order)) return [];
  const init = orders.getInitializeRestingOrderInstruction({
    signer: actor.signer,
    margin: actor.margin,
    order,
    id: packed ? pageNo(n) : n,
  });
  return [packed ? append(init, Buffer.from(c.e(actor.position))) : init];
}

// Read hash nodes by physical scan, without trusting the on-chain bucket lookup.
async function row(c: SettlementHarness, key: Address, n: bigint) {
  const bytes = await c.read(key);
  let start = 0;
  const slot = Number((n - 1n) % 16n);
  if (mode === "array") start = 88 + 392 * slot;
  if (mode === "sokoban") {
    const size = Number(bytes.readBigUInt64LE(88 + 64));
    assert(size > 0 && size <= 16);
    const node = Array.from({ length: size }, (_, i) => 88 + 80 + i * 416).find(
      (i) => bytes.readBigUInt64LE(i + 16) === BigInt(slot),
    );
    assert(node !== undefined);
    start = node + 24;
  }
  const saved = orders.getRestingOrderDecoder().decode(bytes.subarray(start, start + 390));
  assert.equal(saved.id, n);
  if (packed) assert.equal((bytes.readBigUInt64LE(80) >> BigInt(slot)) & 1n, saved.status === 1 ? 1n : 0n);
  return saved;
}

// Adapted from v03-adl-rpc.ts. Every width gets the same actual backstop takeover and signed order set.
async function exercise(c: SettlementHarness, id: number, width: number) {
  const size = 1n,
    entry = 200n,
    mark = 98n,
    cash = 101n;
  const fee = (q: bigint, p: bigint) => (q * p * 2n + 9_999n) / 10_000n;
  const f = await createCounterpartyFixture(c, id, undefined, {
    lots: 4n,
    depth: size * 4n,
    shards: 1,
    collateral: 500n,
    balances: [cash + fee(size, entry), 100n, 40n],
  });
  const { A, B, maker, send } = f;
  const receiver = await fundReceiver(c, f, 200 + 2 * id, c.owner, c.wallet, 1n, 60n, 1n);
  const accounts = f.input(A);
  if (receiver)
    await send("prepare the named receiver record", [
      v.getPreparePositionRecordInstruction({
        payer: c.payer,
        layout: accounts.layout,
        margin: receiver.receiver,
        position: receiver.receiverPosition,
        record: receiver.receiverRecord,
      }),
    ]);
  const { domain, market, risk } = accounts;
  const ip = async (key: Address) => getV03IsolatedDecoder(clearingSchema).decode(await c.read(key));
  const rec = async (key: Address) => v.getExecutionRecordDecoder().decode(await c.read(key));
  const pool = async () => v.getSettlementShardDecoder().decode(await c.read(f.settlement));
  const policy = async () => getV03MarketRiskEntryDecoder(clearingSchema).decode(await c.read(risk));
  const insurance = await c.k("ins", c.num(id)),
    insuranceVault = await c.k("ins_vault", c.num(id), c.e(c.mint));
  const journal = await c.k("ins_journal", c.e(domain), c.num(id), c.zero);
  const role = await c.k("role", c.zero, c.num(id), Uint8Array.of(2), c.e(c.owner.address));
  await send(
    "assign a market-scoped guardian and gross insurance budget",
    [
      v.getGrantRoleInstruction({
        governance: c.governance,
        protocol: c.protocol,
        domain,
        market,
        role,
        tag: 2,
        key: c.owner.address,
        expiry: 4_000_000_000n,
      }),
      v.getInitializeInsuranceJournalInstruction({
        governance: c.governance,
        protocol: c.protocol,
        domain,
        market,
        insurance,
        journal,
        limit: 500n,
      }),
    ],
    [c.governance],
  );
  const pages = (["long", "short"] as const).map((side) => ({
    market: id,
    shard: 0,
    side,
    index: 0n,
  }));
  const fill = async (actor: typeof A, buy: boolean, q: bigint, price: bigint) => {
    await f.reprice(price);
    const feeAtoms = fee(q, price);
    const ix = await c.order(buy, q, q * price + (buy ? feeAtoms : -feeAtoms), [q], false, pages, {
      marketId: id,
      nominees: [maker],
      isolatedMargin: actor.margin,
      isolatedPosition: actor.position,
      traderSigner: actor.signer,
      fee: feeAtoms,
    });
    await send("open or close " + actor.name + " at " + price, [ix], [actor.signer]);
  };
  if (receiver) {
    // Fill the named receiver's only lot through an actual takeover. Its live
    // tick remains a required witness for the subsequent emergency pair.
    const trader = f.C;
    await fill(trader, true, 1n, 100n);
    await f.refresh(61n);
    const generation = (await ip(trader.position)).core.generation;
    const residual = await traderEntitlement(c, trader);
    await send("prepare first trader residual", [
      v.getPrepareTraderResidualInstruction({
        payer: c.payer,
        domain,
        margin: trader.margin,
        residual,
      }),
    ]);
    const take = v.getLiquidateIsolatedInstruction({
      ...f.input(trader),
      ...receiver,
      payer: c.payer,
      position: trader.position,
      vault: c.vault,
      closure: await individualClosure(c, trader.position, generation),
      residual,
      generation,
      traderSequence: (await rec(trader.record)).sequence,
      receiverSequence: (await rec(receiver.receiverRecord)).sequence,
      policyRevision: (await policy()).riskPolicyVersion,
    });
    const ix = {
      ...take,
      accounts: [...take.accounts, ...takeoverPages(f.settlement, [f.keys[0], receiver.destKey])],
    };
    await send("consume the receiver's only lot and index its live position", [ix]);
    assert.equal((await ip(receiver.receiverPosition)).core.q, 1n);
    await send(
      "fund a new unrelated order after takeover",
      [
        getMintToInstruction({
          mint: c.mint,
          token: trader.wallet.address,
          mintAuthority: c.payer,
          amount: 40n,
        }),
        c.moveDeposit(trader.signer, trader.wallet.address, trader.margin, 40n),
        v.getMoveIsolatedCashInstruction({
          owner: trader.signer,
          margin: trader.margin,
          position: trader.position,
          amount: 40n,
          toPosition: true,
        }),
      ],
      [trader.signer],
    );
  }
  {
    await fill(B, false, 1n, 100n);
    await fill(B, true, 1n, 98n);
    assert.equal((await ip(B.position)).core.trading, 2n * scale);
  }
  await fill(A, true, size, entry);
  await fill(B, false, 1n, 99n);
  const place = async (actor: typeof B, reduceOnly: boolean, idSeed: bigint, reject = false) => {
    const buy = actor !== A;
    const address = await orderKey(c, actor, idSeed);
    const route = await c.order(buy, 1n, buy ? 101n : 98n, undefined, false, [], {
      marketId: id,
      nominees: [maker],
      isolatedMargin: actor.margin,
      isolatedPosition: actor.position,
      traderSigner: actor.signer,
    });
    const { market: marketArg, ...intent } = unified
      .getExecuteBestInstructionDataDecoder()
      .decode(route.data!).intent;
    const ix = await buildV03RestingPlacement(
      {
        ...f.input(actor),
        ...intent,
        marketArg,
        signing: await c.k("sign", c.e(domain)),
        signer: actor.signer,
        order: address,
        revision: 0n,
        terms: {
          explicit: false,
          reduceOnly,
          partial: false,
          trigger: Number(idSeed % 3n),
          triggerPrice: idSeed % 3n ? 100_000_000n : 0n,
          limitPrice: buy ? 100_000_000n : 99_000_000n,
        },
      },
      {
        traderPosition: actor.position,
        pages: (await rec(actor.record)).indexed === 1 ? [pages[buy ? 1 : 0]] : [],
      },
    );
    const setup = await initialize(c, actor, idSeed);
    const label = "adl-book/" + width + "/" + actor.name + "/" + idSeed;
    await send(
      reject ? "capacity refusal" : label,
      [...setup, logical(ix, idSeed)],
      [actor.signer],
      reject ? 6011 : undefined,
    );
    if (reject) assert.equal(await c.h.read(address), null);
    else assert.equal((await row(c, address, idSeed)).status, 1);
    return address;
  };
  const sourceOrders: Address[] = [],
    oppositeOrders: Address[] = [];
  const populate = async (actor: typeof A, keys: Address[], count: number) => {
    await send("fund order rent for " + actor.name, [
      getTransferSolInstruction({
        source: c.payer,
        destination: actor.signer.address,
        amount: 300_000_000n,
      }),
    ]);
    for (let i = 1; i <= count; i++) keys.push(await place(actor, true, BigInt(i)));
    const position = await ip(actor.position);
    assert("openOrders" in position.core);
    assert.equal(position.core.openOrders, count);
    if (!packed && count === 16) {
      assert(position.cash - position.core.reservations >= 2n);
      await place(actor, true, 17n, true);
    }
  };
  await populate(A, sourceOrders, width);
  await populate(B, oppositeOrders, width);
  const boundOrders = [...new Set([...sourceOrders, ...oppositeOrders])];
  await send("fund unrelated order rent", [
    getTransferSolInstruction({ source: c.payer, destination: f.C.signer.address, amount: 100_000_000n }),
  ]);
  const sibling = await place(f.C, false, 1n);
  await f.refresh(mark);
  assert.equal((await ip(A.position)).cash, cash);
  const evidence = await c.k("default_case", c.e(domain), c.num(id), nonce(1n));
  const observed = v.getRecordDefaultPendingInstruction({
    ...accounts,
    payer: c.payer,
    position: A.position,
    evidence,
    epoch: 1n,
  });
  await send("record the verified unresolved open default", [withPages(observed, [], AccountRole.READONLY)]);
  const deficit = size * (entry - mark) - cash;
  assert.equal(v.getDefaultCaseDecoder().decode(await c.read(evidence)).deficit, deficit * scale);
  const authorization = await c.k("adl_auth", c.e(evidence), c.e(role), nonce(1n));
  const permit = v.getAuthorizeEmergencyAdlInstruction({
    ...accounts,
    guardian: c.owner,
    role,
    position: A.position,
    evidence,
    authorization,
    nonce: 1n,
    keeper: c.payer.address,
    expiresAt: 3_999_999_999n,
    namedBackstop: receiver?.receiver ?? null,
    reportDigest: createHash("sha256")
      .update(
        c.serialized({
          evidence,
          insuranceVault,
          balance: await c.token(insuranceVault),
          journal,
          deficit,
        }),
      )
      .digest(),
  });
  await send(
    "authorize one keeper for the current verified isolated default",
    [withPages(permit, [], AccountRole.READONLY)],
    [c.owner],
  );
  const opposite = B;
  const makerBinding = [maker.lane];
  const build = async (counterparty = opposite, witnesses = boundOrders) => {
    const ix = v.getAdlPairInstruction({
      ...accounts,
      writableWitnesses: witnesses,
      keeper: c.payer,
      evidence,
      role,
      authorization,
      position: A.position,
      opposite: counterparty.margin,
      oppositePosition: counterparty.position,
      oppositeRecord: counterparty.record,
      settlement: f.settlement,
      vault: c.vault,
      ledger: c.ledger,
      insurance,
      insuranceVault,
      journal,
      sourceSequence: (await rec(A.record)).sequence,
      oppositeSequence: (await rec(counterparty.record)).sequence,
      oppositeGeneration: (await ip(counterparty.position)).core.generation,
    });
    const financial = withPages(ix, [], AccountRole.WRITABLE);
    const bound =
      counterparty.position !== maker.position
        ? financial
        : withPages(financial, makerBinding, AccountRole.READONLY);
    return receiver
      ? withPages(
          bound,
          [
            receiver.receiver,
            receiver.receiverPosition,
            receiver.receiverRecord,
            receiver.capacity,
            receiver.destKey,
          ],
          AccountRole.READONLY,
        )
      : bound;
  };
  const pair = await build();
  const held = [
    ...boundOrders,
    ...(sibling ? [sibling] : []),
    A.position,
    opposite.position,
    role,
    A.record,
    opposite.record,
    B.position,
    B.record,
    f.C.position,
    f.C.record,
    f.keys[0],
    f.keys[1],
    f.settlement,
    authorization,
    c.ledger,
    risk,
    insuranceVault,
    c.vault,
  ];
  const state = () => Promise.all(held.map(c.read));
  const before = await state();
  if (sibling && (width === 16 || width === 64)) {
    const cancel = await buildV03RestingCancellation(
      { ...f.input(B), signer: c.payer, order: oppositeOrders[0], revision: 1n },
      { traderPosition: B.position, otherMarkets: [{ state: accounts.marketState, risk }], pages: [] },
    );
    const cases: [string, Instruction[], number][] = [
      ["refuse standalone keeper cancellation on the healthy opposite", [logical(cancel, 1n)], 6001],
      [
        "require the live receiver tick before releasing either book",
        [{ ...pair, accounts: pair.accounts!.filter((a) => a.address !== receiver!.destKey) }],
        6022,
      ],
      [
        "reject a read-only live-order witness before releasing either book",
        [
          {
            ...pair,
            accounts: pair.accounts!.map((a) =>
              a.address === sourceOrders[0] ? { ...a, role: AccountRole.READONLY } : a,
            ),
          },
        ],
        6028,
      ],
      ["reject incomplete ADL order witnesses", [await build(B, boundOrders.slice(1))], 6012],
      ["reject another position's live order", [await build(B, [...boundOrders, sibling])], 6028],
      ["restore all source and opposing orders on late failure", [pair, pair], 6001],
    ];
    for (const [label, instructions, error] of cases) {
      await send(label, instructions, [], error);
      assert.deepEqual(await state(), before);
    }
  }
  const beforePool = (await pool()).poolSubatoms;
  const fundedBefore = (await ip(opposite.position)).cash;
  const sourceTokens = await c.token(insuranceVault);
  await send("settle exact matched emergency pair " + id, [pair]);
  assert.deepEqual(
    [(await ip(A.position)).cash, (await ip(A.position)).core.q, (await ip(A.position)).core.trading],
    [0n, 0n, 0n],
  );
  assert.deepEqual(
    [
      (await ip(opposite.position)).cash,
      (await ip(opposite.position)).core.q,
      (await ip(opposite.position)).core.trading,
    ],
    [fundedBefore, 0n, 2n * scale],
  );
  assert.equal((await pool()).poolSubatoms - beforePool, cash * scale);
  assert.equal(await c.token(insuranceVault), sourceTokens);
  assert.equal(v.getAdlAuthorizationDecoder().decode(await c.read(authorization)).used, 1);
  await send("refuse consumed ADL permit", [pair], [], 6001);
  // Reread closed rows and decode both release batches after the shared finality barrier.
  return async () => {
    const index = c.main.checks.findIndex((row) =>
      String(row.label).endsWith("settle exact matched emergency pair " + id),
    );
    const tx = JSON.parse(readFileSync(c.dir + "/transaction-" + index + ".json", "utf8"));
    const events = programData(tx.meta, v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS).filter((data) =>
      data.bytes.subarray(0, 8).equals(Buffer.from(v.ADL_PAIR_CLOSED_EVENT_DISCRIMINATOR)),
    );
    assert.equal(events.length, 1);
    const ev = v.getAdlPairClosedEventDecoder().decode(events[0].bytes);
    if (sibling) {
      assert.deepEqual(await c.read(sibling), before[held.indexOf(sibling)]);
      assert.equal((await ip(B.position)).core.reservations, 0n);
      const closedOrders = await Promise.all(
        [...sourceOrders, ...oppositeOrders].map((address, i) => row(c, address, BigInt((i % width) + 1))),
      );
      assert.deepEqual(
        closedOrders.map((o) => [o.status, o.revision, o.risk, o.feeLeft]),
        closedOrders.map(() => [3, 2n, 0n, 0n]),
      );
      const batches = programData(tx.meta, v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS)
        .filter((e) =>
          e.bytes.subarray(0, 8).equals(Buffer.from(orders.ADL_ORDERS_RELEASED_EVENT_DISCRIMINATOR)),
        )
        .map((e) => orders.getAdlOrdersReleasedEventDecoder().decode(e.bytes));
      const groups = [
        [A, sourceOrders],
        [B, oppositeOrders],
      ] as const;
      assert.equal(batches.length, groups.filter(([, keys]) => keys.length).length);
      for (const [actor, keys] of groups) {
        if (!keys.length) continue;
        const batch = batches.find((e) => e.financial === actor.position)!;
        assert.equal(batch.margin, actor.margin);
        assert.equal(batch.reservedAfter, 0n);
        assert.deepEqual(
          batch.orders.map((o) => [o.id, o.revision]),
          keys.map((_, i) => [BigInt(i + 1), 2n]),
        );
        const slot = (await ip(actor.position)).core;
        assert("openOrders" in slot);
        assert.deepEqual([slot.reservations, slot.openOrders], [0n, 0]);
      }
    }
    const gross = (entry * size - cash) * scale;
    assert.deepEqual(
      [
        ev.closedLots,
        ev.aggregateNotional,
        ev.sacrifice,
        ev.collected,
        ev.claimsDelta,
        ev.resourcesDelta,
        ev.externalDelta,
      ],
      [size, gross, deficit * scale, cash * scale, cash * scale, cash * scale, 0n],
    );
    return {
      id,
      evidence,
      authorization,
      closed: true,
      cancelledMargins: sibling ? [A.margin, B.margin] : [],
      cancelledPerMargin: width,
      index,
      gross,
      lots: size,
      deficit,
      cash,
    };
  };
}

async function ordinary(c: SettlementHarness) {
  const id = 12;
  const f = await createCounterpartyFixture(c, id, undefined, {
    lots: 32n,
    depth: 64n,
    shards: 1,
    collateral: 1000n,
    balances: [2000n, 2000n, 2000n],
  });
  const { A, B, C, maker, send } = f;
  const long = { market: id, shard: 0, side: "long" as const, index: -1n };
  const short = { market: id, shard: 0, side: "short" as const, index: 0n };
  await c.prepare(long);
  await f.reprice(100n);
  await send(
    "rent ordinary",
    [A, B, C].map((a) =>
      getTransferSolInstruction({ source: c.payer, destination: a.signer.address, amount: 400_000_000n }),
    ),
  );
  const ip = async (a: { position: Address }) =>
    getV03IsolatedDecoder(clearingSchema).decode(await c.read(a.position));
  const key = (n: bigint, a = A) => orderKey(c, a, n);
  const signing = await c.k("sign", c.e(c.domain));
  const place = async (a: Actor, n: bigint, q: bigint, label: string, conditional = false) => {
    const init = await initialize(c, a, n);
    if (init.length) await send("init/" + label, init, [a.signer]);
    const route = await c.order(true, q, 101n * q, undefined, false, [], {
      marketId: id,
      nominees: [maker],
      isolatedMargin: a.margin,
      isolatedPosition: a.position,
      traderSigner: a.signer,
      fee: q,
    });
    const { market: marketArg, ...intent } = unified
      .getExecuteBestInstructionDataDecoder()
      .decode(route.data!).intent;
    const indexed = v.getExecutionRecordDecoder().decode(await c.read(a.record)).indexed;
    const ix = await buildV03RestingPlacement(
      {
        ...f.input(a),
        ...intent,
        marketArg,
        signing,
        signer: a.signer,
        order: await key(n, a),
        revision: 0n,
        terms: {
          explicit: false,
          partial: q > 1n,
          reduceOnly: false,
          trigger: conditional ? 1 : 0,
          triggerPrice: conditional ? 100_000_000n : 0n,
          limitPrice: 100_000_000n,
        },
      },
      { traderPosition: a.position, pages: indexed === 1 ? [long] : [] },
    );
    await send(label, [logical(ix, n)], [a.signer]);
    const saved = await row(c, await key(n, a), n);
    assert.deepEqual([saved.revision, saved.risk, saved.feeLeft], [1n, q * 10n, q]);
  };
  const cancel = async (a: Actor, n: bigint, revision: bigint, restore = false) =>
    logical(
      await buildV03RestingCancellation(
        {
          ...f.input(a),
          signer: a.signer,
          order: await key(n, a),
          revision,
        },
        { traderPosition: a.position, pages: restore ? [long] : [] },
      ),
      n,
    );
  const fill = async (n: bigint, restore: boolean) =>
    buildUnifiedRestingExecution(
      {
        ...f.input(A),
        signer: c.payer,
        signing,
        budget: await c.k("exposure_cap", c.num(id), c.zero),
        id: n,
        revision: 1n,
        lots: 1n,
        explicitLots: [],
      },
      await key(n),
      { nominees: [maker], traderPosition: A.position, pages: restore ? [long, short] : [short] },
    );
  let live = 0n,
    lots = 0n;
  const check = async (reservations: bigint) => {
    const a = await ip(A),
      m = await ip(maker);
    assert("openOrders" in a.core);
    assert.deepEqual(
      [a.core.q, m.core.q, a.cash, a.core.openOrders, a.core.reservations],
      [lots, -lots, 2000n - lots, Number(live), reservations],
    );
  };
  for (const size of [...widths].sort((a, b) => a - b)) {
    const n = BigInt(size);
    while (live < n - 1n) {
      const seed = 129n + live;
      await place(A, seed, 1n, "grow/" + seed);
      live++;
    }
    await place(A, n, 2n, "place/" + n);
    live++;
    await check(11n * (live + 1n));
    await send("partial/" + n, [await fill(n, false)]);
    lots++;
    await check(11n * live);
    const saved = await row(c, await key(n), n);
    assert.deepEqual([saved.remaining, saved.feeLeft, saved.revision], [1n, 1n, 2n]);
    if (n === 1n) await send("stale revision", [await cancel(A, n, 1n, true)], [A.signer], 6025);
    await send("cancel/" + n, [await cancel(A, n, 2n, n === 1n)], [A.signer]);
    live--;
    await check(11n * live);
    const stop = 64n + n;
    await place(A, stop, 1n, "stop/" + n, true);
    live++;
    if (packed && n === 1n)
      await send("stale id after reuse", [await cancel(A, n, 1n, true)], [A.signer], 6025);
    await send("conditional/" + n, [await fill(stop, n === 1n)]);
    lots++;
    live--;
    await check(11n * live);
    assert.equal((await row(c, await key(stop), stop)).status, 2);
  }
  for (const a of [B, C])
    for (const n of [1n, 2n, 3n]) await place(a, n, 1n, "parallel setup/" + a.name + "/" + n);
  const race = async (a: Actor, n: bigint, label: string) =>
    send(label + "-race-" + a.name, [await cancel(a, n, 1n)], [a.signer]);
  await Promise.all([race(B, 1n, "disjoint"), race(C, 1n, "disjoint")]);
  await Promise.all([race(B, 2n, "shared2"), race(B, 3n, "shared3")]);
  assert.equal((await ip(B)).core.reservations, 0n);
  assert.equal((await ip(C)).core.reservations, 22n);
  const bytes = (await c.read(await key(1n))).length;
  return { bytes, rent: await c.h.rent(bytes), lots };
}

export async function runStorage(c: SettlementHarness) {
  const checks = [];
  for (const [i, n] of widths.entries()) {
    checks.push(await exercise(c, 6 + i, n));
  }
  const actions = await ordinary(c);
  await c.main.flush();
  const pairs = [];
  for (const finish of checks) pairs.push(await finish());
  writeFileSync(c.dir + "/storage.json", c.serialized({ mode, actions, pairs, checks: c.main.checks }));
}
