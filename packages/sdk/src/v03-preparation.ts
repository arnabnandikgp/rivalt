/** Conservative destination coverage for an isolated position in a v0.3 signed search.
 * Prices and widths use oracle subatoms per lot. Position coefficients and the funding index
 * use the clearing account schema's quote units. Fee and cash are whole quote atoms.
 * The caller must bind the price/size/fee bounds to the executed contract.
 */
import {
  transformDecoder,
  type FixedSizeDecoder,
  getAddressEncoder,
  getProgramDerivedAddress,
  type Address,
} from "@solana/kit";
import {
  getIsolatedDecoder,
  getMarginDecoder,
  getMarketRiskEntryDecoder,
  MARGIN_DISCRIMINATOR,
  MARKET_RISK_ENTRY_DISCRIMINATOR,
  ISOLATED_DISCRIMINATOR,
  type Isolated,
  RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
} from "./generatedV03/index.js";
import {
  getIsolatedDecoder as exactIsolatedDecoder,
  type Isolated as ExactIsolated,
} from "./generatedV03Exact/accounts/isolated.js";

import { getIsolatedDecoder as orderIsolatedDecoder, type Isolated as OrderIsolated } from "./generatedV03Orders/accounts/isolated.js";
import { getMarginDecoder as orderMarginDecoder } from "./generatedV03Orders/accounts/margin.js";
import { getMarginDecoder as crossMarginDecoder } from "./generatedV03Cross/accounts/margin.js";
import { getMarketRiskEntryDecoder as crossRiskDecoder } from "./generatedV03Cross/accounts/marketRiskEntry.js";

/** Packed margin accounts reserve all 16 slots even when the serialized vector is shorter. */
export function getV03MarginDecoder(schema: number) {
  v03QuoteUnits(schema);
  const decoder = schema === 6 ? orderMarginDecoder() : schema === 5 ? crossMarginDecoder() : getMarginDecoder();
  return transformDecoder(decoder, (m, bytes, offset) => {
    if (bytes.length - offset !== (schema === 6 ? 1698 : schema === 5 ? 1634 : 1626) || m.version !== schema ||
        m.slots.length > 16 || !m.discriminator.every((b, i) => b === MARGIN_DISCRIMINATOR[i]))
      throw Error("Invalid packed margin for clearing schema");
    return {...m, liquidationSession: "liquidationSession" in m ? BigInt(m.liquidationSession as bigint) : 0n};
  });
}

export function getV03MarketRiskEntryDecoder(schema: number) {
  v03QuoteUnits(schema);
  const decoder = schema >= 5 ? crossRiskDecoder() : getMarketRiskEntryDecoder();
  return transformDecoder(decoder, (r, bytes, offset) => {
    if (bytes.length - offset !== decoder.fixedSize || r.version !== schema ||
        !r.discriminator.every((b, i) => b === MARKET_RISK_ENTRY_DISCRIMINATOR[i]))
      throw Error("Invalid market risk entry for clearing schema");
    return {...r, crossHolds: "crossHolds" in r ? Number(r.crossHolds) : 0,
      isolatedDefault: "isolatedDefault" in r ? Boolean(r.isolatedDefault) : r.settlementStatus !== 0};
  });
}

export type RiskPage = {
  market: number;
  shard: number;
  side: "long" | "short";
  index: bigint;
};
export type IsolatedBounds = {
  market: number;
  shard: number;
  width: bigint;
  position: {
    q: bigint;
    basis: bigint;
    checkpoint: bigint;
    trading: bigint;
    funding: bigint;
    cash: bigint;
    fundedRemainder?: bigint;
  };
  delta: readonly [bigint, bigint];
  price: readonly [bigint, bigint];
  funding: readonly [bigint, bigint];
  feeCeiling: bigint;
  // Current authoritative membership, as read from the IP. Flat/non-indexed IPs have none.
  oldPage?: RiskPage;
};
export type Preparation =
  | { kind: "prepared"; pages: RiskPage[] }
  | { kind: "narrow-search"; envelopePagesAtLeast: bigint };

export function v03QuoteUnits(schema: number) {
  if (![1,2,3,4,5,6].includes(schema))
    throw new RangeError("Unsupported clearing schema");
  const perPriceSubatom = schema >= 2 ? 1_000_000n : 1n;
  return { perPriceSubatom, perAtom: perPriceSubatom * 1_000_000n };
}

