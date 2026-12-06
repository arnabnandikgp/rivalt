import assert from "node:assert/strict";
import { mkdirSync, writeFileSync } from "node:fs";
import type { Address } from "@solana/kit";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { menuInstruction } from "./r02-stateful.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { RiskPage } from "@rivalt/sdk/v03-preparation";
import { getV03MarginDecoder } from "@rivalt/sdk/v03-preparation";
import * as v from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import { clearingSchema } from "./v03-profile.js";

export async function race(
  x: SettlementHarness,
  margin: Address,
  record: Address,
  pages: RiskPage[],
) {
  const maker = x.makers[2],
    url = process.env.RIVALT_RPC_URL!,
    ws = process.env.RIVALT_WS_URL!;
  const dir = x.dir + "/research-drift";
  mkdirSync(dir);
  const writerDir = dir + "/writer";
  mkdirSync(writerDir);
  const writer = await openCanonicalRpcHarness(url, ws, writerDir, {
    deferFinality: true,
  });
  const publish = async (anchor: bigint) => {
    const p = m.getPriceDecoder().decode(await x.read(maker.price));
    await writer.h.send(
      "maker reprice " + anchor,
      [x.publish(maker, p.sequence, anchor)],
      [maker.signer],
    );
  };
  const reader = await openCanonicalRpcHarness(url, ws, dir, {
    deferFinality: true,
    heapSize: () => 262144,
    computeUnitLimit: () => 1400000,
    beforeBroadcast: async (label) => {
      if (label === "signed before live repricing") await publish(90n);
    },
  });
  try {
    const intent = await x.order(true, 1n, 110n, undefined, true, pages);
    const ix = menuInstruction(
      intent,
      109n,
      [0n, 0n, 0n],
      [
        [1, 0, 0],
        [0, 1, 0],
        [0, 0, 1],
      ],
    );
    const before = getV03MarginDecoder(clearingSchema).decode(
      await x.read(margin),
    );
    const used = v
      .getMakerLaneDecoder()
      .decode(await x.read(maker.lane)).consumedAsk;
    await reader.h.send("signed before live repricing", [ix], [x.owner]);
    const after = getV03MarginDecoder(clearingSchema).decode(
      await x.read(margin),
    );
    assert.equal(after.cash, before.cash - 1n);
    assert.equal(
      v.getMakerLaneDecoder().decode(await x.read(maker.lane)).consumedAsk,
      used + 1n,
    );
    const newIx = menuInstruction(
      await x.order(true, 1n, 110n, undefined, true, pages),
      109n,
      [0n, 0n, 0n],
      [
        [1, 0, 0],
        [0, 1, 0],
        [0, 0, 1],
      ],
    );
    await Promise.all([
      reader.h.send("concurrent price and fill", [newIx], [x.owner]),
      publish(91n),
    ]);
    assert.equal(
      v.getMakerLaneDecoder().decode(await x.read(maker.lane)).consumedAsk,
      used + 2n,
    );
    await reader.flush();
    await writer.flush();
    writeFileSync(
      dir + "/results.json",
      x.serialized({
        read: reader.checks,
        write: writer.checks,
        record,
        price: maker.price,
      }),
    );
  } finally {
    reader.ws.close();
    writer.ws.close();
  }
}

export async function missingWinnerPage(
  x: SettlementHarness,
  pages: RiskPage[],
) {
  const margin = await x.root(x.owner.address, 21),
    position = await x.k("iso", x.e(margin), x.mid, x.zero);
  const { getV03IsolatedDecoder, riskPageAddress } =
    await import("@rivalt/sdk/v03-preparation");
  const cash = getV03IsolatedDecoder(clearingSchema).decode(
    await x.read(position),
  ).cash;
  await x.h.send(
    "set flat risk boundary at 100 atoms",
    [
      v.getMoveIsolatedCashInstruction({
        owner: x.owner,
        margin,
        position,
        amount: cash - 100n,
        toPosition: false,
      }),
    ],
    [x.owner],
  );
  const first = x.makers[1],
    second = x.makers[2],
    positive = { ...pages[0], index: 0n };
  const expanded = [positive, pages[0], ...pages.slice(2)],
    preview = [positive, ...pages.slice(2)];
  if (!(await x.h.read(await riskPageAddress(positive))))
    await x.prepare(positive);
  const update = async (maker: typeof first, price: bigint) => {
    const old = m.getPriceDecoder().decode(await x.read(maker.price));
    await x.h.send(
      "independent repricing to " + price,
      [x.publish(maker, old.sequence, price)],
      [maker.signer],
    );
  };
  await update(first, 103n);
  await update(second, 105n);
  const dir = x.dir + "/risk-drift";
  mkdirSync(dir);
  const reader = await openCanonicalRpcHarness(
    process.env.RIVALT_RPC_URL!,
    process.env.RIVALT_WS_URL!,
    dir,
    {
      deferFinality: true,
      computeUnitLimit: () => 1400000,
      heapSize: () => 262144,
      observeOutcomes: (l) => l === "winner moved",
      beforeBroadcast: async (l) => {
        if (l === "winner moved") await update(first, 98n);
      },
    },
  );
  const ix = async (p: RiskPage[]) =>
    menuInstruction(
      await x.order(true, 1n, 180n, undefined, false, p, {
        nominees: [first, second],
      }),
      179n,
      [0n, 0n],
      [
        [1, 0, 0],
        [0, 1, 0],
      ],
    );
  const keys = [
    ...(process.env.R03_LOCAL ? await (await import("./r03-accrual.js")).shardKeys(x) : []),
    margin,
    position,
    await x.rec(position),
    x.ledger,
    x.vault,
    ...[first, second].flatMap((m) => [m.lane, m.record, m.position]),
    ...(await Promise.all(expanded.map(riskPageAddress))),
  ];
  const snapshot = () => Promise.all(keys.map(x.read));
  try {
    const before = await snapshot();
    await reader.h.send("winner moved", [await ix(preview)], [x.owner]);
    await reader.flush();
    assert.equal(reader.checks[0].simulationError, null);
    assert.deepEqual(reader.checks[0].error, {
      InstructionError: [0, { Custom: 6022 }],
    });
    assert.deepEqual(await snapshot(), before);
    await reader.h.send(
      "prepared winner union",
      [await ix(expanded)],
      [x.owner],
    );
    const p = getV03IsolatedDecoder(clearingSchema).decode(
      await x.read(position),
    );
    assert.equal(p.core.basis, 98n * 10n ** 12n);
    assert.equal(p.cash, 99n);
    assert.equal(
      v.getExecutionRecordDecoder().decode(await x.read(await x.rec(position)))
        .pageId,
      -1n,
    );
    await reader.flush();
    writeFileSync(dir + "/results.json", x.serialized(reader.checks));
  } finally {
    reader.ws.close();
  }
}
