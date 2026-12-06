import assert from "node:assert/strict";
import { makerAdapter } from "../adapter.js";
import { reference, type Shape, type Lane, type Terms } from "./reference.js";

const terms: Terms = { anchor: 1000, ttl: 100000, long: 100, short: 100 };
const tiers = Uint8Array.from({ length: 16 }, (_, i) => (i * 11 + 3) % 17);
const producer = makerAdapter("contextual", {
  market: "M",
  registration: "R",
  lane: "L",
  program: "P",
  programData: "D",
  publication: "S",
});
function live(inventory: number) {
  return producer.update({
    anchor: 1000n,
    published: 0n,
    ttl: 100000n,
    sequence: 1n,
    tiers,
    inventory: BigInt(inventory),
    bidUsed: 2n,
    askUsed: 1n,
  });
}
// Calibrate a flat, two-sided binding book to the exact one-lot quotes once.
// This is a specified comparator, not a best-fit estimate for all legal surfaces.
const cal = live(-2);
const bidOffset = 1000 - cal.quoteExact(false, 0n, 1).gross;
const askOffset = cal.quoteExact(true, 0n, 1).gross - 1000;
assert(bidOffset >= 0 && askOffset >= 0);
const flat: Shape = {
  kind: "ladder",
  bids: [[64, bidOffset, 0]],
  asks: [[64, askOffset, 0]],
};
const percentiles = (xs: number[]) => {
  xs.sort((a, b) => a - b);
  return {
    n: xs.length,
    median: xs[Math.ceil(xs.length * 0.5) - 1],
    p95: xs[Math.ceil(xs.length * 0.95) - 1],
    max: xs.at(-1),
  };
};
const slices = [];
for (const inventory of [-2, 2])
  for (const age of [0, 4, 32, 80])
    for (const ask of [false, true]) {
      const src = live(inventory),
        state: Lane = { inventory, bidUsed: 2, askUsed: 1 };
      let falseAvailable = 0,
        falseUnavailable = 0,
        equal = 0;
      const errors: number[] = [],
        regretBps: number[] = [];
      for (let q = 1; q <= 64; q++) {
        const exact = src.quoteExact(ask, BigInt(age), q);
        const b = reference(flat, terms, state, ask, q);
        if (exact.unavailable !== b.unavailable) {
          if (b.unavailable) falseUnavailable++;
          else falseAvailable++;
        } else if (!exact.unavailable) {
          const error = Math.abs(Number(b.gross) - exact.gross);
          if (error === 0) equal++;
          errors.push(error);
          regretBps.push((error / exact.gross) * 10000);
        }
      }
      slices.push({
        inventory,
        age,
        ask,
        falseAvailable,
        falseUnavailable,
        equal,
        absoluteAtoms: percentiles(errors),
        absolutePriceErrorBps: percentiles(regretBps),
      });
    }
const wide: Shape = {
  kind: "spline",
  bids: [[10000, 1, 1]],
  asks: [[10000, 1, 1]],
};
// Exactly 64 bins with boundaries floor(i*10000/64). Integer midpoint offsets.
const coarse: Shape = { kind: "ladder", bids: [], asks: [] };
let previous = 0;
for (let i = 1; i <= 64; i++) {
  const end = Math.floor((i * 10000) / 64),
    offset = Math.floor((previous + 1 + end) / 2);
  coarse.bids.push([end, offset, 0]);
  coarse.asks.push([end, offset, 0]);
  previous = end;
}
const wideTerms = { ...terms, anchor: 100000, long: 10000, short: 10000 };
const lane = { inventory: 0, bidUsed: 0, askUsed: 0 };
const curves = [];
for (const ask of [false, true]) {
  const errors: number[] = [],
    bps: number[] = [];
  let equal = 0;
  for (let q = 1; q <= 10000; q++) {
    const target = Number(reference(wide, wideTerms, lane, ask, q).gross);
    const approx = Number(reference(coarse, wideTerms, lane, ask, q).gross);
    const error = Math.abs(approx - target);
    errors.push(error);
    bps.push((error * 10000) / target);
    if (!error) equal++;
  }
  curves.push({
    ask,
    quantities: 10000,
    equal,
    absoluteAtoms: percentiles(errors),
    absolutePriceErrorBps: percentiles(bps),
  });
}
console.log(
  JSON.stringify(
    {
      scope: "host synthetic fixed-snapshot prices; both sides; no fills",
      flatCalibration: { inventory: -2, age: 0, bidOffset, askOffset },
      slices,
      wideRamp: curves,
    },
    null,
    2,
  ),
);
