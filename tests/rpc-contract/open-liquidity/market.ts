import assert from "node:assert/strict";
import { type Address } from "@solana/kit";
import { type Keypair } from "@solana/web3.js";
import { buildUnifiedMarketOrder, type V03NomineeAccounts } from "@rivalt/sdk";
import * as c from "@rivalt/sdk/unified";
import * as m from "@rivalt/sdk/v03-maker";
import type { Venue } from "../../../packages/local-demo/src/chain.js";
import { bytes, rpc } from "./bank.js";

export const venue: Venue = await (
  await fetch("http://127.0.0.1:18124/config")
).json();
assert.equal(venue.schema, 7);
assert.equal(venue.genesis, await rpc.call("getGenesisHash"));
export const market = venue.markets[Number(process.env.OL_MARKET_ID ?? 0)];
export const pages = (["long", "short"] as const).flatMap((side) =>
  [-1n, 0n].map((index) => ({ market: market.id, side, index, shard: 0 })),
);
export async function order(
  signer: Keypair,
  trader: { margin: Address; position?: Address; record: Address },
  maker: V03NomineeAccounts,
  buy: boolean,
  marginAdvance = 0n,
  allIn = buy ? 120n : 80n,
  policy: "best" | "explicit" | "bestOfMenu" = "explicit",
) {
  const [margin, pos, rec, lane, book, signing] = await Promise.all(
    [
      trader.margin,
      trader.position ?? trader.margin,
      trader.record,
      maker.lane,
      maker.book,
      venue.signing,
    ].map(bytes),
  );
  const record = c.getExecutionRecordDecoder().decode(rec);
  const root = c.getMarginDecoder().decode(margin);
  const generation = trader.position
    ? c.getIsolatedDecoder().decode(pos).core.generation
    : root.slots.find((s) => s.market === market.id)?.generation;
  assert(generation !== undefined, "cross market must be attached");
  const otherMarkets = trader.position
    ? []
    : root.slots
        .filter((s) => s.market !== market.id)
        .map((s) => {
          const m = venue.markets.find((m) => m.id === s.market);
          assert(m, "missing cross valuation market");
          return { state: m.marketState, risk: m.risk };
        });
  const epoch = m.getBookDecoder().decode(book).structuralEpoch;
  return buildUnifiedMarketOrder(
    policy === "bestOfMenu"
      ? {
          kind: policy,
          generations: [0n],
          vectors: [[1n, 0n, 0n]],
          grossLimit: buy ? allIn : allIn + 1n,
        }
      : { kind: policy },
    {
      ...venue,
      ...market,
      ...trader,
      signer,
      intent: {
        schema: 7,
        signatureVersion: 7,
        genesis: c.getOrderSigningDomainDecoder().decode(signing).genesis,
        market: market.id,
        buy,
        quantity: 1n,
        allIn,
        maxFee: 1n,
        expectedMarginSequence:
          c.getMarginDecoder().decode(margin).sequence + marginAdvance,
        expectedSequence: record.sequence,
        expectedGeneration: generation,
        nonce: record.orderNonce,
        expirySlot: BigInt(await rpc.call("getSlot")) + 200n,
        expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 60n,
        candidates: [
          {
            id: maker.id,
            authorityEpoch: 1n,
            shapeEpoch: epoch,
            controlEpoch: epoch,
            depthEpoch: c.getMakerLaneDecoder().decode(lane).depthEpoch,
            exactLots: policy === "explicit" ? 1n : 0n,
          },
        ],
      },
    },
    { traderPosition: trader.position, nominees: [maker], otherMarkets, pages },
  );
}