/** The schema 4 page tail stores one u64 whole-atom custody total per cell. */
export function v03RiskPageSize(schema:number) {
  v03QuoteUnits(schema);
  return 41+64*60+(schema>=4?64*8:0);
}

const maxLots = 100_000_000n,
  maxPrice = 10n ** 15n,
  maxCash = 10n ** 15n;
/** Bind the fixed layout to a known deployment and return funded cash in its original units. */
export function getV03IsolatedDecoder(schema: number) {
  const { perAtom } = v03QuoteUnits(schema);
  const decoder: FixedSizeDecoder<Isolated | ExactIsolated | OrderIsolated> =
    schema === 6 ? orderIsolatedDecoder() : schema >= 3 ? exactIsolatedDecoder() : getIsolatedDecoder();
  return transformDecoder(decoder, (p, bytes, offset) => {
    const fundedRemainder = "fundedRemainder" in p ? p.fundedRemainder : 0n;
    if (
      bytes.length - offset !== decoder.fixedSize ||
      p.version !== schema ||
      !p.discriminator.every((b, i) => b === ISOLATED_DISCRIMINATOR[i]) ||
      fundedRemainder >= perAtom ||
      p.cash * perAtom + fundedRemainder > maxCash * perAtom
    )
      throw new RangeError("Invalid isolated position for clearing schema");
    return { ...p, fundedRemainder };
  });
}

const i64Min = -(1n << 63n),
  i64Max = (1n << 63n) - 1n;
const min = (a: bigint, b: bigint) => (a < b ? a : b);
const max = (a: bigint, b: bigint) => (a > b ? a : b);
const pageKey = (p: RiskPage) => [p.market, p.shard, p.side, p.index].join("/");
function floorRatio(n: bigint, d: bigint): bigint {
  if (d < 0n) return floorRatio(-n, -d);
  const q = n / d;
  return n % d < 0n ? q - 1n : q;
}
function interval(
  [lo, hi]: readonly [bigint, bigint],
  lower: bigint,
  upper: bigint,
) {
  if (lo < lower || hi > upper || lo > hi)
    throw new RangeError("Invalid signed search interval");
}

/** For nonzero q+d, K'=(W+d*(p-F)+fee*SCALE)/(q+d). At fixed p,F,fee
 * this ratio is monotone (or constant) on each side of the zero denominator.
 * Exact interval corners therefore enclose every admissible price/quantity pair.
 * Coarse bounds can require narrowing before signing. Never truncate a range.
 */
export function prepareIsolatedPages(
  participants: readonly IsolatedBounds[],
  pageBudget: number,
  schema = 1,
): Preparation {
  if (!Number.isSafeInteger(pageBudget) || pageBudget < 1 || pageBudget > 64)
    throw new RangeError("Invalid transaction page budget");
  const { perPriceSubatom: quantum, perAtom: scale } = v03QuoteUnits(schema);
  const pages = new Map<string, RiskPage>();
  const add = (page: RiskPage) => {
    pages.set(pageKey(page), page);
  };
  for (const item of participants) {
    const {
      market,
      shard,
      width,
      position,
      delta,
      price,
      funding,
      feeCeiling,
      oldPage,
    } = item;
    if (
      !Number.isInteger(market) ||
      market < 0 ||
      market > 0xffff_ffff ||
      !Number.isInteger(shard) ||
      shard < 0 ||
      shard > 65535
    )
      throw new RangeError("Invalid page namespace");
    interval([width, width], 1n, maxPrice);
    interval([position.q, position.q], -maxLots, maxLots);
    interval([position.cash, position.cash], 0n, maxCash);
    const fraction = position.fundedRemainder ?? 0n;
    interval([fraction, fraction], 0n, schema >= 3 ? scale - 1n : 0n);
    interval(
      [position.cash * scale + fraction, position.cash * scale + fraction],
      0n,
      maxCash * scale,
    );
    interval(delta, -2n * maxLots, 2n * maxLots);
    interval(price, 1n, maxPrice);
    interval(funding, -maxPrice * quantum, maxPrice * quantum);
    interval([feeCeiling, feeCeiling], 0n, maxCash);
    if (oldPage) {
      if (
        oldPage.market !== market ||
        oldPage.shard !== shard ||
        oldPage.index < i64Min ||
        oldPage.index > i64Max ||
        position.q === 0n ||
        oldPage.side !== (position.q > 0n ? "long" : "short")
      )
        throw new RangeError("Old membership mismatch");
      add(oldPage);
    }
    const { q, basis, checkpoint, trading, cash } = position;
    const w =
      basis - checkpoint - trading - position.funding - cash * scale - fraction;
    for (const side of ["short", "long"] as const) {
      const low = max(q + delta[0], side === "long" ? 1n : -maxLots);
      const high = min(q + delta[1], side === "long" ? maxLots : -1n);
      if (low > high) continue;
      let first: bigint | undefined, last: bigint | undefined;
      for (const post of [low, high]) {
        for (const net of [
          price[0] * quantum - funding[1],
          price[1] * quantum - funding[0],
        ]) {
          for (const fee of [0n, feeCeiling]) {
            const index = floorRatio(
              w + (post - q) * net + fee * scale,
              post * width * quantum * 64n,
            );
            first = first === undefined ? index : min(first, index);
            last = last === undefined ? index : max(last, index);
          }
        }
      }
      const start = first!,
        end = last!;
      if (start < i64Min || end > i64Max)
        throw new RangeError("Risk page exceeds signed i64 identity");
      if (end - start + 1n > BigInt(pageBudget))
        return {
          kind: "narrow-search",
          envelopePagesAtLeast: end - start + 1n,
        };
      for (let index = start; index <= end; index++)
        add({ market, shard, side, index });
    }
    if (pages.size > pageBudget)
      return {
        kind: "narrow-search",
        envelopePagesAtLeast: BigInt(pages.size),
      };
  }
  return { kind: "prepared", pages: [...pages.values()] };
}

