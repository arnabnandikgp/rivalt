import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import { getMintToInstruction } from "@solana-program/token";
import * as orders from "@rivalt/sdk/v03-orders";
import * as v from "@rivalt/sdk/v03";
import {
  buildV03RestingPlacement,
  buildV03ProfitPayment,
  withWithdrawalAccounts,
} from "@rivalt/sdk/v03-execution";
import {
  getV03IsolatedDecoder,
  getV03MarginDecoder,
  riskPageAddress,
  riskDirectoryPath,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import { fundReceiver, traderEntitlement } from "./v03-takeover-fixture.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

async function prepareConservationVector(
  c: SettlementHarness,
  f: Awaited<ReturnType<typeof createCounterpartyFixture>>,
) {
  const { A, B, C, maker, send, settlement, id } = f;
  const page = (side: "long" | "short", index: bigint): RiskPage => ({
    market: id,
    shard: 0,
    side,
    index,
  });
  const pages = [page("long", 1n), page("short", 1n), page("short", 2n)];
  const keys = await Promise.all(pages.map(riskPageAddress));
  for (const [i, p] of pages.entries())
    if (!(await c.h.read(keys[i]))) {
      for (const node of await riskDirectoryPath(p))
        if (await c.h.read(node.address)) c.dirs.add(node.address);
      await c.prepare(p);
    }
  const fill = async (
    actor: typeof A,
    buy: boolean,
    q: bigint,
    price: bigint,
  ) => {
    await f.reprice(price);
    const fee = (q * price * 2n + 9999n) / 10000n;
    const ix = await c.order(
      buy,
      q,
      q * price + (buy ? fee : -fee),
      [q],
      false,
      pages,
      {
        marketId: id,
        nominees: [maker],
        isolatedMargin: actor.margin,
        isolatedPosition: actor.position,
        traderSigner: actor.signer,
        fee,
      },
    );
    await c.prepareTable(ix);
    await send(
      "open conservation-vector position " + actor.name,
      [ix],
      [actor.signer],
    );
  };
  await fill(A, true, 4n, 2250n);
  await fill(C, true, 21n, 2300n);
  await f.refresh(2013n);
  for (const actor of [A, C]) {
    const ix = v.getCollectLossInstruction({
      ...f.input(actor),
      signer: c.payer,
    });
    await send("fund realized loss from " + actor.name, [
      {
        ...ix,
        accounts: [
          ...ix.accounts,
          ...[actor.position, settlement, keys[0]].map((address) => ({
            address,
            role: AccountRole.WRITABLE,
          })),
        ],
      },
    ]);
  }
  await fill(B, false, 25n, 2005n);
  const pay = buildV03ProfitPayment(
    {
      ...f.input(B),
      margin: maker.margin,
      record: maker.record,
      signer: maker.signer,
      requested: 6975n,
      minimum: 6975n,
    },
    { settlement, position: maker.position, pages: [] },
  );
  await send(
    "fund closed maker claim from actual earlier collections",
    [pay],
    [maker.signer],
  );
  assert.equal(
    v.getSettlementShardDecoder().decode(await c.read(settlement)).poolSubatoms,
    0n,
  );
  return keys;
}

export async function verifyCollectiveReceipt(
  c: SettlementHarness,
  golden = false,
) {
  assert([4,6].includes(clearingSchema));
  const {
    payer,
    domain,
    mint,
    vault,
    ledger,
    vaultAuthority,
    read,
    k,
    e,
    num,
    zero,
    governance,
    protocol,
  } = c;
  const target = golden
    ? {
        q: 25n,
        cash: 200n,
        positive: 100n,
        negative: 100n,
        draw: 125n,
        claim: 125n,
        mark: 2005n,
        rebound: 2300n,
        defaultMark: 2300n,
        independentDebt: 375n,
        offset: 2,
        page: 1n,
      }
    : {
        q: 4n,
        cash: 75n,
        positive: 1n,
        negative: 2n,
        draw: 12n,
        claim: 11n,
        mark: 101n,
        rebound: 120n,
        defaultMark: 160n,
        independentDebt: 60n,
        offset: 12,
        page: 0n,
      };
  const f = await createCounterpartyFixture(c, golden ? 11 : 12, undefined, {
    lots: target.q,
    depth: 100n,
    collateral: golden ? 7500n : 80n,
    balances: golden ? [1082n, 7011n, 6105n] : [21n, 102n, 56n],
    shards: 1,
    tickWidth: golden ? 30_000_000n : 8_000_000n,
  });
  const { A, B, C, send, settlement } = f;
  const { market, marketState, risk, layout } = f.input(A);
  const lane = await fundReceiver(
    c,
    f,
    96,
    c.owner,
    c.wallet,
    target.q,
    golden ? 6000n : 60n,
    0n,
  );
  const insurance = await k("ins", num(f.id)),
    insuranceAuthority = await k("ins_auth", num(f.id));
  const insuranceVault = await k("ins_vault", num(f.id), e(mint)),
    journal = await k("ins_journal", e(domain), num(f.id), zero);
  const carryA = await traderEntitlement(c, A),
    carryC = await traderEntitlement(c, C);
  await send(
    "prepare aggregate receiver and gross insurance allowance",
    [
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin: lane.receiver,
        position: lane.receiverPosition,
        record: lane.receiverRecord,
      }),
      v.getInitializeInsuranceJournalInstruction({
        governance,
        protocol,
        domain,
        market,
        insurance,
        journal,
        limit: target.draw,
      }),
    ],
    [governance],
  );
  for (const [actor, residual] of [
    [A, carryA],
    [C, carryC],
  ] as const)
    await send("prepare separate member entitlement " + actor.name, [
      v.getPrepareTraderResidualInstruction({
        payer,
        domain,
        margin: actor.margin,
        residual,
      }),
    ]);
  let keys = f.keys;
  if (golden) keys = await prepareConservationVector(c, f);
  else {
    await f.reprice(120n);
    await f.relay(A, B, 120n, false, 1n);
    await f.relay(C, B, 120n, false, 3n);
  }
  const record = async (addr: Address) =>
    v.getExecutionRecordDecoder().decode(await read(addr));
  const pos = async (addr: Address) =>
    getV03IsolatedDecoder(clearingSchema).decode(await read(addr));
  const root = async (addr: Address) =>
    getV03MarginDecoder(clearingSchema).decode(await read(addr));
  const pool = async () =>
    v.getSettlementShardDecoder().decode(await read(settlement));
  const active = await record(A.record),
    cActive = await record(C.record);
  const sourcePage = keys[0],
    scale = quoteUnits.perAtom;
  assert.deepEqual(
    [active.cohortGeneration, active.offset, active.pageId, active.shard],
    [cActive.cohortGeneration, target.offset, target.page, 0],
  );
  assert.deepEqual(
    [cActive.offset, cActive.shard, active.indexed],
    [target.offset, 0, 1],
  );
  const raw = async () => Buffer.from(await read(sourcePage));
  const at = 41 + 60 * active.offset,
    whole = 41 + 64 * 60 + 8 * active.offset;
  assert.deepEqual(
    [(await raw()).readUInt32LE(at), (await raw()).readBigUInt64LE(whole)],
    [2, target.cash],
  );
  const gen = (n: bigint) => {
    const bytes = Buffer.alloc(8);
    bytes.writeBigUInt64LE(n);
    return bytes;
  };
  const origin = {
    sourcePage,
    riskShard: active.shard,
    side: active.side,
    pageId: active.pageId,
    offset: active.offset,
    incarnation: active.incarnation,
    generation: active.cohortGeneration,
  };
  const receipt = await k(
    "receipt",
    e(domain),
    e(sourcePage),
    Uint8Array.of(origin.offset),
    gen(origin.incarnation),
    gen(origin.generation),
  );
  const progress = await k("receipt_settle", e(receipt));
  const funds = {
    domain,
    market,
    insurance,
    mint,
    insuranceAuthority,
    insuranceVault,
    ledger,
    vaultAuthority,
    vault,
    settlement,
    journal,
  };
  const writable = (address: Address) => ({
    address,
    role: AccountRole.WRITABLE,
  });
  const withExtra = (ix: Instruction, keys: Address[]): Instruction => ({
    ...ix,
    accounts: [...ix.accounts!, ...[...new Set(keys)].map(writable)],
  });
  const close = async () =>
    withExtra(
      v.getLiquidateCohortInstruction({
        ...funds,
        ...lane,
        receipt,
        progress,
        payer,
        marketState,
        risk,
        layout,
        origin,
        receiverSequence: (await record(lane.receiverRecord)).sequence,
        policyRevision: v.getMarketRiskEntryDecoder().decode(await read(risk))
          .riskPolicyVersion,
      }),
      [sourcePage, lane.destKey],
    );
  const finalize = v.getFinalizeReceiptInstruction({
    ...funds,
    receipt,
    progress,
  });
  const materialize = (a: typeof A, carry: Address) =>
    withExtra(
      v.getMaterializeReceiptInstruction({
        domain,
        market,
        margin: a.margin,
        position: a.position,
        record: a.record,
        ledger,
        receipt,
        progress,
      }),
      [carry],
    );
  const receiptState = async () =>
    v.getLiquidationSettlementDecoder().decode(await read(progress));
  const before = await Promise.all(
    [A.position, C.position, A.record, C.record].map(read),
  );
  await f.refresh(target.mark);
  const ix = await close();
  for (const actor of [A, C])
    for (const addr of [actor.margin, actor.position, actor.record])
      assert(
        !ix.accounts!.some((meta) => meta.address === addr),
        "aggregate commit included a member account",
      );
  await c.prepareTable(ix);
  await send("reject insufficient funded cohort insurance", [ix], [], 6037);
  assert.equal(await c.h.read(receipt), null);
  await send(
    "fund remaining insurance reservation",
    [
      getMintToInstruction({
        mint,
        token: c.wallet,
        mintAuthority: payer,
        amount: target.draw - 1n,
      }),
      v.getTopUpInsuranceInstruction({
        ...funds,
        funder: c.owner,
        source: c.wallet,
        amount: target.draw - 1n,
      }),
    ],
    [c.owner],
  );
  await f.refresh(target.rebound);
  await send("reject recovered tick", [ix], [], 6039);
  assert.equal(await c.h.read(receipt), null);
  await f.refresh(target.mark);
  const vaultBefore = await c.token(vault),
    bankBefore = await f.cl();
  const transfer = await close();
  const failureAfter = materialize(B, carryA);
  await c.prepareTable({
    ...transfer,
    accounts: [...transfer.accounts!, ...failureAfter.accounts!],
  });
  await send(
    "reject late member and roll back cohort draw",
    [transfer, failureAfter],
    [],
    6023,
  );
  assert.equal(await c.h.read(receipt), null);
  assert.equal(await c.token(insuranceVault), target.draw);
  assert.equal(await c.token(vault), vaultBefore);
  await send("commit funded mixed cohort", [transfer]);
  assert.deepEqual(
    await Promise.all([A.position, C.position, A.record, C.record].map(read)),
    before,
  );
  const frozen = v.getLiquidationReceiptDecoder().decode(await read(receipt)),
    current = await receiptState();
  assert.deepEqual(
    [
      frozen.cell.q,
      frozen.cell.cash,
      frozen.activeAtoms,
      frozen.equity,
      frozen.claimBound,
      frozen.deficitBound,
      frozen.refundBound,
    ],
    [
      target.q,
      target.cash * scale,
      target.cash,
      (target.positive - target.negative) * scale,
      target.claim * scale,
      target.draw * scale,
      target.draw * scale,
    ],
  );
  assert.deepEqual(
    [
      current.remaining,
      current.signedRemaining,
      (await pos(lane.receiverPosition)).core.q,
    ],
    [2, (target.positive - target.negative) * scale, target.q],
  );
  assert.deepEqual(
    [
      (await raw()).readUInt32LE(at),
      (await raw()).readBigUInt64LE(whole),
      (await raw()).readBigUInt64LE(at + 4),
    ],
    [0, 0n, origin.generation + 1n],
  );
  assert.deepEqual(
    [
      (await f.cl()).activeAtoms - bankBefore.activeAtoms,
      (await f.cl()).settlementAtoms - bankBefore.settlementAtoms,
      (await pool()).poolSubatoms,
      await c.token(insuranceVault),
      (await c.token(vault)) - vaultBefore,
    ],
    [
      -target.cash,
      target.cash + target.draw,
      (target.cash - target.claim) * scale,
      0n,
      target.draw,
    ],
  );
  await send("reject premature receipt finalization", [finalize], [], 6012);
  const staleRelease = withWithdrawalAccounts(
    v.getReleasePositionCashInstruction({
      ...f.input(A),
      owner: A.signer,
      position: A.position,
      amount: 1n,
    }),
    [{ id: f.id, state: marketState, risk }],
    [sourcePage],
  );
  await send(
    "reject cash release from retired generation",
    [staleRelease],
    [A.signer],
    6023,
  );
  const stalePage: RiskPage = {
    market: f.id,
    shard: 0,
    side: "long",
    index: origin.pageId,
  };
  const staleOrder = await c.order(
    false,
    1n,
    1n,
    undefined,
    false,
    [stalePage],
    {
      nominees: [f.maker],
      marketId: f.id,
      traderSigner: A.signer,
      isolatedMargin: A.margin,
      isolatedPosition: A.position,
      fee: 1n,
    },
  );
  await c.prepareTable(staleOrder);
  await send(
    "reject signed order from retired generation",
    [staleOrder],
    [A.signer],
    6023,
  );
  if (clearingSchema === 6) {
    const orderId=42n,order=await k("resting",e(A.margin),gen(orderId));
    const intent=v.getExecuteBestInstructionDataDecoder().decode(staleOrder.data!).intent;
    const {market:marketArg,...signed}=intent;
    const place=await buildV03RestingPlacement({...f.input(A),signer:A.signer,
      signing:await k("sign",e(domain)),order,...signed,marketArg,revision:0n,
      terms:{limitPrice:1_000_000n,explicit:false,partial:false,reduceOnly:true,trigger:0,triggerPrice:0n}},
      {traderPosition:A.position,pages:[stalePage]});
    const init=orders.getInitializeRestingOrderInstruction({signer:A.signer,margin:A.margin,id:orderId,order});
    await c.prepareTable({...place,accounts:[...init.accounts,...place.accounts!]});
    await send("T22 refuse placement on retired cohort before materialization",[init,place],[A.signer],6023);
    assert.equal(await c.h.read(order),null);
  }
  assert.deepEqual(
    await Promise.all([A.position, C.position, A.record, C.record].map(read)),
    before,
  );
  await f.refresh(target.defaultMark);
  const evidence = await k("default_case", e(domain), num(f.id), gen(1n));
  const detect = v.getRecordDefaultPendingInstruction({
    payer,
    ...f.input(B),
    position: B.position,
    evidence,
    epoch: 1n,
  });
  await send("verify independent bankrupt short after receipt was funded", [
    {
      ...detect,
      accounts: [
        ...detect.accounts,
        { address: keys[1], role: AccountRole.READONLY },
      ],
    },
  ]);
  assert.equal(
    v.getDefaultCaseDecoder().decode(await read(evidence)).deficit,
    target.independentDebt * scale,
  );
  const posA = materialize(A, carryA),
    posC = materialize(C, carryC);
  await send("settle frozen negative member after rebound", [posC]);
  let state = await receiptState();
  assert.deepEqual(
    [
      state.remaining,
      state.signedRemaining,
      state.writtenOffUnits,
      (await pos(C.position)).core.q,
    ],
    [1, target.positive * scale, target.negative * scale, 0n],
  );
  await send("reject repeated historical member", [posC], [], 6023);
  await send("settle frozen positive member after rebound", [posA]);
  state = await receiptState();
  assert.deepEqual(
    [
      state.remaining,
      state.signedRemaining,
      state.paidUnits,
      (await root(A.margin)).cash,
    ],
    [0, 0n, target.positive * scale, target.positive],
  );
  await send("refund excess to historical insurance source", [finalize]);
  const insuranceBook = v
    .getInsuranceJournalDecoder()
    .decode(await read(journal));
  assert.deepEqual(
    [
      (await receiptState()).finalized,
      (await pool()).poolSubatoms,
      await c.token(insuranceVault),
      (await c.token(vault)) - vaultBefore,
      insuranceBook.grossDrawn,
      insuranceBook.drawnTotal,
      insuranceBook.refundedTotal,
      insuranceBook.writtenOffUnits,
    ],
    [
      true,
      (target.cash + target.negative - target.positive) * scale,
      target.draw - target.negative,
      target.negative,
      target.draw,
      target.draw,
      target.draw - target.negative,
      target.negative * scale,
    ],
  );
  await send("reject repeated finalization", [finalize], [], 6023);
  await c.main.flush();
  writeFileSync(
    c.dir + "/summary.json",
    c.serialized({
      stats: c.main.checks,
      receipt,
      progress,
      sourcePage,
      origin,
      domain,
      market: f.id,
      qty: Number(target.q),
      receiverPosition: lane.receiverPosition,
      positive: A.position,
      negative: C.position,
      vault,
      insuranceVault,
      scale,
    }),
  );
}
