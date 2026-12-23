/** The ambient release site has no GPR4 instruction or account decoder.
 * This harness exercises the isolated GPR4 image only. */
import assert from "node:assert/strict";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import * as v from "@rivalt/sdk/v03";
import { getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { marketFeeCounters } from "@rivalt/sdk/unified-execution";
import { getV03IsolatedDecoder } from "./gpr3-layout.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import {
  fundReceiver,
  individualClosure,
  traderEntitlement,
  takeoverPages,
  type MarketFixture,
} from "./v03-takeover-fixture.js";
import { quoteUnits } from "./v03-profile.js";

type Actor = MarketFixture["A"];
type Offer = { payer: Keypair; signers: Keypair[]; ixs: Instruction[] };
export type Inputs = {
  orderId?: bigint;
  lane: Awaited<ReturnType<typeof fundReceiver>>;
  seal: Instruction;
  evidence: Address;
  funds: {
    insurance: Address;
    insuranceVault: Address;
    insuranceAuthority: Address;
    fees: Address;
  };
  journal: Address;
  sweep: Instruction;
  principal: bigint;
  fee: bigint;
  partial: bigint;
  cutoff: bigint;
  n: bigint;
  users: Actor[];
  batch: (stage: string, offers: Offer[]) => Promise<number>;
};
const unit = quoteUnits.perAtom;
const write = (address: Address) => ({ address, role: AccountRole.WRITABLE });
const ro = (address: Address) => ({ address, role: AccountRole.READONLY });
const plus = (ix: Instruction, ...keys: Address[]) => ({
  ...ix,
  accounts: [...ix.accounts!, ...keys.map(write)],
});
const omit = (ix: Instruction, key: Address) => ({
  ...ix,
  accounts: ix.accounts!.filter((x) => x.address !== key),
});

