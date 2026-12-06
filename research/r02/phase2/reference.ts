// Independent SDK oracle. For small books enumerate marginal lots. For large books
// integrate each whole segment with BigInt prefix sums and subtract consumed depth.
export type Region = readonly [end: number, offset: number, slope: number];
export type Shape = {
  kind: "ladder" | "spline";
  bids: Region[];
  asks: Region[];
};
export type Lane = { inventory: number; bidUsed: number; askUsed: number };
export type Terms = {
  anchor: number;
  long: number;
  short: number;
  ttl: number;
};
export const rampLadder: Shape = { kind: "ladder", bids: [], asks: [] };
for (let x = 1; x <= 64; x++) {
  rampLadder.bids.push([x, x, 0]);
  rampLadder.asks.push([x, x, 0]);
}
export const rampSpline: Shape = {
  kind: "spline",
  bids: [[64, 1, 1]],
  asks: [[64, 1, 1]],
};

function prefix(levels: Region[], count: number): bigint {
  let total = 0n,
    start = 0;
  for (const [end, off, slope] of levels) {
    const n = BigInt(Math.max(0, Math.min(end, count) - start));
    total += n * BigInt(off) + (BigInt(slope) * n * (n - 1n)) / 2n;
    start = end;
  }
  return total;
}
export function reference(
  shape: Shape,
  terms: Terms,
  lane: Lane,
  ask: boolean,
  lots: number,
) {
  const levels = ask ? shape.asks : shape.bids,
    used = ask ? lane.askUsed : lane.bidUsed;
  const room = ask ? terms.short + lane.inventory : terms.long - lane.inventory;
  if (lots <= 0 || lots > room || lots + used > levels[levels.length - 1][0])
    return { lots, gross: "0", unavailable: true };
  const delta = prefix(levels, used + lots) - prefix(levels, used);
  const gross = BigInt(terms.anchor) * BigInt(lots) + (ask ? delta : -delta);
  if (lots <= 256) {
    let check = 0n;
    for (let index = used; index < used + lots; index++) {
      const region = levels.findIndex(([end]) => end > index);
      const [, off, slope] = levels[region];
      const start = region === 0 ? 0 : levels[region - 1][0];
      check += BigInt(
        terms.anchor + (ask ? 1 : -1) * (off + slope * (index - start)),
      );
    }
    if (check !== gross) throw Error("Independent marginal integral disagrees");
  }
  return { lots, gross: gross.toString(), unavailable: false };
}

export function random(seed: number) {
  let state = seed >>> 0;
  return () => {
    state ^= state << 13;
    state ^= state >>> 17;
    state ^= state << 5;
    return state >>> 0;
  };
}
export function shuffled<T>(input: T[], next: () => number): T[] {
  const values = input.slice();
  for (let i = values.length - 1; i > 0; i--) {
    const j = next() % (i + 1);
    [values[i], values[j]] = [values[j], values[i]];
  }
  return values;
}

export const stepLadder: Shape = {
  kind: "ladder",
  bids: [
    [12, 1, 0],
    [24, 3, 0],
    [48, 5, 0],
    [64, 9, 0],
  ],
  asks: [
    [6, 2, 0],
    [18, 4, 0],
    [40, 6, 0],
    [64, 8, 0],
  ],
};
export const liveStepBytes = Uint8Array.from(
  [...stepLadder.bids, ...stepLadder.asks].flatMap(([end, offset]) => [
    end,
    offset,
  ]),
);
