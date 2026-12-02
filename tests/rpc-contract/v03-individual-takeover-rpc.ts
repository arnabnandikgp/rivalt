/** Signed isolated takeovers with funded counterparties, physical insurance and default-cohort retention. */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { AccountRole, unwrapOption, type Address } from "@solana/kit";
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

type Scenario = "solvent" | "insured" | "pending";
async function takeoverFixture(c: SettlementHarness, scenario: Scenario) {
  const insured = scenario === "insured",
    pending = scenario === "pending";
  const {
    A: first,
    B,
    C,
    maker,
    reporter,
    feed,
    relay,
    makeOrder,
    collect,
    pay,
    send,
    input,
    keys,
    settlement,
    id,
    cl,
  } = await createCounterpartyFixture(c, pending ? 7 : insured ? 6 : 5);
  const A = pending ? C : first;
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
  const sourceId = pending ? 74 : insured ? 72 : 70;
  const source = await root(owner.address, sourceId);
  const receiver = await root(owner.address, sourceId + 1);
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
        id: sourceId,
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
        id: sourceId + 1,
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
  await relay(first, B, 100_000n);
  if (pending) {
    const buy = await makeOrder(C, true, 100_000n, 10_002_000_000n, lots);
    await c.prepareTable(buy);
    await send(
      "independent long faces an ordinary funded maker",
      [buy],
      [C.signer],
    );
  }
  const position = await ip(A.position),
    opposite = await ip(B.position);
  assert.deepEqual(
    [position.core.q, position.cash, opposite.core.q],
    [
      lots,
      pending ? 1_052_080_000n : insured ? 1_000_000_000n : 1_002_100_000n,
      -lots,
    ],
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
  const pages = [...new Set([keys[pending ? 2 : 0], destKey])];
  const insurance = await k("ins", num(id)),
    insuranceAuthority = await k("ins_auth", num(id));
  const insuranceVault = await k("ins_vault", num(id), e(mint)),
    journal = await k("ins_journal", e(domain), num(id), zero);
  const build = async (
    witnesses = pages,
    stale = false,
    withInsurance = false,
  ) => {
    const r = await record(A.record),
      b = await record(receiverRecord),
      riskNow = await snapshot();
    const fields = {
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
    };
    const ix = withInsurance
      ? v.getLiquidateIsolatedInsuredInstruction({
          ...fields,
          insurance,
          insuranceAuthority,
          insuranceVault,
          journal,
          mint,
          vaultAuthority: c.vaultAuthority,
        })
      : v.getLiquidateIsolatedInstruction(fields);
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
    insurance,
    insuranceVault,
    journal,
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
  return {
    A,
    first,
    B,
    C,
    maker,
    collect,
    pay,
    send,
    input,
    keys,
    settlement,
    id,
    cl,
    domain,
    payer,
    owner,
    zero,
    k,
    e,
    num,
    read,
    governance,
    protocol,
    vault,
    mint,
    wallet,
    market,
    marketState,
    risk,
    layout,
    budget,
    receiver,
    receiverPosition,
    receiverRecord,
    capacity,
    residual,
    lots,
    committed,
    scale,
    ip,
    rootState,
    record,
    snapshot,
    shard,
    position,
    opposite,
    closure,
    destKey,
    pages,
    insurance,
    insuranceAuthority,
    insuranceVault,
    journal,
    build,
    capture,
    reject,
    mark,
  };
}
type Fixture = Awaited<ReturnType<typeof takeoverFixture>>;
async function verifyCoveredGap(c: SettlementHarness, fixture: Fixture) {
  const {
    A,
    B,
    C,
    maker,
    send,
    id,
    cl,
    domain,
    payer,
    owner,
    read,
    governance,
    protocol,
    vault,
    mint,
    wallet,
    market,
    budget,
    receiver,
    receiverPosition,
    receiverRecord,
    capacity,
    lots,
    committed,
    scale,
    ip,
    record,
    snapshot,
    shard,
    position,
    opposite,
    closure,
    pages,
    insurance,
    insuranceAuthority,
    insuranceVault,
    journal,
    build,
    capture,
    reject,
    mark,
  } = fixture;
  const target = 200_000_000n;
  const funding = {
    funder: owner,
    source: wallet,
    domain,
    market,
    mint,
    insuranceAuthority,
    insuranceVault,
    insurance,
  };
  await send(
    "prepare gross epoch insurance budget",
    [
      v.getInitializeInsuranceJournalInstruction({
        governance,
        protocol,
        domain,
        market,
        insurance,
        journal,
        limit: target,
      }),
      getMintToInstruction({
        mint,
        token: wallet,
        mintAuthority: payer,
        amount: target - 1n,
      }),
      v.getTopUpInsuranceInstruction({ ...funding, amount: target - 2n }),
    ],
    [governance, owner],
  );
  assert.equal(await c.token(insuranceVault), target - 1n);
  await c.prepareTable(await build(pages, false, true));
  await mark(95_000_000_000n);
  await reject(
    "A01 exact positive maintenance protects the position",
    await build(pages, false, true),
    6039,
  );
  await mark(88_000_000_000n);
  await reject(
    "A04 insurance one atom short preserves exposure and custody",
    await build(pages, false, true),
    6037,
  );
  await send(
    "supply the last real insurance atom",
    [v.getTopUpInsuranceInstruction({ ...funding, amount: 1n })],
    [owner],
  );
  const ix = await build(pages, false, true),
    ledgerBefore = await cl(),
    initialVault = await c.token(vault);
  const initialPeer = await Promise.all(
    [
      B.position,
      B.record,
      C.position,
      maker.position,
      maker.record,
      maker.lane,
    ].map(read),
  );
  const before = await capture();
  await send(
    "A04 late release reverts insured closure and SPL transfer",
    [
      ix,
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
  assert.deepEqual(await capture(), before);
  await send("A01 A04 physically cover the verified 200 dollar gap", [ix]);
  const actual = await ip(A.position),
    held = await ip(receiverPosition),
    bank = await cl(),
    fund = v.getInsuranceJournalDecoder().decode(await read(journal));
  assert.deepEqual(
    [
      actual.cash,
      actual.core.q,
      actual.core.trading,
      actual.core.funding,
      (await record(A.record)).indexed,
      held.core.q,
      (await record(receiverRecord)).indexed,
    ],
    [0n, 0n, 0n, 0n, 0, lots, 1],
  );
  assert.deepEqual(
    [held.cash, held.core.basis, held.core.q + (await ip(B.position)).core.q],
    [committed, lots * 88_000n * scale, 0n],
  );
  assert.deepEqual(
    [
      await c.token(insuranceVault),
      await c.token(vault),
      v.getMarketInsuranceDecoder().decode(await read(insurance)).funded,
    ],
    [0n, initialVault + target, 0n],
  );
  assert.deepEqual(
    [
      bank.activeAtoms - ledgerBefore.activeAtoms,
      bank.settlementAtoms - ledgerBefore.settlementAtoms,
      bank.feeAtoms - ledgerBefore.feeAtoms,
    ],
    [-1_000_000_000n, 1_200_000_000n, 0n],
  );
  assert.deepEqual(
    [
      fund.drawnTotal,
      fund.grossDrawn,
      fund.refundedTotal,
      fund.refundUnits,
      fund.writtenOffUnits,
    ],
    [target, target, 0n, 0n, target * scale],
  );
  const claims = opposite.core.q * 88_000n * scale - opposite.core.basis;
  assert.equal((await shard()).poolSubatoms, 1_200_000_000n * scale);
  assert.equal(claims, (await shard()).poolSubatoms);
  assert.equal((await snapshot()).settlementStatus, 0);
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
    initialPeer,
  );
  await c.main.flush();
  writeFileSync(
    c.dir + "/summary.json",
    c.serialized({
      stats: c.main.checks,
      domain,
      market: id,
      closure,
      trader: A.position,
      receiver: receiverPosition,
      lots,
      originalCash: position.cash,
      vault,
      insuranceVault,
      scale,
      target,
      price: 88_000n * scale,
    }),
  );
}
async function verifySolvent(c: SettlementHarness, fixture: Fixture) {
  const {
    A,
    B,
    C,
    maker,
    send,
    keys,
    id,
    cl,
    domain,
    owner,
    read,
    vault,
    market,
    budget,
    receiver,
    receiverPosition,
    receiverRecord,
    capacity,
    residual,
    lots,
    committed,
    scale,
    ip,
    rootState,
    record,
    shard,
    position,
    opposite,
    closure,
    destKey,
    pages,
    build,
    capture,
    reject,
    mark,
  } = fixture;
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
async function verifyFrozen(c: SettlementHarness, fixture: Fixture) {
  const {
    A,
    first,
    B,
    C,
    maker,
    collect,
    pay,
    send,
    input,
    keys,
    id,
    domain,
    payer,
    k,
    e,
    num,
    read,
    vault,
    mint,
    risk,
    receiverPosition,
    lots,
    scale,
    ip,
    rootState,
    shard,
    closure,
    build,
    capture,
    reject,
    mark,
  } = fixture;

  await mark(89_900_000_000n);
  await collect(A);
  const cash = 42_080_000n,
    backed = 1_010_000_000n * scale;
  assert.deepEqual(
    [(await ip(A.position)).cash, (await shard()).poolSubatoms],
    [cash, backed],
  );
  const epoch = Buffer.alloc(8);
  epoch.writeBigUInt64LE(1n);
  const evidence = await k("default_case", e(domain), num(id), epoch);
  const obs = v.getRecordDefaultPendingInstruction({
    payer,
    ...input(first),
    position: first.position,
    evidence,
    epoch: 1n,
  });
  await send("verify separate debtor and persist default", [
    {
      ...obs,
      accounts: [
        ...obs.accounts,
        { address: keys[0], role: AccountRole.READONLY },
      ],
    },
  ]);
  assert.equal(
    v.getDefaultCaseDecoder().decode(await read(evidence)).deficit,
    7_900_000n * scale,
  );
  await mark(95_000_000_000n);
  await reject(
    "recovery uncertainty alone cannot force closure",
    await build(),
    6039,
  );
  await mark(89_940_000_000n);
  const frozen = 4_000_000n * scale;
  const riskBefore = await read(risk),
    fundedBefore = await shard(),
    vaultBefore = await c.token(vault);
  const untouched = await Promise.all(
    [first.position, B.position, maker.position].map(read),
  );
  await send("transfer lot during default and retain flat cohort gain", [
    await build(),
  ]);
  const closed = await ip(A.position),
    held = await ip(receiverPosition),
    receipt = v.getIndividualClosureDecoder().decode(await read(closure));
  assert.deepEqual(
    [
      closed.core.q,
      closed.core.trading,
      closed.core.funding,
      closed.cash,
      (await rootState(A.margin)).cash,
      held.core.q,
    ],
    [0n, frozen, 0n, 0n, cash, lots],
  );
  assert.deepEqual(
    [unwrapOption(receipt.frozenClaimEpoch), receipt.trading, receipt.funding],
    [1n, frozen, 0n],
  );
  assert.equal((await shard()).poolSubatoms, fundedBefore.poolSubatoms);
  assert.equal(await c.token(vault), vaultBefore);
  assert.deepEqual(await read(risk), riskBefore);
  assert.deepEqual(
    await Promise.all([first.position, B.position, maker.position].map(read)),
    untouched,
  );
  const beforePay = await capture();
  await send(
    "owner cannot pay the flat gain while default persists",
    [pay(A, 1n)],
    [A.signer],
    6020,
  );
  assert.deepEqual(await capture(), beforePay);
  await send(
    "owner withdraws the funded residual",
    [
      v.getWithdrawInstruction({
        owner: A.signer,
        domain,
        margin: A.margin,
        ledger: c.ledger,
        mint,
        vaultAuthority: c.vaultAuthority,
        vault,
        wallet: A.wallet.address,
        amount: cash,
      }),
    ],
    [A.signer],
  );
  assert.equal(await c.token(vault), vaultBefore - cash);
  assert.equal((await ip(A.position)).core.trading, frozen);
  assert.equal((await shard()).poolSubatoms, backed);
  assert.deepEqual(await read(risk), riskBefore);
  const all = await Promise.all(
    [
      first.position,
      B.position,
      C.position,
      maker.position,
      receiverPosition,
    ].map(ip),
  );
  const price = 89_940n * scale;
  assert.equal(
    all.reduce((sum, p) => sum + p.core.q, 0n),
    0n,
  );
  assert.equal(
    all.reduce(
      (sum, p) =>
        sum +
        p.core.q * price -
        p.core.basis +
        p.core.trading +
        p.core.funding +
        p.core.checkpoint,
      0n,
    ),
    backed,
  );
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
      scale,
      lots,
      cash,
      frozen,
      backed,
      vault,
      wallet: A.wallet.address,
    }),
  );
}
export async function verifyIndividualTakeover(
  c: SettlementHarness,
  scenario: Scenario = "solvent",
) {
  const fixture = await takeoverFixture(c, scenario);
  if (scenario === "insured") return verifyCoveredGap(c, fixture);
  if (scenario === "pending") return verifyFrozen(c, fixture);
  return verifySolvent(c, fixture);
}
