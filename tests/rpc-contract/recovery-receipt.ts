/** A frozen pair has signed equities +1 and -2 at the transfer mark.
 * Count the historical members until each settles, but transfer all four
 * economic lots exactly once. The independent short remains open throughout.
 */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import { getV03IsolatedDecoder, getV03MarginDecoder, getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import { fundReceiver, traderEntitlement } from "./v03-takeover-fixture.js";
import { quoteUnits } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import { recoveryBank } from "./recovery-bank.js";
import { includeRegister, register, shards } from "./recovery-shadow.js";

export async function trial(c: SettlementHarness) {
  assert.equal(shards, 1);
  const id = 8, scale = quoteUnits.perAtom;
  const { payer, domain, mint, vault, ledger, vaultAuthority, read, k, e, num,
    zero, governance, protocol, owner, wallet } = c;
  const f = await createCounterpartyFixture(c, id, undefined, {
    lots: 4n, depth: 100n, collateral: 80n, balances: [21n, 102n, 56n],
    shards, tickWidth: 8_000_000n,
  });
  const { A, B, C, send, settlement } = f;
  const { market, marketState, risk, layout } = f.input(A);
  const lane = await fundReceiver(c, f, 96, owner, wallet, 4n, 60n, 0n);
  const insurance = await k("ins", num(id)), insuranceAuthority = await k("ins_auth", num(id));
  const insuranceVault = await k("ins_vault", num(id), e(mint));
  const journal = await k("ins_journal", e(domain), num(id), zero);
  const funds = { domain, market, insurance, mint, insuranceAuthority, insuranceVault,
    ledger, vaultAuthority, vault, settlement, journal };
  await send("prepare receiver and insurance", [
    v.getPreparePositionRecordInstruction({ payer, layout, margin: lane.receiver,
      position: lane.receiverPosition, record: lane.receiverRecord }),
    v.getInitializeInsuranceJournalInstruction({ governance, protocol, domain, market,
      insurance, journal, limit: 12n }),
  ], [governance]);
  const prepare = async (actor: typeof A) => {
    const residual = await traderEntitlement(c, actor);
    await send("prepare residual " + actor.name, [
      v.getPrepareTraderResidualInstruction({ payer, domain, margin: actor.margin, residual }),
    ]);
    return residual;
  };
  const carryA = await prepare(A), carryC = await prepare(C);
  await f.reprice(120n);
  await f.relay(A, B, 120n, false, 1n);
  await f.relay(C, B, 120n, false, 3n);
  await f.refresh(101n);
  const rec = async (key: Address) => v.getExecutionRecordDecoder().decode(await read(key));
  const active = await rec(A.record), second = await rec(C.record);
  assert.deepEqual([active.shard, active.pageId, active.offset, active.cohortGeneration],
    [second.shard, second.pageId, second.offset, second.cohortGeneration]);
  const origin = { sourcePage: f.keys[0], riskShard: active.shard, side: active.side,
    pageId: active.pageId, offset: active.offset, incarnation: active.incarnation,
    generation: active.cohortGeneration };
  const word = (n: bigint) => {
    const bytes = Buffer.alloc(8);
    bytes.writeBigUInt64LE(n);
    return bytes;
  };
  const receipt = await k("receipt", e(domain), e(origin.sourcePage), Uint8Array.of(origin.offset),
    word(origin.incarnation), word(origin.generation));
  const progress = await k("receipt_settle", e(receipt));
  const images = recoveryBank(c, id);
  const { marketFeeCounters } = await import("@rivalt/sdk/unified-execution");
  await images.track(() => [A.position, B.position, C.position, f.maker.position, lane.receiverPosition],
    settlement, risk, await marketFeeCounters(market), [], progress);
  const extra = (ix: Instruction, writable: Address[], peer = false) => includeRegister({
    ...ix, accounts: [...ix.accounts!, ...Array.from(new Set(writable), address =>
      ({ address, role: AccountRole.WRITABLE })),
      ...(peer ? [{ address: layout, role: AccountRole.READONLY }] : [])],
  });
  const close = extra(v.getLiquidateCohortInstruction({
    ...funds, ...lane, receipt, progress, payer, marketState, risk, layout, origin,
    receiverSequence: (await rec(lane.receiverRecord)).sequence,
    policyRevision: getV03MarketRiskEntryDecoder(7).decode(await read(risk)).riskPolicyVersion,
  }), [origin.sourcePage, lane.destKey]);
  const settle = (actor: typeof A, carry: Address) => extra(v.getMaterializeReceiptInstruction({
    domain, market, margin: actor.margin, position: actor.position, record: actor.record,
    ledger, receipt, progress,
  }), [carry], true);
  const finish = extra(v.getFinalizeReceiptInstruction({ ...funds, receipt, progress }), [], true);
  await send("receipt insufficient insurance", [close], [], 6037);
  await send("fund twelve atoms including initial atom", [
    getMintToInstruction({ mint, token: wallet, mintAuthority: payer, amount: 11n }),
    v.getTopUpInsuranceInstruction({ ...funds, funder: owner, source: wallet, amount: 11n }),
  ], [owner]);
  const initialVault = await c.token(vault), initial = await f.cl();
  const rows: object[] = [];
  const pos = async (key: Address) => getV03IsolatedDecoder(7).decode(await read(key));
  async function check(label: string, remaining: number, finalized: boolean) {
    const transferred = remaining >= 0;
    const draw = finalized ? 2n : transferred ? 12n : 0n;
    const paid = remaining === 0 ? 1n : 0n;
    const writtenOff = remaining === 0 || remaining === 1 ? 2n : 0n;
    const pool = v.getSettlementShardDecoder().decode(await read(settlement));
    const lots = await Promise.all([A.position, B.position, C.position, f.maker.position,
      lane.receiverPosition].map(async key => (await pos(key)).core.q));
    assert.deepEqual(lots, [remaining === 0 ? 0n : 1n, -4n, remaining === 1 || remaining === 0 ? 0n : 3n,
      0n, transferred ? 4n : 0n]);
    const frozen = transferred ? lots[0] + lots[2] : 0n;
    assert.equal(lots.reduce((a, b) => a + b, 0n) - frozen, 0n);
    assert.equal(await c.token(insuranceVault), 12n - draw);
    assert.equal(await c.token(vault), initialVault + draw);
    const cl = await f.cl();
    const settled = transferred ? 75n + draw - paid : 0n;
    assert.equal(cl.activeAtoms - initial.activeAtoms, draw - settled);
    assert.equal(cl.settlementAtoms - initial.settlementAtoms, settled);
    assert.equal(cl.feeAtoms, initial.feeAtoms);
    assert(initialVault + draw >= cl.activeAtoms + cl.feeAtoms + cl.settlementAtoms);
    assert.equal(pool.poolSubatoms, (finalized ? 76n : transferred ? 64n : 0n) * scale);
    assert.equal(pool.dustSubatoms, 0n);
    if (transferred) {
      const p = v.getLiquidationSettlementDecoder().decode(await read(progress));
      const signed = (-1n + writtenOff - paid);
      assert.deepEqual([p.remaining, p.signedRemaining, p.paidUnits, p.writtenOffUnits, p.finalized],
        [remaining, signed * scale, paid * scale, writtenOff * scale, finalized]);
      // +76 on the independent short, plus unsettled historical equity.
      assert.equal(76n + signed - settled + draw - writtenOff, 0n);
      assert.equal(getV03MarginDecoder(7).decode(await read(A.margin)).cash, paid);
    } else {
      assert.equal(await c.h.read(receipt), null);
    }
    await images.capture();
    rows.push({ label, lots, remaining, finalized, pool: pool.poolSubatoms / scale, draw, paid, writtenOff });
  }
  const before = await read(register);
  await send("receipt rollback", [close, settle(B, carryA)], [], 6023);
  assert.deepEqual(await read(register), before);
  await check("rolled back", -1, false);
  await send("receipt transfer", [close]);
  await check("frozen", 2, false);
  await send("receipt premature", [finish], [], 6012);
  await send("receipt debtor", [settle(C, carryC)]);
  await check("debtor", 1, false);
  await send("receipt creditor", [settle(A, carryA)]);
  await check("materialized", 0, false);
  await send("receipt refund", [finish]);
  await check("finalized", 0, true);
  const book = v.getInsuranceJournalDecoder().decode(await read(journal));
  assert.deepEqual([book.grossDrawn, book.drawnTotal, book.refundedTotal, book.writtenOffUnits],
    [12n, 12n, 10n, 2n * scale]);
  await c.main.flush();
  await images.finalize();
  const tx = c.main.checks.filter(t => String(t.label).includes("individual receipt ")).map(t => ({
    label: String(t.label).split("individual ")[1], cu: t.computeUnits, keys: t.loadedAccounts,
    bytes: t.bytes, error: t.error,
  }));
  writeFileSync(c.dir + "/r05.json", c.serialized({ arm: "receipt", rows, tx }) + "\n");
}
