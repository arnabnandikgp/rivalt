import type { BindingPublication } from "./generatedUnified/accounts/bindingPublication.js";

/** Live clearing-owned publication, acquired with its funded lane on the same bank. */
export function bindingQuote(
  publication: BindingPublication,
  buy: boolean,
  inventory: bigint,
  consumed: bigint,
  lots: bigint,
) {
  const { terms, anchor } = publication;
  const regions = buy ? terms.asks : terms.bids;
  const cap = buy ? terms.shortCap + inventory : terms.longCap - inventory;
  if (
    !publication.active ||
    lots <= 0n ||
    consumed < 0n ||
    lots > cap ||
    consumed + lots > BigInt(regions.at(-1)?.end ?? 0)
  )
    return null;
  let start = 0n,
    gross = 0n;
  for (const region of regions) {
    const stop = BigInt(region.end),
      end = consumed + lots;
    const left = consumed > start ? consumed : start,
      right = end < stop ? end : stop;
    if (right > left) {
      const n = right - left;
      const offset =
        BigInt(region.offset) + BigInt(region.slope) * (left - start);
      const spread = n * offset + (BigInt(region.slope) * n * (n - 1n)) / 2n;
      gross += n * anchor + (buy ? spread : -spread);
    }
    if (stop >= end) break;
    start = stop;
  }
  return gross;
}
