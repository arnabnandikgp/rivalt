import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { getBase58Decoder, type Address } from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import * as v from "@rivalt/sdk/v03";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import { classifyV03PrimaryCell } from "../../packages/indexer/src/v03-risk-classification.js";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import {getV03IsolatedDecoder,getV03MarketRiskEntryDecoder} from "@rivalt/sdk/v03-preparation";

export async function verifyActiveMaintenance(f: {
  main: Awaited<ReturnType<typeof openCanonicalRpcHarness>>;
  dir: string;
  read: (address: Address) => Promise<Buffer>;
  governance: Keypair;
  owner: Keypair;
  reporter: Keypair;
  feed: Address;
  protocol: Address;
  domain: Address;
  market: Address;
  marketState: Address;
  risk: Address;
  layout: Address;
  positions: Address[];
  tracked: Address[];
}) {
  const { h } = f.main;
  const getRisk = async () =>
    getV03MarketRiskEntryDecoder(clearingSchema).decode(await f.read(f.risk));
  const state = async () =>
    v.getMarketStateDecoder().decode(await f.read(f.marketState));
  const layout = v.getRiskLayoutDecoder().decode(await f.read(f.layout));
  const fixed = {
    protocol: f.protocol,
    domain: f.domain,
    market: f.market,
    marketState: f.marketState,
    risk: f.risk,
  };
  const revise = (
    expectedRevision: bigint,
    maintenanceBps: number,
    governance = f.governance,
  ) =>
    v.getReviseMarketMaintenanceInstruction({
      ...fixed,
      governance,
      expectedRevision,
      maintenanceBps,
    });
  const mark = async (price: bigint) => {
    const before = oracle.getLocalMarkDecoder().decode(await f.read(f.feed));
    await h.send(
      "publish mark for active maintenance " + price,
      [
        oracle.getPublishInstruction({
          authority: f.reporter,
          feed: f.feed,
          expected: before.sequence,
          price,
          confidence: 0n,
        }),
      ],
      [f.reporter],
    );
    // The authenticated oracle account is read-only on the clearing transaction.
    await h.send("refresh mark for active maintenance " + price, [
      v.getRefreshRiskSnapshotInstruction({
        domain: f.domain,
        market: f.market,
        marketState: f.marketState,
        risk: f.risk,
        feed: f.feed,
      }),
    ]);
  };
  const capture = async (label: string) => {
    await f.main.flush();
    const r = await f.main.rpc.call("getMultipleAccounts", [
      [f.layout, f.risk, f.marketState],
      { commitment: "finalized", encoding: "base64" },
    ]);
    writeFileSync(f.dir + "/maintenance-" + label + ".json", JSON.stringify(r));
  };
  const economic = await Promise.all(f.tracked.map(f.read));
  const old = await getRisk(),
    rev = (await state()).revision;
  assert.equal(old.maintenanceBps, 500);
  await mark(650_000_000n);
  const stressed = await getRisk();
  assert.equal(
    classifyV03PrimaryCell(layout, stressed, rev, 1, 0n, 63),
    "safe",
  );
  const direct = async (s: v.MarketRiskEntry) =>
    Promise.all(
      f.positions.map(async (address) => {
        const p = getV03IsolatedDecoder(clearingSchema).decode(await f.read(address)),
          q = p.core.q;
        const mark = s.price * quoteUnits.perPriceSubatom;
        const equity =
          p.cash * quoteUnits.perAtom + p.fundedRemainder +
          q * (mark - s.fundingIndex) -
          p.core.basis +
          p.core.checkpoint +
          p.core.trading +
          p.core.funding;
        return (
          10000n * equity - (q < 0n ? -q : q) * mark * BigInt(s.maintenanceBps)
        );
      }),
    );
  assert.deepEqual(
    (await direct(stressed)).map((n) => n > 0n),
    [true, true],
  );
  await capture("safe");
  const controlled = [f.market, f.marketState, f.risk],
    baseline = await Promise.all(controlled.map(f.read));
  const refuse = async (
    label: string,
    ix: ReturnType<typeof revise>[],
    signer: Keypair,
    code: number,
  ) => {
    await h.send(label, ix, [signer], code);
    assert.deepEqual(await Promise.all(controlled.map(f.read)), baseline);
    assert.deepEqual(await Promise.all(f.tracked.map(f.read)), economic);
  };
  await refuse(
    "refuse maintenance by ordinary wallet",
    [revise(rev, 1000, f.owner)],
    f.owner,
    2001,
  );
  await refuse(
    "refuse maintenance beyond configured IM",
    [revise(rev, 1001)],
    f.governance,
    v.RIVALT_V03_CLEARING_ERROR__MARKET,
  );
  await refuse(
    "refuse stale active maintenance revision",
    [revise(rev - 1n, 1000)],
    f.governance,
    v.RIVALT_V03_CLEARING_ERROR__MARKET,
  );
  await refuse(
    "rollback active maintenance revision",
    [revise(rev, 1000), revise(rev, 1000)],
    f.governance,
    v.RIVALT_V03_CLEARING_ERROR__MARKET,
  );
  await h.send(
    "apply uniform active maintenance",
    [revise(rev, 1000)],
    [f.governance],
  );
  const current = await getRisk(),
    market = v.getMarketDecoder().decode(await f.read(f.market));
  assert.equal((await state()).revision, rev + 1n);
  assert.equal(market.maintenanceBps, 1000);
  assert.deepEqual(current, {
    ...stressed,
    maintenanceBps: 1000,
    configRevision: rev + 1n,
    sequence: stressed.sequence + 1n,
  });
  assert.throws(
    () => classifyV03PrimaryCell(layout, stressed, rev + 1n, 1, 0n, 63),
    /Unsynchronized/,
  );
  assert.equal(
    classifyV03PrimaryCell(layout, current, rev + 1n, 1, 0n, 63),
    "full",
  );
  await capture("full");
  const post = await direct(current);
  assert(post.every((n) => n < 0n));
  assert.deepEqual(await Promise.all(f.tracked.map(f.read)), economic);
  await h.send(
    "restore configured maintenance",
    [revise(rev + 1n, 500)],
    [f.governance],
  );
  await mark(664_285_714n);
  const boundary = await getRisk();
  assert.equal(
    classifyV03PrimaryCell(layout, boundary, rev + 2n, 1, 0n, 63),
    "boundary",
  );
  assert.deepEqual(
    (await direct(boundary)).map((n) => n <= 0n),
    [false, true],
  );
  await capture("boundary");
  const census = async () => {
    await f.main.flush();
    const out = [];
    const types = [
      v.RISK_TICK_PAGE_DISCRIMINATOR,
      v.RISK_DIRECTORY_DISCRIMINATOR,
    ];
    for (const discriminator of types) {
      const rows = await f.main.rpc.call("getProgramAccounts", [
        v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
        {
          commitment: "finalized",
          encoding: "base64",
          filters: [
            {
              memcmp: {
                offset: 0,
                bytes: getBase58Decoder().decode(discriminator),
              },
            },
          ],
        },
      ]);
      out.push(
        rows
          .map(
            (r: {
              pubkey: string;
              account: { lamports: number; data: [string, string] };
            }) => [r.pubkey, r.account.lamports, r.account.data[0]],
          )
          .sort(),
      );
    }
    return out;
  };
  const allocation = await census();
  const drift = [];
  for (const price of [60_000_000_000n, 120_000_000_000n]) {
    await mark(price);
    assert.equal((await getRisk()).price, price);
    assert.deepEqual(await census(), allocation);
    assert.deepEqual(await Promise.all(f.tracked.map(f.read)), economic);
    drift.push(String(price));
  }
  const storage = allocation.map((rows) => ({
    accounts: rows.length,
    lamports: rows.reduce(
      (n: number, r: [string, number, string]) => n + r[1],
      0,
    ),
  }));
  await mark(old.price);
  assert.deepEqual(await Promise.all(f.tracked.map(f.read)), economic);
  writeFileSync(
    f.dir + "/active-maintenance.json",
    JSON.stringify({
      storage,
      drift,
      boundaryCandidate: f.positions[1],
      accountsCompared: economic.length,
      mark: "650",
      before: "safe",
      after: "full",
      preSurplus: (await direct(stressed)).map(String),
      postSurplus: post.map(String),
      bps: [500, 1000],
      revision: String(rev + 1n),
    }),
  );
}