function pageSeeds(page: RiskPage) {
  if (
    !Number.isInteger(page.market) ||
    page.market < 0 ||
    page.market > 0xffff_ffff ||
    !Number.isInteger(page.shard) ||
    page.shard < 0 ||
    page.shard > 65535 ||
    !["long", "short"].includes(page.side) ||
    page.index < i64Min ||
    page.index > i64Max
  )
    throw new RangeError("Invalid risk page identity");
  const market = new Uint8Array(4),
    shard = new Uint8Array(2),
    index = new Uint8Array(8);
  new DataView(market.buffer).setUint32(0, page.market, true);
  new DataView(shard.buffer).setUint16(0, page.shard, true);
  new DataView(index.buffer).setBigInt64(0, page.index, true);
  return {
    namespace: [market, Uint8Array.of(page.side === "long" ? 0 : 1), shard],
    index,
  };
}

/** Page identity uses signed little endian. Only the directory maps signed order to unsigned. */
export async function riskPageAddress(page: RiskPage) {
  const { namespace, index } = pageSeeds(page);
  return (
    await getProgramDerivedAddress({
      programAddress: RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      seeds: ["tick", ...namespace, index],
    })
  )[0];
}

/** Root through leaf in creation order. A node's bit names the next node or the page. */
export async function riskDirectoryPath(page: RiskPage) {
  const { namespace } = pageSeeds(page);
  const biased = BigInt.asUintN(64, page.index) ^ (1n << 63n);
  return Promise.all(
    Array.from({ length: 11 }, async (_, i) => {
      const level = 10 - i;
      const prefix = biased >> BigInt((level + 1) * 6);
      const digit = Number((biased >> BigInt(level * 6)) & 63n);
      const bytes = new Uint8Array(8);
      new DataView(bytes.buffer).setBigUint64(0, prefix, true);
      const [address] = await getProgramDerivedAddress({
        programAddress: RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
        seeds: ["rdir", ...namespace, Uint8Array.of(level), bytes],
      });
      return { level, prefix, digit, address };
    }),
  );
}

export async function isolatedPositionShard(
  position: Address,
  market: number,
  shards: number,
  schema = 1,
) {
  if (
    !Number.isInteger(market) ||
    market < 0 ||
    market > 0xffff_ffff ||
    ![1, 2, 4, 8, 16, 32].includes(shards)
  )
    throw new RangeError("Invalid risk shard namespace");
  const bytes = new Uint8Array(37);
  bytes.set(getAddressEncoder().encode(position));
  new DataView(bytes.buffer).setUint32(32, market, true);
  v03QuoteUnits(schema);
  bytes[36] = schema;
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return new DataView(digest).getUint16(0, true) & (shards - 1);
}
