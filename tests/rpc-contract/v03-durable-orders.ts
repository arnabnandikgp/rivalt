import { clearingSchema } from "./v03-profile.js";
import {buildUnifiedRestingExecution} from "@rivalt/sdk/unified-execution";
import assert from "node:assert/strict";
import { Rpc } from "../../packages/indexer/src/rpc.js";
import { spawnSync } from "node:child_process";
import { openV03Queue } from "../../packages/services/src/v03-funding-keeper.js";
import { stageOrderOriginal } from "../../packages/services/src/v03-order-keeper.js";
import { eventually, WireSubscriptions } from "./wire.js";
import { writeFileSync } from "node:fs";
import type { Address, Instruction } from "@solana/kit";
import { getTransferSolInstruction } from "@solana-program/system";
import { getMintToInstruction } from "@solana-program/token";
import * as base from "@rivalt/sdk/v03";
import * as orders from "@rivalt/sdk/v03-orders";
import {
  buildV03RestingPlacement,
  buildV03RestingExecution,
  buildV03RestingCancellation,
} from "@rivalt/sdk/v03-execution";
import {
  getV03MarginDecoder,
  getV03IsolatedDecoder,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function verifyDurableOrders(c: SettlementHarness) {
  const market = await createCounterpartyFixture(c, 10, undefined, {
    lots: 16n,
    depth: 32n,
    shards: 1,
    collateral: 600n,
    balances: [52n, 180n, 180n],
  });
  const { payer, owner, domain, ledger, mint, wallet } = c;
  const { id, maker, send, A } = market;
  const margin = await c.root(owner.address, 111),
    record = await c.rec(margin);
  await send(
    "fund cross order owner",
    [
      base.getCreateMarginInstruction({
        owner,
        domain,
        margin,
        id: 111,
        mode: 1,
      }),
      getMintToInstruction({
        mint,
        token: wallet,
        mintAuthority: payer,
        amount: 70n,
      }),
      c.moveDeposit(owner, wallet, margin, 52n),
      base.getPrepareCrossRecordInstruction({ payer, margin, record }),
    ],
    [owner],
  );
  await market.reprice(100n);
  const { market: listing, risk, layout, marketState } = market.input(A);
  const signing = await c.k("sign", c.e(domain));
  const genesis = base
    .getOrderSigningDomainDecoder()
    .decode(await c.read(signing)).genesis;
  const fees = await c.k("fee", c.num(id), c.zero),
    budget = await c.k("exposure_cap", c.num(id), c.zero);
  const cross = {
    signer: owner,
    margin,
    record,
    position: undefined as Address | undefined,
  };
  type Actor = typeof cross;
  const page = (side: RiskPage["side"], index = 0n): RiskPage => ({
    market: id,
    shard: 0,
    side,
    index,
  });
  const state = async (actor: Actor) =>
    getV03MarginDecoder(clearingSchema).decode(await c.read(actor.margin));
  const saved = async (address: Address) =>
    orders.getRestingOrderDecoder().decode(await c.read(address));
  const orderKey = async (actor: Actor, n: bigint) => {
    const b = Buffer.alloc(8);
    b.writeBigUInt64LE(n);
    return c.k("resting", c.e(actor.margin), b);
  };
  const init = async (actor: Actor, n: bigint) =>
    orders.getInitializeRestingOrderInstruction({
      signer: actor.signer,
      margin: actor.margin,
      order: await orderKey(actor, n),
      id: n,
    });
  const terms = {
    limitPrice: 100_000_000n,
    explicit: false,
    partial: true,
    reduceOnly: false,
    trigger: 0,
    triggerPrice: 0n,
  };
  const place = async (
    actor: Actor,
    n: bigint,
    revision: bigint,
    quantity: bigint,
    fee: bigint,
    settings: typeof terms = terms,
    buy = true,
    pages: RiskPage[] = [],
    allIn = buy ? quantity * 100n + fee : quantity * 90n - fee,
  ) => {
    const m = await state(actor),
      r = base.getExecutionRecordDecoder().decode(await c.read(actor.record));
    const gen = actor.position
      ? getV03IsolatedDecoder(clearingSchema).decode(await c.read(actor.position)).core
          .generation
      : (m.slots.find((l) => l.market === id)?.generation ?? 1n);
    return buildV03RestingPlacement(
      {
        signer: actor.signer,
        domain,
        signing,
        market: listing,
        marketState,
        risk,
        layout,
        margin: actor.margin,
        record: actor.record,
        order: await orderKey(actor, n),
        terms: settings,
        marketArg: id,
        genesis,
        schema: clearingSchema,
        signatureVersion: clearingSchema,
        buy,
        quantity,
        allIn,
        maxFee: fee,
        expectedMarginSequence: m.sequence,
        expectedSequence: r.sequence,
        expectedGeneration: gen,
        nonce: r.orderNonce,
        expirySlot:
          BigInt(
            await c.main.rpc.call("getSlot", [{ commitment: "confirmed" }]),
          ) + 3000n,
        expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 300n,
        candidates: [
          {
            id: maker.id,
            authorityEpoch: 1n,
            controlEpoch: 1n,
            shapeEpoch: 1n,
            depthEpoch: 1n,
            exactLots: settings.explicit ? quantity : 0n,
          },
        ],
        revision,
      },
      { traderPosition: actor.position, pages },
    );
  };
  const fill = async (
    actor: Actor,
    n: bigint,
    revision: bigint,
    lots: bigint,
    pages: RiskPage[],
    exact: bigint[] = [],
  ) =>
    (process.env.RIVALT_UNIFIED==="1"?buildUnifiedRestingExecution:buildV03RestingExecution)(
      {
        signer: payer,
        domain,
        signing,
        market: listing,
        marketState,
        risk,
        layout,
        budget,
        fees,
        ledger,
        margin: actor.margin,
        record: actor.record,
        id: n,
        revision,
        lots,
        explicitLots: exact,
      },
      await orderKey(actor, n),
      { nominees: [maker], traderPosition: actor.position, pages },
    );
  const cancel = async (
    actor: Actor,
    n: bigint,
    revision: bigint,
    pages: RiskPage[] = [],
  ) =>
    buildV03RestingCancellation(
      {
        signer: actor.signer,
        domain,
        market: listing,
        layout,
        margin: actor.margin,
        record: actor.record,
        order: await orderKey(actor, n),
        revision,
      },
      { traderPosition: actor.position, pages },
    );
  const submit = async (
    label: string,
    ix: Instruction[],
    signers: Actor["signer"][] = [],
    error?: number,
  ) => {
    await send(label, ix, signers, error);
  };
  const k1 = await orderKey(cross, 1n),
    k2 = await orderKey(cross, 2n);
  await submit(
    "place two-lot signed buy",
    [await init(cross, 1n), await place(cross, 1n, 0n, 2n, 2n)],
    [owner],
  );
  await submit(
    "place independent sibling",
    [await init(cross, 2n), await place(cross, 2n, 0n, 1n, 2n)],
    [owner],
  );
  assert.equal((await state(cross)).reserved, 34n);
  await market.refresh(80n);
  const first = await fill(cross, 1n, 1n, 1n, [page("short")]);
  await submit("keeper executes first chunk", [first]);
  assert.deepEqual(
    [
      (await saved(k1)).remaining,
      (await saved(k1)).risk,
      (await saved(k1)).feeLeft,
      (await state(cross)).reserved,
    ],
    [1n, 10n, 1n, 23n],
  );
  const before = async () =>
    Promise.all(
      [margin, record, k1, k2, ledger, fees, maker.position, maker.lane].map(
        c.read,
      ),
    );
  const snapshot = await before();
  await submit(
    "cancel loses to first fill",
    [await cancel(cross, 1n, 1n)],
    [owner],
    6025,
  );
  await submit(
    "insufficient current admission",
    [await fill(cross, 1n, 2n, 1n, [page("short")])],
    [],
    6026,
  );
  assert.deepEqual(await before(), snapshot);
  await send(
    "deposit extra eighteen",
    [c.moveDeposit(owner, wallet, margin, 18n)],
    [owner],
  );
  await submit("keeper completes order", [
    await fill(cross, 1n, 2n, 1n, [page("short")]),
  ]);
  const m = await state(cross);
  assert.deepEqual(
    [
      m.cash,
      m.reserved,
      m.slots[0].q,
      m.slots[0].basis,
      (await saved(k1)).status,
    ],
    [68n, 12n, 2n, 200n * 10n ** 12n, 2],
  );
  await submit(
    "replace direct from wallet",
    [
      await place(
        cross,
        2n,
        1n,
        1n,
        1n,
        {
          ...terms,
          reduceOnly: true,
          limitPrice: 90_000_000n,
          trigger: 1,
          triggerPrice: 110_000_000n,
        },
        false,
      ),
    ],
    [owner],
  );
  await submit(
    "stop waits for authenticated mark",
    [await fill(cross, 2n, 2n, 1n, [page("short")])],
    [],
    6025,
  );
  await submit("direct cancellation", [await cancel(cross, 2n, 2n)], [owner]);
  assert.equal((await state(cross)).reserved, 0n);
  const isolated = {
    signer: A.signer,
    margin: A.margin,
    position: A.position,
    record: A.record,
  };
  await market.reprice(100n);
  // The maker already holds two shorts. Use a signed sell to buy one back.
  await submit(
    "isolated opens short",
    [await market.makeOrder(A, false, 100n, 99n, 1n)],
    [A.signer],
  );
  const old = base.getExecutionRecordDecoder().decode(await c.read(A.record));
  assert.equal(old.indexed, 1);
  const oldPage = page(old.side === 1 ? "short" : "long", old.pageId);
  await submit(
    "live stop removes isolated cohort member",
    [
      await init(isolated, 3n),
      await place(
        isolated,
        3n,
        0n,
        1n,
        1n,
        { ...terms, reduceOnly: true, trigger: 2, triggerPrice: 95_000_000n },
        true,
        [oldPage],
      ),
    ],
    [A.signer],
  );
  assert.equal(
    base.getExecutionRecordDecoder().decode(await c.read(A.record)).indexed,
    2,
  );
  await submit(
    "cancel restores isolated cohort",
    [await cancel(isolated, 3n, 1n, [oldPage])],
    [A.signer],
  );
  assert.equal(
    base.getExecutionRecordDecoder().decode(await c.read(A.record)).indexed,
    1,
  );
  const stop = {
    ...terms,
    reduceOnly: true,
    trigger: 2,
    triggerPrice: 95_000_000n,
  };
  await submit(
    "protect existing short",
    [
      await init(isolated, 4n),
      await place(isolated, 4n, 0n, 1n, 1n, stop, true, [oldPage]),
    ],
    [A.signer],
  );
  await submit(
    "close protected exposure",
    [await market.makeOrder(A, true, 100n, 101n, 1n)],
    [A.signer],
  );
  await submit(
    "reopen independent short",
    [await market.makeOrder(A, false, 100n, 99n, 1n)],
    [A.signer],
  );
  await market.refresh(95n);
  await submit(
    "retired stop generation refuses",
    [await fill(isolated, 4n, 1n, 1n, [oldPage, page("short")])],
    [],
    6025,
  );
  await submit(
    "wallet clears stale order",
    [await cancel(isolated, 4n, 1n, [oldPage])],
    [A.signer],
  );

  await submit(
    "protect new generation",
    [
      await init(isolated, 5n),
      await place(isolated, 5n, 0n, 1n, 1n, stop, true, [oldPage]),
    ],
    [A.signer],
  );
  await c.main.flush();
  const runId = "schema6-order-keeper",
    genesisHash = String(await c.main.rpc.call("getGenesisHash"));
  const queue = await openV03Queue(
    process.env.RIVALT_DATABASE_URL!,
    new Rpc(process.env.RIVALT_RPC_URL!),
    runId,
    0,
    genesisHash,
    "v03-orders",
  );
  const ws = new WireSubscriptions(process.env.RIVALT_WS_URL!);
  let keeperSignature = "";
  try {
    await ws.ready();
    const build = () => fill(isolated, 5n, 1n, 1n, [page("short")]);
    const request = await eventually(
      () => stageOrderOriginal(queue, A.margin, 5n, 1n, payer, build),
      (key) => key !== null,
      "finalized order visible",
    );
    assert(request);
    const original = await queue.get(request);
    keeperSignature = original.signature;
    const sub = await ws.call("signatureSubscribe", [
      keeperSignature,
      { commitment: "confirmed" },
    ]);
    const child = (mode: string, code: number) => {
      const result = spawnSync(
        process.execPath,
        [
          "--import",
          "tsx",
          "tests/rpc-contract/v03-order-restart.ts",
          mode,
          request,
        ],
        { encoding: "utf8", timeout: 75_000 },
      );
      assert.equal(result.status, code, result.stdout + result.stderr);
    };
    child("interrupt", 73);
    assert.equal((await ws.notification(sub)).params.result.value.err, null);
    await eventually(
      () =>
        c.main.rpc.call("getSignatureStatuses", [
          [keeperSignature],
          { searchTransactionHistory: true },
        ]),
      (r) => r.value[0]?.confirmationStatus === "finalized",
      "order original finality",
    );
    child("recover", 0);
    const recovered = await queue.get(request);
    assert.deepEqual(
      [recovered.signature, recovered.status],
      [keeperSignature, "finalized"],
    );
    assert.equal(
      await stageOrderOriginal(queue, A.margin, 5n, 1n, payer, () => {
        throw Error("rebuilt original");
      }),
      request,
    );
    const ip = getV03IsolatedDecoder(clearingSchema).decode(await c.read(A.position));
    assert.deepEqual(
      [
        ip.core.q,
        ip.core.reservations,
        (await saved(await orderKey(isolated, 5n))).status,
      ],
      [0n, 0n, 2],
    );
  } finally {
    ws.close();
    await queue.store.pool.end();
  }
  await submit(
    "terminal revision cannot pay again",
    [await fill(isolated, 5n, 2n, 1n, [page("short")])],
    [],
    6025,
  );
  await market.reprice(100n);
  const fan = {
    signer: market.B.signer,
    margin: market.B.margin,
    record: market.B.record,
    position: market.B.position,
  };
  await send("fund rent for fan-out accounts", [
    getTransferSolInstruction({
      source: payer,
      destination: fan.signer.address,
      amount: 50_000_000n,
    }),
  ]);
  const nomineeBefore = await Promise.all(
    [maker.lane, maker.position].map(c.read),
  );
  for (let n = 1n; n <= 16n; n++) {
    await send(
      "fan-out placement " + n,
      [await init(fan, n), await place(fan, n, 0n, 1n, 1n)],
      [fan.signer],
    );
    assert.equal(
      getV03IsolatedDecoder(clearingSchema).decode(await c.read(fan.position)).core
        .reservations,
      n * 11n,
    );
  }
  await send(
    "seventeenth isolated order exceeds the live-order cap",
    [await init(fan, 17n), await place(fan, 17n, 0n, 1n, 1n)],
    [fan.signer],
    6011,
  );
  assert.equal(await c.h.read(await orderKey(fan, 17n)), null);
  for (let n = 1n; n <= 16n; n++)
    await send(
      "fan-out direct cancel " + n,
      [await cancel(fan, n, 1n)],
      [fan.signer],
    );
  assert.deepEqual(
    await Promise.all([maker.lane, maker.position].map(c.read)),
    nomineeBefore,
  );
  for (const [buy, n, cap] of [
    [true, 18n, 201n],
    [false, 19n, 199n],
  ] as const) {
    const key = await orderKey(fan, n);
    await send(
      "place signed partial " + (buy ? "buy" : "sell") + " rate",
      [
        await init(fan, n),
        await place(fan, n, 0n, 2n, 2n, terms, buy, [], cap),
      ],
      [fan.signer],
    );
    const affected = [
      key,
      fan.position,
      fan.record,
      maker.lane,
      maker.position,
      fees,
      ledger,
    ];
    const original = await Promise.all(affected.map(c.read));
    await submit(
      "per-chunk limit refuses " + (buy ? "101 cost" : "99 proceeds"),
      [await fill(fan, n, 1n, 1n, [page("long"), page("short")])],
      [],
      6026,
    );
    assert.deepEqual(await Promise.all(affected.map(c.read)), original);
    await send(
      "release unused partial rate reservation",
      [await cancel(fan, n, 1n)],
      [fan.signer],
    );
  }
  const physical = await c.read(await orderKey(fan, 1n));
  const orderRent = await c.h.rent(physical.length);
  await c.main.flush();
  writeFileSync(
    c.dir + "/summary.json",
    c.serialized({
      stats: c.main.checks,
      margin,
      market: id,
      isolated: A.position,
      orders: [k1, k2],
      keeperSignature,
      orderBytes: physical.length,
      orderRent,
    }),
  );
}
