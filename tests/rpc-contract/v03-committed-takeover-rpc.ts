/** Signed committed-backstop residual, subsequent risk, collection and verified release. */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { AccountRole, type Address } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import {
  getV03MarginDecoder,
  getV03MarketRiskEntryDecoder,
  getV03IsolatedDecoder,
} from "@rivalt/sdk/v03-preparation";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import {
  fundReceiver,
  traderEntitlement,
  individualClosure,
  takeoverPages,
} from "./v03-takeover-fixture.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function verifyCommittedTakeover(c: SettlementHarness) {
  assert(clearingSchema >= 3);
  const f = await createCounterpartyFixture(c, 9, undefined, {
    lots: 4n,
    depth: 16n,
    collateral: 2000n,
    balances: [21n, 1000n, 7n],
  });
  const { A, B, C, maker, send, input, keys, settlement } = f;
  const { read, payer, domain, vault, ledger } = c;
  const { market, marketState, risk, layout } = input(A);
  const lane = await fundReceiver(
    c,
    f,
    80,
    A.signer,
    A.wallet.address,
    2n,
    20n,
    0n,
  );
  const receiver = await fundReceiver(
    c,
    f,
    82,
    c.owner,
    c.wallet,
    4n,
    145n,
    0n,
  );
  const ip = async (key: Address) =>
    getV03IsolatedDecoder(clearingSchema).decode(await read(key));
  const rec = async (key: Address) =>
    v.getExecutionRecordDecoder().decode(await read(key));
  const root = async (key: Address) =>
    getV03MarginDecoder(clearingSchema).decode(await read(key));
  const pool = async () =>
    v.getSettlementShardDecoder().decode(await read(settlement));
  const current = async () =>
    getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk));
  const carry = await traderEntitlement(c, A);
  const cCarry = await traderEntitlement(c, C);
  const residual = async (key: Address) =>
    v.getTraderResidualBalanceDecoder().decode(await read(key));
  for (const [out, trader, entitlement] of [
    [lane, A, carry],
    [receiver, C, cCarry],
  ] as const) {
    await send(
      "prepare committed position record and separate owner entitlement",
      [
        v.getPreparePositionRecordInstruction({
          payer,
          layout,
          margin: out.receiver,
          position: out.receiverPosition,
          record: out.receiverRecord,
        }),
        v.getPrepareTraderResidualInstruction({
          payer,
          domain,
          margin: trader.margin,
          residual: entitlement,
        }),
      ],
    );
  }
  const src = (
    margin: Address,
    position: Address,
    record: Address,
    page: Address,
  ) => ({ margin, position, record, page });
  const lv = src(
    lane.receiver,
    lane.receiverPosition,
    lane.receiverRecord,
    lane.destKey,
  );
  const a = src(A.margin, A.position, A.record, keys[0]),
    cv = src(C.margin, C.position, C.record, keys[2]);
  const build = async (
    victim: typeof lv,
    out: typeof lane,
    ownerResidual?: Address,
    witness = lane.capacity,
  ) => {
    const position = await ip(victim.position),
      trader = await rec(victim.record);
    const closure = await individualClosure(
      c,
      victim.position,
      position.core.generation,
    );
    const fields = {
      payer,
      domain,
      market,
      marketState,
      risk,
      layout,
      ...victim,
      ...out,
      ledger,
      vault,
      closure,
      generation: position.core.generation,
      traderSequence: trader.sequence,
      receiverSequence: (await rec(out.receiverRecord)).sequence,
      policyRevision: (await current()).riskPolicyVersion,
    };
    const ix = ownerResidual
      ? v.getLiquidateIsolatedInstruction({
          ...fields,
          residual: ownerResidual,
        })
      : v.getLiquidateCommittedLaneInstruction(fields);
    return {
      ...ix,
      accounts: [
        ...ix.accounts,
        ...(ownerResidual
          ? []
          : [{ address: witness, role: AccountRole.READONLY }]),
        ...takeoverPages(settlement, [victim.page, out.destKey]),
      ],
    };
  };
  const mark = async (priceTenths: bigint) => {
    const s = oracle.getLocalMarkDecoder().decode(await read(f.feed));
    await send(
      "publish verified mark in tenths " + priceTenths,
      [
        oracle.getPublishInstruction({
          authority: f.reporter,
          feed: f.feed,
          expected: s.sequence,
          price: priceTenths * 100_000n,
          confidence: 0n,
        }),
      ],
      [f.reporter],
    );
    await send("authenticate mark in tenths " + priceTenths, [
      v.getRefreshRiskSnapshotInstruction({
        domain,
        market,
        marketState,
        risk,
        feed: f.feed,
      }),
    ]);
  };
  const scale = quoteUnits.perAtom,
    tenth = scale / 10n;
  const mainKeys = [
    A.position,
    B.position,
    C.position,
    maker.position,
    lane.receiverPosition,
    receiver.receiverPosition,
  ];
  const rootKeys = [
    A.margin,
    B.margin,
    C.margin,
    maker.margin,
    lane.receiver,
    receiver.receiver,
  ];
  const opening = await f.cl(),
    vaultStart = await c.token(vault);
  const initialRoot = (await Promise.all(rootKeys.map(root))).reduce(
    (sum, r) => sum + r.cash,
    0n,
  );
  const initialCash = (await Promise.all(mainKeys.map(ip))).reduce(
    (sum, r) => sum + r.cash,
    0n,
  );
  const verify = async () => {
    const rows = await Promise.all(mainKeys.map(ip)),
      roots = await Promise.all(rootKeys.map(root));
    const bank = await f.cl(),
      marketRisk = await current(),
      sb = await pool();
    const sum = (arr: bigint[]) => arr.reduce((a, b) => a + b, 0n);
    const price = marketRisk.price * quoteUnits.perPriceSubatom,
      index = marketRisk.fundingIndex;
    assert.equal(sum(rows.map((p) => p.core.q)), 0n);
    assert.equal(
      sum(
        rows.map(
          (p) =>
            p.core.q * price -
            p.core.basis +
            p.core.trading +
            p.core.funding +
            p.core.checkpoint -
            p.core.q * index,
        ),
      ),
      sb.poolSubatoms,
    );
    assert.equal(
      sum(rows.map((p) => p.cash)) +
        sum(roots.map((r) => r.cash)) -
        initialCash -
        initialRoot,
      bank.activeAtoms - opening.activeAtoms,
    );
    const fractions =
      sum(rows.map((p) => p.fundedRemainder)) +
      (await residual(carry)).units +
      (await residual(cCarry)).units;
    assert.equal(
      (bank.settlementAtoms - opening.settlementAtoms) * scale,
      sb.poolSubatoms + sb.dustSubatoms + fractions,
    );
    assert.equal(
      (await c.token(vault)) - vaultStart,
      bank.activeAtoms -
        opening.activeAtoms +
        bank.feeAtoms -
        opening.feeAtoms +
        bank.settlementAtoms -
        opening.settlementAtoms,
    );
  };
  await f.reprice(200n);
  await f.relay(A, B, 200n, false, 1n);
  await mark(1806n);
  const first = await build(a, lane, carry);
  await c.prepareTable(first);
  await send("ordinary trader residual stays with the owner", [first]);
  await verify();
  assert.equal((await residual(carry)).units, 6n * tenth);
  await mark(1662n);
  const failed = await build(lv, receiver, undefined, receiver.capacity);
  const before = await Promise.all(
    [
      lv.position,
      receiver.receiverPosition,
      lv.record,
      lane.destKey,
      carry,
      ledger,
      settlement,
    ].map(read),
  );
  await c.prepareTable(failed);
  await send("refuse foreign victim capacity witness", [failed], [], 6014);
  assert.deepEqual(
    await Promise.all(
      [
        lv.position,
        receiver.receiverPosition,
        lv.record,
        lane.destKey,
        carry,
        ledger,
        settlement,
      ].map(read),
    ),
    before,
  );
  const take = await build(lv, receiver);
  await c.prepareTable(take);
  await send("backstop retains five whole atoms and six tenths", [take]);
  await verify();
  const held = await ip(lv.position);
  assert.deepEqual(
    [
      held.cash,
      held.fundedRemainder,
      (await root(lv.margin)).cash,
      (await residual(carry)).units,
    ],
    [5n, 6n * tenth, 0n, 6n * tenth],
  );
  await f.reprice(55n);
  const buy = await f.makeOrder(C, true, 55n, 56n, 1n);
  await c.prepareTable(buy);
  await send("independent candidate opens one lot at 55", [buy], [C.signer]);
  await verify();
  await mark(500n);
  const newLot = await build(cv, lane, cCarry);
  await c.prepareTable(newLot);
  await send(
    "committed lane accepts another position with its funded remainder",
    [newLot],
  );
  await verify();
  const state = v.getMarketStateDecoder().decode(await read(marketState));
  await send(
    "set exact maintenance to five atoms",
    [
      v.getReviseMarketMaintenanceInstruction({
        governance: c.governance,
        protocol: c.protocol,
        domain,
        market,
        marketState,
        risk,
        expectedRevision: state.revision,
        maintenanceBps: 1000,
      }),
    ],
    [c.governance],
  );
  const health = await build(lv, receiver);
  await c.prepareTable(health);
  await send(
    "five point six remains healthy against five maintenance",
    [health],
    [],
    6039,
  );
  const readCell = async () => {
    const position = await ip(lv.position);
    const layout = v.getRiskLayoutDecoder().decode(await read(input(A).layout));
    const p = position.core, qAbs = p.q < 0n ? -p.q : p.q;
    const wUnits = p.basis - position.cash * scale - position.fundedRemainder - p.trading - p.funding - p.checkpoint;
    const denominator = qAbs * layout.tickWidth * quoteUnits.perPriceSubatom;
    const numerator = p.q < 0n ? -wUnits : wUnits;
    const expectedTick = numerator / denominator - (numerator % denominator < 0n ? 1n : 0n);
    const record = await rec(lv.record),
      raw = Buffer.from(await read(lane.destKey)),
      off = 41 + record.offset * 60;
    assert.equal(64n * record.pageId + BigInt(record.offset), expectedTick);
    const i128 = (offset: number) =>
      raw.readBigUInt64LE(offset) + (raw.readBigInt64LE(offset + 8) << 64n);
    // Independent per-cell membership, including participants sharing the lane's shard.
    const addr = [
      A.record,
      B.record,
      C.record,
      maker.record,
      lane.receiverRecord,
      receiver.receiverRecord,
    ];
    let q = 0n,
      w = 0n,
      cash = 0n,
      whole = 0n,
      count = 0;
    for (const [i, key] of mainKeys.entries()) {
      const r = await rec(addr[i]);
      if (
        !r.indexed ||
        r.side !== record.side ||
        r.pageId !== record.pageId ||
        r.shard !== record.shard ||
        r.offset !== record.offset
      )
        continue;
      const p = await ip(key),
        units = p.cash * scale + p.fundedRemainder;
      count++;
      q += p.core.q;
      cash += units;
      whole += p.cash;
      w +=
        p.core.basis -
        units -
        p.core.trading -
        p.core.funding -
        p.core.checkpoint;
    }
    assert.deepEqual(
      [raw.readUInt32LE(off), i128(off + 12), i128(off + 28), i128(off + 44)],
      [count, q, w, cash],
    );
    if(clearingSchema>=4)assert.equal(raw.readBigUInt64LE(41+64*60+8*record.offset),whole);
  };
  await readCell();
  await mark(496n);
  const collect = v.getCollectLossInstruction({
    ...input(A),
    signer: payer,
    margin: lv.margin,
    record: lv.record,
  });
  await send("four tenths of own trading loss spends the lane fraction", [
    {
      ...collect,
      accounts: [
        ...collect.accounts,
        ...[lv.position, settlement, lv.page].map((address) => ({
          address,
          role: AccountRole.WRITABLE,
        })),
      ],
    },
  ]);
  await verify();
  await readCell();
  const settled = await ip(lv.position);
  assert.deepEqual(
    [
      settled.cash,
      settled.fundedRemainder,
      settled.core.q,
      settled.core.trading,
    ],
    [5n, 2n * tenth, 1n, 0n],
  );
  await mark(450n);
  const close = await build(lv, receiver);
  await c.prepareTable(close);
  await send("second forced transfer leaves six tenths locked", [close]);
  await verify();
  assert.deepEqual(
    [
      (await ip(lv.position)).cash,
      (await ip(lv.position)).fundedRemainder,
      (await residual(carry)).units,
    ],
    [0n, 6n * tenth, 6n * tenth],
  );
  await send(
    "owner gives backstop withdrawal notice",
    [
      v.getRequestBackstopExitInstruction({
        owner: A.signer,
        margin: lv.margin,
        capacity: lane.capacity,
      }),
    ],
    [A.signer],
  );
  const retirement = {
    owner: A.signer, margin: lv.margin, position: lv.position,
    capacity: lane.capacity, record: lv.record, budget: lane.budget,
  };
  const ix = v.getReleaseBackstopInstruction(retirement);
  const release = v.getReleaseBackstopInstruction({
    ...retirement, readonlyWitnesses: [domain], writableWitnesses: [carry, ledger],
  });
  await send(
    "notice protects the funded fraction",
    [release],
    [A.signer],
    6038,
  );
  await verify();
  const cap = v.getBackstopCapacityDecoder().decode(await read(lane.capacity));
  await c.main.flush();
  await c.main.rpc.call("surfnet_timeTravel", [
    { absoluteTimestamp: Number(cap.exitAfter + 1n) * 1000 },
  ]);
  await send(
    "retirement requires the backed carry ledger",
    [ix],
    [A.signer],
    6002,
  );
  await send(
    "verified retirement merges two six-tenth entitlements",
    [release],
    [A.signer],
  );
  await verify();
  assert.deepEqual(
    [
      (await ip(lv.position)).closed,
      (await ip(lv.position)).fundedRemainder,
      (await residual(carry)).units,
      (await root(lv.margin)).cash,
    ],
    [1, 0n, 2n * tenth, 1n],
  );
  const beforeWallet = await c.token(A.wallet.address);
  await send(
    "withdraw the one released whole atom",
    [
      v.getWithdrawInstruction({
        owner: A.signer,
        domain,
        margin: lv.margin,
        ledger,
        mint: c.mint,
        vaultAuthority: c.vaultAuthority,
        vault,
        wallet: A.wallet.address,
        amount: 1n,
      }),
    ],
    [A.signer],
  );
  await verify();
  assert.equal(await c.token(A.wallet.address), beforeWallet + 1n);
  await c.main.flush();
  writeFileSync(
    c.dir + "/summary.json",
    c.serialized({
      stats: c.main.checks,
      market: f.id,
      domain,
      scale,
      lane: lv.position,
      owner: A.signer.address,
      wallet: A.wallet.address,
      vault,
    }),
  );
}
