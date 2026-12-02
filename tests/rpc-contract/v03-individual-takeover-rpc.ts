/** Signed E05 with source cash, an actual two-sided trade, and zero-sum takeover at an authenticated mark. */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { AccountRole, type Address } from "@solana/kit";
import { getMintToInstruction } from "@solana-program/token";
import { getTransferSolInstruction } from "@solana-program/system";
import * as v from "@rivalt/sdk/v03";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import {
  isolatedPositionShard,
  riskDirectoryPath,
  riskPageAddress,
} from "@rivalt/sdk/v03-preparation";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function verifyIndividualTakeover(c: SettlementHarness) {
  const {
    A,
    B,
    C,
    maker,
    reporter,
    feed,
    relay,
    send,
    input,
    keys,
    settlement,
    id,
    cl,
  } = await createCounterpartyFixture(c, 5);
  const {
    domain,
    payer,
    owner,
    zero,
    k,
    root,
    e,
    num,
    read,
    rec,
    governance,
    protocol,
    vault,
    mint,
    wallet,
  } = c;
  const { market, marketState, risk, layout } = input(A);
  const budget = await k("exposure_cap", num(id), zero);
  const source = await root(owner.address, 70);
  const receiver = await root(owner.address, 71);
  const receiverPosition = await k("iso", e(receiver), num(id), zero);
  const receiverRecord = await rec(receiverPosition);
  const capacity = await k("backstop_cap", e(receiver), num(id));
  const residual = await k(
    "trader_residual",
    e(domain),
    e(A.signer.address),
    zero,
  );
  const lots = 100_000n,
    committed = 2_000_000_000n,
    scale = quoteUnits.perAtom;
  const ip = async (key: Address) =>
    v.getIsolatedDecoder().decode(await read(key));
  const rootState = async (key: Address) =>
    v.getMarginDecoder().decode(await read(key));
  const record = async (key: Address) =>
    v.getExecutionRecordDecoder().decode(await read(key));
  const snapshot = async () =>
    v.getMarketRiskEntryDecoder().decode(await read(risk));
  const shard = async () =>
    v.getSettlementShardDecoder().decode(await read(settlement));
  const takeBudget = v.getExposureBudgetDecoder().decode(await read(budget));
  await send(
    "fund independent receiver source",
    [
      getTransferSolInstruction({
        source: payer,
        destination: owner.address,
        amount: 100_000_000n,
      }),
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: source,
        id: 70,
        mode: 0,
      }),
      getMintToInstruction({
        mint,
        token: wallet,
        mintAuthority: payer,
        amount: committed,
      }),
      c.moveDeposit(owner, wallet, source, committed),
    ],
    [owner],
  );
  await send(
    "authorize exclusive receiver capacity",
    [
      v.getConfigureExposureBudgetInstruction({
        governance,
        protocol,
        market,
        budget,
        expectedRevision: takeBudget.riskRevision,
        maximum: takeBudget.assigned + lots,
        makerStressBps: takeBudget.makerStressBps,
      }),
      v.getRegisterBackstopInstruction({
        governance,
        owner,
        protocol,
        domain,
        market,
        budget,
        source,
        margin: receiver,
        position: receiverPosition,
        capacity,
        id: 71,
        amount: committed,
        maxAbsBase: lots,
        stressAtoms: 2n,
        cooldownSeconds: 600n,
      }),
    ],
    [governance, owner],
  );
  await send("prepare receiver record and trader entitlement", [
    v.getPreparePositionRecordInstruction({
      payer,
      layout,
      margin: receiver,
      position: receiverPosition,
      record: receiverRecord,
    }),
    v.getPrepareTraderResidualInstruction({
      payer,
      domain,
      margin: A.margin,
      residual,
    }),
  ]);
  await relay(A, B, 100_000n);
  const position = await ip(A.position),
    opposite = await ip(B.position);
  assert.deepEqual(
    [position.core.q, position.cash, opposite.core.q],
    [lots, 1_002_100_000n, -lots],
  );
  const gen = Buffer.alloc(8);
  gen.writeBigUInt64LE(position.core.generation);
  const closure = await k("individual_close", e(A.position), gen);
  const dest = {
    market: id,
    side: "long" as const,
    shard: await isolatedPositionShard(
      receiverPosition,
      id,
      16,
      clearingSchema,
    ),
    index: 0n,
  };
  const destKey = await riskPageAddress(dest);
  if (!(await c.h.read(destKey))) {
    for (const node of await riskDirectoryPath(dest))
      if (await c.h.read(node.address)) c.dirs.add(node.address);
    await c.prepare(dest);
  }
  const pages = [...new Set([keys[0], destKey])];
  const build = async (witnesses = pages, stale = false) => {
    const r = await record(A.record),
      b = await record(receiverRecord),
      riskNow = await snapshot();
    const ix = v.getLiquidateIsolatedInstruction({
      payer,
      ...input(A),
      position: A.position,
      receiver,
      receiverPosition,
      receiverRecord,
      capacity,
      residual,
      vault,
      closure,
      generation: position.core.generation,
      traderSequence: r.sequence,
      receiverSequence: b.sequence,
      policyRevision: riskNow.riskPolicyVersion + (stale ? 1n : 0n),
    });
    return {
      ...ix,
      accounts: [
        ...ix.accounts,
        ...[settlement, ...witnesses].map((address) => ({
          address,
          role: AccountRole.WRITABLE,
        })),
      ],
    };
  };
  await c.prepareTable(await build());
  const tracked = [
    A.margin,
    A.position,
    A.record,
    B.position,
    C.position,
    maker.position,
    receiver,
    receiverPosition,
    receiverRecord,
    capacity,
    residual,
    closure,
    settlement,
    c.ledger,
    vault,
    ...pages,
  ];
  const capture = () => Promise.all(tracked.map((key) => c.h.read(key)));
  const reject = async (
    name: string,
    ix: Awaited<ReturnType<typeof build>>,
    error: number,
  ) => {
    const before = await capture();
    await send(name, [ix], [], error);
    assert.deepEqual(await capture(), before, name);
  };
  const mark = async (price: bigint) => {
    const src = oracle.getLocalMarkDecoder().decode(await read(feed));
    await send(
      "publish mark subatoms " + price,
      [
        oracle.getPublishInstruction({
          authority: reporter,
          feed,
          expected: src.sequence,
          price,
          confidence: 0n,
        }),
      ],
      [reporter],
    );
    await send("authenticate published mark " + price, [
      v.getRefreshRiskSnapshotInstruction({
        domain,
        market,
        marketState,
        risk,
        feed,
      }),
    ]);
  };
  await reject("normal health protects live position", await build(), 6039);
  await mark(88_000_000_000n);
  await reject("unfunded shortfall preserves lot", await build(), 6037);
  await mark(89_979_000_006n);
  await reject(
    "stale default revision preserves lot",
    await build(pages, true),
    6034,
  );
  await reject(
    "missing authoritative page preserves lot",
    await build([]),
    6022,
  );
  await send(
    "receiver gives notice before assignment",
    [
      v.getRequestBackstopExitInstruction({
        owner,
        margin: receiver,
        capacity,
      }),
    ],
    [owner],
  );
  const liability = await shard(),
    ledgerBefore = await cl(),
    initialVault = await c.token(vault);
  const untouched = await Promise.all(
    [
      B.position,
      B.record,
      C.position,
      maker.position,
      maker.record,
      maker.lane,
    ].map(read),
  );
  const markUnits = 89_979_000_006n * quoteUnits.perPriceSubatom;
  const originalExposure = position.core.q + opposite.core.q;
  assert.equal(originalExposure, 0n);
  const loss = lots * (100_000n * scale - markUnits);
  assert.equal(position.cash * scale - loss, (6n * scale) / 10n);
  const success = await build();
  const beforeReverted = await capture();
  await send(
    "late receiver release rolls back complete takeover",
    [
      success,
      v.getReleaseBackstopInstruction({
        owner,
        margin: receiver,
        position: receiverPosition,
        capacity,
        record: receiverRecord,
        budget,
      }),
    ],
    [owner],
    6023,
  );
  assert.deepEqual(await capture(), beforeReverted);
  await send(
    "E05 transfer lot and protect exact trader fraction during notice",
    [success],
  );
  const closed = await ip(A.position),
    held = await ip(receiverPosition),
    srcRecord = await record(A.record),
    dstRecord = await record(receiverRecord);
  const funded = v
    .getTraderResidualBalanceDecoder()
    .decode(await read(residual));
  const receipt = v.getIndividualClosureDecoder().decode(await read(closure));
  const pool = await shard(),
    ledgerAfter = await cl();
  assert.deepEqual(
    [
      closed.core.q,
      closed.cash,
      closed.core.basis,
      closed.core.checkpoint,
      closed.core.trading,
      closed.core.funding,
      closed.core.generation,
    ],
    [0n, 0n, 0n, 0n, 0n, 0n, position.core.generation + 1n],
  );
  assert.deepEqual(
    [
      held.core.q,
      held.core.basis,
      held.cash,
      dstRecord.indexed,
      srcRecord.indexed,
    ],
    [lots, lots * markUnits, committed, 1, 0],
  );
  assert.equal(held.core.q + (await ip(B.position)).core.q, 0n);
  assert.deepEqual(
    [
      funded.owner,
      funded.units,
      (await rootState(A.margin)).cash,
      pool.poolSubatoms - liability.poolSubatoms,
      pool.dustSubatoms,
    ],
    [A.signer.address, (6n * scale) / 10n, 0n, loss, liability.dustSubatoms],
  );
  assert.deepEqual(
    [
      ledgerBefore.activeAtoms - ledgerAfter.activeAtoms,
      ledgerAfter.settlementAtoms - ledgerBefore.settlementAtoms,
      await c.token(vault),
    ],
    [position.cash, position.cash, initialVault],
  );
  assert.equal(loss + funded.units, position.cash * scale);
  assert.equal(
    opposite.core.q * markUnits - opposite.core.basis,
    pool.poolSubatoms,
  );
  assert.deepEqual(
    [
      receipt.position,
      receipt.receiverPosition,
      receipt.quantity,
      receipt.price,
      receipt.fundingIndex,
      receipt.trading,
      receipt.funding,
    ],
    [A.position, receiverPosition, lots, markUnits, 0n, 0n, 0n],
  );
  assert.deepEqual(
    await Promise.all(
      [
        B.position,
        B.record,
        C.position,
        maker.position,
        maker.record,
        maker.lane,
      ].map(read),
    ),
    untouched,
  );
  const readI128 = (raw: Buffer, offset: number) =>
    raw.readBigUInt64LE(offset) + (raw.readBigInt64LE(offset + 8) << 64n);
  const page = Buffer.from(await read(destKey)),
    offset = 41 + dstRecord.offset * 60;
  assert.deepEqual(
    [
      page.readUInt32LE(offset),
      page.readBigUInt64LE(offset + 4),
      readI128(page, offset + 12),
      readI128(page, offset + 28),
      readI128(page, offset + 44),
    ],
    [
      1,
      dstRecord.cohortGeneration,
      lots,
      held.core.basis - committed * scale,
      committed,
    ],
  );
  if (keys[0] !== destKey)
    assert.equal(Buffer.from(await read(keys[0])).readUInt32LE(41), 0);
  const deadline = v
    .getBackstopCapacityDecoder()
    .decode(await read(capacity)).exitAfter;
  await c.main.flush();
  await c.main.rpc.call("surfnet_timeTravel", [
    { absoluteTimestamp: Number(deadline + 1n) * 1000 },
  ]);
  const beforeRelease = await capture();
  await send(
    "expired notice cannot release an occupied receiver",
    [
      v.getReleaseBackstopInstruction({
        owner,
        margin: receiver,
        position: receiverPosition,
        capacity,
        record: receiverRecord,
        budget,
      }),
    ],
    [owner],
    6023,
  );
  assert.deepEqual(await capture(), beforeRelease);
  await c.main.flush();
  writeFileSync(
    c.dir + "/summary.json",
    c.serialized({
      stats: c.main.checks,
      domain,
      market: id,
      trader: A.position,
      receiver: receiverPosition,
      closure,
      residual,
      originalCash: position.cash,
      lots,
      markUnits,
      loss,
      carry: funded.units,
      scale,
      closureBytes: (await read(closure)).length,
      closureRent: await c.h.rent((await read(closure)).length),
      residualBytes: (await read(residual)).length,
      residualRent: await c.h.rent((await read(residual)).length),
    }),
  );
}
