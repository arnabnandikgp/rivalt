// Signed PL02 comparisons. Independently sum one marginal at a time on small books.
import assert from "node:assert/strict";
import type { Address, ReadonlyUint8Array } from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import * as sdk from "@rivalt/sdk";
import * as c from "@rivalt/sdk/unified";
import * as m from "@rivalt/sdk/v03-maker";
import { flatBook } from "../../packages/maker-kit/src/index.js";
import { type Market } from "../../packages/local-demo/src/chain.js";
import { bytes, submit, ix, rpc } from "./bank.js";
export function shape(depth: bigint) {
  const book = flatBook(depth);
  return {
    ...book,
    skewTick: 1n,
    skewStep: 1n,
    bids: book.bids.map((r, i) =>
      i === 0 ? { ...r, offset: 1n, slope: 2n } : r,
    ),
    asks: book.asks.map((r, i) =>
      i === 0 ? { ...r, offset: 1n, slope: 2n } : r,
    ),
  };
}
type Nominee = sdk.V03NomineeAccounts;
type Args = {
  market: Market;
  sponsor: Nominee;
  priceProgram: Address;
  updater: Address;
  trader: Keypair;
  config: Address;
  root: Address;
  record: Address;
  position: Address;
  domain: Address;
  signing: Address;
  genesis: ReadonlyUint8Array;
  pages: sdk.V03RouteCoverage["pages"];
  thin: boolean;
  wrongRisk: Address;
};
export async function compete(x: Args) {
  const { market, sponsor, trader, updater, priceProgram } = x;
  const update = (risk = market.risk, data = Buffer.alloc(0)) =>
    ix(
      priceProgram,
      [
        [risk, 0],
        [market.marketState, 0],
        [sponsor.book, 0],
        [sponsor.price, 1],
        [updater, 0],
        [sponsor.producer, 0],
      ],
      data,
    );
  await submit(
    "oracle crank rejects chosen anchor",
    [update(market.risk, Buffer.of(99))],
    [],
    "InvalidAccountData",
  );
  await submit(
    "oracle crank rejects other market risk",
    [update(x.wrongRisk)],
    [],
    "InvalidAccountData",
  );
  await submit("permissionless authenticated oracle anchor", [update()]);
  const results: {
    label: string;
    ids: number[];
    expected: number[];
    exhaustive: { split: number[]; total: number }[];
    gross: number;
    cu: number;
    bytes: number;
    keys: number;
    writable: number;
    signature: string;
  }[] = [];
  const sources = async (n: Nominee) => ({
    n,
    ip: c.getIsolatedDecoder().decode(await bytes(n.position)),
    cap: c.getMakerLaneDecoder().decode(await bytes(n.lane)),
    book: m.getBookDecoder().decode(await bytes(n.book)),
    price: m.getPriceDecoder().decode(await bytes(n.price)),
  });
  type Source = Awaited<ReturnType<typeof sources>>;
  function gross(s: Source, buy: boolean, k: number) {
    const d = buy ? -1 : 1,
      book = s.book.shape;
    const used = Number(buy ? s.cap.consumedAsk : s.cap.consumedBid),
      regions = buy ? book.asks : book.bids;
    let q = Number(s.ip.core.q),
      total = 0;
    for (let i = 0; i < k; i++) {
      const next = q + d;
      if (
        next > Number(book.longCap) ||
        -next > Number(book.shortCap) ||
        Math.abs(next) > Number(s.cap.baseLimit - s.cap.reservedBase)
      )
        return null;
      let first = 0;
      const region = regions.find((r) => {
        if (used + i < Number(r.endLots)) return true;
        first = Number(r.endLots);
        return false;
      });
      if (!region) return null;
      const distance = Math.max(
        Math.abs(q - Number(book.target)),
        Math.abs(next - Number(book.target)),
      );
      const skew =
        Math.sign(
          Math.abs(next - Number(book.target)) -
            Math.abs(q - Number(book.target)),
        ) *
        Math.floor((distance - 1) / Number(book.skewStep)) *
        Number(book.skewTick);
      total +=
        Number(s.price.anchor) -
        d *
          (Number(region.offset) +
            (used + i - first) * Number(region.slope) +
            skew);
      q = next;
    }
    return total;
  }
  async function run(
    label: string,
    buy: boolean,
    k: number,
    nominees: Nominee[],
    expected: number[],
    explicit = false,
  ) {
    const sourcesNow = await Promise.all(nominees.map(sources));
    const candidates = sourcesNow.map((s, i) => ({
      id: s.n.id,
      authorityEpoch: 1n,
      shapeEpoch: s.book.structuralEpoch,
      controlEpoch: s.book.structuralEpoch,
      depthEpoch: s.cap.depthEpoch,
      exactLots: explicit ? BigInt(expected[i]) : 0n,
    }));
    const routes = [];
    for (let i = 0; i <= k; i++) {
      const split = nominees.length === 1 ? [k] : [i, k - i];
      const prices = split.map((v, j) => gross(sourcesNow[j], buy, v));
      // Directed flat, one-lot thin case. IM=10 and stress=2 against 5 funded atoms.
      // Other cases are pre-funded and check the balances after the authoritative fill.
      if (x.thin && split[nominees.findIndex((n) => n.id === sponsor.id)] > 0)
        continue;
      if (prices.every((v) => v !== null))
        routes.push({ split, total: prices.reduce((a, b) => a + b, 0) });
      if (nominees.length === 1) break;
    }
    const chosen = routes.find((r) =>
      r.split.every((n, j) => expected[j] === n),
    );
    assert(chosen, label);
    if (!explicit)
      assert.equal(
        chosen.total,
        (buy ? Math.min : Math.max)(...routes.map((r) => r.total)),
        label,
      );
    const ex = c.getExecutionRecordDecoder().decode(await bytes(x.record)),
      root = c.getMarginDecoder().decode(await bytes(x.root)),
      pos = c.getIsolatedDecoder().decode(await bytes(x.position));
    const instruction = await sdk.buildUnifiedMarketOrder(
      { kind: explicit ? "explicit" : "best" },
      {
        ...market,
        domain: x.domain,
        signing: x.signing,
        margin: x.root,
        record: x.record,
        signer: trader,
        intent: {
          schema: 7,
          signatureVersion: 7,
          genesis: x.genesis,
          market: market.id,
          buy,
          quantity: BigInt(k),
          allIn: BigInt(buy ? chosen.total + 1 : chosen.total - 1),
          maxFee: 1n,
          expectedMarginSequence: root.sequence,
          expectedSequence: ex.sequence,
          expectedGeneration: pos.core.generation,
          nonce: ex.orderNonce,
          expirySlot: BigInt(await rpc.call("getSlot")) + 900n,
          expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 100n,
          candidates,
        },
      },
      { nominees, traderPosition: x.position, pages: x.pages },
    );
    const receipt = await submit(label, [instruction], [trader]);
    assert(
      !receipt.keys.includes(x.config) && !receipt.keys.includes(priceProgram),
    );
    const post = await Promise.all(nominees.map(sources));
    assert.deepEqual(
      post.map((s, i) =>
        Number((s.ip.core.q - sourcesNow[i].ip.core.q) * (buy ? -1n : 1n)),
      ),
      expected,
    );
    const traderAfter = c.getIsolatedDecoder().decode(await bytes(x.position));
    assert.equal(traderAfter.cash, pos.cash - 1n);
    assert.equal(traderAfter.core.q - pos.core.q, BigInt(buy ? k : -k));
    results.push({
      label,
      ids: nominees.map((m) => m.id),
      expected,
      exhaustive: routes,
      gross: chosen.total,
      cu: receipt.cu,
      bytes: receipt.bytes,
      keys: receipt.keys.length,
      writable: receipt.writable.length,
      signature: receipt.sig,
    });
  }
  const [a, b, cMaker] = market.nominees;
  if (x.thin) {
    const s = await sources(sponsor);
    assert.equal(s.ip.cash, 5n);
    assert.equal(s.ip.core.q, 0n);
    const risk = c.getMarketRiskEntryDecoder().decode(await bytes(market.risk)),
      budget = c.getExposureBudgetDecoder().decode(await bytes(market.budget));
    assert.deepEqual(
      [risk.price, risk.initialBps, budget.makerStressBps],
      [100000000n, 1000, 200],
    );
    assert.equal(gross(s, true, 1), 101);
    assert.equal(gross(await sources(cMaker), true, 1), 102);
    await run(
      "better passive offer fails margin and professional executes",
      true,
      1,
      [cMaker, sponsor],
      [1, 0],
    );
    return results;
  }
  await run(
    "split professional and passive at live marginals",
    true,
    2,
    [cMaker, sponsor],
    [1, 1],
  );
  await run(
    "professional alone beats accumulated passive ask",
    true,
    1,
    [a, sponsor],
    [1, 0],
  );
  await run(
    "explicit passive inventory reduction",
    false,
    1,
    [sponsor],
    [1],
    true,
  );
  await run(
    "professional-only complete-fill comparator",
    false,
    1,
    [b],
    [1],
    true,
  );
  // Previously consumed depth persists, even when inventory returns to zero.
  const s = await sources(sponsor);
  assert.equal(s.ip.core.q, 0n);
  assert.equal(s.cap.consumedAsk, 1n);
  assert.equal(s.cap.consumedBid, 1n);
  await run(
    "explicit build inventory for a cheaper passive offer",
    false,
    5,
    [sponsor],
    [5],
    true,
  );
  await run(
    "passive alone beats professional with inventory-reducing offer",
    true,
    1,
    [a, sponsor],
    [0, 1],
  );
  return results;
}
