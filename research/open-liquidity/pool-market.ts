// One private market. Use two genuine LP treasuries and ordinary professional lanes.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { type Address } from "@solana/kit";
import * as sdk from "@rivalt/sdk";
import * as c from "@rivalt/sdk/unified";
import * as m from "@rivalt/sdk/v03-maker";
import { fixtureKey } from "../../tests/rpc-contract/harness.js";
import {
  traderAccounts,
  type Venue,
} from "../../packages/local-demo/src/chain.js";
import { bytes, rpc, ix, directory, u64, payer } from "./bank.js";

type Pool = {
  id: number;
  config: Address;
  wallet: Address;
  owner: Address;
  margin: Address;
  position: Address;
  lane: Address;
  maker: sdk.V03NomineeAccounts;
  updater: Address;
  shareholders: Address[];
  program: Address;
  capLots: string;
};
const ids = (process.env.PL_POOL_IDS ?? "525,526").split(",").map(Number);
const [a, b]: Pool[] = ids.map((i) =>
  JSON.parse(readFileSync(directory + "/ready-" + i + ".json", "utf8")),
);
const v: Venue = await (await fetch("http://127.0.0.1:18124/config")).json(),
  market = v.markets[0];
const g = c
  .getOrderSigningDomainDecoder()
  .decode(await bytes(v.signing)).genesis;
const pages = ["long", "short"].flatMap((side) =>
  [-1n, 0n].map((index) => ({
    market: market.id,
    side: side as "long" | "short",
    index,
    shard: 0,
  })),
);
const raw = (p: Pool) => [p.config, p.wallet, p.owner, ...p.shareholders];
assert(raw(a).every((k) => !raw(b).includes(k)));
assert.notEqual(a.capLots, b.capLots);
const position = async (p: Address) =>
  c.getIsolatedDecoder().decode(await bytes(p));
const lots = async (n: sdk.V03NomineeAccounts) =>
  (await position(n.position)).core.q;
const mark = () =>
  bytes(market.risk).then((d) => c.getMarketRiskEntryDecoder().decode(d));
async function nav(p: Pool) {
  const s = await position(p.position),
    r = await mark(),
    core = s.core;
  return {
    q: String(core.q),
    cash: String(s.cash),
    equity: String(
      s.cash * 10n ** 12n +
        s.fundedRemainder +
        core.trading +
        core.funding +
        core.q * r.price * 10n ** 6n -
        core.basis +
        core.checkpoint -
        core.q * r.fundingIndex,
    ),
  };
}
async function order(
  p: Pool,
  mk: sdk.V03NomineeAccounts[],
  qty: bigint,
  buy: boolean,
  explicit: boolean,
) {
  const who = await fixtureKey("pl-lp-" + p.id + "-trader"),
    t = await traderAccounts(who.address, market.id);
  const [root, ex, ip] = await Promise.all([
    bytes(t.margin).then((x) => c.getMarginDecoder().decode(x)),
    bytes(t.record).then((x) => c.getExecutionRecordDecoder().decode(x)),
    position(t.position),
  ]);
  const candidates = await Promise.all(
    mk.map(async (n) => {
      const cap = c.getMakerLaneDecoder().decode(await bytes(n.lane)),
        book = m.getBookDecoder().decode(await bytes(n.book));
      return {
        id: n.id,
        authorityEpoch: 1n,
        shapeEpoch: book.structuralEpoch,
        controlEpoch: book.structuralEpoch,
        depthEpoch: cap.depthEpoch,
        exactLots: explicit ? qty : 0n,
      };
    }),
  );
  return {
    who,
    ins: await sdk.buildUnifiedMarketOrder(
      { kind: explicit ? "explicit" : "best" },
      {
        ...v,
        ...market,
        ...t,
        signer: who,
        intent: {
          schema: 7,
          signatureVersion: 7,
          genesis: g,
          market: market.id,
          buy,
          quantity: qty,
          allIn: (buy ? 120n : 80n) * qty,
          maxFee: 2n,
          expectedMarginSequence: root.sequence,
          expectedSequence: ex.sequence,
          expectedGeneration: ip.core.generation,
          nonce: ex.orderNonce,
          expirySlot: BigInt(await rpc.call("getSlot")) + 300n,
          expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 100n,
          candidates,
        },
      },
      { traderPosition: t.position, nominees: mk, pages },
    ),
  };
}
const publish = (p: Pool) =>
  ix(
    p.program,
    [
      [payer.address, 2],
      [p.config, 0],
      [p.owner, 0],
      [market.risk, 0],
      [market.marketState, 0],
      [p.maker.book, 0],
      [p.maker.price, 1],
      [p.updater, 0],
      [p.maker.producer, 0],
    ],
    Buffer.concat([u64(0n), Buffer.of(16)]),
  );
export { a, b, ids, market, v, order, position, nav, mark, lots, publish, raw };
