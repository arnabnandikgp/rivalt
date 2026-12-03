/** Read-only pricing across fresh maker programs with actual signed RPC, WS and finalized evidence. */
import assert from "node:assert/strict";
import { readFileSync, mkdirSync, writeFileSync } from "node:fs";
import {
  address,
  getAddressEncoder,
  getProgramDerivedAddress,
  type Instruction,
} from "@solana/kit";
import { getTransferSolInstruction } from "@solana-program/system";
import * as m from "@rivalt/sdk/v03-maker";
import * as clearing from "@rivalt/sdk/v03";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { fixtureKey, payerKey } from "./harness.js";

const parent = process.env.RIVALT_RUN_DIR!;
const custody = JSON.parse(readFileSync(parent + "/custody.json", "utf8"));
const dir = parent + "/maker-wire";
mkdirSync(dir);
const payer = await payerKey(),
  owner = await fixtureKey("v03-book-owner"),
  updater = await fixtureKey("v03-update");
const enc = getAddressEncoder();
const markets = await clearing.findMarketPda({ id: 0 });
const domain = address(custody.identities.domain);
const [capital] = await clearing.findMarginPda({ owner: owner.address, id: 7 });
const [ip] = await getProgramDerivedAddress({
  programAddress: clearing.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  seeds: ["iso", enc.encode(capital), new Uint8Array(4), new Uint8Array(2)],
});
let reprice: Instruction | undefined;
const { h, rpc, checks, flush, ws } = await openCanonicalRpcHarness(
  process.env.RIVALT_RPC_URL!,
  process.env.RIVALT_WS_URL!,
  dir,
  {
    instructionConformance: () => false,
    deferFinality: true,
    async beforeBroadcast(label) {
      if (label.startsWith("signed read ")) {
        assert(reprice);
        await h.send(
          "intervening price update " + label.slice(12),
          [reprice],
          [updater],
        );
      }
    },
  },
);
try {
  await h.send(
    "fund real book authorities",
    [owner, updater].map((w) =>
      getTransferSolInstruction({
        source: payer,
        destination: w.address,
        amount: 100_000_000n,
      }),
    ),
  );
  await h.send(
    "create isolated book owner account",
    [
      clearing.getCreateMarginInstruction({
        owner,
        domain,
        margin: capital,
        id: 7,
        mode: 0,
      }),
    ],
    [owner],
  );
  await h.send(
    "create actual isolated child",
    [
      clearing.getCreateIsolatedPositionInstruction({
        owner,
        margin: capital,
        market: markets[0],
        position: ip,
        subId: 0,
      }),
    ],
    [owner],
  );
  const result = [];
  for (const [name, program] of [
    ["maker-a", m.RIVALT_V03_MAKER_PROGRAM_ADDRESS],
    ["maker-b", address("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe")],
  ] as const) {
    const config = { programAddress: program };
    const [book] = await getProgramDerivedAddress({
      programAddress: program,
      seeds: ["book", enc.encode(owner.address), enc.encode(ip)],
    });
    const [price] = await getProgramDerivedAddress({
      programAddress: program,
      seeds: ["price", enc.encode(book)],
    });
    const levels = Array.from({ length: 8 }, (_, i) =>
      i === 0
        ? { endLots: 8n, offset: 2n, slope: 1n }
        : { endLots: 0n, offset: 0n, slope: 0n },
    );
    const shape = {
      mode: 1,
      ttlSlots: 800,
      target: 0n,
      skewStep: 1n,
      skewTick: 0n,
      longCap: 8n,
      shortCap: 8n,
      bidCount: 1,
      askCount: 1,
      bids: levels,
      asks: levels,
    };
    await h.send(
      "open publication " + name,
      [
        m.getCreateBookInstruction(
          {
            owner,
            book,
            price,
            capital: ip,
            domain,
            market: markets[0],
            id: 2,
            shape,
            updater: updater.address,
            expiry: 1_000_000n,
          },
          config,
        ),
      ],
      [owner],
    );
    const update = (expectedSequence: bigint, anchor: bigint) =>
      m.getPublishInstruction(
        {
          actor: updater,
          book,
          price,
          expectedEpoch: 1n,
          expectedSequence,
          anchor,
        },
        config,
      );
    await h.send("initial price " + name, [update(0n, 1000n)], [updater]);
    const request = {
      version: 1,
      domain,
      market: markets[0],
      capital: ip,
      id: 2,
      structuralEpoch: 1n,
      side: 0,
      lots: 2n,
      inventory: 0n,
      consumed: 0n,
    };
    const quote = m.getQuoteInstruction({ book, price, request }, config);
    assert(quote.accounts.every((meta) => meta.role === 0));
    reprice = update(1n, 980n);
    await h.send("signed read " + name, [quote]);
    await h.send(
      "refuse stale update " + name,
      [update(1n, 1050n)],
      [updater],
      6003,
    );
    await flush();
    const index = checks.findIndex((v) => v.label === "signed read " + name);
    const simulated = JSON.parse(
      readFileSync(dir + "/simulation-" + index + ".json", "utf8"),
    ).value.returnData;
    const finalized = JSON.parse(
      readFileSync(dir + "/transaction-" + index + ".json", "utf8"),
    );
    assert.equal(simulated.programId, program);
    assert.equal(finalized.meta.returnData.programId, program);
    const decode = (value: any) =>
      m.getResponseDecoder().decode(Buffer.from(value.data[0], "base64"));
    assert.equal(decode(simulated).gross, 2005n);
    const actual = decode(finalized.meta.returnData);
    assert.deepEqual(actual.request, request);
    assert.equal(actual.gross, 1965n);
    assert.equal(actual.sequence, 2n);
    const stored = await rpc.call("getAccountInfo", [
      price,
      { encoding: "base64", commitment: "finalized" },
    ]);
    assert.equal(stored.value.owner, program);
    const final = m
      .getPriceDecoder()
      .decode(Buffer.from(stored.value.data[0], "base64"));
    assert.equal(final.sequence, 2n);
    assert.equal(final.anchor, 980n);
    result.push({
      name,
      program,
      book,
      price,
      sequence: "2",
      anchor: "980",
      previewGross: "2005",
      executedQuoteGross: "1965",
    });
  }
  await flush();
  writeFileSync(
    dir + "/summary.json",
    JSON.stringify({ result, checks }, null, 2),
  );
} finally {
  try {
    await flush();
  } finally {
    ws.close();
  }
}