export async function moving(
  c: SettlementHarness,
  f: MarketFixture,
  params: Inputs,
) {
  const { payer, read, k, e, num, domain, vault, vaultAuthority, mint } = c;
  const { A, B, C, id, send, maker, settlement, keys } = f;
  const {
    lane,
    evidence,
    funds,
    journal,
    sweep,
    principal,
    fee,
    partial,
    cutoff,
    n,
    users,
    batch,
  } = params;
  const { insurance, insuranceVault, insuranceAuthority, fees } = funds;
  const { risk, layout, market } = f.input(A);
  const ip = async (key: Address) =>
    getV03IsolatedDecoder(7).decode(await read(key));
  const rec = async (key: Address) =>
    v.getExecutionRecordDecoder().decode(await read(key));
  const snap = async () =>
    getV03MarketRiskEntryDecoder(7).decode(await read(risk));
  const readLast = async (key: Address, len: number) => {
    const b = Buffer.from(await read(key));
    return Array.from({ length: len }, (_, i) => {
      const p = b.length - 16 * (len - i);
      return (b.readBigInt64LE(p + 8) << 64n) + b.readBigUInt64LE(p);
    });
  };
  const reserve = async (key: Address) => {
    const [price, index, face, budget, outstanding, left] = await readLast(
      key,
      6,
    );
    assert(
      [price, index, face, budget, outstanding, left].every(
        (x) => x % unit === 0n,
      ),
    );
    return [price, index, face, budget, outstanding, left].map((x) => x / unit);
  };
  const tag = async () => readLast(maker.position, 2);
  const claim = async (u: Actor, amount: bigint, key = evidence) =>
    plus(await f.pay(u, amount), key);
  const makerAccount = {
    ...B,
    signer: maker.signer,
    margin: maker.margin,
    position: maker.position,
    record: maker.record,
  };
  const seal = plus(
    {
      ...params.seal,
      accounts: params.seal.accounts!.map((m) =>
        m.address === maker.record || m.address === maker.position
          ? write(m.address)
          : m,
      ),
    },
    evidence,
  );
  const winner = users[0];
  const stack = process.env.RIVALT_GPR5 === "stack";
  const firstFace = (cutoff === 89n ? 31n : 30n) * n;
  const per = cutoff === 89n ? 15n : 21n;
  const debit = cutoff === 91n ? n : 0n;
  const firstBudget = principal + partial + debit;
  const firstOpen = firstBudget - per * n;
  assert(n % 2n === 0n);
  await send("require fee sweep", [seal], [], 6013);
  await send("consolidate all counters", [sweep]);
  const before = await c.token(vault);
  const beforeInsurance = await c.token(insuranceVault);
  const pre = await f.cl();
  const oldRecord = await rec(maker.record);
  await f.refresh(cutoff);
  await send("reject omitted live maker", [omit(seal, maker.record)], [], 6012);
  await send("reject omitted default record", [omit(seal, evidence)], [], 6034);
  await send("rollback cut and insurance transfer", [seal, sweep], [], 6009);
  await send("live cutoff and takeover G1", [seal]);
  assert.equal((await snap()).settlementStatus, 0);
  assert.equal(await c.token(vault), before + partial);
  assert.equal(await c.token(insuranceVault), beforeInsurance - partial);
  const sealed = await reserve(evidence);
  assert.deepEqual(sealed, [
    cutoff,
    0n,
    firstFace,
    firstBudget,
    stack ? 30n * n : firstFace,
    stack ? per * n : firstBudget,
  ]);
  const m = await ip(maker.position),
    receiver = await ip(lane.receiverPosition),
    debtor = await ip(A.position);
  assert.deepEqual(
    [m.core.q, m.core.basis, m.core.trading, m.cash],
    [-n, -cutoff * n * unit, firstOpen * unit, 60n * n - debit],
  );
  assert.deepEqual(
    [
      receiver.core.q,
      receiver.core.basis,
      receiver.cash,
      debtor.cash,
      debtor.core.q,
      debtor.core.trading,
    ],
    [n, cutoff * n * unit, 30n * n, 0n, 0n, 0n],
  );
  const post = await f.cl();
  assert.equal(post.settlementAtoms - pre.settlementAtoms, firstBudget);
  assert.equal(pre.activeAtoms - post.activeAtoms, principal + debit);
  const fresh = await rec(maker.record);
  assert.equal(fresh.sequence, oldRecord.sequence + 1n);
  assert.equal(fresh.indexed, 1);
  assert.equal((await rec(lane.receiverRecord)).indexed, 1);
  assert.equal((await rec(A.record)).indexed, 0);
  assert.equal((await ip(winner.position)).core.trading, 30n * unit);
  await send(
    "no excess release",
    [await claim(winner, per + 1n)],
    [winner.signer],
    6012,
  );
  await send(
    "require matching generation",
    [await f.pay(winner, per)],
    [winner.signer],
    6034,
  );
  const receipts = [evidence],
    books = [sealed];
  let previous = 0,
    sweptAgain = 0n;
  let locked = firstOpen,
    qty = n,
    ownerCase = evidence;
  if (cutoff === 91n || stack) {
    const second = await fundReceiver(
      c,
      f,
      252,
      c.owner,
      c.wallet,
      n,
      30n * n,
      0n,
    );
    const residual = await traderEntitlement(c, C);
    await send("prepare fresh receiver and C", [
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin: second.receiver,
        position: second.receiverPosition,
        record: second.receiverRecord,
      }),
      v.getPrepareTraderResidualInstruction({
        payer,
        domain,
        margin: C.margin,
        residual,
      }),
    ]);
    await f.reprice(120n);
    await send(
      "new borrower long with G1 outstanding",
      [await f.makeOrder(C, true, 120n, 120n * n + fee, n)],
      [C.signer],
    );
    sweptAgain = (((2n * n + fee) % 4n) + fee) / 4n;
    if (sweptAgain > 0n) {
      const held = await c.token(insuranceVault);
      await send("fold new fee before second default", [sweep]);
      assert.equal(await c.token(insuranceVault), held + sweptAgain);
    }
    const next = Buffer.alloc(8);
    next.writeBigUInt64LE(2n);
    const evidence2 = await k("default_case", e(domain), num(id), next);
    await f.refresh(cutoff);
    const pending = v.getRecordDefaultPendingInstruction({
      payer,
      ...f.input(C),
      position: C.position,
      evidence: evidence2,
      epoch: 2n,
    });
    await send("G2 pending", [
      { ...pending, accounts: [...pending.accounts, ro(keys[0])] },
    ]);
    assert.equal((await snap()).settlementStatus, 1);
    assert.equal(
      v.getDefaultCaseDecoder().decode(await read(evidence2)).deficit,
      (100n - cutoff) * n * unit,
    );
    await send(
      "ordinary payments held",
      [await f.pay(B, 1n)],
      [B.signer],
      6020,
    );
    await send(
      "wrong generation cannot pay G1",
      [await claim(winner, per, evidence2)],
      [winner.signer],
      6034,
    );
    const pay = await claim(winner, per);
    await send(
      "rollback G1 during G2",
      [pay, await f.pay(B, 1n)],
      [winner.signer, B.signer],
      6020,
    );
    assert.deepEqual(await reserve(evidence), sealed);
    await send("pay sealed G1 during pending G2", [pay], [winner.signer]);
    previous = 1;
    await send("deny replay during hold", [pay], [winner.signer], 6020);
    const left = await reserve(evidence);
    assert.deepEqual(left, [
      ...sealed.slice(0, 4),
      sealed[4] - 30n,
      sealed[5] - per,
    ]);
    const gen = (await ip(C.position)).core.generation;
    const take = v.getLiquidateIsolatedInsuredInstruction({
      payer,
      ...f.input(C),
      ...second,
      residual,
      vault,
      closure: await individualClosure(c, C.position, gen),
      position: C.position,
      generation: gen,
      traderSequence: (await rec(C.record)).sequence,
      receiverSequence: (await rec(second.receiverRecord)).sequence,
      policyRevision: (await snap()).riskPolicyVersion,
      insurance,
      insuranceVault,
      insuranceAuthority,
      journal,
      mint,
      vaultAuthority,
    });
    const again = {
      ...take,
      accounts: [
        ...take.accounts.map((x) => (x.address === risk ? write(risk) : x)),
        ...takeoverPages(settlement, [keys[0], second.destKey, keys[1]]),
        ...[
          fees,
          ...(await marketFeeCounters(market)),
          lane.receiverPosition,
          lane.receiverRecord,
        ].map(ro),
        ...[maker.position, maker.record, evidence2].map(write),
      ],
    };
    const nowInsurance = await c.token(insuranceVault);
    await send(
      "require prior receiver in census",
      [omit(again, lane.receiverRecord)],
      [],
      6012,
    );
    await send("live cutoff and takeover G2", [again]);
    assert.equal(await c.token(insuranceVault), nowInsurance);
    assert.equal((await snap()).settlementStatus, 0);
    assert.deepEqual(await reserve(evidence), left);
    const secondBook = await reserve(evidence2);
    assert.deepEqual(secondBook, [
      cutoff,
      0n,
      (120n - cutoff) * n,
      20n * n,
      stack ? 0n : 29n * n,
      stack ? 0n : 20n * n,
    ]);
    assert.equal((await ip(second.receiverPosition)).core.q, n);
    assert.equal((await ip(lane.receiverPosition)).core.q, n);
    assert.equal((await ip(C.position)).core.q, 0n);
    receipts.push(evidence2);
    books.push(secondBook);
    locked = firstOpen + 20n * n;
    qty = 2n * n;
    ownerCase = evidence2;
  }
  const original = stack ? locked : ownerCase === evidence ? n : 29n * n;
  assert.deepEqual(await tag(), [original * unit, locked * unit]);
  const early = await claim(makerAccount, locked, ownerCase);
  await send(
    "no payout on open inventory",
    [plus(early, keys[1])],
    [maker.signer],
    6012,
  );
  await f.reprice(cutoff);
  const size = stack ? n : qty;
  const cost = (size * cutoff * 2n + 9999n) / 10000n;
  if (stack) {
    await send(
      "close half the combined inventory",
      [await f.makeOrder(B, false, cutoff, size * cutoff - cost, size)],
      [B.signer],
    );
    assert.deepEqual(await tag(), [original * unit, (locked * unit) / 2n]);
    assert.equal((await ip(maker.position)).core.q, -n);
    await send(
      "no payout on half-open inventory",
      [plus(await claim(makerAccount, locked, evidence), keys[1])],
      [maker.signer],
      6012,
    );
    await f.reprice(cutoff);
  }
  await send(
    "close through actual opposite",
    [await f.makeOrder(B, false, cutoff, size * cutoff - cost, size)],
    [B.signer],
  );
  assert.deepEqual(await tag(), [original * unit, 0n]);
  assert.equal((await ip(B.position)).core.q, -qty);
  if (stack) {
    await send(
      "flat owner must present latest receipt",
      [await claim(makerAccount, locked, evidence)],
      [maker.signer],
      6034,
    );
    await send(
      "no partial withdrawal of combined award",
      [await claim(makerAccount, locked - 1n, ownerCase)],
      [maker.signer],
      6012,
    );
    assert.deepEqual(await tag(), [original * unit, 0n]);
  }
  await send("pay unlocked maker", [early], [maker.signer]);
  assert.equal((await ip(maker.position)).cash, m.cash + locked);
  assert.deepEqual(await tag(), [0n, 0n]);
  const offers = await Promise.all(
    users
      .slice(previous)
      .reverse()
      .map(async (u) => ({
        payer: u.signer,
        signers: [],
        ixs: [await claim(u, per)],
      })),
  );
  await batch("redeem", offers);
  for (let i = 0; i < users.length; i += 80) {
    const res = await c.main.rpc.call("getMultipleAccounts", [
      users.slice(i, i + 80).map((u) => u.position),
      { commitment: "confirmed", encoding: "base64" },
    ]);
    for (const row of res.value) {
      const x = getV03IsolatedDecoder(7).decode(
        Buffer.from(row.data[0], "base64"),
      );
      assert.deepEqual(
        [x.cash, x.core.q, x.core.trading, x.core.funding],
        [40n + per, 0n, 0n, 0n],
      );
    }
  }
  const end = await Promise.all(receipts.map(reserve));
  for (const [i, book] of end.entries())
    assert.deepEqual(book, [...books[i].slice(0, 4), 0n, 0n]);
  assert.equal((await f.cl()).settlementAtoms, pre.settlementAtoms);
  assert.equal(
    v.getSettlementShardDecoder().decode(await read(settlement)).poolSubatoms,
    0n,
  );
  assert.equal(
    await c.token(vault),
    before + partial + (qty - n) * 30n - sweptAgain,
  );
  return {
    n,
    principal,
    fee,
    partial,
    cutoff,
    per,
    books,
    end,
    before,
    beforeInsurance,
    sweptAgain,
    locked,
    qty,
    previous,
    ...(stack
      ? {
          kind: "stack",
          halfLocked: locked / 2n,
          makerCash: (await ip(maker.position)).cash,
        }
      : {}),
    makerTick: [oldRecord.offset, fresh.offset],
    post,
    pre,
  };
}

