import { quoteCanonical, validateCanonicalShape, type CanonicalShape } from './canonical-quote.js';
import { convexMinimum, lastTrue } from './quantity-search.js';
import { requireValue } from './wallet-client.js';

/** Price inputs extracted only after complete snapshot authentication. This
 * search supports the canonical curve capability, never arbitrary quote callbacks.
 * Inventory/consumption affect price/depth; cash, claims and margin do not. */
export type FundingCurve = Readonly<{
  shape: CanonicalShape; anchor: bigint; inventory: bigint; buyConsumed: bigint; sellConsumed: bigint;
}>;
export type FundingAllocation = Readonly<{ gross: bigint; quantities: readonly bigint[] }>;
export type FundingSearchMetrics = { quantityQuotes: number; compositions: number };
const minimum = (...values: bigint[]) => values.reduce((left, right) => left < right ? left : right);
const maximum = (...values: bigint[]) => values.reduce((left, right) => left > right ? left : right);

export type PublishedFundingCurve = FundingCurve & { baseLimit: bigint };

/** Successor funding samples cover the target on each side using the published
 * firm quantity and independent lane headroom. The reporter bounds the aggregate
 * VWAP against the authenticated mark after choosing the best pair. */
export function allocatePublishedFundingSide(makers: readonly PublishedFundingCurve[], quantity: bigint, side: 0 | 1): FundingAllocation | null {
  requireValue(makers.length <= 32 && quantity > 0n && quantity <= 100_000_000n && (side === 0 || side === 1), 'Invalid published funding domain.');
  const maxTtl = 800;
  const table = makers.map(maker => {
    const { shape, inventory, anchor } = maker;
    validateCanonicalShape(shape, maxTtl);
    const consumed = side === 0 ? maker.buyConsumed : maker.sellConsumed;
    const regions = side === 0 ? shape.asks : shape.bids;
    let upper = minimum(quantity, (regions.at(-1)?.endLots ?? 0n) - consumed,
      side === 0 ? inventory + shape.shortCap : shape.longCap - inventory);
    requireValue(maker.baseLimit >= 0n && maker.baseLimit <= 100_000_000n, 'Invalid maker lane limit.');
    upper = minimum(upper, maker.baseLimit + (side === 0 ? inventory : -inventory));
    if (shape.mode === 3) upper = minimum(upper, side === 0 ? inventory : -inventory);
    if (shape.mode === 0 || upper <= 0n) return null;
    const cache = new Map<bigint, bigint | null>();
    const read = (lots: bigint) => {
      if (!cache.has(lots)) {
        try { cache.set(lots, quoteCanonical(shape, anchor, side, lots, inventory, consumed, maxTtl).gross); }
        catch { cache.set(lots, null); }
      }
      return cache.get(lots)!;
    };
    if (read(1n) === null) return null;
    upper = lastTrue(1n, upper, lots => read(lots) !== null);
    const quote = (lots: bigint) => { const gross = read(lots); requireValue(gross !== null, 'Invalid bounded funding quote.'); return gross; };
    return { lower: 1n, upper, quote };
  });
  let best: FundingAllocation | null = null;
  const consider = (gross: bigint, quantities: bigint[]) => {
    if (best === null || (side === 0 ? gross < best.gross : gross > best.gross)) best = { gross, quantities };
  };
  // Stable ties: one leg, ascending instance IDs, descending first quantity.
  for (let maker = 0; maker < makers.length; maker++) {
    const entry = table[maker];
    if (!entry || quantity < entry.lower || quantity > entry.upper) continue;
    const quantities = Array<bigint>(makers.length).fill(0n); quantities[maker] = quantity;
    consider(entry.quote(quantity), quantities);
  }
  for (let first = 0; first < makers.length; first++) for (let second = first + 1; second < makers.length; second++) {
    const left = table[first], right = table[second];
    if (!left || !right) continue;
    const lower = maximum(left.lower, quantity - right.upper), upper = minimum(left.upper, quantity - right.lower);
    if (lower > upper) continue;
    const gross = (lots: bigint) => left.quote(lots) + right.quote(quantity - lots);
    const firstLots = convexMinimum(lower, upper, lots => side === 0 ? gross(lots) : -gross(lots));
    const quantities = Array<bigint>(makers.length).fill(0n); quantities[first] = firstLots; quantities[second] = quantity - firstLots;
    consider(gross(firstLots), quantities);
  }
  return best;
}
/** Independently reprice the selected vector without the pair optimizer or
 * its caches. This validates the reported depth and gross against published
 * curves. It says nothing about hidden liquidity or a maker's future fill. */
export function verifyFundingLegs(curves: readonly PublishedFundingCurve[], target: bigint,
  side: 0 | 1, route: FundingAllocation) {
  requireValue(target > 0n && route.quantities.length === curves.length, "Impact vector shape");
  let lots = 0n, gross = 0n, legs = 0;
  for (const [i, n] of route.quantities.entries()) {
    if (n === 0n) continue;
    const c = curves[i];
    const after = c.inventory + (side === 0 ? -n : n);
    requireValue(n > 0n && ++legs <= 2 && after <= c.baseLimit && after >= -c.baseLimit,
      "Impact exceeds committed lane");
    const consumed = side === 0 ? c.buyConsumed : c.sellConsumed;
    gross += quoteCanonical(c.shape, c.anchor, side, n, c.inventory, consumed, 800).gross;
    lots += n;
  }
  requireValue(lots === target && gross === route.gross, "Impact execution mismatch");
}
