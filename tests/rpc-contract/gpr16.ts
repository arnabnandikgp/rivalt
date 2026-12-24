/** Isolated local comparison. All changes flow through signed clearing and token instructions. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync, readdirSync } from "node:fs";
import {
  address,
  AccountRole,
  type Address,
  type Instruction,
} from "@solana/kit";
import { getTransferSolInstruction } from "@solana-program/system";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import {
  getV03IsolatedDecoder,
  getV03MarketRiskEntryDecoder,
  getV03MarginDecoder,
} from "@rivalt/sdk/v03-preparation";
import { marketFeeCounters } from "@rivalt/sdk/unified-execution";
import { getFeeCounterDecoder } from "@rivalt/sdk/unified";
import { forkCut, saveChain, saveRange } from "./gpr16-runtime.js";
import { getInitializeOrderPageInstruction } from "@rivalt/sdk/unified";
import {
  buildPackedPlacement,
  buildPackedCancellation,
  packedOrderId,
  packedOrderAddress,
} from "@rivalt/sdk/packed-orders";
import { fixtureKey } from "./harness.js";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import {
  individualClosure,
  traderEntitlement,
  fundReceiver,
  takeoverPages,
} from "./v03-takeover-fixture.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

const mode = process.env.RIVALT_GPR16!;
const pilot = mode !== "control";
const scale = 1_000_000_000_000n;
const u64 = (n: bigint) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(n);
  return b;
};
const hash = (s: string) => createHash("sha256").update(s).digest();
const extra = (
  ix: Instruction,
  keys: Address[],
  role = AccountRole.WRITABLE,
): Instruction => ({
  ...ix,
  accounts: [
    ...ix.accounts!,
    ...[...new Set(keys)].map((address) => ({ address, role })),
  ],
});
// The candidate uses separate instruction identities with the same account prefix.
const asCut = (ix: Instruction, name: string): Instruction =>
  pilot
    ? {
        ...ix,
        data: Buffer.concat([
          hash("global:" + name).subarray(0, 8),
          ix.data!.slice(8),
        ]),
      }
    : ix;
export async function run(
  c: SettlementHarness,
  attach: (id: number) => Promise<unknown>,
) {
  const {
    num,
    k,
    zero,
    e,
    payer,
    domain,
    read,
    governance,
    protocol,
    mint,
    owner,
    vault,
    ledger,
  } = c;
  const id = 14,
    mid = num(id);
  const clock = async () => {
    const b = await read(
      address("SysvarC1ock11111111111111111111111111111111"),
    );
    return { time: b.readBigInt64LE(32), slot: b.readBigUInt64LE(0) };
  };
  const wait = async (time: bigint) => {
    const until = Date.now() + 125000;
    while ((await clock()).time < time) {
      assert(Date.now() < until, "local clock stalled");
      await new Promise((r) => setTimeout(r, 180));
    }
  };
  const start = (await clock()).time;
  if (start % 60n > 10n) await wait(start + 60n - (start % 60n));
  await attach(id);
  const f = await createCounterpartyFixture(c, id, undefined, {
    lots: 4n,
    depth: 32n,
    shards: 1,
    tickWidth: 4_000_000n,
    collateral: 45n,
    balances: [13n, 17n, 11n],
    funding: true,
  });
  const { A, B, C, maker, settlement, risk, send } = f;
  const { market, layout, marketState } = f.input(A);
  const D = {
    ...A,
    name: "D",
    signer: await fixtureKey("gpr16-D"),
    wallet: await fixtureKey("gpr16-wallet-D"),
    amount: 11n,
  };
  D.margin = await c.root(D.signer.address, 33);
  D.position = await k("iso", e(D.margin), mid, zero);
  D.record = await c.rec(D.position);
  await f.provision(D);
  const receiver = await fundReceiver(c, f, 211, owner, c.wallet, 1n, 30n, 1n);
  const R = {
    ...A,
    name: "R",
    signer: owner,
    margin: receiver.receiver,
    position: receiver.receiverPosition,
    record: receiver.receiverRecord,
  };
  const role = await k("role", zero, mid, Uint8Array.of(2), e(owner.address));
  const reporterRole = await k(
    "role",
    zero,
    mid,
    Uint8Array.of(1),
    e(owner.address),
  );
  const insurance = await k("ins", mid),
    insuranceVault = await k("ins_vault", mid, e(mint)),
    insuranceAuthority = await k("ins_auth", mid);
  const journal = await k("ins_journal", e(domain), mid, zero);
  const residual = async (t: typeof A) => traderEntitlement(c, t);
  await send(
    "authorize scoped services and one insurance atom",
    [
      ...[role, reporterRole].map((role, i) =>
        v.getGrantRoleInstruction({
          governance,
          protocol,
          domain,
          market,
          role,
          tag: 2 - i,
          key: owner.address,
          expiry: 4_000_000_000n,
        }),
      ),
      v.getInitializeInsuranceJournalInstruction({
        governance,
        protocol,
        domain,
        market,
        insurance,
        journal,
        limit: 1n,
      }),
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin: R.margin,
        position: R.position,
        record: R.record,
      }),
    ],
    [governance],
  );
  await send(
    "prepare liquidated trader residuals",
    await Promise.all(
      [A, C, D].map(async (t) =>
        v.getPrepareTraderResidualInstruction({
          payer,
          domain,
          margin: t.margin,
          residual: await residual(t),
        }),
      ),
    ),
  );
  const ip = async (t: { position: Address }) =>
    getV03IsolatedDecoder(7).decode(await read(t.position));
  const rec = async (t: { record: Address }) =>
    v.getExecutionRecordDecoder().decode(await read(t.record));
  const policy = async () =>
    getV03MarketRiskEntryDecoder(7).decode(await read(risk));
  const pages = (["long", "short"] as const).map((side) => ({
    market: id,
    side,
    shard: 0,
    index: 0n,
  }));
  const actors = [A, B, C, D, R, { ...maker, name: "M" }];
  const counters = await marketFeeCounters(market);
  const history: unknown[] = [];
  let competitor: typeof maker | undefined;
  const svm: Record<string, unknown> = {};
  const capture = async (label: string) => {
    const riskState = await policy(),
      bytes = await read(settlement),
      sb = v.getSettlementShardDecoder().decode(bytes.subarray(0, 88));
    const cl = await f.cl(),
      fund = v.getInsuranceJournalDecoder().decode(await read(journal));
    const pending = (
      await Promise.all(
        counters.map(
          async (a) =>
            getFeeCounterDecoder().decode(await read(a)).pendingAtoms,
        ),
      )
    ).reduce((x, y) => x + y, 0n);
    const positions = await Promise.all(
      actors.map(async (t) => {
        const { cash, core: p } = await ip(t),
          r = await rec(t),
          ma = getV03MarginDecoder(7).decode(await read(t.margin));
        return {
          name: t.name,
          cash,
          q: p.q,
          basis: p.basis,
          trading: p.trading,
          funding: p.funding,
          checkpoint: p.checkpoint,
          gen: p.generation,
          reserved: p.reservations,
          idx: r.indexed,
          side: r.side,
          offset: r.offset,
          seq: r.sequence,
          tickGen: r.cohortGeneration,
          free: ma.cash,
        };
      }),
    );
    const tickPages = await Promise.all(
      f.keys.slice(0, 2).map(async (key) => {
        const b = await read(key),
          mask = b.readBigUInt64LE(33),
          cells = [];
        for (let i = 0; i < 64; i++) {
          const base = 41 + i * 60;
          if (!(mask & (1n << BigInt(i)))) {
            assert.equal(b.readUInt32LE(base), 0);
            continue;
          }
          const s = (o: number) =>
            b.readBigUInt64LE(base + o) +
            (b.readBigInt64LE(base + o + 8) << 64n);
          cells.push([
            i,
            b.readUInt32LE(base),
            b.readBigUInt64LE(base + 4),
            s(12),
            s(28),
            s(44),
            b.readBigUInt64LE(41 + 64 * 60 + i * 8),
          ]);
        }
        return cells;
      }),
    );
    const awards = pilot
      ? Array.from({ length: 8 }, (_, i) =>
          bytes.readBigUInt64LE(88 + 256 + 64 + 8 * i),
        )
      : [];
    const slots = pilot
      ? Array.from(
          { length: 8 },
          (_, i) =>
            actors.find((t) =>
              Buffer.from(e(t.position)).equals(
                bytes.subarray(88 + i * 32, 120 + i * 32),
              ),
            )?.name ?? "-",
        )
      : [];
    const row = {
      label,
      tx:
        readdirSync(c.dir).filter((x) => /^wire-\d+\.json$/.test(x)).length - 1,
      riskState,
      revision: v.getMarketStateDecoder().decode(await read(marketState))
        .revision,
      competingCash: competitor ? (await ip(competitor)).cash : 0n,
      sequence: riskState.sequence,
      loss: pilot ? bytes.readBigUInt64LE(488) : 0n,
      impairment: pilot ? bytes.readBigUInt64LE(496) : 0n,
      price: riskState.price,
      index: riskState.fundingIndex,
      epoch: riskState.fundingEpoch,
      hold: riskState.settlementStatus,
      generation: riskState.defaultEpoch,
      positions,
      tickPages,
      pool: sb.poolSubatoms,
      dust: sb.dustSubatoms,
      awards,
      slots,
      pending,
      vault: await c.token(vault),
      insurance: await c.token(insuranceVault),
      drawn: fund.drawnTotal,
      active: cl.activeAtoms,
      settled: cl.settlementAtoms,
      fees: cl.feeAtoms,
    };
    history.push(row);
    console.log(
      label,
      c
        .serialized([
          row.price,
          row.index,
          row.pool,
          positions.map((p) => [p.q, p.cash, p.trading]),
          slots,
          awards,
        ])
        .replace(/\s/g, ""),
    );
    writeFileSync(c.dir + "/partial16.json", c.serialized(history));
    return row;
  };
  const fill = async (
    t: typeof A,
    buy: boolean,
    price: bigint,
    others: (typeof maker)[] = [],
  ) => {
    const ix = await c.order(
      buy,
      1n,
      price + (buy ? 1n : -1n),
      undefined,
      false,
      pages,
      {
        marketId: id,
        nominees: [maker, ...others],
        isolatedMargin: t.margin,
        isolatedPosition: t.position,
        traderSigner: t.signer,
      },
    );
    return pilot ? extra(ix, [settlement]) : ix;
  };
  const transfer = async (t: typeof A, insured: boolean) => {
    const p = await ip(t),
      r = await rec(t),
      policyRevision = (await policy()).riskPolicyVersion;
    const fields = {
      ...f.input(t),
      ...receiver,
      position: t.position,
      payer,
      vault,
      closure: await individualClosure(c, t.position, p.core.generation),
      residual: await residual(t),
      generation: p.core.generation,
      traderSequence: r.sequence,
      receiverSequence: (await rec(R)).sequence,
      policyRevision,
    };
    const ix = insured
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
    // Authenticate every old side and the actual receiver destination, including a net close.
    const held = (await ip(R)).core.q;
    const keys = [p.core.q, held, held + p.core.q]
      .filter((q) => q !== 0n)
      .map((q) => f.keys[Number(q < 0n)]);
    return {
      ...ix,
      accounts: [...ix.accounts, ...takeoverPages(settlement, keys)],
    };
  };
  const cut = async (source: typeof A, opposite: typeof A, n: bigint) => {
    const input = f.input(source),
      evidence = await k("default_case", e(domain), mid, u64(n));
    const side = Number((await ip(source)).core.q < 0n);
    await send("commit scoped hold " + n, [
      extra(
        v.getRecordDefaultPendingInstruction({
          ...input,
          payer,
          position: source.position,
          evidence,
          epoch: n,
        }),
        [f.keys[side]],
        AccountRole.READONLY,
      ),
    ]);
    await capture("hold" + n);
    const authorization = await k("adl_auth", e(evidence), e(role), u64(n));
    const permit = v.getAuthorizeEmergencyAdlInstruction({
      ...input,
      guardian: owner,
      role,
      position: source.position,
      evidence,
      authorization,
      nonce: n,
      keeper: payer.address,
      expiresAt: 3_999_999_999n,
      namedBackstop: R.margin,
      reportDigest: hash(
        c.serialized([
          evidence,
          journal,
          await c.token(insuranceVault),
          await rec(R),
        ]),
      ),
    });
    await send(
      "permit " + n,
      [
        extra(
          asCut(permit, "gpr_permit"),
          [f.keys[side]],
          AccountRole.READONLY,
        ),
      ],
      [owner],
    );
    const raw = v.getAdlPairInstruction({
      ...input,
      writableWitnesses: [],
      keeper: payer,
      evidence,
      role,
      authorization,
      position: source.position,
      opposite: opposite.margin,
      oppositePosition: opposite.position,
      oppositeRecord: opposite.record,
      settlement,
      vault,
      ledger,
      insurance,
      insuranceVault,
      journal,
      sourceSequence: (await rec(source)).sequence,
      oppositeSequence: (await rec(opposite)).sequence,
      oppositeGeneration: (await ip(opposite)).core.generation,
    });
    const ix = asCut(raw, "gpr_cut");
    const pair = pilot
      ? extra(
          extra(
            {
              ...ix,
              accounts: ix.accounts!.map((a) =>
                a.address === risk ? { ...a, role: AccountRole.WRITABLE } : a,
              ),
            },
            [
              ...f.keys.slice(0, 2),
              ...actors
                .filter(
                  (t) =>
                    t.position !== source.position &&
                    t.position !== opposite.position,
                )
                .flatMap((t) => [t.position, t.record]),
            ],
          ),
          [
            ...actors
              .filter(
                (t) =>
                  t.position !== source.position &&
                  t.position !== opposite.position,
              )
              .map((t) => t.margin),
            receiver.capacity,
          ],
          AccountRole.READONLY,
        )
      : extra(
          extra(ix, f.keys.slice(0, 2)),
          [R.margin, R.position, R.record, receiver.capacity],
          AccountRole.READONLY,
        );
    let parity: (() => Promise<unknown>) | undefined;
    if (pilot) {
      const missing = {
        ...pair,
        accounts: pair.accounts!.filter((a) => a.address !== maker.record),
      };
      await send("interrupted census " + n, [missing], [], 6027);
      await send(
        "payment blocked by incomplete census " + n,
        [f.pay(B, 1n, n === 1n)],
        [B.signer],
        6020,
      );
      assert.equal((await policy()).settlementStatus, 1);
      parity = await forkCut(c, pair, missing);
      await send("rollback after cut " + n, [pair, pair], [], 6020);
    }
    await send(pilot ? "common mark G" + n : "control bankruptcy pair", [pair]);
    if (parity) svm[String(n)] = await parity();
    await capture("cut" + n);
  };
  const finish = async () => {
    await c.main.flush();
    writeFileSync(
      c.dir + "/gpr16.json",
      c.serialized({
        mode,
        history,
        svm,
        chain: await saveChain(c),
        inputs: {
          layout: v.getRiskLayoutDecoder().decode(await read(layout)),
          domain,
          marketState,
          risk,
          names: actors.map((t) => [t.position, t.name]),
          pages: f.keys.slice(0, 2),
        },
        checks: c.main.checks,
      }),
    );
  };
  await capture("start");
  const relay = async (
    buyer: typeof A,
    seller: typeof A,
    p: bigint,
    label: string,
  ) => {
    await f.reprice(p);
    await send(
      "JIT " + label,
      [await fill(buyer, true, p), await fill(seller, false, p)],
      [buyer.signer, seller.signer],
    );
    await capture(label);
  };
  await relay(C, B, 100n, "open");
  await f.refresh(89n);
  await send("insured takeover", [await transfer(C, true)]);
  await capture("insured");
  await relay(A, D, 89n, "secondPair");
  await f.refresh(67n);
  await send(
    "receiver capacity exhausted",
    [await transfer(A, true)],
    [],
    6011,
  );
  await cut(A, B, 1n);
  if (!pilot) {
    await finish();
    return;
  }
  const pay = async (t: typeof A, n: bigint) => {
    await send("redeem " + t.name, [f.pay(t, n)], [t.signer]);
    await capture("paid" + t.name);
  };
  if (mode === "eager") await pay(B, 27n);
  await send(
    "locked winner cannot spend",
    [extra(f.pay(D, 18n), [f.keys[1]])],
    [D.signer],
    6012,
  );
  // Give both liquidated traders fresh collateral. Neither has any outstanding award.
  for (const [t, n] of [
    [A, 19n],
    [C, 21n],
  ] as const) {
    await send(
      "recapitalize " + t.name,
      [
        getMintToInstruction({
          mint,
          token: t.wallet.address,
          mintAuthority: payer,
          amount: n,
        }),
        c.moveDeposit(t.signer, t.wallet.address, t.margin, n),
        v.getMoveIsolatedCashInstruction({
          owner: t.signer,
          margin: t.margin,
          position: t.position,
          amount: n,
          toPosition: true,
        }),
      ],
      [t.signer],
    );
    await capture("deposit" + t.name);
  }
  await f.reprice(67n);
  // A live packed reservation on the funded, flat participant precedes the new fill.
  const route = await fill(C, true, 67n);
  const intent = v
    .getExecuteBestInstructionDataDecoder()
    .decode(route.data!).intent;
  const order = packedOrderId(intent.expectedMarginSequence, 0);
  const page = await packedOrderAddress(C.margin, C.position, order);
  const place = await buildPackedPlacement(
    {
      ...f.input(C),
      signing: await k("sign", e(domain)),
      signer: C.signer,
      revision: 0n,
      id: order,
      terms: {
        explicit: false,
        reduceOnly: false,
        partial: false,
        trigger: 0,
        triggerPrice: 0n,
        limitPrice: 67_000_000n,
      },
      route: intent,
    },
    { traderPosition: C.position, pages: [] },
  );
  await send(
    "reserve during deferred recovery",
    [
      getTransferSolInstruction({
        source: payer,
        destination: C.signer.address,
        amount: 60_000_000n,
      }),
      getInitializeOrderPageInstruction({
        signer: C.signer,
        margin: C.margin,
        position: C.position,
        page,
        number: 0,
        readonlyWitnesses: [],
      }),
      place,
    ],
    [C.signer],
  );
  await capture("reserved");
  const cancel = await buildPackedCancellation(
    { ...f.input(C), signer: C.signer, revision: 1n, id: order },
    { traderPosition: C.position, pages: [] },
  );
  await send("owner cancels reservation", [cancel], [C.signer]);
  await capture("cancelled");

  // Second producer publishes a live, strictly more expensive ask on this market.
  const base = c.makers[1],
    pos = await k("iso", e(base.margin), mid, zero);
  const book = await c.pda(
    base.producer,
    "book",
    e(base.signer.address),
    e(pos),
  );
  const alt = {
    ...base,
    shard: 0,
    position: pos,
    record: await c.rec(pos),
    book,
    price: await c.pda(base.producer, "price", e(book)),
    lane: await k("maker_cap", num(base.id), mid, zero),
  };
  const budget = receiver.budget,
    limit = v.getExposureBudgetDecoder().decode(await read(budget));
  const legs = c.levels.map((l, i) => ({ ...l, endLots: i === 0 ? 8n : 0n }));
  await send(
    "fund competing maker",
    [
      v.getConfigureExposureBudgetInstruction({
        governance,
        protocol,
        market,
        budget,
        expectedRevision: limit.riskRevision,
        maximum: limit.assigned + 1n,
        makerStressBps: limit.makerStressBps,
      }),
      getMintToInstruction({
        mint,
        token: alt.source.address,
        mintAuthority: payer,
        amount: 45n,
      }),
      c.moveDeposit(alt.signer, alt.source.address, alt.margin, 45n),
      m.getCreateBookInstruction(
        {
          owner: alt.signer,
          book,
          price: alt.price,
          capital: pos,
          domain,
          market,
          id: alt.id,
          shape: {
            ...c.shape,
            bids: legs,
            asks: legs,
            longCap: 1n,
            shortCap: 1n,
          },
          updater: alt.signer.address,
          expiry: 1_000_000n,
        },
        { programAddress: alt.producer },
      ),
      c.publish(alt, 0n, 68n),
    ],
    [governance, alt.signer],
  );
  await send(
    "bind competing maker",
    [
      v.getOpenMakerLaneInstruction({
        governance,
        owner: alt.signer,
        protocol,
        registration: alt.registration,
        margin: alt.margin,
        market,
        budget,
        position: pos,
        lane: alt.lane,
        producer: alt.producer,
        programData: alt.programData,
        book,
        price: alt.price,
        amount: 45n,
        baseLimit: 1n,
      }),
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin: alt.margin,
        position: pos,
        record: alt.record,
      }),
    ],
    [governance, alt.signer],
  );
  competitor = alt;
  const unchanged = await read(pos);
  await capture("competitor");
  const buy = await fill(C, true, 67n, [alt]),
    sell = await fill(A, false, 67n);
  assert(
    buy.accounts!.some((a) => a.address === alt.book) &&
      buy.accounts!.some((a) => a.address === maker.book),
  );
  await send("resume JIT", [buy, sell], [C.signer, A.signer]);
  assert.deepEqual(await read(pos), unchanged);
  await capture("resume");
  const funding = await k("fund", mid),
    accumulator = await k("fund_acc", mid);
  const rollover = async () => {
    const p = await policy();
    // An uncovered minute must first exhaust the configured 10 second grace.
    await wait(p.nextFundingTime + (p.fundingEpoch === 0n ? 10n : 0n));
    await send("funding epoch " + p.fundingEpoch, [
      v.getFinalizeFundingInstruction({
        market,
        domain,
        risk,
        funding,
        accumulator,
        epoch: p.fundingEpoch,
      }),
    ]);
  };
  await saveRange(c);
  await f.refresh(69n);
  await rollover();
  await capture("uncovered");
  const deadline = (await policy()).nextFundingTime;
  // A covered local minute. 69 * 1% / 60 = 0.0115 atoms per lot.
  for (let i = 0; i < 8; i++) {
    if (i === 4) await saveRange(c);
    await wait(deadline - 50n + BigInt(6 * i));
    if (i > 0) await f.refresh(69n);
    const p = await policy(),
      now = await clock();
    const sequence = v
      .getFundingAccumulatorDecoder()
      .decode(await read(accumulator)).sequence;
    await send(
      "trusted depth " + i,
      [
        v.getSamplePremiumInstruction({
          market,
          domain,
          marketState,
          risk,
          funding,
          accumulator,
          reporter: owner,
          role: reporterRole,
          epoch: p.fundingEpoch,
          sequence,
          observedSlot: now.slot,
          observedTime: now.time,
          oracleSource: f.feed,
          oracleSequence: p.sourceSequence,
          universeRevision: 1n,
          impactAtoms: 100n,
          lots: 2n,
          bidDepth: 2n,
          askDepth: 2n,
          bidGross: 152n,
          askGross: 154n,
          routeDigest: hash("local depth " + i),
        }),
      ],
      [owner],
    );
  }
  await rollover();
  assert.equal((await policy()).fundingIndex, 11_500_000_000n);
  await capture("funding");
  await f.refresh(79n, 11_500n);
  const rebound = await capture("rebound");
  assert.deepEqual(
    rebound.positions
      .filter(
        (p) =>
          p.q !== 0n &&
          20n *
            (p.cash * scale +
              p.q * (rebound.price * 1_000_000n - rebound.index) -
              p.basis +
              p.trading +
              p.funding +
              p.checkpoint) <=
            (p.q < 0n ? -p.q : p.q) * rebound.price * 1_000_000n,
      )
      .map((p) => p.name),
    ["D"],
  );
  await send(
    "insurance exhausted at rebound",
    [await transfer(D, true)],
    [],
    6037,
  );
  await cut(D, R, 2n);
  await send(
    "surviving trader award still locked",
    [extra(f.pay(C, 11n), [f.keys[0]])],
    [C.signer],
    6012,
  );
  if (mode === "candidate") await pay(B, 27n);
  await pay(R, 11n);
  await pay(D, 18n);
  await send(
    "healthy survivor fails exact liquidation check",
    [await transfer(A, false)],
    [],
    6039,
  );
  await f.refresh(85n, 11_500n);
  await send("absorb residual short by ordinary liquidation", [
    await transfer(A, false),
  ]);
  await capture("receiverShort");
  await f.refresh(59n, 11_500n);
  await send("net residual long by ordinary liquidation", [
    await transfer(C, false),
  ]);
  await capture("flat");
  await pay(C, 11n);
  await pay(R, 26n);
  await send("no duplicate payment", [f.pay(R, 26n)], [owner], 6012);
  await finish();
}