export async function shorts(
  c: SettlementHarness,
  f: MarketFixture,
  users: Actor[],
  batch: Inputs["batch"],
) {
  const { id, maker } = f;
  for (const [i, p] of [118n, 122n].entries()) {
    const part = users.slice(
      (i * users.length) / 2,
      ((i + 1) * users.length) / 2,
    );
    const offers: Offer[] = [];
    for (let j = 0; j < part.length; j += 24)
      offers.push(
        ...(await Promise.all(
          part.slice(j, j + 24).map(async (u) => ({
            payer: u.signer,
            signers: [],
            ixs: [
              await c.order(
                false,
                1n,
                p - 1n,
                [1n],
                false,
                [{ market: id, side: "short", shard: 0, index: 0n }],
                {
                  nominees: [maker],
                  traderSigner: u.signer,
                  marketId: id,
                  isolatedMargin: u.margin,
                  isolatedPosition: u.position,
                  fee: 1n,
                },
              ),
            ],
          })),
        )),
      );
    await f.reprice(p);
    await batch("entry" + p, offers);
  }
  await f.refresh(90n);
}

export async function grouped(
  c: SettlementHarness,
  f: MarketFixture,
  params: Inputs,
) {
  const { read, payer } = c;
  const { send, settlement, keys, maker, A, C, id } = f;
  const {
    users,
    cutoff,
    n,
    principal,
    partial,
    fee,
    evidence,
    lane,
    sweep,
    batch,
  } = params;
  const ip = async (key: Address) =>
    getV03IsolatedDecoder(7).decode(await read(key));
  const rec = async (key: Address) =>
    v.getExecutionRecordDecoder().decode(await read(key));
  const cell = async () => {
    const raw = Buffer.from(await read(keys[1]));
    const i128 = (i: number) =>
      (raw.readBigInt64LE(i + 8) << 64n) + raw.readBigUInt64LE(i);
    return [
      BigInt(raw.readUInt32LE(41)),
      raw.readBigUInt64LE(45),
      i128(53),
      i128(69) / unit,
      i128(85) / unit,
    ];
  };
  const before = await cell();
  const old = before[1];
  assert.deepEqual(before, [n, old, -n, -161n * n, 41n * n]);
  const u = users[0];
  const cold = await read(u.position);
  const seal = plus(
    omit(omit(params.seal, maker.position), maker.record),
    evidence,
  );
  await send("consolidate counters", [sweep]);
  const pre = await f.cl();
  const rawVault = await c.token(c.vault);
  await f.refresh(89n);
  await send("decline unsupported reserve precision", [seal], [], 6012);
  await f.refresh(cutoff);
  await send("require physical page", [omit(seal, keys[1])], [], 6022);
  await send("revert risk rebase and insurance", [seal, sweep], [], 6009);
  await send("seal active generation", [seal]);
  const after = await cell();
  assert.deepEqual(after, [n, old + 1n, -n, -145n * n, 41n * n]);
  assert.deepEqual(await read(u.position), cold);
  assert.equal((await rec(u.record)).cohortGeneration, old);
  const post = await f.cl();
  assert.equal(post.settlementAtoms - pre.settlementAtoms, 16n * n);
  assert.equal(pre.activeAtoms - post.activeAtoms, principal);
  assert.equal((await ip(lane.receiverPosition)).core.q, n);
  assert.equal((await ip(A.position)).core.q, 0n);
  assert.equal(await c.token(c.vault), rawVault + partial);
  const terms = async () => {
    const b = Buffer.from(await read(evidence));
    return Array.from({ length: 6 }, (_, i) => {
      const p = b.length - 96 + i * 16;
      return ((b.readBigInt64LE(p + 8) << 64n) + b.readBigUInt64LE(p)) / unit;
    });
  };
  const books = [await terms()];
  assert.deepEqual(books[0], [88n, 0n, 32n * n, 16n * n, 32n * n, 16n * n]);
  const touch = (who: Actor) => {
    const ix = v.getCollectLossInstruction({ ...f.input(who), signer: payer });
    return {
      ...ix,
      accounts: [
        ...ix.accounts,
        write(who.position),
        write(keys[1]),
        ro(evidence),
      ],
    };
  };
  await f.reprice(88n);
  const cost = (88n * n * 2n + 9999n) / 10000n;
  await send(
    "trade before any projection",
    [await f.makeOrder(C, true, 88n, 88n * n + cost, n)],
    [C.signer],
  );
  const close = () =>
    c.order(
      true,
      1n,
      89n,
      [1n],
      false,
      [{ market: id, side: "short", shard: 0, index: 0n }],
      {
        nominees: [maker],
        traderSigner: u.signer,
        marketId: id,
        isolatedMargin: u.margin,
        isolatedPosition: u.position,
        fee: 1n,
      },
    );
  await send("reject raw old generation", [await close()], [u.signer], 6023);
  const active = await cell();
  await send("permissionless first projection", [touch(u)]);
  await send("reject repeated projection", [touch(u)], [], 6023);
  await batch(
    "projection",
    users.slice(1).map((v) => ({ payer, signers: [], ixs: [touch(v)] })),
  );
  assert.deepEqual(await cell(), active);
  for (let j = 0; j < users.length; j += 64) {
    const rows = await c.main.rpc.call("getMultipleAccounts", [
      users.slice(j, j + 64).map((x) => x.position),
      { commitment: "confirmed", encoding: "base64" },
    ]);
    for (const [i, row] of rows.value.entries()) {
      const x = getV03IsolatedDecoder(7).decode(
        Buffer.from(row.data[0], "base64"),
      );
      assert.deepEqual(
        [x.core.q, x.core.basis, x.core.trading, x.cash],
        [-1n, -88n * unit, (i + j < users.length / 2 ? 15n : 17n) * unit, 41n],
      );
    }
  }
  assert.deepEqual(await terms(), books[0]);
  await send("first member closes at mark", [await close()], [u.signer]);
  await send(
    "first closed award",
    [plus(await f.pay(u, 15n), evidence)],
    [u.signer],
  );
  assert.equal((await ip(u.position)).cash, 55n);
  const end = await terms();
  assert.deepEqual(end, [
    ...books[0].slice(0, 4),
    32n * n - 30n,
    16n * n - 15n,
  ]);
  assert.equal((await ip(maker.position)).core.q, -n - 1n);
  assert.equal((await ip(C.position)).core.q, n);
  assert.equal(
    (await f.cl()).settlementAtoms - pre.settlementAtoms,
    16n * n - 15n,
  );
  return {
    n,
    cutoff,
    principal,
    partial,
    fee,
    books,
    end,
    before,
    after,
    active,
    pre,
    post,
    final: await cell(),
  };
}
