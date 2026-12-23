import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import { getTransferSolInstruction } from "@solana-program/system";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import * as u from "@rivalt/sdk/unified";
import { buildPackedPlacement, buildPackedCancellation, packedOrderId, decodeOrderPage,
  packedOrderAddress, packedOrder, orderPagePda, MAX_PACKED_ORDERS } from "@rivalt/sdk/packed-orders";
import * as orders from "@rivalt/sdk/v03-orders";
import { buildV03RestingPlacement, buildV03RestingCancellation } from "@rivalt/sdk/v03-execution";
import { getV03IsolatedDecoder } from "./gpr3-layout.js";
import { getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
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
  accounts: [
    ...ix.accounts!,
    ...Array.from(new Set(keys), (address) => ({ address, role })),
  ],
});

async function exercise(c: SettlementHarness, id: 6 | 7 | 8 | 9) {
  const protectedCredit = id === 7 || id === 6,
    t17 = id === 8;
  const packed = clearingSchema === 7 && id === 6;
  const limit = packed ? MAX_PACKED_ORDERS : 16;
  const fullBook = id === 6 && clearingSchema >= 6;
  const packedIds = new Map<Address, bigint[]>();
  const size = t17 ? 10n : protectedCredit ? 1n : 3n;
  const entry = t17 ? 1000n : fullBook ? 200n : 100n,
    mark = t17 ? 880n : protectedCredit ? 98n : 99n;
  const cash = t17 ? 1000n : fullBook ? 101n : 1n;
  const fee = (q: bigint, p: bigint) => (q * p * 2n + 9_999n) / 10_000n;
  const f = await createCounterpartyFixture(c, id, undefined, {
    lots: fullBook ? 4n : size,
    depth: size * 4n,
    shards: 1,
    collateral: t17 ? 1500n : fullBook ? 500n : 50n,
    balances: [cash + fee(size, entry), packed ? 100n : 40n, 40n],
  });
  const { A, B, maker, send } = f;
  const receiver =
    id === 6
      ? await fundReceiver(c, f, 211, c.owner, c.wallet, 1n, fullBook ? 60n : 1n, 1n)
      : undefined;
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
  const ip = async (key: Address) =>
    getV03IsolatedDecoder(clearingSchema).decode(await c.read(key));
  const rec = async (key: Address) =>
    v.getExecutionRecordDecoder().decode(await c.read(key));
  const pool = async () =>
    v.getSettlementShardDecoder().decode(await c.read(f.settlement));
  const policy = async () =>
    getV03MarketRiskEntryDecoder(clearingSchema).decode(await c.read(risk));
  const insurance = await c.k("ins", c.num(id)),
    insuranceVault = await c.k("ins_vault", c.num(id), c.e(c.mint));
  const journal = await c.k("ins_journal", c.e(domain), c.num(id), c.zero);
  const role = await c.k(
    "role",
    c.zero,
    c.num(id),
    Uint8Array.of(2),
    c.e(c.owner.address),
  );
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
        limit: id === 7 ? 0n : 500n,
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
  const fill = async (
    actor: typeof A,
    buy: boolean,
    q: bigint,
    price: bigint,
  ) => {
    await f.reprice(price);
    const feeAtoms = fee(q, price);
    const ix = await c.order(
      buy,
      q,
      q * price + (buy ? feeAtoms : -feeAtoms),
      [q],
      false,
      pages,
      {
        marketId: id,
        nominees: [maker],
        isolatedMargin: actor.margin,
        isolatedPosition: actor.position,
        traderSigner: actor.signer,
        fee: feeAtoms,
      },
    );
    await send(
      "open or close " + actor.name + " at " + price,
      [ix],
      [actor.signer],
    );
  };
  if (fullBook && receiver) {
    // Fill the named receiver's only lot through an actual takeover. Its live
    // tick remains a required witness for the subsequent emergency pair.
    const trader = f.C;
    await fill(trader, true, 1n, 100n);
    await f.refresh(61n);
    const generation = (await ip(trader.position)).core.generation;
    const residual = await traderEntitlement(c, trader);
    await send("prepare first trader residual", [v.getPrepareTraderResidualInstruction({
      payer: c.payer, domain, margin: trader.margin, residual,
    })]);
    const take = v.getLiquidateIsolatedInstruction({
      ...f.input(trader), ...receiver, payer: c.payer, position: trader.position, vault: c.vault,
      closure: await individualClosure(c, trader.position, generation), residual, generation,
      traderSequence: (await rec(trader.record)).sequence, receiverSequence: (await rec(receiver.receiverRecord)).sequence,
      policyRevision: (await policy()).riskPolicyVersion,
    });
    // The isolated GPR bank advances the policy snapshot in the takeover handler.
    const metas = process.env.RIVALT_GPR4_CONTROLS === "1"
      ? take.accounts.map(x => x.address === risk ? { ...x, role: AccountRole.WRITABLE } : x)
      : take.accounts;
    const ix = { ...take, accounts: [...metas, ...takeoverPages(f.settlement, [f.keys[0], receiver.destKey])] };
    await send("consume the receiver's only lot and index its live position", [ix]);
    assert.equal((await ip(receiver.receiverPosition)).core.q, 1n);
    await send("fund a new unrelated order after takeover", [
      getMintToInstruction({ mint: c.mint, token: trader.wallet.address, mintAuthority: c.payer, amount: 40n }),
      c.moveDeposit(trader.signer, trader.wallet.address, trader.margin, 40n),
      v.getMoveIsolatedCashInstruction({ owner: trader.signer, margin: trader.margin, position: trader.position, amount: 40n, toPosition: true }),
    ], [trader.signer]);
  }
  if (protectedCredit) {
    await fill(B, false, 1n, 100n);
    await fill(B, true, 1n, 98n);
    assert.equal((await ip(B.position)).core.trading, 2n * scale);
  }
  await fill(A, true, size, entry);
  if (protectedCredit) await fill(B, false, 1n, id === 6 ? 99n : 98n);
  if (id === 9) {
    // B has one profitable opposing lot. C and the maker keep the whole market matched.
    await fill(B, false, 1n, entry);
    await fill(f.C, true, 1n, entry);
  }
  const orderState = async (address: Address) => orders.getRestingOrderDecoder().decode(await c.read(address));
  const place = async (actor: typeof B, reduceOnly: boolean, idSeed: bigint, reject = false) => {
    const buy = actor !== A;

    const route = await c.order(buy, 1n, buy ? 101n : 98n, undefined, false, [], {
      marketId: id, nominees: [maker], isolatedMargin: actor.margin,
      isolatedPosition: actor.position, traderSigner: actor.signer,
    });
    const { market: marketArg, ...intent } = v.getExecuteBestInstructionDataDecoder().decode(route.data!).intent;
    const index = Number(idSeed-1n) % limit;
    const logical = packed ? packedOrderId(intent.expectedMarginSequence, index) : idSeed;
    const address = packed ? await packedOrderAddress(actor.margin, actor.position, logical)
      : await c.k("resting", c.e(actor.margin), nonce(idSeed));
    const setup: Instruction[] = [];
    if (!packed) {
      setup.push(orders.getInitializeRestingOrderInstruction({signer: actor.signer, margin: actor.margin, order: address, id: idSeed}));
    } else if (!reject && index % 16 === 0) {
      setup.push(u.getInitializeOrderPageInstruction({
        signer:actor.signer,margin:actor.margin,position:actor.position,page:address,number:index/16,
        readonlyWitnesses:index ? [(await orderPagePda(actor.margin,actor.position,0))[0]] : [],
      }));
    }
    const terms = { explicit:false, reduceOnly, partial:false, trigger:Number(idSeed % 3n),
      triggerPrice:idSeed % 3n ? 100_000_000n : 0n, limitPrice:buy ? 100_000_000n : 99_000_000n };
    const common = { ...f.input(actor), signing:await c.k("sign", c.e(domain)), signer:actor.signer, revision:0n, terms };
    const coverage = {traderPosition: actor.position, pages:(await rec(actor.record)).indexed === 1 ? [pages[buy ? 1 : 0]] : []};
    const ix = packed ? await buildPackedPlacement({...common, id:logical, route:{...intent,market:marketArg}},coverage)
      : await buildV03RestingPlacement({...common,...intent,marketArg,order:address},coverage);
    const before = reject ? await c.h.read(address) : null;
    await send((reject ? "refuse funded order above capacity on " : "place live order on ") + actor.name,
      [...setup,ix], [actor.signer], reject ? 6011 : undefined);
    if (reject) assert.deepEqual(await c.h.read(address),before);
    else if (packed) {
      assert.equal(packedOrder(await decodeOrderPage(address,await c.read(address)),logical).status,1);
      packedIds.set(actor.margin,[...(packedIds.get(actor.margin) ?? []),logical]);
    } else assert.equal((await orderState(address)).status,1);
    return address;
  };
  const testOrders = (clearingSchema === 6 && protectedCredit) || packed;
  const sourceOrders: Address[] = [], oppositeOrders: Address[] = [];
  const populate = async (actor: typeof A, keys: Address[], count: number) => {
    await send("fund order rent for " + actor.name, [getTransferSolInstruction({
      source: c.payer, destination: actor.signer.address, amount: packed ? 130_000_000n : 80_000_000n,
    })]);
    for (let i = 1; i <= count; i++) keys.push(await place(actor, true, BigInt(i)));
    const position = await ip(actor.position);
    assert("openOrders" in position.core);
    assert.equal(position.core.openOrders, count);
    if (count === limit) {
      assert(position.cash - position.core.reservations >= 2n);
      await place(actor,true,BigInt(limit+1),true);
    }
  };
  if (fullBook) await populate(A, sourceOrders, limit);
  if (testOrders) await populate(B, oppositeOrders, fullBook ? limit : 2);
  const boundOrders = [...new Set([...sourceOrders, ...oppositeOrders])];
  if (packed) await send("fund unrelated order rent", [
    getTransferSolInstruction({source:c.payer,destination:f.C.signer.address,amount:60_000_000n}),
  ]);
  const sibling = testOrders ? await place(f.C, false, 1n) : undefined;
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
  await send("record the verified unresolved open default", [
    withPages(observed, fullBook ? [] : [f.keys[0]], AccountRole.READONLY),
  ]);
  const deficit = size * (entry - mark) - cash;
  assert.equal(
    v.getDefaultCaseDecoder().decode(await c.read(evidence)).deficit,
    deficit * scale,
  );
  const authorization = await c.k(
    "adl_auth",
    c.e(evidence),
    c.e(role),
    nonce(1n),
  );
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
    [withPages(permit, fullBook ? [] : [f.keys[0]], AccountRole.READONLY)],
    [c.owner],
  );
  const opposite = protectedCredit ? B : maker;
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
    const financial = withPages(
      ix,
      fullBook ? [] : testOrders ? [f.keys[0]] : [f.keys[0], f.keys[1]],
      AccountRole.WRITABLE,
    );
    const bound = counterparty.position !== maker.position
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
            ...(fullBook ? [receiver.destKey] : []),
          ],
          AccountRole.READONLY,
        )
      : bound;
  };
  const pair = await build();
  const held = [
    ...boundOrders, ...(sibling ? [sibling] : []),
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
  if (sibling && id === 6) {
    const cancelInput = {...f.input(B),signer:c.payer,revision:1n};
    const coverage = {traderPosition:B.position,otherMarkets:[{state:accounts.marketState,risk}],pages:[]};
    const cancel = packed
      ? await buildPackedCancellation({...cancelInput,id:packedIds.get(B.margin)![0]},coverage)
      : await buildV03RestingCancellation({...cancelInput,order:oppositeOrders[0]},coverage);
    const cases: [string, Instruction[], number][] = [
      ["refuse standalone keeper cancellation on the healthy opposite", [cancel], 6001],
      ["require the live receiver tick before releasing either book",
        [{ ...pair, accounts: pair.accounts!.filter(a => a.address !== receiver!.destKey) }], 6022],
      ["reject a read-only live-order witness before releasing either book",
        [{ ...pair, accounts: pair.accounts!.map(a => a.address === sourceOrders[0] ? { ...a, role: AccountRole.READONLY } : a) }], 6028],
      ["reject incomplete ADL order witnesses", [await build(B, boundOrders.slice(1))], 6012],
      ["reject another position's live order", [await build(B, [...boundOrders, sibling])], 6028],
      ["restore all source and opposing orders on late failure", [pair, pair], 6001],
    ];
    for (const [label, instructions, error] of cases) {
      await send(label, instructions, [], error);
      assert.deepEqual(await state(), before);
    }
  }
  if (id === 7) {
    await send(
      "refuse zero open profit despite previous two-atom gain",
      [pair],
      [],
      6040,
    );
    assert.deepEqual(await state(), before);
    assert.equal((await policy()).settlementStatus, 1);
    assert.equal((await ip(B.position)).core.trading, 2n * scale);
    const recover = withPages(
      v.getEnterDefaultRecoveryInstruction({
        ...accounts,
        guardian: c.owner,
        role,
        evidence,
        position: A.position,
      }),
      [f.keys[0]],
      AccountRole.READONLY,
    );
    await send(
      "late failed recovery preserves the pending restriction",
      [recover, recover],
      [c.owner],
      6020,
    );
    assert.deepEqual(await state(), before);
    const old = await policy();
    await send(
      "enter explicit scoped recovery without reducing claims",
      [recover],
      [c.owner],
    );
    const next = await policy();
    assert.deepEqual(
      [next.settlementStatus, next.defaultEpoch, next.riskPolicyVersion],
      [2, old.defaultEpoch, old.riskPolicyVersion + 1n],
    );
    const frozen = await state();
    held.forEach((key, i) => {
      if (key !== risk) assert.deepEqual(frozen[i], before[i]);
    });
    await send(
      "ordinary payment of previous gains stays frozen in recovery",
      [f.pay(B, 1n, true)],
      [B.signer],
      6020,
    );
    assert.deepEqual(await state(), frozen);
    return { id, evidence, authorization, closed: false };
  }
  if (id === 9) {
    assert.equal((await ip(B.position)).core.q, -1n);
    const partial = await build(B);
    await send("refuse partial ADL against one profitable opposing lot", [partial], [], 6040);
    assert.deepEqual(await state(), before);
    await send(
      "revoked guardian cannot exercise an outstanding authorization",
      [
        v.getUpdateRoleInstruction({
          governance: c.governance,
          protocol: c.protocol,
          domain,
          role,
          expiry: 0n,
        }),
        pair,
      ],
      [c.governance],
      6001,
    );
    assert.deepEqual(await state(), before);
    const amount = 3n;
    await send(
      "refuse ADL after same-transaction sufficient insurance top-up",
      [
        getMintToInstruction({
          mint: c.mint,
          token: c.wallet,
          mintAuthority: c.payer,
          amount,
        }),
        v.getTopUpInsuranceInstruction({
          funder: c.owner,
          source: c.wallet,
          domain,
          market,
          mint: c.mint,
          insuranceAuthority: await c.k("ins_auth", c.num(id)),
          insuranceVault,
          insurance,
          amount,
        }),
        pair,
      ],
      [c.owner],
      6041,
    );
    assert.deepEqual(await state(), before);
    await send(
      "rollback an actual full close and its consumed authorization",
      [pair, pair],
      [],
      6001,
    );
    assert.deepEqual(await state(), before);
  }
  const beforePool = (await pool()).poolSubatoms;
  const fundedBefore = (await ip(opposite.position)).cash;
  const sourceTokens = await c.token(insuranceVault);
  await send("settle exact matched emergency pair " + id, [pair]);
  assert.deepEqual(
    [
      (await ip(A.position)).cash,
      (await ip(A.position)).core.q,
      (await ip(A.position)).core.trading,
    ],
    [0n, 0n, 0n],
  );
  assert.deepEqual(
    [
      (await ip(opposite.position)).cash,
      (await ip(opposite.position)).core.q,
      (await ip(opposite.position)).core.trading,
    ],
    [fundedBefore, 0n, (id === 6 ? 2n : cash) * scale],
  );
  assert.equal((await pool()).poolSubatoms - beforePool, cash * scale);
  assert.equal(await c.token(insuranceVault), sourceTokens);
  assert.equal(
    v.getAdlAuthorizationDecoder().decode(await c.read(authorization)).used,
    1,
  );
  await send("refuse consumed ADL permit", [pair], [], 6001);
  await c.main.flush();
  const index = c.main.checks.findIndex((row) =>
    String(row.label).endsWith("settle exact matched emergency pair " + id),
  );
  const tx = JSON.parse(
    readFileSync(c.dir + "/transaction-" + index + ".json", "utf8"),
  );
  const events = programData(
    tx.meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  ).filter((data) =>
    data.bytes
      .subarray(0, 8)
      .equals(Buffer.from(v.ADL_PAIR_CLOSED_EVENT_DISCRIMINATOR)),
  );
  assert.equal(events.length, 1);
  const ev = v.getAdlPairClosedEventDecoder().decode(events[0].bytes);
  if (sibling) {
    assert.deepEqual(await c.read(sibling), before[held.indexOf(sibling)]);
    assert.equal((await ip(B.position)).core.reservations, 0n);
    const closedOrders = packed
      ? (await Promise.all(boundOrders.map(async k => (await decodeOrderPage(k,await c.read(k))).rows))).flat().filter(o=>o!==null)
      : await Promise.all(boundOrders.map(orderState));
    assert.deepEqual(closedOrders.map(o => [o.status, o.revision, o.risk, o.feeLeft]), [...sourceOrders,...oppositeOrders].map(() => [3, 2n, 0n, 0n]));
    const batches = programData(tx.meta, v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS)
      .filter(e => e.bytes.subarray(0, 8).equals(Buffer.from(orders.ADL_ORDERS_RELEASED_EVENT_DISCRIMINATOR)))
      .map(e => orders.getAdlOrdersReleasedEventDecoder().decode(e.bytes));
    const groups = [[A, sourceOrders], [B, oppositeOrders]] as const;
    assert.equal(batches.length, groups.filter(([, keys]) => keys.length).length);
    for (const [actor, keys] of groups) {
      if (!keys.length) continue;
      const batch = batches.find(e => e.financial === actor.position)!;
      assert.equal(batch.margin, actor.margin);
      assert.equal(batch.reservedAfter, 0n);
      assert.deepEqual(batch.orders.map(o => [o.id, o.revision]), keys.map((_, i) => [packed ? packedIds.get(actor.margin)![i] : BigInt(i+1), 2n]));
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
    [
      size,
      gross,
      deficit * scale,
      cash * scale,
      cash * scale,
      cash * scale,
      0n,
    ],
  );
  return {
    id,
    evidence,
    authorization,
    closed: true,
    cancelledMargins: sibling ? [A.margin, B.margin] : [],
    cancelledPerMargin: fullBook ? limit : 0,
    cancelledIds: Object.fromEntries(packedIds),
    index,
    gross,
    lots: size,
    deficit,
    cash,
  };
}

export async function verifyAdl(c: SettlementHarness, fullOnly = false) {
  const outcomes = [];
  for (const id of fullOnly ? [6] as const : [9, 8, 7, 6] as const) outcomes.push(await exercise(c, id));
  await c.main.flush();
  writeFileSync(
    c.dir + "/summary.json",
    c.serialized({ outcomes, stats: c.main.checks }),
  );
}
