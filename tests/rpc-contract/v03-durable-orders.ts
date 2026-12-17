import { clearingSchema } from "./v03-profile.js";
import { buildUnifiedRestingExecution } from "@rivalt/sdk/unified-execution";
import assert from "node:assert/strict";
import { Rpc } from "../../packages/indexer/src/rpc.js";
import { spawnSync } from "node:child_process";
import { openV03Queue } from "../../packages/services/src/v03-funding-keeper.js";
import {
  orderPda,
  orderRevisionValue,
} from "../../packages/services/src/v03-order-original.js";
import { stageOrderOriginal } from "../../packages/services/src/v03-order-keeper.js";
import { eventually, WireSubscriptions } from "./wire.js";
import { writeFileSync } from "node:fs";
import {
  address as asAddress,
  type Address,
  type Instruction,
} from "@solana/kit";
import { getTransferSolInstruction } from "@solana-program/system";
import { getMintToInstruction } from "@solana-program/token";
import * as base from "@rivalt/sdk/v03";
import * as u from "@rivalt/sdk/unified";
import {
  buildPackedPlacement,
  buildPackedExecution,
  buildPackedCancellation,
  packedOrderAddress,
  decodeOrderPage,
  nextPackedOrder,
  packedOrder,
  packedOrderId,
  orderPagePda,
  MAX_PACKED_ORDERS,
} from "@rivalt/sdk/packed-orders";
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
  const packed = clearingSchema === 7;
  const market = await createCounterpartyFixture(c, 10, undefined, {
    lots: 16n,
    depth: 32n,
    shards: 1,
    collateral: 600n,
    balances: [52n, packed ? 400n : 180n, 180n],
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
  // Fixture names remain stable across both storage profiles. Packed IDs come
  // from the same signed sequence that guards financial admission.
  const ids = new Map<string, bigint>();
  const logical = (actor: Actor, n: bigint) => {
    if (!packed || !actor.position) return n;
    const value = ids.get(actor.margin + "/" + n);
    assert(value);
    return value;
  };
  const orderKey = async (actor: Actor, n: bigint) => {
    if (packed && actor.position)
      return packedOrderAddress(
        actor.margin,
        actor.position,
        logical(actor, n),
      );
    const b = Buffer.alloc(8);
    b.writeBigUInt64LE(n);
    return c.k("resting", c.e(actor.margin), b);
  };
  const init = async (actor: Actor, n: bigint): Promise<Instruction[]> => {
    const { margin, position, signer } = actor;
    if (!packed || !position)
      return [
        orders.getInitializeRestingOrderInstruction({
          signer,
          margin,
          order: await orderKey(actor, n),
          id: n,
        }),
      ];
    const present = [];
    for (const number of [0, 1]) {
      const [address] = await orderPagePda(margin, position, number);
      const data = await c.h.read(address);
      if (data) present.push(await decodeOrderPage(address, data));
    }
    const next = await nextPackedOrder(
      margin,
      position,
      (await state(actor)).sequence,
      present,
    );
    ids.set(margin + "/" + n, next.id);
    return next.initialize
      ? [
          u.getInitializeOrderPageInstruction({
            signer,
            margin,
            position,
            page: next.address,
            number: next.number,
            readonlyWitnesses: next.witnesses,
          }),
        ]
      : [];
  };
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
    expirySlot?: bigint,
  ) => {
    const m = await state(actor),
      r = base.getExecutionRecordDecoder().decode(await c.read(actor.record));
    const gen = actor.position
      ? getV03IsolatedDecoder(clearingSchema).decode(
          await c.read(actor.position),
        ).core.generation
      : (m.slots.find((l) => l.market === id)?.generation ?? 1n);
    const common = {
      signer: actor.signer,
      domain,
      signing,
      market: listing,
      marketState,
      risk,
      layout,
      margin: actor.margin,
      record: actor.record,
      revision,
      terms: settings,
    };
    const route = {
      market: id,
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
        expirySlot ??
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
    };
    if (packed && actor.position)
      return buildPackedPlacement(
        { ...common, route, id: logical(actor, n) },
        { traderPosition: actor.position, pages },
      );
    const { market: marketArg, ...signed } = route;
    return buildV03RestingPlacement(
      { ...common, ...signed, marketArg, order: await orderKey(actor, n) },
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
  ) => {
    const input = {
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
      id: logical(actor, n),
      revision,
      lots,
      explicitLots: exact,
    };
    if (packed && actor.position)
      return buildPackedExecution(input, {
        nominees: [maker],
        traderPosition: actor.position,
        pages,
      });
    return (packed ? buildUnifiedRestingExecution : buildV03RestingExecution)(
      input,
      await orderKey(actor, n),
      { nominees: [maker], traderPosition: actor.position, pages },
    );
  };
  const cancel = async (
    actor: Actor,
    n: bigint,
    revision: bigint,
    pages: RiskPage[] = [],
  ) =>
    packed && actor.position
      ? buildPackedCancellation(
          {
            signer: actor.signer,
            domain,
            market: listing,
            layout,
            margin: actor.margin,
            record: actor.record,
            id: logical(actor, n),
            revision,
          },
          { traderPosition: actor.position, pages },
        )
      : buildV03RestingCancellation(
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
    [...(await init(cross, 1n)), await place(cross, 1n, 0n, 2n, 2n)],
    [owner],
  );
  await submit(
    "place independent sibling",
    [...(await init(cross, 2n)), await place(cross, 2n, 0n, 1n, 2n)],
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
  if (packed)
    await send("fund page rent", [
      getTransferSolInstruction({
        source: payer,
        destination: A.signer.address,
        amount: 60_000_000n,
      }),
    ]);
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
      ...(await init(isolated, 3n)),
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
  if (packed) {
    const orderPage = await orderKey(isolated, 3n);
    const close = u.getCloseOrderPageInstruction({
      payer: A.signer,
      page: orderPage,
    });
    const raw = await c.read(orderPage);
    await submit("active page cannot close", [close], [A.signer], 6012);
    assert.deepEqual(await c.read(orderPage), raw);
  }
  const staleCancel = await cancel(isolated, 3n, 1n, [oldPage]);
  await submit(
    "cancel restores isolated cohort",
    [await cancel(isolated, 3n, 1n, [oldPage])],
    [A.signer],
  );
  assert.equal(
    base.getExecutionRecordDecoder().decode(await c.read(A.record)).indexed,
    1,
  );
  if (packed) {
    const orderPage = await orderKey(isolated, 3n);
    await submit(
      "only rent payer can reclaim empty page",
      [u.getCloseOrderPageInstruction({ payer, page: orderPage })],
      [],
      6001,
    );
    const balance = async () =>
      BigInt(
        (
          await c.main.rpc.call("getBalance", [
            A.signer.address,
            { commitment: "confirmed" },
          ])
        ).value,
      );
    const old = await balance();
    const rent = await c.h.rent((await c.read(orderPage)).length);
    await submit(
      "reclaim empty page rent",
      [u.getCloseOrderPageInstruction({ payer: A.signer, page: orderPage })],
      [A.signer],
    );
    assert.equal(await c.h.read(orderPage), null);
    assert.equal(await balance(), old + BigInt(rent));
  }
  const stop = {
    ...terms,
    reduceOnly: true,
    trigger: 2,
    triggerPrice: 95_000_000n,
  };
  await submit(
    "protect existing short",
    [
      ...(await init(isolated, 4n)),
      await place(isolated, 4n, 0n, 1n, 1n, stop, true, [oldPage]),
    ],
    [A.signer],
  );
  if (packed) {
    const orderPage = await orderKey(isolated, 4n);
    assert.equal(orderPage, await orderKey(isolated, 3n));
    const raw = await c.read(orderPage);
    const witness = (n: bigint) =>
      orderRevisionValue(
        {
          kind: "v03OrderRevision",
          schema: 7,
          position: A.position,
          margin: A.margin,
          account: orderPage,
          orderId: String(logical(isolated, n)),
          value: "1",
        },
        Buffer.from(raw),
      );
    assert.equal(await witness(3n), null);
    assert.equal(await witness(4n), 1n);
    await submit(
      "reclaimed ID cannot cancel new revision one",
      [staleCancel],
      [A.signer],
      6025,
    );
    assert.deepEqual(await c.read(orderPage), raw);
  }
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
      ...(await init(isolated, 5n)),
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
      () =>
        stageOrderOriginal(
          queue,
          A.margin,
          logical(isolated, 5n),
          1n,
          payer,
          build,
          packed ? A.position : undefined,
        ),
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
      await stageOrderOriginal(
        queue,
        A.margin,
        logical(isolated, 5n),
        1n,
        payer,
        () => {
          throw Error("rebuilt original");
        },
        packed ? A.position : undefined,
      ),
      request,
    );
    const ip = getV03IsolatedDecoder(clearingSchema).decode(
      await c.read(A.position),
    );
    assert.deepEqual(
      [
        ip.core.q,
        ip.core.reservations,
        packed
          ? packedOrder(
              await decodeOrderPage(
                await orderKey(isolated, 5n),
                await c.read(await orderKey(isolated, 5n)),
              ),
              logical(isolated, 5n),
            ).status
          : (await saved(await orderKey(isolated, 5n))).status,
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
      amount: packed ? 120_000_000n : 50_000_000n,
    }),
  ]);
  const nomineeBefore = await Promise.all(
    [maker.lane, maker.position].map(c.read),
  );
  const limit = packed ? BigInt(MAX_PACKED_ORDERS) : 16n;
  for (let n = 1n; n <= limit; n++) {
    const setup = await init(fan, n);
    const placement = await place(fan, n, 0n, 1n, 1n);
    if (packed && n === 1n) {
      const target = await orderKey(fan, n);
      const wrong = u.getInitializeOrderPageInstruction({
        signer: payer,
        margin: fan.margin,
        position: fan.position,
        page: target,
        number: 0,
      });
      await send("unrelated payer cannot initialize a page", [wrong], [], 6001);
      await send(
        "individual isolated creation disabled",
        [
          orders.getInitializeRestingOrderInstruction({
            signer: fan.signer,
            margin: fan.margin,
            id: 1n,
            order: await c.k(
              "resting",
              c.e(fan.margin),
              Buffer.from([1, 0, 0, 0, 0, 0, 0, 0]),
            ),
          }),
        ],
        [fan.signer],
        6006,
      );
      const [prior] = await orderPda(fan.margin, logical(fan, n));
      assert(placement.accounts!.some((a) => a.address === prior));
      await send(
        "missing prior ID witness rolls back initialization",
        [
          ...setup,
          {
            ...placement,
            accounts: placement.accounts!.filter((a) => a.address !== prior),
          },
        ],
        [fan.signer],
        6025,
      );
      assert.equal(await c.h.read(target), null);
    }
    if (packed && n === 17n) {
      await send(
        "page two requires live sibling coverage",
        [{ ...setup[0], accounts: setup[0].accounts!.slice(0, -1) }],
        [fan.signer],
        6012,
      );
      assert.equal(await c.h.read(await orderKey(fan, n)), null);
    }
    await send("fan-out placement " + n, [...setup, placement], [fan.signer]);
    assert.equal(
      getV03IsolatedDecoder(clearingSchema).decode(await c.read(fan.position))
        .core.reservations,
      n * 11n,
    );
  }
  if (packed) {
    await assert.rejects(init(fan, limit + 1n), /capacity reached/);
    ids.set(
      fan.margin + "/" + (limit + 1n),
      packedOrderId((await state(fan)).sequence, 0),
    );
    const keys = [
      fan.margin,
      fan.record,
      fan.position,
      await orderKey(fan, 1n),
      await orderKey(fan, 17n),
    ];
    const read = () => Promise.all(keys.map(c.read));
    const before = await read();
    const bad = await cancel(fan, 1n, 1n);
    const wrong = await orderKey(isolated, 5n);
    await send(
      "substituted page from another margin",
      [
        {
          ...bad,
          accounts: bad.accounts!.map((a) =>
            a.address === keys[3] ? { ...a, address: wrong } : a,
          ),
        },
      ],
      [fan.signer],
      6025,
    );
    const first = await cancel(fan, 1n, 1n);
    await send(
      "late failure restores active bitmap and all reservations",
      [first, first],
      [fan.signer],
      6025,
    );
    await send(
      "reject funded 33rd order",
      [await place(fan, limit + 1n, 0n, 1n, 1n)],
      [fan.signer],
      6011,
    );
    assert.deepEqual(await read(), before);
    await send(
      "replace at capacity",
      [await place(fan, 17n, 1n, 1n, 1n)],
      [fan.signer],
    );
    await send(
      "stale page revision",
      [await cancel(fan, 17n, 1n)],
      [fan.signer],
      6025,
    );
    const second = await orderKey(fan, 17n);
    await send(
      "cancel non-prefix row",
      [await cancel(fan, 17n, 2n)],
      [fan.signer],
    );
    const again = await init(fan, limit + 2n);
    assert.equal(again.length, 0);
    assert.equal(await orderKey(fan, limit + 2n), second);
    await send(
      "reuse only free row",
      [await place(fan, limit + 2n, 0n, 1n, 1n)],
      [fan.signer],
    );
    await send(
      "stale id after row reuse",
      [await cancel(fan, 17n, 1n)],
      [fan.signer],
      6025,
    );
    await send(
      "cancel new id",
      [await cancel(fan, limit + 2n, 1n)],
      [fan.signer],
    );
  } else {
    await send(
      "seventeenth isolated order exceeds the live-order cap",
      [...(await init(fan, 17n)), await place(fan, 17n, 0n, 1n, 1n)],
      [fan.signer],
      6011,
    );
    assert.equal(await c.h.read(await orderKey(fan, 17n)), null);
  }
  for (let n = 1n; n <= limit; n++) {
    if (packed && n === 17n) continue;
    await send(
      "fan-out direct cancel " + n,
      [await cancel(fan, n, 1n)],
      [fan.signer],
    );
  }
  assert.deepEqual(
    await Promise.all([maker.lane, maker.position].map(c.read)),
    nomineeBefore,
  );
  for (const [buy, n, cap] of [
    [true, limit + 3n, 201n],
    [false, limit + 4n, 199n],
  ] as const) {
    const prepare = await init(fan, n);
    const key = await orderKey(fan, n);
    await send(
      "place signed partial " + (buy ? "buy" : "sell") + " rate",
      [...prepare, await place(fan, n, 0n, 2n, 2n, terms, buy, [], cap)],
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
  if (packed) {
    await market.refresh(100n);
    await market.reprice(100n);
    const delegate = { ...fan, signer: A.signer };
    const permission = (flags: number) =>
      u.getSetDelegateInstruction({
        owner: fan.signer,
        margin: fan.margin,
        key: flags
          ? A.signer.address
          : asAddress("11111111111111111111111111111111"),
        flags,
        expiry: flags ? BigInt(Math.floor(Date.now() / 1000)) + 900n : 0n,
      });
    await send("delegate may trade", [permission(1)], [fan.signer]);
    const n = limit + 5n;
    await init(delegate, n);
    const delegated = await place(delegate, n, 0n, 2n, 2n, {
      ...terms,
      explicit: true,
    });
    await send("delegated packed explicit placement", [delegated], [A.signer]);
    const both = [page("long"), page("short")];
    await send("partial explicit packed execution", [
      await fill(fan, n, 1n, 1n, [page("short")], [1n]),
    ]);
    const address = await orderKey(fan, n);
    const row = packedOrder(
      await decodeOrderPage(address, await c.read(address)),
      logical(fan, n),
    );
    assert.deepEqual(
      [
        row.remaining,
        row.risk,
        row.feeLeft,
        row.revision,
        row.candidates[0].exactLots,
      ],
      [1n, 10n, 1n, 2n, 1n],
    );
    await send("revoke delegate", [permission(0)], [fan.signer]);
    await send(
      "revoked delegate cannot fill remainder",
      [await fill(fan, n, 2n, 1n, both, [1n])],
      [],
      6025,
    );
    // The filled long has 399 atoms of cash against a basis of 100. Its
    // negative key returns to page -1 when the last reservation is released.
    const destination = page("long", -1n);
    const beforeRelease = await c.read(address);
    await send(
      "refuse cancellation without negative destination",
      [await cancel(fan, n, 2n, [page("long")])],
      [fan.signer],
      6022,
    );
    assert.deepEqual(await c.read(address), beforeRelease);
    await c.prepare(destination);
    await send(
      "owner releases delegated remainder",
      [await cancel(fan, n, 2n, [destination])],
      [fan.signer],
    );
    const restored = base
      .getExecutionRecordDecoder()
      .decode(await c.read(fan.record));
    assert.deepEqual([restored.indexed, restored.pageId], [1, -1n]);
    const exp = n + 1n;
    await init(fan, exp);
    const deadline =
      BigInt(await c.main.rpc.call("getSlot", [{ commitment: "confirmed" }])) +
      35n;
    await send(
      "place expiring order",
      [
        await place(
          fan,
          exp,
          0n,
          1n,
          1n,
          terms,
          true,
          [destination],
          101n,
          deadline,
        ),
      ],
      [fan.signer],
    );
    await eventually(
      () => c.main.rpc.call("getSlot", [{ commitment: "confirmed" }]),
      (slot) => BigInt(slot) >= deadline,
      "order expiry",
    );
    await send("keeper expires packed order", [
      await cancel({ ...fan, signer: payer }, exp, 1n, [destination]),
    ]);
    assert.equal(
      packedOrder(
        await decodeOrderPage(address, await c.read(address)),
        logical(fan, exp),
      ).status,
      4,
    );
    const final = getV03IsolatedDecoder(clearingSchema).decode(
      await c.read(fan.position),
    ).core;
    assert("openOrders" in final);
    assert.deepEqual(
      [final.q, final.openOrders, final.reservations],
      [1n, 0, 0n],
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
