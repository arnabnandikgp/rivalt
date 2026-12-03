import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import { readV03FundingReport } from "@rivalt/sdk/v03-funding";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import {
  riskPageAddress,
  riskDirectoryPath,
  getV03IsolatedDecoder,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import {
  fundReceiver,
  traderEntitlement,
  individualClosure,
  takeoverPages,
} from "./v03-takeover-fixture.js";
import { quoteUnits } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function verifyFrozenMaker(c: SettlementHarness) {
  const {
    payer,
    domain,
    ledger,
    vault,
    mint,
    vaultAuthority,
    k,
    num,
    e,
    zero,
    read,
    governance,
    protocol,
  } = c;
  const f = await createCounterpartyFixture(c, 10, undefined, {
    lots: 2n,
    depth: 16n,
    collateral: 13n,
    balances: [11n, 40n, 40n],
    tickWidth: 2_000_000n,
    funding: true,
  });
  const { A, B, maker, send, settlement, id } = f,
    { market, marketState, risk, layout } = f.input(A);
  const lane = await fundReceiver(c, f, 166, c.owner, c.wallet, 2n, 20n, 0n);
  const residual = await traderEntitlement(c, A),
    insurance = await k("ins", num(id)),
    insuranceAuthority = await k("ins_auth", num(id));
  const insuranceVault = await k("ins_vault", num(id), e(mint)),
    journal = await k("ins_journal", e(domain), num(id), zero);
  const funds = {
    domain,
    ledger,
    vault,
    mint,
    vaultAuthority,
    market,
    insurance,
    insuranceVault,
    insuranceAuthority,
    journal,
    settlement,
  };
  await send(
    "fund and bind the two-atom gross insurance source",
    [
      getMintToInstruction({
        mint,
        mintAuthority: payer,
        token: c.wallet,
        amount: 1n,
      }),
      v.getTopUpInsuranceInstruction({
        ...funds,
        funder: c.owner,
        source: c.wallet,
        amount: 1n,
      }),
      v.getInitializeInsuranceJournalInstruction({
        governance,
        protocol,
        domain,
        market,
        insurance,
        journal,
        limit: 2n,
      }),
    ],
    [c.owner, governance],
  );
  await send("prepare receiver and trader residual", [
    v.getPreparePositionRecordInstruction({
      payer,
      layout,
      margin: lane.receiver,
      position: lane.receiverPosition,
      record: lane.receiverRecord,
    }),
    v.getPrepareTraderResidualInstruction({
      payer,
      domain,
      margin: A.margin,
      residual,
    }),
  ]);
  await f.reprice(100n);
  const open = await f.makeOrder(A, true, 100n, 101n, 1n);
  await c.prepareTable(open);
  await send("create opposite positions at one hundred", [open], [A.signer]);
  const ip = async (addr: Address) =>
    getV03IsolatedDecoder(4).decode(await read(addr));
  const rec = async (addr: Address) =>
    v.getExecutionRecordDecoder().decode(await read(addr));
  const policy = async () =>
    v.getMarketRiskEntryDecoder().decode(await read(risk));
  const pool = async () =>
    v.getSettlementShardDecoder().decode(await read(settlement));
  const claims = (p: Awaited<ReturnType<typeof ip>>, price: bigint) =>
    p.core.q * price -
    p.core.basis +
    p.core.trading +
    p.core.funding +
    p.core.checkpoint;
  const s = quoteUnits.perAtom;
  await f.refresh(94n);
  const trader = await ip(A.position),
    closure = await individualClosure(c, A.position, trader.core.generation);
  const receive = v.getLiquidateIsolatedInstruction({
    ...f.input(A),
    ...lane,
    payer,
    ledger,
    vault,
    residual,
    closure,
    position: A.position,
    generation: trader.core.generation,
    traderSequence: (await rec(A.record)).sequence,
    receiverSequence: (await rec(lane.receiverRecord)).sequence,
    policyRevision: (await policy()).riskPolicyVersion,
  });
  const individual = {
    ...receive,
    accounts: [
      ...receive.accounts,
      ...takeoverPages(settlement, [f.keys[0], lane.destKey]),
    ],
  };
  await c.prepareTable(individual);
  await send("give funded receiver an existing long at ninety-four", [
    individual,
  ]);
  const price = 113_400_000n;
  const observed = oracle.getLocalMarkDecoder().decode(await read(f.feed));
  await send(
    "publish fractional bankruptcy snapshot",
    [
      oracle.getPublishInstruction({
        authority: f.reporter,
        feed: f.feed,
        expected: observed.sequence,
        price,
        confidence: 0n,
      }),
    ],
    [f.reporter],
  );
  const funding = await k("fund", num(id));
  await send("authenticate fractional bankruptcy snapshot", [
    v.getRefreshFundingMarkInstruction({
      domain,
      market,
      marketState,
      risk,
      feed: f.feed,
      funding,
    }),
  ]);
  assert.equal(
    (await readV03FundingReport(c.main.rpc, 0, id, 4)).kind,
    "ready",
  );
  assert.equal(
    claims(await ip(lane.receiverPosition), price * quoteUnits.perPriceSubatom),
    (194n * s) / 10n,
  );
  const old = await rec(maker.record),
    sourcePage = f.keys[3];
  assert.deepEqual(
    [old.indexed, old.side, old.pageId, old.offset],
    [1, 1, 0n, 56],
  );
  const key = {
    sourcePage,
    side: old.side,
    pageId: old.pageId,
    offset: old.offset,
    incarnation: old.incarnation,
    generation: old.cohortGeneration,
    riskShard: old.shard,
  };
  const u64 = (n: bigint) => {
    const bytes = Buffer.alloc(8);
    bytes.writeBigUInt64LE(n);
    return bytes;
  };
  const build = async (origin: typeof key) => {
    const receipt = await k(
      "receipt",
      e(domain),
      e(origin.sourcePage),
      Uint8Array.of(origin.offset),
      u64(origin.incarnation),
      u64(origin.generation),
    );
    const progress = await k("receipt_settle", e(receipt));
    const ix = v.getLiquidateCohortInstruction({
      ...funds,
      ...lane,
      payer,
      marketState,
      risk,
      layout,
      origin,
      receipt,
      progress,
      receiverSequence: (await rec(lane.receiverRecord)).sequence,
      policyRevision: (await policy()).riskPolicyVersion,
    });
    return {
      receipt,
      progress,
      ix: {
        ...ix,
        accounts: [
          ...ix.accounts,
          ...[...new Set([origin.sourcePage, lane.destKey])].map((address) => ({
            address,
            role: AccountRole.WRITABLE,
          })),
        ],
      },
    };
  };
  const { receipt, progress, ix } = await build(key);
  await c.prepareTable(ix);
  const wrong: RiskPage = {
    market: id,
    side: "short",
    shard: (key.riskShard + 1) % 16,
    index: 0n,
  };
  const other = await riskPageAddress(wrong);
  if (!(await c.h.read(other))) {
    for (const item of await riskDirectoryPath(wrong))
      if (await c.h.read(item.address)) c.dirs.add(item.address);
    await c.prepare(wrong);
  }
  const foreign = await build({ ...key, sourcePage: other });
  await send(
    "reject source supplied from a different risk shard",
    [foreign.ix],
    [],
    6021,
  );
  const stale = await build({ ...key, generation: key.generation + 1n });
  await send("reject wrong cohort generation", [stale.ix], [], 6023);
  const before = await read(maker.position),
    vaultStart = await c.token(vault);
  await send("net frozen maker short against actual backstop long", [ix]);
  assert.deepEqual(await read(maker.position), before);
  const backstop = await ip(lane.receiverPosition);
  assert.deepEqual(
    [backstop.core.q, backstop.core.trading],
    [0n, (194n * s) / 10n],
  );
  const r = v.getLiquidationReceiptDecoder().decode(await read(receipt));
  // All members' keys lie in [112,114). The short's equity is -0.4.
  assert.deepEqual(
    [
      r.cell.q,
      r.equity,
      r.deficitBound,
      r.claimBound,
      r.drawAtoms,
      r.refundBound,
    ],
    [-1n, (-4n * s) / 10n, (14n * s) / 10n, (6n * s) / 10n, 2n, 2n * s],
  );
  const staleCandidate = await c.order(
    true,
    1n,
    200n,
    undefined,
    false,
    [{ market: id, side: "short", shard: old.shard, index: 0n }],
    {
      nominees: [maker],
      marketId: id,
      traderSigner: B.signer,
      isolatedMargin: B.margin,
      isolatedPosition: B.position,
      fee: 1n,
    },
  );
  await c.prepareTable(staleCandidate);
  await send(
    "reject stale signed maker candidate before matching",
    [staleCandidate],
    [B.signer],
    6023,
  );
  assert.equal(
    (await readV03FundingReport(c.main.rpc, 0, id, 4)).kind,
    "insufficient-depth",
  );
  const frozen = v.getLiquidationReceiptDecoder().decode(await read(receipt));
  const boundary = (await policy()).nextFundingTime;
  await c.main.flush();
  await c.main.rpc.call("surfnet_timeTravel", [
    { absoluteTimestamp: Number(boundary + 121n) * 1000 },
  ]);
  await send("finalize a new funding epoch with the receipt outstanding", [
    v.getFinalizeFundingInstruction({
      domain,
      market,
      risk,
      funding,
      accumulator: await k("fund_acc", num(id)),
      epoch: 0n,
    }),
  ]);
  assert.equal((await policy()).fundingEpoch, frozen.fundingEpoch + 1n);
  const settle = v.getMaterializeReceiptInstruction({
    domain,
    market,
    margin: maker.margin,
    position: maker.position,
    record: maker.record,
    ledger,
    receipt,
    progress,
  });
  await send("settle the market's frozen committed maker debt", [settle]);
  assert.deepEqual(
    [(await ip(maker.position)).cash, (await ip(maker.position)).core.q],
    [0n, 0n],
  );
  const final = v.getFinalizeReceiptInstruction({
    ...funds,
    receipt,
    progress,
  });
  await send("refund to insurance and retain its fractional entitlement", [
    final,
  ]);
  const source = v.getInsuranceJournalDecoder().decode(await read(journal));
  assert.deepEqual(
    [
      source.grossDrawn,
      source.refundUnits,
      source.writtenOffUnits,
      await c.token(insuranceVault),
      (await c.token(vault)) - vaultStart,
    ],
    [2n, (6n * s) / 10n, (4n * s) / 10n, 1n, 1n],
  );
  assert.equal((await pool()).poolSubatoms, (194n * s) / 10n);
  assert.equal(
    claims(backstop, price * quoteUnits.perPriceSubatom),
    (await pool()).poolSubatoms,
  );
  await c.main.flush();
  writeFileSync(
    c.dir + "/summary.json",
    c.serialized({
      stats: c.main.checks,
      receipt,
      progress,
      market: id,
      source: insuranceVault,
      receiver: lane.receiverPosition,
    }),
  );
}
