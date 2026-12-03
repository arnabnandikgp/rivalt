import {
  getV03MarginDecoder,
  getV03IsolatedDecoder,
  getV03MarketRiskEntryDecoder,
} from "@rivalt/sdk/v03-preparation";
/** Signed A02/T19 at one million lots per BTC. */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import type { Address } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import {
  traderEntitlement,
  individualClosure,
  fundReceiver,
  takeoverPages,
} from "./v03-takeover-fixture.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function verifyTakeoverCapacity(c: SettlementHarness) {
  const btc = 1_000_000n,
    entry = 100_000n,
    mark = 92_000n;
  const first = 30n * btc,
    second = 25n * btc;
  // After the 2 bps fee each distressed trader starts with 10,500 atoms per lot.
  const fixture = await createCounterpartyFixture(c, 8, undefined, {
    lots: first,
    depth: first + second,
    collateral: 400_000_000_000n,
    balances: [first * 10_520n, (first + second) * 11_020n, second * 10_520n],
  });
  const { A, B, C, maker, send, input, keys, cl, risk, settlement } = fixture;
  const r1 = await fundReceiver(
    c,
    fixture,
    76,
    c.owner,
    c.wallet,
    45n * btc,
    650_000_000_000n,
  );
  const r2 = await fundReceiver(
    c,
    fixture,
    78,
    maker.signer,
    maker.source.address,
    second,
    300_000_000_000n,
  );
  const { payer, domain, read, vault } = c;
  const ip = async (key: Address) =>
    getV03IsolatedDecoder(clearingSchema).decode(await read(key));
  const rec = async (key: Address) =>
    v.getExecutionRecordDecoder().decode(await read(key));
  const margin = async (key: Address) =>
    getV03MarginDecoder(clearingSchema).decode(await read(key));
  const pool = async () =>
    v.getSettlementShardDecoder().decode(await read(settlement));
  const budget = v.getExposureBudgetDecoder().decode(await read(r1.budget));
  assert.deepEqual([budget.assigned, budget.maximum], [100n * btc, 100n * btc]);
  for (const [trader, receiver] of [
    [A, r1],
    [C, r2],
  ] as const) {
    await send(
      "prepare receiver risk record and distressed owner entitlement",
      [
        v.getPreparePositionRecordInstruction({
          payer,
          layout: input(trader).layout,
          margin: receiver.receiver,
          position: receiver.receiverPosition,
          record: receiver.receiverRecord,
        }),
        v.getPrepareTraderResidualInstruction({
          payer,
          domain,
          margin: trader.margin,
          residual: await traderEntitlement(c, trader),
        }),
      ],
    );
  }
  await fixture.relay(A, B, entry, false, first);
  await fixture.relay(C, B, entry, false, second);
  await fixture.refresh(mark);
  const participants = [
    A.position,
    B.position,
    C.position,
    maker.position,
    r1.receiverPosition,
    r2.receiverPosition,
  ];
  const scale = quoteUnits.perAtom;
  const beforeLedger = await cl(),
    vaultBefore = await c.token(vault);
  const unchanged = [
    B.position,
    B.record,
    maker.position,
    maker.record,
    maker.lane,
    r1.capacity,
    r2.capacity,
    r1.budget,
  ];
  const snapshot = (keys: Address[]) =>
    Promise.all(keys.map((key) => c.h.read(key)));
  const counterparties = await snapshot(unchanged);
  const verify = async (movedFirst: bigint, movedSecond: bigint) => {
    const positions = await Promise.all(participants.map(ip));
    assert.deepEqual(
      positions.map((p) => p.core.q),
      [
        first - movedFirst,
        -(first + second),
        second - movedSecond,
        0n,
        movedFirst,
        movedSecond,
      ],
    );
    const moved = movedFirst + movedSecond;
    const losses = (entry - mark) * moved;
    const cashReturnedPerLot = 10_500n - (entry - mark);
    const bucket = await pool();
    const ledger = await cl();
    assert.equal(
      positions.reduce((s, p) => s + p.core.q, 0n),
      0n,
    );
    assert.equal(
      positions.reduce(
        (s, p) =>
          s +
          p.core.q * mark * scale -
          p.core.basis +
          p.core.trading +
          p.core.funding +
          p.core.checkpoint,
        0n,
      ),
      losses * scale,
    );
    assert.deepEqual(
      [bucket.poolSubatoms, bucket.dustSubatoms],
      [losses * scale, 0n],
    );
    assert.deepEqual(
      [
        ledger.activeAtoms - beforeLedger.activeAtoms,
        ledger.settlementAtoms - beforeLedger.settlementAtoms,
        ledger.feeAtoms - beforeLedger.feeAtoms,
      ],
      [-losses, losses, 0n],
    );
    assert.deepEqual(
      [(await margin(A.margin)).cash, (await margin(C.margin)).cash],
      [movedFirst * cashReturnedPerLot, movedSecond * cashReturnedPerLot],
    );
    assert.equal(await c.token(vault), vaultBefore);
    assert.deepEqual(await snapshot(unchanged), counterparties);
  };
  const build = async (
    trader: typeof A,
    receiver: typeof r1,
    oldPage: Address,
  ) => {
    const p = await ip(trader.position);
    const closure = await individualClosure(
      c,
      trader.position,
      p.core.generation,
    );
    const ix = v.getLiquidateIsolatedInstruction({
      payer,
      ...input(trader),
      position: trader.position,
      ...receiver,
      residual: await traderEntitlement(c, trader),
      vault,
      closure,
      generation: p.core.generation,
      traderSequence: (await rec(trader.record)).sequence,
      receiverSequence: (await rec(receiver.receiverRecord)).sequence,
      policyRevision: getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk))
        .riskPolicyVersion,
    });
    return {
      closure,
      ix: {
        ...ix,
        accounts: [
          ...ix.accounts,
          ...takeoverPages(settlement, [oldPage, receiver.destKey]),
        ],
      },
    };
  };
  await verify(0n, 0n);
  const a = await build(A, r1, keys[0]);
  await c.prepareTable(a.ix);
  await send("A02 assign 30 BTC to the 45 BTC receiver", [a.ix]);
  await verify(first, 0n);
  const shortfall = await build(C, r1, keys[2]);
  await c.prepareTable(shortfall.ix);
  const protectedKeys = [
    ...participants,
    A.margin,
    C.margin,
    C.record,
    r1.receiverRecord,
    r2.receiverRecord,
    r1.receiver,
    r2.receiver,
    ...keys,
    r1.destKey,
    r2.destKey,
    a.closure,
    shortfall.closure,
    await traderEntitlement(c, C),
    settlement,
    c.ledger,
    vault,
  ];
  const before = await snapshot(protectedKeys);
  await send(
    "A02 25 BTC exceeds 15 BTC of remaining capacity",
    [shortfall.ix],
    [],
    6011,
  );
  assert.deepEqual(await snapshot(protectedKeys), before);
  await verify(first, 0n);
  const alternate = await build(C, r2, keys[2]);
  assert.equal(alternate.closure, shortfall.closure);
  await c.prepareTable(alternate.ix);
  await send("A02 assign 25 BTC to the independently funded receiver", [
    alternate.ix,
  ]);
  await verify(first, second);
  for (const [key, trader, receiver, lots] of [
    [a.closure, A, r1, first],
    [alternate.closure, C, r2, second],
  ] as const) {
    const closure = v.getIndividualClosureDecoder().decode(await read(key));
    assert.deepEqual(
      [
        closure.position,
        closure.receiverPosition,
        closure.quantity,
        closure.price,
      ],
      [trader.position, receiver.receiverPosition, lots, mark * scale],
    );
    assert.deepEqual(
      [
        (await rec(trader.record)).indexed,
        (await rec(receiver.receiverRecord)).indexed,
      ],
      [0, 1],
    );
  }
  await c.main.flush();
  writeFileSync(
    c.dir + "/summary.json",
    c.serialized({
      stats: c.main.checks,
      market: fixture.id,
      domain,
      scale,
      first: { from: A.position, to: r1.receiverPosition, closure: a.closure },
      second: {
        from: C.position,
        to: r2.receiverPosition,
        closure: alternate.closure,
      },
    }),
  );
}
